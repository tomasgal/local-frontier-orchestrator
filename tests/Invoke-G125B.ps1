param([Parameter(Mandatory)][string]$SurrealBinary,[Parameter(Mandatory)][string]$OutputFile,[Parameter(Mandatory)][ValidateRange(1024,65535)][int]$Port,[switch]$ProjectL4OptIn,[int]$Limit=48,[ValidateSet('H0','H0-DIRECT')][string]$Arbitration='H0')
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
$env:LFO_RUNTIME_DEVICE='UMA'
$tag='79893a245870e2084d84409be86b15874cdd87b7'

. (Join-Path $PSScriptRoot 'G125View.ps1')
if (!$ProjectL4OptIn -or $Port -eq 11434 -or !$env:G125_TICKET -or $Limit -lt 1 -or $Limit -gt 48) {throw 'Explicit isolated host required'}
$gateway='http://127.0.0.1:'+$Port+'/'+$env:G125_TICKET
$expiry=[datetime]::UtcNow.AddHours(6)
function Invoke-G125BCell($App,$Arm,$Feed,[bool]$UseH0,$Scenario) {
    $projectId=$Scenario.id
    $fresh=Join-Path $dir ([guid]::NewGuid().ToString('N'))
    $mem=Join-Path $fresh 'memory'
    $cfgDir=Join-Path $fresh 'config'
    foreach ($d in @($mem,$cfgDir)) { [void][IO.Directory]::CreateDirectory($d) }
    $env:LFO_G2_DEV_ROOT=$mem
    foreach ($marker in 'p144-isolated.marker','p120-dev.marker') {
        [IO.File]::WriteAllText((Join-Path $mem $marker),'')
    }
    $cfg=Join-Path $cfgDir 'QwenChat.config.psd1'
    $template=[IO.File]::ReadAllText((Join-Path $App 'config/QwenChat.config.psd1')).Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',$mem.Replace("'","''")).Replace('http://127.0.0.1:11434',$gateway)
    [IO.File]::WriteAllText($cfg,$template,[Text.UTF8Encoding]::new($true))
    $projectPath=Join-Path $cfgDir 'project.psd1'
    if ($projectId -cnotmatch '\Ap10[0-4][0-9]\z') {throw 'fixture scope'}
    [IO.File]::WriteAllText($projectPath,"@{ProjectId='$projectId';ContextPolicy='SCOPED'}")
    $isStable=$Arm -ceq 'stable'
    $version=if ($isStable) {'v9.7.2'} else {'v9.7.2-dev'}
    $control=if ($UseH0) {'INTERVENE'} else {'OBSERVE'}
    if ($UseH0) {
        $cfgData=@{schemaVersion=1;settings=@{'Models.G2.Variant'='B';'Models.G2.Arbitration'=$Arbitration}}
        [IO.File]::WriteAllText((Join-Path $cfgDir 'user-settings.json'),(ConvertTo-Json $cfgData -Compress))
    }
    $session=@{root=$mem;settings=@{num_ctx=8192;num_gpu=99;seed=132};g2_mode=$control
        local_calls=[Collections.Generic.List[object]]::new()
        install_state=[pscustomobject]@{InstallRoot=$fresh;AppRoot=$App;Ollama=@{BaseUri=$gateway}
            LFO=[pscustomobject]@{RuntimeContract=$version;G2RuntimeEnabled=$false;DefaultProfile='UMA';MemoryDirectory=$mem;ConfigPath=$cfg}}}
    $timer=[Diagnostics.Stopwatch]::StartNew()
    . (Join-Path $App 'src/QwenChat.ps1') -Model 'm06-q4-q4:latest' -ConfigPath $cfg -ContextLengthHint 8192 -P144Session $session -ProjectConfig $projectPath *> $null
    $script:LfoRouteMode='LOCAL'
    $script:Config.LocalGeneration.Temperature=0.0
    $script:Config.LocalGeneration.NumPredictNormal=256
    $script:Config.LocalGeneration.UmaNumPredictNormal=256
    if ($script:LfoG2Controller.Mode -cne $control -or $script:LfoProject.Id -cne $projectId -or
        $script:LfoL4Recording.Status -cne 'DISABLED' -or
        ($UseH0 -and $script:LfoUserSettings['Models.G2.Arbitration'] -cne $Arbitration)) {throw 'DEV admission failed'}
    $timer.Stop()
    $slot=$projectId+'-'+$Arm
    $null=Invoke-RestMethod -Uri "$gateway/start/$slot" -Method Post -Headers @{Ticket=$env:G125_TICKET} -TimeoutSec 10
    $clock=[Diagnostics.Stopwatch]::StartNew()
    if (!$ProjectL4OptIn -or [datetime]::UtcNow -ge $expiry) {throw 'Project experiment inactive'}
    $view=New-G125View $Feed $Scenario.mode $projectId
    $packet=ConvertTo-Json -InputObject ([ordered]@{records=$view.docs;index=$view.index}) -Depth 10 -Compress
    if ($view.docs.Count) { $script:Messages+=@(@{role='user';content=$packet}) }
    if ($UseH0) {
        $binding=$null
        if ($view.docs.Count -eq 2) {
            $links=@(foreach ($d in $view.docs) {
                [ordered]@{scope=$projectId;epoch=$d.epoch;actor=$d.actor;turn_id=$d.turn;stage_id=('user-'+$d.turn);content_sha256=$d.sha}
            })
            $binding=[pscustomobject]@{id=$projectId;records=$links;epoch=1;next=3;request_sha256=Get-LfoG2ConstructionHash $Scenario.question}
        }
        $session.g125=[pscustomobject]@{project=$projectId;enabled=$true;project_l4=[bool]$ProjectL4OptIn
            feed=$Feed;docs=$view.docs;index=$view.index;packet=$packet;binding=$binding
            turn=$script:RuntimeState.next_turn_id;epoch=1;expires=$expiry
            request_hash=Get-LfoG2ConstructionHash $Scenario.question}
    }
    $start=$clock.Elapsed.TotalMilliseconds
    Invoke-Qwen $Scenario.question *> $null
    $clock.Stop()
    $result=$session.last_turn
    $calls=$session.local_calls
    $gen=@($calls | Where-Object phase -CEQ 'local_generation')
    $report=$null
    $invalid=$false
    if ($Arbitration -ceq 'H0-DIRECT') {
        $report=Invoke-RestMethod -Uri "$gateway/cell-status" -Method Get -TimeoutSec 10
        if ($report.project -cne $projectId -or $report.arm -cne $Arm -or $report.reason -cnotin @('valid','generation_limit','malformed_output','invalid_envelope','invalid_route','invalid_answer')) {throw 'Transport report mismatch'}
        $invalid=$report.reason -cne 'valid'
    }
    if (!$result -or $result.route -cne 'LOCAL' -or !$result.receipt -or $result.receipt.l2_written.Count -or $gen.Count -ne 1 -or !$gen[0].success -or
        @($calls | Where-Object { $_.transport -cne 'LIVE_LOCAL' }).Count) {throw "Runtime failure: $slot $($calls.phase -join ',')"}
    $extras=@($calls | Where-Object phase -CNE 'local_generation')
    if ($invalid) {
        if ($extras.Count -ne $report.blocked_recovery -or $extras.Count -gt 1 -or @($extras | Where-Object { $_.phase -cne 'answer_recovery' -or $_.success }).Count) {throw 'Unexpected invalid-output recovery'}
    } elseif (@($calls | Where-Object { !$_.success }).Count) {throw 'Failed runtime call'}
    $request=ConvertFrom-Json -InputObject $gen[0].request_json
    if (!$request.messages[-1].content.Equals($Scenario.question) -or
        ($view.docs.Count -and !@($request.messages | Where-Object {$_.content.Equals($packet)}).Count)) {throw 'Input not bound'}
    $rv=$result.routing.turn_review
    if ($invalid) {
        if ($rv.revision.accepted -or $rv.arbitration.action -ceq 'REPLACE') {throw 'Invalid generation authorized'}
        return [pscustomobject][ordered]@{id=$projectId;arm=$Arm;mode=$Scenario.mode;backend=$Feed;h0=$UseH0;strategy=if($UseH0){$Arbitration}else{'NONE'};version=$version
            packet_hash=Get-LfoG2ConstructionHash $packet;source_hash=Get-LfoG2ConstructionHash (ConvertTo-Json -InputObject $view.docs -Depth 8 -Compress)
            original=$null;final=$null;changed=$null;display=$result.answer;arbitration=$rv.arbitration;post_reason=$rv.post.reason
            generation_status='invalid_response';generation_reason=$report.reason;request_slot=$report.slot;blocked_recovery=$report.blocked_recovery
            phases=@($calls | ForEach-Object phase);startup_ms=$timer.Elapsed.TotalMilliseconds
            retrieval_ms=$view.retrieval;consolidation_ms=$view.projection;application_ms=$clock.Elapsed.TotalMilliseconds
            invoke_ms=($clock.Elapsed.TotalMilliseconds-$start);first_visible_ms=$script:LfoFirstVisibleAnswerMs}
    }
    $o=(ConvertFrom-Json -InputObject $gen[0].response.message.content).answer
    if ($UseH0 -and (!$rv.arbitration -or $rv.arbitration.effective -cne $Arbitration)) { throw 'No runtime audit' }
    if ($UseH0 -and $Arbitration -ceq 'H0-DIRECT' -and @($calls | Where-Object phase -CNE 'local_generation').Count) {throw 'Unexpected DIRECT model call'}
    $changed=!$result.answer.Equals($o)
    if ($changed -and (!$UseH0 -or $rv.arbitration.action -cne 'REPLACE' -or $rv.arbitration.warrant -cne 'PROVEN' -or !$rv.revision.accepted)) {throw 'Unauthorized change'}
    [pscustomobject][ordered]@{id=$projectId;arm=$Arm;mode=$Scenario.mode;backend=$Feed;h0=$UseH0;strategy=if($UseH0){$Arbitration}else{'NONE'};version=$version
        packet_hash=Get-LfoG2ConstructionHash $packet;source_hash=Get-LfoG2ConstructionHash (ConvertTo-Json -InputObject $view.docs -Depth 8 -Compress)
        original=$o;final=$result.answer;changed=$changed;arbitration=$rv.arbitration;post_reason=$rv.post.reason
        generation_status='valid';generation_reason=if($report){$report.reason}else{'valid'};request_slot=$report.slot;blocked_recovery=$report.blocked_recovery
        phases=@($calls | ForEach-Object phase);startup_ms=$timer.Elapsed.TotalMilliseconds
        retrieval_ms=$view.retrieval;consolidation_ms=$view.projection;application_ms=$clock.Elapsed.TotalMilliseconds
        invoke_ms=($clock.Elapsed.TotalMilliseconds-$start);first_visible_ms=$script:LfoFirstVisibleAnswerMs}
}
$dev=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$dir=Join-Path $dev ('G125B-test-'+[guid]::NewGuid().ToString('N'))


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
    if ($env:G125_STABLE_ARCHIVE) {
        $baseline=(Resolve-Path -LiteralPath $env:G125_STABLE_ARCHIVE).Path
        if ($env:G125_STABLE_SHA256 -cnotmatch '^[a-f0-9]{64}$' -or
            (Get-FileHash -LiteralPath $baseline -Algorithm SHA256).Hash.ToLowerInvariant() -cne $env:G125_STABLE_SHA256) {throw 'Stable archive mismatch'}
        Copy-Item -LiteralPath $baseline -Destination $archive -ErrorAction Stop
        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -cne $env:G125_STABLE_SHA256) {throw 'Stable archive copy mismatch'}
    } else {
        & git -C $repo archive '--format=zip' "-o" $archive $tag src config policy schema
        if ($LASTEXITCODE) {throw 'Stable tag missing'}
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($archive,$stable)
    $source=Join-Path $PSScriptRoot 'fixtures/g125b/pilot.json'
    if ((Get-FileHash $source).Hash -ne '692600116F665CF9E29088A5B620EA56083534F27B2CB6D2D349D74E0AD80B09') {throw 'Payload drift'}
    $cases=Get-Content -Raw -Encoding UTF8 $source | ConvertFrom-Json
    $results=New-Object 'Collections.Generic.List[object]'
    $serial=0
    $arms='stable','base','H0','raw','rawH','sql','sqlH','l4','l4H'
    $feeds='native','native','native','raw','raw','sql','sql','l4','l4'
    foreach ($trajectory in $cases) {
        if ($serial -ge $Limit) {break}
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
                $e.project=$trajectory.id
                Add-TrajectoryEvent $e
            }
            $entries=@($all | Where-Object { $_.project_id -ceq $trajectory.id -and $_.source.epoch -eq 1 })
            $approved=@{}
            foreach ($entry in $entries) { $approved[$entry.id]=$entry }
            $manifest=[pscustomobject]@{enabled=$true;route='LOCAL';project_id=$trajectory.id;store_id=$store;epoch=1
                first_turn=1;last_turn=$last;entries=$entries}
            foreach ($i in 0..8) {
                $j=($i+$serial)%9
                $appPath=if ($j -eq 0) {$stable} else {$repo}
                $r=Invoke-G125BCell $appPath $arms[$j] $feeds[$j] ($j -in 2,4,6,8) $trajectory
                $results.Add($r)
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
        (Split-Path -Leaf $dir) -cmatch '^G125B-test-[a-f0-9]{32}$') { Remove-Item -LiteralPath $dir -Recurse -Force }
}
