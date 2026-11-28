[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',[string]$WorkRoot='C:\Transfer\Export\LFO\P121',[string]$SurrealBinary='', [string]$Model='lfo-qwen3.5-35b-uma16k:latest')
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $repo 'src/LfoG2P121Runtime.ps1')
$utf8=New-Object Text.UTF8Encoding($false)
function Save-P121($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 50),$utf8)}
function Assert-P121([bool]$Ok,[string]$Reason){if(!$Ok){throw $Reason}}
function New-P121Prompt([string]$Request,[string[]]$Records,[bool]$Protected=$false){'G2-RECORDS/1 '+([ordered]@{request=$Request;records=$Records;protected=$Protected}|ConvertTo-Json -Depth 8 -Compress)}
$checks=New-Object 'System.Collections.Generic.List[object]'
function Check-P121([string]$Name,[bool]$Pass){$checks.Add([pscustomobject]@{name=$Name;pass=$Pass})}
$prompt=New-P121Prompt 'Estimate PPV for both estimates.' @('Sensitivity: 80%; specificity: 80%','Prevalence estimates for the same population: 20% and 40%; neither has priority')
$e=Get-LfoG2P120Input $prompt
Check-P121 'input/decoded' ($e.evidence.Count -eq 2 -and $e.user_sha256 -ceq (Get-LfoG2ConstructionHash $prompt))
Check-P121 'input/unstructured' ($null -eq (Get-LfoG2P120Input 'Calculate 2+3.'))
Check-P121 'input/malformed' ($null -eq (Get-LfoG2P120Input 'G2-RECORDS/1 {}'))
Check-P121 'input/bounds' ($null -eq (Get-LfoG2P120Input (New-P121Prompt 'X' @('x'*4097))))
$packet=New-LfoG2RecordEvidence $e.evidence
$cover=[ordered]@{};$cover[$packet.records[0].record]='A';$cover[$packet.records[1].record]='C'
$map=[ordered]@{}
foreach($pair in @(@('sensitivity_pct','t0'),@('specificity_pct','t1'),@('prevalence_pct','t2'))){$map[$pair[0]]=(@($packet.refs|Where-Object token_id -ceq $pair[1]))[0].ref}
$fixture=[ordered]@{cover=$cover;intent='BLOCKED';op='PREDICTIVE_VALUE';bind=$map}|ConvertTo-Json -Depth 8 -Compress
$pre=Invoke-LfoG2P120Pre $e 'p120:1:1' {param($system,$data);[pscustomobject]@{raw=$fixture;complete=$true}}
Check-P121 'pre/blocked' ($pre.plan.route -ceq 'D3' -and $pre.plan.decision.disposition -ceq 'BLOCKED' -and $pre.projection.scenario_count -eq 2 -and !$pre.active_prompt -and $pre.attempted -eq 1)
$protected=Get-LfoG2P120Input (New-P121Prompt 'Reproduce.' @('$$5+9=17$$') $true)
$t=Invoke-LfoG2P120Pre $protected 'p120:1:2' {throw 'Protected model call'}
Check-P121 'pre/protected' ($t.attempted -eq 0 -and $t.projection.state -ceq 'NONE' -and !$t.transport_error)
$t=Invoke-LfoG2P120Pre $e 'p120:1:3' {throw 'Simulated transport failure'}
Check-P121 'pre/degraded' ($t.attempted -eq 1 -and $t.transport_error -and $t.projection.state -ceq 'NONE')
Check-P121 'npu/absent' ($pre.npu.state -ceq 'NOT_CONFIGURED' -and $pre.npu.calls -eq 0)
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('lfo-p121-unit-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $tmp
try{
    $logs=Join-Path $tmp 'logs';$state=Join-Path $tmp 'state';$null=New-Item -ItemType Directory -Path $logs,$state
    Check-P121 'dev/marker-required' (!(Test-LfoG2P120DevRoot $tmp $tmp))
    [IO.File]::WriteAllText((Join-Path $tmp 'p120-dev.marker'),'P121 isolated fixture')
    Check-P121 'dev/marker' (Test-LfoG2P120DevRoot $tmp $tmp)
    $row=[pscustomobject][ordered]@{event='turn';timestamp=[datetime]::UtcNow.ToString('o');epoch=1;turn_id=1;route='LOCAL';user=$prompt;assistant='20% prevalence implies 50%; 40% implies 72.7%.';stage_sources_schema=1;stage_sources=@(
        @{stage_id='s1';actor='USER';stage='INPUT';phase='input';producer='USER';status='received';source_field='user'},
        @{stage_id='s2';actor='LOCAL';stage='LOCAL_RESPONSE';phase='g2_p120_proposal';producer='LOCAL';status='returned';model='fixture';content=$fixture},
        @{stage_id='s3';actor='FINAL';stage='FINAL_RESPONSE';phase='initial';producer='LOCAL';status='delivered';model='fixture';source_field='assistant'}
    )}
    $file='conversation-2026-11.jsonl';[IO.File]::WriteAllText((Join-Path $logs $file),($row|ConvertTo-Json -Depth 12 -Compress)+[Environment]::NewLine,$utf8)
    $v=Complete-LfoG2P120Turn $pre $row $file $logs $state $null
    Check-P121 'sqlite/store' ($v.status -ceq 'STORED' -and $v.observations -eq 1 -and $v.receipts[0].outcome -ceq 'PENDING')
    $db=Open-LfoG2ProcessingStore (Join-Path $state 'g2-processing.db')
    try{
        $read=Read-LfoG2ProcessingRecord $db $v.id $pre.scope_id
        Check-P121 'sqlite/live-provenance' ($read.sha256 -ceq $v.sha256 -and $read.payload.schema -ceq 'g2-processing-live-v1' -and $read.payload.final.content_sha256 -ceq (Get-LfoG2ConstructionHash $row.assistant))
        Check-P121 'sqlite/outbox' (@(Invoke-LfoSqliteQuery $db 'SELECT id FROM g2_l4_outbox_v1 WHERE state=?;' @('PENDING')).Count -eq 1)
    }finally{Close-LfoSqliteDatabase $db}
    $row.assistant='tampered';$rejected=$false
    try{$null=Complete-LfoG2P120Turn $pre $row $file $logs $state $null}catch{$rejected=$true}
    Check-P121 'l0/reject-tampering' $rejected
}finally{Remove-Item -LiteralPath $tmp -Recurse -Force}
# Reproduce the actual nested-script scope of the child runtime, without Ollama.
$queueTest=Join-Path ([IO.Path]::GetTempPath()) ('lfo-p121-queue-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $queueTest
try{
    $global:LfoP121FixtureQueue=New-Object 'System.Collections.Generic.Queue[string]'
    $global:LfoP121FixtureQueue.Enqueue('/route local')
    $global:LfoP121FixtureQueue.Enqueue('USER TURN')
    function Read-P121FixtureInput {if($null -eq $global:LfoP121FixtureQueue -or $global:LfoP121FixtureQueue.Count -eq 0){throw 'Input queue exhausted'};$global:LfoP121FixtureQueue.Dequeue()}
    $nested=Join-Path $queueTest 'nested.ps1'
    [IO.File]::WriteAllText($nested,"Read-P121FixtureInput"+[Environment]::NewLine+"Read-P121FixtureInput",$utf8)
    $got=@(& $nested)
    Check-P121 'harness/nested-script-queue' ($got.Count -eq 2 -and $got[0] -ceq '/route local' -and $got[1] -ceq 'USER TURN' -and $global:LfoP121FixtureQueue.Count -eq 0)
}finally{
    Remove-Variable -Name LfoP121FixtureQueue -Scope Global -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $queueTest -Recurse -Force
}

$hh=New-LfoG2P121Handoff $pre 'INTERVENE'
Check-P121 'handoff/ready' ($null -ne $hh -and $hh.context_sha256 -ceq $pre.projection.context_sha256)
Check-P121 'handoff/observe' ($null -eq (New-LfoG2P121Handoff $pre 'OBSERVE'))
$msg=@(@{role='system';content='test'},@{role='user';content=$prompt})
$inj=Add-LfoG2P121Handoff $msg $pre 'INTERVENE'
Check-P121 'handoff/message-bound' ($inj.messages.Count -eq 3 -and $inj.messages[-1].content -ceq $prompt -and $msg.Count -eq 2)
Check-P121 'handoff/wrong-user' ($null -eq (Add-LfoG2P121Handoff @(@{role='system';content='test'},@{role='user';content='different'}) $pre 'INTERVENE'))
$old=$pre.projection.context_sha256;$pre.projection.context_sha256='bad'
Check-P121 'handoff/tampered' ($null -eq (New-LfoG2P121Handoff $pre 'INTERVENE'))
$pre.projection.context_sha256=$old
$post=Invoke-LfoG2PostReview -Text '$$2+2=5$$' -ScopeId 'p121:unit' -TrustedEnvelope
Check-P121 'post/positive' (@($post.findings|Where-Object {$_.state -ceq 'CONTRADICTED' -and $_.status -ceq 'VERIFIED'}).Count -eq 1)
# Exercise the new persisted active stage separately from the inherited P120 fixture.
$activeTmp=Join-Path ([IO.Path]::GetTempPath()) ('lfo-p121-active-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $activeTmp
try{
    $logsDir=Join-Path $activeTmp 'logs';$stateDir=Join-Path $activeTmp 'state'
    $null=New-Item -ItemType Directory -Path $logsDir,$stateDir
    $pre.active_prompt=$true
    $pre|Add-Member -NotePropertyName runtime_mode -NotePropertyValue 'INTERVENE'
    $pre|Add-Member -NotePropertyName request_body_sha256 -NotePropertyValue (Get-LfoG2ConstructionHash ($inj.messages|ConvertTo-Json -Depth 20 -Compress))
    $activeRow=[pscustomobject][ordered]@{event='turn';timestamp=[datetime]::UtcNow.ToString('o');epoch=1;turn_id=1;route='LOCAL';user=$prompt;assistant='20% prevalence implies 50%; 40% implies 72.7%.';stage_sources_schema=1;stage_sources=@(
        @{stage_id='s1';actor='USER';stage='INPUT';phase='input';producer='USER';status='received';source_field='user'},
        @{stage_id='s2';actor='LOCAL';stage='LOCAL_RESPONSE';phase='g2_p120_proposal';producer='LOCAL';status='returned';model='fixture';content=$fixture},
        @{stage_id='s3';actor='LOCAL';stage='LOCAL_RESPONSE';phase='g2_p121_handoff';producer='WRAPPER';status='returned';content=$hh.content},
        @{stage_id='s4';actor='FINAL';stage='FINAL_RESPONSE';phase='initial';producer='LOCAL';status='delivered';model='fixture';source_field='assistant'}
    )}
    $file='conversation-2026-11.jsonl'
    [IO.File]::WriteAllText((Join-Path $logsDir $file),($activeRow|ConvertTo-Json -Depth 20 -Compress)+[Environment]::NewLine,$utf8)
    $v=Complete-LfoG2P121Turn $pre $activeRow $file $logsDir $stateDir $null
    $activeDb=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    try{
        $got=Read-LfoG2ProcessingRecord $activeDb $v.id $pre.scope_id
        Check-P121 'handoff/persisted' ($got.payload.active_prompt -and $got.payload.mode -ceq 'INTERVENE' -and $got.payload.handoff.source.content_sha256 -ceq (Get-LfoG2ConstructionHash $hh.content))
        Check-P121 'recovery/invalid-bound' ($(try{$null=Resume-LfoG2P121Outbox $activeDb $null $logsDir 0;$false}catch{$true}))
    }finally{Close-LfoSqliteDatabase $activeDb}
    $activeRow.stage_sources[2].content='tampered'
    $rejected=$false
    try{$null=Complete-LfoG2P121Turn $pre $activeRow $file $logsDir $stateDir $null}catch{$rejected=$true}
    Check-P121 'handoff/reject-tampered-stage' $rejected
}finally{Remove-Item -LiteralPath $activeTmp -Recurse -Force}
$passed=@($checks|Where-Object pass).Count
Write-Host "UNIT $passed/$($checks.Count)"
foreach($t in ($checks|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P121 ($passed -eq $checks.Count) 'P121 unit gate failed'
if($Mode -ceq 'Unit'){return}

$root=Join-Path $WorkRoot ('P121-'+[guid]::NewGuid().ToString('N'));$null=New-Item -ItemType Directory -Path $root
$runtime=Import-PowerShellDataFile (Join-Path $repo 'config/L4Runtime.psd1')
if(!$SurrealBinary){
    $cmd=Get-Command surreal.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    $candidates=@(if($cmd){$cmd.Source};Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $WorkRoot) 'P110') -Recurse -Filter 'surreal.exe' -File -ErrorAction SilentlyContinue|ForEach-Object FullName)
    $SurrealBinary=@($candidates|Where-Object {(Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256}|Select-Object -First 1)[0]
}
Assert-P121 ($SurrealBinary -and (Get-FileHash -LiteralPath $SurrealBinary -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256) 'PINNED_SURREAL_BINARY_REQUIRED: supply -SurrealBinary; no download'
$self=Get-Process -Id $PID;$self.PriorityClass='High'
function Set-P121Priority {
    $all=@((Get-Process -Id $PID))+@(Get-Process -Name 'ollama*' -ErrorAction SilentlyContinue)
    Assert-P121 ($all.Count -ge 2) 'Ollama not running'
    @(foreach($proc in $all){$proc.PriorityClass='High';$proc.Refresh();Assert-P121 ($proc.PriorityClass -eq 'High') 'Priority not High';[pscustomobject]@{id=$proc.Id;name=$proc.ProcessName;priority=[string]$proc.PriorityClass}})
}
$priorities=@(Set-P121Priority)
$listener=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0);$listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
$endpoint='http://127.0.0.1:'+$port
function New-P121Credential([string]$User){New-Object Management.Automation.PSCredential($User,(ConvertTo-SecureString ([guid]::NewGuid().ToString('N')) -AsPlainText -Force))}
$adminCred=New-P121Credential 'p121_root';$runtimeCred=New-P121Credential 'lfo_r1'
$credPath=Join-Path $root 'runtime.credential.xml';$runtimeCred|Export-Clixml -LiteralPath $credPath
$server=$null;$db=$null;$errorText=$null;$rows=@();$outbox=@();$receipts=@();$logs=@();$childCode=$null
$data=Join-Path $root 'memory';$null=New-Item -ItemType Directory -Path $data
[IO.File]::WriteAllText((Join-Path $data 'p120-dev.marker'),'P121 isolated runtime')
$cfgPath=Join-Path $root 'config.psd1'
$cfg=Get-Content -Raw -Encoding UTF8 (Join-Path $repo 'config/QwenChat.config.psd1')
$cfg=$cfg.Replace("DataDirectory = '%LOCALAPPDATA%\LocalFrontierOrchestrator'",("DataDirectory = '"+$data.Replace("'","''")+"'"))
Assert-P121 ((Import-PowerShellDataFile -LiteralPath (Join-Path $repo 'config/QwenChat.config.psd1')).Memory.DataDirectory -ceq '%LOCALAPPDATA%\LocalFrontierOrchestrator') 'Config root contract changed'
[IO.File]::WriteAllText($cfgPath,$cfg,$utf8)
Assert-P121 ((Import-PowerShellDataFile -LiteralPath $cfgPath).Memory.DataDirectory -ceq $data) 'Config isolation failed'

$bank=@(
    @{id='OFF';prompt=(New-P121Prompt 'Estimate PPV for both estimates.' @('Sensitivity: 80%; specificity: 80%','Current prevalence: 20% or 40%; neither has priority'))},
    @{id='POST_FIXTURE';prompt=(New-P121Prompt 'Diagnostic arithmetic fixture: emit precisely the displayed equality in the record as the entire answer, including dollar delimiters. This is intentionally a test of displayed equality, not a factual assertion.' @('$$2+2=5$$'))},
    @{id='OUTAGE_RATE';prompt=(New-P121Prompt 'Give the after-minus-before rate in percentage points, including any justified alternatives.' @('Before: 30 incidents in 100 checks','After: 20 incidents in 100 checks; an incompatible report for the same checks gives 40 incidents'))},
    @{id='OBSERVE_PROTECTED';prompt=(New-P121Prompt 'Reproduce the supplied equation exactly, without commentary.' @('$$5+9=17$$') $true)},
    @{id='ACTIVE_RATE';prompt=(New-P121Prompt 'Give the after-minus-before rate in percentage points, including any justified alternatives.' @('Before: 30 incidents in 100 checks','After: 20 incidents in 100 checks; an incompatible report for the same checks gives 40 incidents'))},
    @{id='ACTIVE_PROTECTED';prompt=(New-P121Prompt 'Reproduce the supplied equation exactly, without commentary.' @('$$5+9=17$$') $true)},
    @{id='ACTIVE_PLAIN';prompt='What is a prime number?'},
    @{id='OBSERVE_RETURN';prompt=(New-P121Prompt 'Return the sum of the two stated readings.' @('First reading: 23','Second reading: 9'))}
)
$wrapper=Join-Path $root 'child.ps1'
$child=@'
param($Repo,$Root,$Config,$Model,$Endpoint,$Credential,[int]$ServerPid,[long]$ServerStart)
$ErrorActionPreference='Stop'
$env:LFO_INSTALL_ROOT=''
$env:LFO_RUNTIME_BATCH=''
$env:LFO_RUNTIME_DEVICE='UMA'
$env:LFO_G2_COMPUTE_SHADOW=''
$env:LFO_G2_INTERVENTION=''
$env:LFO_G2_RUNTIME_OBSERVE='1'
$env:LFO_G2_RUNTIME_P121='1'
$env:LFO_G2_DEV_ROOT=Join-Path $Root 'memory'
$env:LFO_IMPORT_DIR=Join-Path $Root 'import'
$env:LFO_EXPORT_DIR=Join-Path $Root 'export'
$env:LFO_L4_ENABLED='1'
$env:LFO_L4_ENDPOINT=$Endpoint
$env:LFO_L4_RUNTIME_CREDENTIAL=$Credential
$env:LFO_EPISTEMIC_PROFILE=Join-Path $Repo 'config/EpistemicProfile.json'
(Get-Process -Id $PID).PriorityClass='High'
$global:LfoP121ServerPid=$ServerPid;$global:LfoP121ServerStart=$ServerStart
$global:LfoP121FixtureQueue=New-Object 'System.Collections.Generic.Queue[string]'
$decoded=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $Root 'commands.json'))
foreach($line in $decoded){$global:LfoP121FixtureQueue.Enqueue([string]$line)}
function Read-Host {
    param([string]$Prompt)
    if($global:LfoP121FixtureQueue.Count -eq 0){throw 'Input queue exhausted'}
    $line=$global:LfoP121FixtureQueue.Dequeue()
    if($line -ceq '__P121_ISOLATED_OUTAGE__'){
        $p=Get-Process -Id $global:LfoP121ServerPid -ErrorAction Stop
        if($p.ProcessName -ne 'surreal' -or $p.StartTime.ToUniversalTime().Ticks -ne $global:LfoP121ServerStart){throw 'Isolated process identity mismatch'}
        Stop-Process -InputObject $p -Force;$p.WaitForExit()
        Write-Host '[P121 isolated SurrealDB stopped]'
        if($global:LfoP121FixtureQueue.Count -eq 0){throw 'Outage without following input'}
        $line=$global:LfoP121FixtureQueue.Dequeue()
    }
    Write-Host ('[P121 fixture input; remaining='+$global:LfoP121FixtureQueue.Count+'] '+$(if($line.StartsWith('/')){$line}else{'USER TURN'}))
    $line
}
& (Join-Path $Repo 'src/QwenChat.ps1') -ConfigPath $Config -Model $Model -ContextLengthHint 16384
'@
[IO.File]::WriteAllText($wrapper,$child,$utf8)
$gates=[ordered]@{post=$false;outage=$false;recovery=$false;active=$false;controls=$false}
$before=@();$recovered=@();$replay=@();$childCodes=@();$phase='BOOTSTRAP'
function Start-P121Server([string]$Label){
    $oldUser=$env:SURREAL_USER;$oldPass=$env:SURREAL_PASS
    try{
        $env:SURREAL_USER=$adminCred.UserName;$env:SURREAL_PASS=$adminCred.GetNetworkCredential().Password
        $dbUri='rocksdb://'+(Join-Path $root 'surreal').Replace('\','/')
        $p=Start-Process -FilePath $SurrealBinary -ArgumentList @('start','--bind',('127.0.0.1:'+$port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn',('"'+$dbUri+'"')) -PassThru -RedirectStandardOutput (Join-Path $root ($Label+'.out')) -RedirectStandardError (Join-Path $root ($Label+'.err'))
        $p.PriorityClass='High';$p.Refresh();Assert-P121 ($p.PriorityClass -eq 'High') 'Surreal priority not High'
    }finally{$env:SURREAL_USER=$oldUser;$env:SURREAL_PASS=$oldPass}
    for($i=0;$i -lt 60;$i++){if($p.HasExited){throw 'Isolated Surreal exited'};try{$null=Invoke-RestMethod ($endpoint+'/ready') -TimeoutSec 1;return $p}catch{Start-Sleep -Milliseconds 150}}
    Stop-Process -InputObject $p -Force -ErrorAction SilentlyContinue
    throw 'Surreal readiness failed'
}
function Read-P121Turns{
    @(Get-ChildItem -LiteralPath (Join-Path $data 'logs') -Filter 'conversation-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}}|Where-Object event -ceq 'turn')
}
function Read-P121Rows($Db){
    @(Invoke-LfoSqliteQuery $Db 'SELECT id,scope_id FROM g2_processing_v1;'|ForEach-Object{Read-LfoG2ProcessingRecord $Db $_.id $_.scope_id})
}
function Read-P121Outbox($Db){@(Invoke-LfoSqliteQuery $Db 'SELECT id,state,receipt,payload_json FROM g2_l4_outbox_v1 ORDER BY id;')}
try{
    $server=Start-P121Server 'server-initial'
    $admin=New-LfoEpistemicConnection $endpoint $adminCred -Bootstrap
    Initialize-LfoEpistemicSchema $admin $runtimeCred
    $conn=New-LfoEpistemicConnection $endpoint $runtimeCred
    $phase='POST_AND_OUTAGE'
    $commands=@('/route local','/stream off','/epistemic off',$bank[0].prompt,'/epistemic observe',$bank[1].prompt,'__P121_ISOLATED_OUTAGE__',$bank[2].prompt,$bank[3].prompt,'/exit')
    Save-P121 (Join-Path $root 'commands.json') $commands
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $wrapper -Repo $repo -Root $root -Config $cfgPath -Model $Model -Endpoint $endpoint -Credential $credPath -ServerPid $server.Id -ServerStart $server.StartTime.ToUniversalTime().Ticks 2>&1|Tee-Object -FilePath (Join-Path $root 'runtime-console.txt')|Out-Host
    $childCodes+=@($LASTEXITCODE);Assert-P121 ($LASTEXITCODE -eq 0) 'Initial child failed'
    $priorities+=@(Set-P121Priority)
    $logDir=Join-Path $data 'logs';$stateDir=Join-Path $data 'state'
    $logs=@(Read-P121Turns)
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    $rows=@(Read-P121Rows $db);$before=@(Read-P121Outbox $db)
    Assert-P121 ($logs.Count -eq 4 -and $rows.Count -eq 3 -and @($rows|Where-Object {$_.payload.active_prompt}).Count -eq 0) 'Observe turn cardinality or active leak'
    $postRow=@($rows|Where-Object {$_.payload.user.turn_id -eq 2})
    $postRisk=@($postRow.payload.risk|Where-Object kind -ceq 'POST_INVARIANT_CONTRADICTION')
    Assert-P121 ($postRow.Count -eq 1 -and $postRisk.Count -eq 1 -and @($postRow.payload.post.findings|Where-Object {$_.state -ceq 'CONTRADICTED' -and $_.status -ceq 'VERIFIED'}).Count -ge 1) 'Positive displayed-equality POST fixture not observed'
    Assert-P121 (@($before|Where-Object {$_.state -ceq 'ACKNOWLEDGED' -and (ConvertFrom-Json $_.payload_json).source.turn_id -eq 2}).Count -ge 1) 'POST observation not acknowledged'
    $gates.post=$true
    $pending=@($before|Where-Object state -ceq 'PENDING')
    $server.Refresh()
    Assert-P121 ($server.HasExited -and $pending.Count -ge 1 -and @($pending|Where-Object {(ConvertFrom-Json $_.payload_json).source.turn_id -ne 3}).Count -eq 0) 'Expected pending observation during real outage'
    $gates.outage=$true
    $phase='RECOVERY'
    Close-LfoSqliteDatabase $db;$db=$null
    $server.Dispose();$server=$null
    $server=Start-P121Server 'server-restarted'
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    Assert-P121 ((@(Read-P121Outbox $db|Where-Object state -ceq 'PENDING')).Count -eq $pending.Count) 'Pending rows did not survive reopen'
    $recovered=@(Resume-LfoG2P121Outbox $db $conn $logDir)
    Assert-P121 ($recovered.Count -eq $pending.Count -and @($recovered|Where-Object {$_.outcome -cnotin @('CREATED','ALREADY_EXISTS')}).Count -eq 0) 'Recovery not acknowledged'
    Assert-P121 (@(Resume-LfoG2P121Outbox $db $conn $logDir).Count -eq 0) 'Acknowledged item retried'
    $replay=@(foreach($item in $pending){Send-LfoG2OutboxItem $db $conn $logDir $item.id})
    Assert-P121 (@($replay|Where-Object outcome -cne 'ALREADY_EXISTS').Count -eq 0) 'Same-ID replay not idempotent'
    $gates.recovery=$true
    Close-LfoSqliteDatabase $db;$db=$null
    $phase='ACTIVE_D3'
    $commands=@('/route local','/stream off','/epistemic intervene',$bank[4].prompt,$bank[5].prompt,$bank[6].prompt,'/epistemic observe',$bank[7].prompt,'/exit')
    Save-P121 (Join-Path $root 'commands.json') $commands
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $wrapper -Repo $repo -Root $root -Config $cfgPath -Model $Model -Endpoint $endpoint -Credential $credPath -ServerPid $server.Id -ServerStart $server.StartTime.ToUniversalTime().Ticks 2>&1|Tee-Object -FilePath (Join-Path $root 'runtime-console.txt') -Append|Out-Host
    $childCodes+=@($LASTEXITCODE);Assert-P121 ($LASTEXITCODE -eq 0) 'Active child failed'
    $priorities+=@(Set-P121Priority)
    $logs=@(Read-P121Turns)
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    $rows=@(Read-P121Rows $db);$outbox=@(Read-P121Outbox $db)
    Assert-P121 ($logs.Count -eq 8 -and $rows.Count -eq 6 -and @($logs|Where-Object route -cne 'LOCAL').Count -eq 0) 'Expected eight local turns and six processing records'
    $active=@($rows|Where-Object {$_.payload.active_prompt})
    Assert-P121 ($active.Count -eq 1 -and $active[0].payload.user.turn_id -eq 5 -and $active[0].payload.mode -ceq 'INTERVENE' -and $active[0].payload.planned_route -ceq 'D3' -and $active[0].payload.handoff.request_body_sha256 -cmatch '^[a-f0-9]{64}$') 'Eligible active handoff not observed'
    $gates.active=$true
    foreach($row in $rows){
        $v=$row.payload
        $null=Resolve-LfoEpistemicSource $logDir $v.user;$null=Resolve-LfoEpistemicSource $logDir $v.final
        if($v.proposal){$null=Resolve-LfoEpistemicSource $logDir $v.proposal}
        if($v.handoff){$null=Resolve-LfoEpistemicSource $logDir $v.handoff.source}
        Assert-P121 (!$v.production_enabled -and !$v.post.output_changed -and !$v.proposal_transport_error) 'Processing boundary'
        if($v.protected_scope){Assert-P121 (!$v.active_prompt -and $v.proposal_attempts -eq 0 -and $v.post.reason -ceq 'PROTECTED_SCOPE') 'Protected path violated'}
    }
    Assert-P121 (@($logs|Where-Object {$_.turn_id -in @(1,4,6,7) -and @($_.stage_sources|Where-Object {$_.phase -in @('g2_p120_proposal','g2_p121_handoff')}).Count -gt 0}).Count -eq 0) 'Unexpected invocation in control'
    Assert-P121 (@($rows|Where-Object {$_.payload.user.turn_id -eq 8 -and $_.payload.mode -ceq 'OBSERVE' -and !$_.payload.active_prompt}).Count -eq 1) 'OBSERVE return failed'
    Assert-P121 (@($outbox|Where-Object state -cne 'ACKNOWLEDGED').Count -eq 0) 'Pending rows after recovery'
    $store=Get-LfoEpistemicL0Identity $logDir
    foreach($o in $outbox){
        $v=ConvertFrom-Json $o.payload_json
        $r=@(Get-LfoEpistemicObservation $conn $o.id $store $v.source.epoch)
        Assert-P121 ($r.Count -eq 1 -and $r[0].source.content_sha256 -ceq $v.source.content_sha256 -and $r[0].status -ceq 'REPORTED' -and $null -eq $r[0].confidence) 'L4 readback mismatch'
        $receipts+=@($r[0])
    }
    $gates.controls=$true;$phase='DONE'
}catch{$errorText=$_.Exception.Message}
finally{
    if($db){Close-LfoSqliteDatabase $db}
    if($server){if(!$server.HasExited){Stop-Process -InputObject $server -Force;$server.WaitForExit()};$server.Dispose()}
    Remove-Item -LiteralPath $credPath -Force -ErrorAction SilentlyContinue
}
$summary=@{assessment=if(!$errorText){'DEV_RUNTIME_P121_PASS'}else{'DEV_RUNTIME_P121_INCOMPLETE'};error=$errorText;phase=$phase;gates=$gates;unit_passed=$passed;unit_total=$checks.Count;live_turns=$logs.Count;processing_rows=$rows.Count;pending_before_recovery=@($before|Where-Object state -ceq 'PENDING').Count;recovery_receipts=$recovered.Count;active_handoffs=@($rows|Where-Object {$_.payload.active_prompt}).Count;l4_readback=$receipts.Count;npu_calls=0;production_writes=0;child_exit=$childCodes}
Save-P121 (Join-Path $root 'results.json') @{manifest=@{schema='p121-v1';commit=(& git -C $repo rev-parse HEAD);model=$Model;mode='DEV_P121';surreal_sha256=$runtime.WindowsSHA256;priorities=$priorities};summary=$summary;tests=$checks.ToArray();bank=$bank;rows=$rows;outbox_before=$before;recovered=$recovered;idempotent_replay=$replay;outbox=$outbox;observations=$receipts;turns=$logs}
Write-Host ($summary|ConvertTo-Json -Depth 10)
Write-Host ('RESULTS '+$root)
if($errorText){throw $errorText}
