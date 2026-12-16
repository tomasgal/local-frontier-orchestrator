param([Parameter(Mandatory)][string]$SurrealBinary,[Parameter(Mandatory)][string]$OutputFile)
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {throw 'Use Windows PowerShell 5.1'}
. (Join-Path $PSScriptRoot '../research/g2/G123Consolidation.ps1')
. (Join-Path $PSScriptRoot '../src/LfoEpistemicObservatory.ps1')
$binary=(Resolve-Path -LiteralPath $SurrealBinary).Path
if ((Get-FileHash -LiteralPath $binary).Hash -ne '3e5e9d363a352be81f5a983d53f0bc0cd77a90e305f01e2fed929987cf79735c') { throw 'Unreviewed binary' }
. (Join-Path $PSScriptRoot '../src/LfoMemoryStore.ps1')
. (Join-Path $PSScriptRoot 'G123FixtureAdapters.ps1')
$dev=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$dir=Join-Path $dev ('G123B-test-'+[guid]::NewGuid().ToString('N'))


$null=New-Item -ItemType Directory -Path $dir
$server=$null
try {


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

    $source=Join-Path $PSScriptRoot 'fixtures/g123b/events.jsonl'
    $raw=[IO.File]::ReadAllText($source).Replace([string][char]13,'')
    if ((Get-LfoEpistemicHash $raw) -cne '11f6c4d629a83cd4b10d8cf55dff4f7c4709d7c9761345bd72d346b99bb3957f') {throw 'Event drift'}
    $file='conversation-2026-12.jsonl'
    $records=New-Object 'Collections.Generic.List[object]'
    $serial=0
    $arms='M0','M1','M2'
    foreach ($line in (Get-Content -LiteralPath $source -Encoding UTF8)) {
        $trajectory=ConvertFrom-Json -InputObject $line
        $serial++
        $logs=Join-Path $dir $trajectory.name
        $null=New-Item -ItemType Directory -Path $logs
        $store=Register-LfoEpistemicL0Store $logs
        $all=New-Object 'Collections.Generic.List[object]'
        $db=Open-LfoSqliteDatabase (Join-Path $logs 'index.sqlite')
        try {
            Invoke-LfoSqliteExec $db 'CREATE TABLE events(id TEXT PRIMARY KEY,project TEXT,store TEXT,epoch INTEGER,turn_no INTEGER,arrived INTEGER,origin TEXT,rev INTEGER,val TEXT,role TEXT,op TEXT,target TEXT,valid INTEGER,payload TEXT); CREATE INDEX scope_time ON events(project,store,epoch,turn_no);'
            $last=0
            foreach ($eventRow in $trajectory.events) {
                $step=[int]$eventRow.id
                $last=[Math]::Max($last,[int]$eventRow.turn)
                Add-TrajectoryEvent $eventRow
                $entries=@($all | Where-Object { $_.project_id -ceq 'lab' -and $_.source.epoch -eq 1 })
                $approved=@{}
                foreach ($entry in $entries) { $approved[$entry.id]=$entry }
                $manifest=[pscustomobject]@{enabled=$true;route='LOCAL';project_id='lab';store_id=$store;epoch=1
                    first_turn=1;last_turn=$last;entries=$entries}
                $digests=@{}
                $inputHash=''
                foreach ($trial in 0..2) {
                    foreach ($pos in 0..2) {
                        $arm=$arms[($step+$serial+$trial+$pos)%3]
                        $current=@{}; $invalid=@{}
                        $timer=New-Object Diagnostics.Stopwatch
                        $start=[GC]::GetAllocatedBytesForCurrentThread()
                        $timer.Start()
                        $rows=@(Read-TrajectoryWindow $arm)
                        $queryMs=$timer.Elapsed.TotalMilliseconds
                        $queryBytes=[GC]::GetAllocatedBytesForCurrentThread()-$start
                        $value=Get-TrajectoryResult $arm $rows
                        $timer.Stop()
                        $allocated=[GC]::GetAllocatedBytesForCurrentThread()-$start
                        $ids=@($rows | ForEach-Object observation_id | Sort-Object)
                        if (($ids -join '/') -cne (@($approved.Keys | Sort-Object) -join '/')) { throw 'Input ID mismatch' }
                        $digest=Get-LfoEpistemicHash (@($rows | Sort-Object observation_id | ForEach-Object {
                            $_.observation_id+':'+$_.payload_sha256+':'+$approved[$_.observation_id].valid
                        }) -join '/')
                        if ($inputHash -and $inputHash -cne $digest) {throw 'Different inputs'}
                        $inputHash=$digest
                        $json=ConvertTo-Json -InputObject $value -Depth 8 -Compress
                        if ($digests.ContainsKey($arm) -and $digests[$arm] -cne $json) { throw 'Unstable output' }
                        $digests[$arm]=$json
                        $records.Add([ordered]@{name=$trajectory.name;step=$step;store=$store;arm=$arm;trial=$trial
                            input_hash=$inputHash;elapsed_ms=$timer.Elapsed.TotalMilliseconds;read_ms=$queryMs
                            allocated=$allocated;read_allocated=$queryBytes;output_bytes=[Text.Encoding]::UTF8.GetByteCount($json)
                            result=$value})
                    }
                }
            }
        } finally { Close-LfoSqliteDatabase $db }
    }
    $outputPath=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile)
    $stream=[IO.File]::Open($outputPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $records.ToArray() -Depth 12 -Compress))
        $stream.Write($bytes,0,$bytes.Length)
    } finally { $stream.Dispose() }
    "PS $($PSVersionTable.PSVersion) trajectories=$serial snapshots=$($records.Count) identical scoped inputs and stable replay"
} finally {
    if ($server) {
        if (!$server.HasExited) { $server.Kill(); $server.WaitForExit() }
        $server.Dispose()
    }
    if ((Resolve-Path -LiteralPath $dir).Path -ceq $dir -and (Split-Path -Parent $dir) -ceq $dev -and
        (Split-Path -Leaf $dir) -cmatch '^G123B-test-[a-f0-9]{32}$') { Remove-Item -LiteralPath $dir -Recurse -Force }
}
