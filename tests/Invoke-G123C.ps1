param([Parameter(Mandatory)][ValidateSet('M0','M1','M2','M3','M1S')][string]$Variant,[Parameter(Mandatory)][string]$SurrealBinary,[Parameter(Mandatory)][string]$OutputFile)
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {throw 'Use Windows PowerShell 5.1'}
. (Join-Path $PSScriptRoot '../research/g2/G123Consolidation.ps1')
. (Join-Path $PSScriptRoot '../src/LfoEpistemicObservatory.ps1')
$binary=(Resolve-Path -LiteralPath $SurrealBinary).Path
if ((Get-FileHash -LiteralPath $binary).Hash -ne '3e5e9d363a352be81f5a983d53f0bc0cd77a90e305f01e2fed929987cf79735c') { throw 'Unreviewed binary' }
. (Join-Path $PSScriptRoot '../src/LfoMemoryStore.ps1')
. (Join-Path $PSScriptRoot 'G123FixtureAdapters.ps1')
. (Join-Path $PSScriptRoot '../research/g2/G123Identity.ps1')
$pidFile=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile+'.pid')
if ((Test-Path -LiteralPath $OutputFile) -or (Test-Path -LiteralPath $pidFile)) { throw 'Use an unused output path' }
$sqlite=$Variant -in @('M1','M1S')
$backend=if ($sqlite) {'Sqlite'} else {'Surreal'}
$semantic=$Variant -in @('M3','M1S')
$arm=if ($sqlite) {'M1'} elseif ($semantic) {'M2'} else {$Variant}
$dev=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$dir=Join-Path $dev ('G123C-test-'+[guid]::NewGuid().ToString('N'))


$null=New-Item -ItemType Directory -Path $dir
$server=$null
try {


    if (!$sqlite) {
    $socket=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0)
    $socket.Start()
    try { $port=$socket.LocalEndpoint.Port } finally { $socket.Stop() }
    $uri='http://127.0.0.1:'+$port
    $secret=[guid]::NewGuid().ToString('N')
    $runtime=Get-G123Credential 'lfo_r1' ([guid]::NewGuid().ToString('N'))
    $admin=New-LfoEpistemicConnection $uri (Get-G123Credential 'test_root' $secret) -Bootstrap
    $conn=New-LfoEpistemicConnection $uri $runtime
    $oldUser=$env:SURREAL_USER; $oldPass=$env:SURREAL_PASS
    try {
        $env:SURREAL_USER='test_root'; $env:SURREAL_PASS=$secret
        $server=Start-Process -FilePath $binary -ArgumentList @('start','--bind',('127.0.0.1:'+$port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn','memory') -WorkingDirectory $dir -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $dir 'db.out') -RedirectStandardError (Join-Path $dir 'db.err')
    } finally { $env:SURREAL_USER=$oldUser; $env:SURREAL_PASS=$oldPass }
    $ready=$false
    foreach ($attempt in 1..60) {
        if ($server.HasExited) { throw (Get-Content (Join-Path $dir 'db.err') -Raw) }
        try { $null=Invoke-RestMethod ($uri+'/ready') -TimeoutSec 1; $ready=$true; break } catch { Start-Sleep -Milliseconds 150 }
    }
    if (!$ready -or $server.HasExited) { throw 'Fixture unavailable' }
    Initialize-LfoEpistemicSchema $admin $runtime

    [IO.File]::WriteAllText($pidFile,[string]$server.Id)
    }

    $source=Join-Path $PSScriptRoot 'fixtures/g123c/sources.jsonl'
    $raw=[IO.File]::ReadAllText($source).Replace([string][char]13,'')
    if ((Get-LfoEpistemicHash $raw) -cne '031b609728b1c8bb3ae63438d6fefc69a1a95f06b36ba55456297a2643f28c8b') {throw 'Unreviewed source records'}
    $file='conversation-2026-12.jsonl'
    $records=New-Object 'Collections.Generic.List[object]'
    $serial=0
    foreach ($line in (Get-Content -LiteralPath $source -Encoding UTF8)) {
        $trajectory=ConvertFrom-Json -InputObject $line
        $serial++
        $logs=Join-Path $dir $trajectory.name
        $null=New-Item -ItemType Directory -Path $logs
        $store=Register-LfoEpistemicL0Store $logs
        $all=New-Object 'Collections.Generic.List[object]'
        $db=$null
        try {
            if ($sqlite) {
                $db=Open-LfoSqliteDatabase (Join-Path $logs 'index.sqlite')
                Invoke-LfoSqliteExec $db 'CREATE TABLE events(id TEXT PRIMARY KEY,project TEXT,store TEXT,epoch INTEGER,turn_no INTEGER,arrived INTEGER,origin TEXT,rev INTEGER,val TEXT,role TEXT,op TEXT,target TEXT,valid INTEGER,payload TEXT); CREATE INDEX scope_time ON events(project,store,epoch,turn_no);'
            }
            foreach ($eventRow in $trajectory.events) {
                $step=[int]$eventRow.id
                $last=$step
                Add-TrajectoryEvent $eventRow $backend
                $entries=@($all | Where-Object { $_.project_id -ceq 'lab' -and $_.source.epoch -eq 1 })
                $approved=@{}
                foreach ($entry in $entries) { $approved[$entry.id]=$entry }
                $manifest=[pscustomobject]@{enabled=$true;route='LOCAL';project_id='lab';store_id=$store;epoch=1
                    first_turn=1;last_turn=$last;entries=$entries}
                foreach ($trial in 0..2) {
                    $current=@{}; $invalid=@{}
                    $timer=New-Object Diagnostics.Stopwatch
                    $start=[GC]::GetAllocatedBytesForCurrentThread()
                    $timer.Start()
                    $rows=@(Read-TrajectoryWindow $arm)
                    $readMs=$timer.Elapsed.TotalMilliseconds
                    $base=Get-TrajectoryResult $arm $rows
                    $result=Get-G123SourceProjection $base $manifest $logs $semantic
                    $timer.Stop()
                    $allocated=[GC]::GetAllocatedBytesForCurrentThread()-$start
                    $seen=@($rows | Sort-Object observation_id | ForEach-Object {
                        $_.observation_id+':'+$_.source.content_sha256+':'+(Get-LfoEpistemicHash $_.excerpt)
                    })
                    $records.Add([ordered]@{trajectory=$trajectory.name;step=$step;trial=$trial;arm=$Variant
                        fingerprint=Get-LfoEpistemicHash ($seen -join '/');result=$result
                        read_ms=$readMs;ms=$timer.Elapsed.TotalMilliseconds;allocation=$allocated})
                }
            }
        } finally { if ($db) {Close-LfoSqliteDatabase $db} }
    }
    $outputPath=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile)
    $stream=[IO.File]::Open($outputPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $records.ToArray() -Depth 12 -Compress))
        $stream.Write($bytes,0,$bytes.Length)
    } finally { $stream.Dispose() }
    "PS $($PSVersionTable.PSVersion) trajectories=$serial snapshots=$($records.Count)"
} finally {
    if ($server) {
        if (!$server.HasExited) { $server.Kill(); $server.WaitForExit() }
        $server.Dispose()
    }
    if ((Resolve-Path -LiteralPath $dir).Path -ceq $dir -and (Split-Path -Parent $dir) -ceq $dev -and
        (Split-Path -Leaf $dir) -cmatch '^G123C-test-[a-f0-9]{32}$') { Remove-Item -LiteralPath $dir -Recurse -Force }
}
