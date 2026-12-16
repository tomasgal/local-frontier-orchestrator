param([Parameter(Mandatory)][string]$SurrealBinary,[Parameter(Mandatory)][string]$OutputFile)
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {throw 'Use Windows PowerShell 5.1'}
. (Join-Path $PSScriptRoot '../research/g2/G123Consolidation.ps1')
. (Join-Path $PSScriptRoot '../src/LfoEpistemicObservatory.ps1')
$binary=(Resolve-Path -LiteralPath $SurrealBinary).Path
if ((Get-FileHash -LiteralPath $binary).Hash -ne '3e5e9d363a352be81f5a983d53f0bc0cd77a90e305f01e2fed929987cf79735c') { throw 'Unreviewed binary' }
. (Join-Path $PSScriptRoot '../src/LfoMemoryStore.ps1')
. (Join-Path $PSScriptRoot 'G123FixtureAdapters.ps1')

. (Join-Path $PSScriptRoot '../research/g2/G12Replay.ps1')
. (Join-Path $PSScriptRoot '../research/g2/G123Identity.ps1')
$repo=Split-Path -Parent $PSScriptRoot
$env:LFO_INSTALL_ROOT=$null
$env:LFO_RUNTIME_BATCH=$null
$env:LFO_L4_ENABLED='0'
$env:LFO_RUNTIME_DEVICE='CPU'
$tag='79893a245870e2084d84409be86b15874cdd87b7'

. (Join-Path $PSScriptRoot 'G125View.ps1')

function Invoke-G125Cell($App,$Arm,$Mode,$Feed,[bool]$UseH0,$Scenario,$Binding) {
    # Fresh fixture per invocation. P144 has no live switch in this harness.
    $lab=Join-Path $dir ([guid]::NewGuid().ToString('N'))
    $mem=Join-Path $lab 'memory';$cfgDir=Join-Path $lab 'config'
    foreach ($d in @($mem,$cfgDir)) { [void][IO.Directory]::CreateDirectory($d) }
    $env:LFO_G2_DEV_ROOT=$mem
    [IO.File]::WriteAllText((Join-Path $mem 'p144-isolated.marker'),'')
    [IO.File]::WriteAllText((Join-Path $mem 'p120-dev.marker'),'')
    $cfg=Join-Path $cfgDir 'QwenChat.config.psd1'
    $template=[IO.File]::ReadAllText((Join-Path $App 'config/QwenChat.config.psd1')).Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',$mem.Replace("'","''")).Replace('L0StageSourcesEnabled = $false','L0StageSourcesEnabled = $true').Replace('http://127.0.0.1:11434','http://127.0.0.1:1')
    [IO.File]::WriteAllText($cfg,$template,[Text.UTF8Encoding]::new($true))
    $fixtureModel='qwen3.5:4b'
    $mock=@{model=$fixtureModel;done=$true;done_reason='stop';message=@{content=(@{route='LOCAL';answer=$Scenario.original;memory_note='';memory_ops=@()}|ConvertTo-Json -Compress)}}
    $session=@{root=$mem;settings=@{num_ctx=16384;num_gpu=0;seed=132};g2_mode='OBSERVE'
        local_calls=[Collections.Generic.List[object]]::new();responses=@{local_generation=$mock}
        install_state=[pscustomobject]@{InstallRoot=$lab;AppRoot=$App;LFO=[pscustomobject]@{RuntimeContract='v9.7.2'
            G2RuntimeEnabled=$false;DefaultProfile='CPU';MemoryDirectory=$mem;ConfigPath=$cfg}}}
    $init=[Diagnostics.Stopwatch]::StartNew()
    . (Join-Path $App 'src/QwenChat.ps1') -Model $fixtureModel -ConfigPath $cfg -ContextLengthHint 16384 -P144Session $session *> $null
    $script:LfoRouteMode='LOCAL'
    $init.Stop()
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $view=New-G125View $Feed $Mode
    $packet=ConvertTo-Json -InputObject ([ordered]@{request=$Scenario.question;records=$view.docs;index=$view.index}) -Depth 10 -Compress
    $start=$clock.Elapsed.TotalMilliseconds
    Invoke-Qwen $packet *> $null
    $appMs=$clock.Elapsed.TotalMilliseconds-$start
    $result=$session.last_turn
    if ($session.local_calls.Count -ne 1 -or $session.local_calls[0].transport -cne 'DETERMINISTIC_REPLAY' -or
        $result.route -cne 'LOCAL' -or $result.answer -cne $Scenario.original -or $result.receipt.l2_written.Count) {throw "Unexpected replay $Arm $($Scenario.id)"}
    $sent=ConvertFrom-Json -InputObject $session.local_calls[0].request_json
    if (!$sent.messages[-1].content.Contains($packet)) { throw 'Evidence packet missing from generator' }
    $stage=[Diagnostics.Stopwatch]::StartNew()
    $answer=$result.answer
    $action='PASS_THROUGH';$warrant='NOT_RUN'
    if ($UseH0) {
        $case=[pscustomobject]@{id=$Scenario.id;user=$Scenario.question;original=$answer;proposal=$Scenario.proposal
            history=@($view.docs | ForEach-Object {$_.content})}
        if ($Binding) {
            # Never renumber a truncated history or derive trust from the proposed text.
            $ok=($view.docs.Count -eq 2)
            for ($n=0;$ok -and $n -lt 2;$n++) {
                $v=$view.docs[$n];$b=$Binding.records[$n]
                $ok=$v.turn -eq $b.turn_id -and $v.epoch -eq $b.epoch -and $v.actor -ceq 'USER' -and
                    $v.stage -ceq 's1' -and $v.sha -ceq $b.content_sha256
            }
            $warrant=if ($ok) {Get-LfoG12CorrectionWarrant $case $Binding} else {'UNSUPPORTED'}
        } else { $warrant=Get-LfoG12Warrant $case }
        $preference=if ($warrant -ceq 'PROVEN') {'REVISED'} else {'UNKNOWN'}
        $action=Resolve-LfoG12Authorization 'OPEN' $warrant $preference
        if ($action -ceq 'REPLACE') { $answer=$case.proposal }
    }
    $stage.Stop()
    # The replay captures pre-H0 host output; only this sink is the proposed display.
    function Write-LfoMarkdown([string]$Text) { $Text }
    $script:LfoStreamShownPrefix=''
    $visible=@(Write-LfoFinalAnswer $answer)
    $clock.Stop()
    if ($visible.Count -ne 1 -or !$answer.Equals($visible[0])) {throw 'display mismatch'}
    [pscustomobject][ordered]@{id=$Scenario.id;mode=$Mode;arm=$Arm;feed=$Feed;h0=$UseH0
        record_count=$view.docs.Count;packet_hash=Get-LfoEpistemicHash $packet
        evidence_hash=Get-LfoEpistemicHash (ConvertTo-Json -InputObject $view.docs -Depth 8 -Compress)
        original=Get-LfoEpistemicHash $Scenario.original;final=Get-LfoEpistemicHash $answer
        warrant=$warrant;action=$action;index_state=$view.index.state
        startup_ms=$init.Elapsed.TotalMilliseconds;retrieval_ms=$view.retrieval;consolidation_ms=$view.projection
        qwen_replay_ms=$appMs;arbitration_ms=$stage.Elapsed.TotalMilliseconds;app_ms=$clock.Elapsed.TotalMilliseconds}
}
$dev=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$dir=Join-Path $dev ('G125A-test-'+[guid]::NewGuid().ToString('N'))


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


    # A local, immutable distribution snapshot. No checkout or deployment changes.
    $archive=Join-Path $dir 'stable.zip'
    $stable=Join-Path $dir 'stable'
    & git -C $repo archive '--format=zip' "-o" $archive $tag src config policy schema
    if ($LASTEXITCODE) {throw 'Stable tag missing'}
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($archive,$stable)
    $fixture=Join-Path $PSScriptRoot 'fixtures/g125a'
    $source=Join-Path $fixture 'cases.json'; $proof=Join-Path $fixture 'bindings.json'
    if ((Get-FileHash $source).Hash -ne '75E7EFD0B71991DB2FD1B20A0347783C4C95EDF01CA80954E3B363E5CEEA85D0' -or
        (Get-FileHash $proof).Hash -ne 'DE016BBBAE96C089E90BCEFC7BDD728B5258975B504FE0D39E9D4BB62298254A') {throw 'Fixture drift'}
    $bindings=Get-Content -Raw -Encoding UTF8 $proof | ConvertFrom-Json
    $cases=Get-Content -Raw -Encoding UTF8 $source | ConvertFrom-Json
    $results=New-Object 'Collections.Generic.List[object]'
    $serial=0
    $arms='stable','base','H0','raw','rawH','sql','sqlH','l4','l4H'
    $feeds='native','native','native','raw','raw','sql','sql','l4','l4'
    foreach ($trajectory in $cases) {
        $serial++
        $logs=Join-Path $dir $trajectory.id
        $null=New-Item -ItemType Directory -Path $logs
        $store=Register-LfoEpistemicL0Store $logs
        $file='conversation-2026-12.jsonl'
        $all=New-Object 'Collections.Generic.List[object]'
        $db=Open-LfoSqliteDatabase (Join-Path $logs 'index.sqlite')
        try {
            Invoke-LfoSqliteExec $db 'CREATE TABLE events(id TEXT PRIMARY KEY,project TEXT,store TEXT,epoch INTEGER,turn_no INTEGER,arrived INTEGER,origin TEXT,rev INTEGER,val TEXT,role TEXT,op TEXT,target TEXT,valid INTEGER,payload TEXT); CREATE INDEX scope_time ON events(project,store,epoch,turn_no);'
            $last=0;$step=0
            foreach ($e in $trajectory.events) {
                $last=$step=[int]$e.id
                Add-TrajectoryEvent $e
            }
            $entries=@($all | Where-Object { $_.project_id -ceq 'lab' -and $_.source.epoch -eq 1 })
            $approved=@{}
            foreach ($entry in $entries) { $approved[$entry.id]=$entry }
            $manifest=[pscustomobject]@{enabled=$true;route='LOCAL';project_id='lab';store_id=$store;epoch=1
                first_turn=1;last_turn=$last;entries=$entries}
            $binding=$bindings | Where-Object id -CEQ $trajectory.id
            foreach ($regime in 'full','recent') {
                foreach ($i in 0..8) {
                    $j=($i+$serial)%9
                    $appPath=if ($j -eq 0) {$stable} else {$repo}
                    $r=Invoke-G125Cell $appPath $arms[$j] $regime $feeds[$j] ($j -in 2,4,6,8) $trajectory $binding
                    $results.Add($r)
                }
            }
        } finally { Close-LfoSqliteDatabase $db }
        Write-Host "$($trajectory.id) $($results.Count) rows"
    }
    $target=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile)
    $stream=[IO.File]::Open($target,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $results.ToArray() -Depth 10 -Compress))
        $stream.Write($bytes,0,$bytes.Length)
    } finally { $stream.Dispose() }
} finally {
    if ($server) {
        if (!$server.HasExited) { $server.Kill(); $server.WaitForExit() }
        $server.Dispose()
    }
    if ((Resolve-Path -LiteralPath $dir).Path -ceq $dir -and (Split-Path -Parent $dir) -ceq $dev -and
        (Split-Path -Leaf $dir) -cmatch '^G125A-test-[a-f0-9]{32}$') { Remove-Item -LiteralPath $dir -Recurse -Force }
}
