[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',[string]$WorkRoot='C:\Transfer\Export\LFO\P120',[string]$SurrealBinary='', [string]$Model='lfo-qwen3.5-35b-uma16k:latest')
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $repo 'src/LfoG2P120Runtime.ps1')
$utf8=New-Object Text.UTF8Encoding($false)
function Save-P120($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 50),$utf8)}
function Assert-P120([bool]$Ok,[string]$Reason){if(!$Ok){throw $Reason}}
function New-P120Prompt([string]$Request,[string[]]$Records,[bool]$Protected=$false){'G2-RECORDS/1 '+([ordered]@{request=$Request;records=$Records;protected=$Protected}|ConvertTo-Json -Depth 8 -Compress)}
$checks=New-Object 'System.Collections.Generic.List[object]'
function Check-P120([string]$Name,[bool]$Pass){$checks.Add([pscustomobject]@{name=$Name;pass=$Pass})}
$prompt=New-P120Prompt 'Estimate PPV for both estimates.' @('Sensitivity: 80%; specificity: 80%','Prevalence estimates for the same population: 20% and 40%; neither has priority')
$e=Get-LfoG2P120Input $prompt
Check-P120 'input/decoded' ($e.evidence.Count -eq 2 -and $e.user_sha256 -ceq (Get-LfoG2ConstructionHash $prompt))
Check-P120 'input/unstructured' ($null -eq (Get-LfoG2P120Input 'Calculate 2+3.'))
Check-P120 'input/malformed' ($null -eq (Get-LfoG2P120Input 'G2-RECORDS/1 {}'))
Check-P120 'input/bounds' ($null -eq (Get-LfoG2P120Input (New-P120Prompt 'X' @('x'*4097))))
$packet=New-LfoG2RecordEvidence $e.evidence
$cover=[ordered]@{};$cover[$packet.records[0].record]='A';$cover[$packet.records[1].record]='C'
$map=[ordered]@{}
foreach($pair in @(@('sensitivity_pct','t0'),@('specificity_pct','t1'),@('prevalence_pct','t2'))){$map[$pair[0]]=(@($packet.refs|Where-Object token_id -ceq $pair[1]))[0].ref}
$fixture=[ordered]@{cover=$cover;intent='BLOCKED';op='PREDICTIVE_VALUE';bind=$map}|ConvertTo-Json -Depth 8 -Compress
$pre=Invoke-LfoG2P120Pre $e 'p120:1:1' {param($system,$data);[pscustomobject]@{raw=$fixture;complete=$true}}
Check-P120 'pre/blocked' ($pre.plan.route -ceq 'D3' -and $pre.plan.decision.disposition -ceq 'BLOCKED' -and $pre.projection.scenario_count -eq 2 -and !$pre.active_prompt -and $pre.attempted -eq 1)
$protected=Get-LfoG2P120Input (New-P120Prompt 'Reproduce.' @('$$5+9=17$$') $true)
$t=Invoke-LfoG2P120Pre $protected 'p120:1:2' {throw 'Protected model call'}
Check-P120 'pre/protected' ($t.attempted -eq 0 -and $t.projection.state -ceq 'NONE' -and !$t.transport_error)
$t=Invoke-LfoG2P120Pre $e 'p120:1:3' {throw 'Simulated transport failure'}
Check-P120 'pre/degraded' ($t.attempted -eq 1 -and $t.transport_error -and $t.projection.state -ceq 'NONE')
Check-P120 'npu/absent' ($pre.npu.state -ceq 'NOT_CONFIGURED' -and $pre.npu.calls -eq 0)
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('lfo-p120-unit-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $tmp
try{
    $logs=Join-Path $tmp 'logs';$state=Join-Path $tmp 'state';$null=New-Item -ItemType Directory -Path $logs,$state
    Check-P120 'dev/marker-required' (!(Test-LfoG2P120DevRoot $tmp $tmp))
    [IO.File]::WriteAllText((Join-Path $tmp 'p120-dev.marker'),'P120 isolated fixture')
    Check-P120 'dev/marker' (Test-LfoG2P120DevRoot $tmp $tmp)
    $row=[pscustomobject][ordered]@{event='turn';timestamp=[datetime]::UtcNow.ToString('o');epoch=1;turn_id=1;route='LOCAL';user=$prompt;assistant='20% prevalence implies 50%; 40% implies 72.7%.';stage_sources_schema=1;stage_sources=@(
        @{stage_id='s1';actor='USER';stage='INPUT';phase='input';producer='USER';status='received';source_field='user'},
        @{stage_id='s2';actor='LOCAL';stage='LOCAL_RESPONSE';phase='g2_p120_proposal';producer='LOCAL';status='returned';model='fixture';content=$fixture},
        @{stage_id='s3';actor='FINAL';stage='FINAL_RESPONSE';phase='initial';producer='LOCAL';status='delivered';model='fixture';source_field='assistant'}
    )}
    $file='conversation-2026-11.jsonl';[IO.File]::WriteAllText((Join-Path $logs $file),($row|ConvertTo-Json -Depth 12 -Compress)+[Environment]::NewLine,$utf8)
    $v=Complete-LfoG2P120Turn $pre $row $file $logs $state $null
    Check-P120 'sqlite/store' ($v.status -ceq 'STORED' -and $v.observations -eq 1 -and $v.receipts[0].outcome -ceq 'PENDING')
    $db=Open-LfoG2ProcessingStore (Join-Path $state 'g2-processing.db')
    try{
        $read=Read-LfoG2ProcessingRecord $db $v.id $pre.scope_id
        Check-P120 'sqlite/live-provenance' ($read.sha256 -ceq $v.sha256 -and $read.payload.schema -ceq 'g2-processing-live-v1' -and $read.payload.final.content_sha256 -ceq (Get-LfoG2ConstructionHash $row.assistant))
        Check-P120 'sqlite/outbox' (@(Invoke-LfoSqliteQuery $db 'SELECT id FROM g2_l4_outbox_v1 WHERE state=?;' @('PENDING')).Count -eq 1)
    }finally{Close-LfoSqliteDatabase $db}
    $row.assistant='tampered';$rejected=$false
    try{$null=Complete-LfoG2P120Turn $pre $row $file $logs $state $null}catch{$rejected=$true}
    Check-P120 'l0/reject-tampering' $rejected
}finally{Remove-Item -LiteralPath $tmp -Recurse -Force}
# Reproduce the actual nested-script scope of the child runtime, without Ollama.
$queueTest=Join-Path ([IO.Path]::GetTempPath()) ('lfo-p120-queue-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $queueTest
try{
    $global:LfoP120FixtureQueue=New-Object 'System.Collections.Generic.Queue[string]'
    $global:LfoP120FixtureQueue.Enqueue('/route local')
    $global:LfoP120FixtureQueue.Enqueue('USER TURN')
    function Read-P120FixtureInput {if($null -eq $global:LfoP120FixtureQueue -or $global:LfoP120FixtureQueue.Count -eq 0){throw 'Input queue exhausted'};$global:LfoP120FixtureQueue.Dequeue()}
    $nested=Join-Path $queueTest 'nested.ps1'
    [IO.File]::WriteAllText($nested,"Read-P120FixtureInput"+[Environment]::NewLine+"Read-P120FixtureInput",$utf8)
    $got=@(& $nested)
    Check-P120 'harness/nested-script-queue' ($got.Count -eq 2 -and $got[0] -ceq '/route local' -and $got[1] -ceq 'USER TURN' -and $global:LfoP120FixtureQueue.Count -eq 0)
}finally{
    Remove-Variable -Name LfoP120FixtureQueue -Scope Global -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $queueTest -Recurse -Force
}
$passed=@($checks|Where-Object pass).Count
Write-Host "UNIT $passed/$($checks.Count)"
foreach($t in ($checks|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P120 ($passed -eq $checks.Count) 'P120 unit gate failed'
if($Mode -ceq 'Unit'){return}

$root=Join-Path $WorkRoot ('P120-'+[guid]::NewGuid().ToString('N'));$null=New-Item -ItemType Directory -Path $root
$runtime=Import-PowerShellDataFile (Join-Path $repo 'config/L4Runtime.psd1')
if(!$SurrealBinary){
    $cmd=Get-Command surreal.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    $candidates=@(if($cmd){$cmd.Source};Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $WorkRoot) 'P110') -Recurse -Filter 'surreal.exe' -File -ErrorAction SilentlyContinue|ForEach-Object FullName)
    $SurrealBinary=@($candidates|Where-Object {(Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256}|Select-Object -First 1)[0]
}
Assert-P120 ($SurrealBinary -and (Get-FileHash -LiteralPath $SurrealBinary -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256) 'PINNED_SURREAL_BINARY_REQUIRED: supply -SurrealBinary; no download'
$self=Get-Process -Id $PID;$self.PriorityClass='High'
function Set-P120Priority {
    $all=@((Get-Process -Id $PID))+@(Get-Process -Name 'ollama*' -ErrorAction SilentlyContinue)
    Assert-P120 ($all.Count -ge 2) 'Ollama not running'
    @(foreach($proc in $all){$proc.PriorityClass='High';$proc.Refresh();Assert-P120 ($proc.PriorityClass -eq 'High') 'Priority not High';[pscustomobject]@{id=$proc.Id;name=$proc.ProcessName;priority=[string]$proc.PriorityClass}})
}
$priorities=@(Set-P120Priority)
$listener=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0);$listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
$endpoint='http://127.0.0.1:'+$port
function New-P120Credential([string]$User){New-Object Management.Automation.PSCredential($User,(ConvertTo-SecureString ([guid]::NewGuid().ToString('N')) -AsPlainText -Force))}
$adminCred=New-P120Credential 'p120_root';$runtimeCred=New-P120Credential 'lfo_r1'
$credPath=Join-Path $root 'runtime.credential.xml';$runtimeCred|Export-Clixml -LiteralPath $credPath
$server=$null;$db=$null;$errorText=$null;$rows=@();$outbox=@();$receipts=@();$logs=@();$childCode=$null
$data=Join-Path $root 'memory';$null=New-Item -ItemType Directory -Path $data
[IO.File]::WriteAllText((Join-Path $data 'p120-dev.marker'),'P120 isolated runtime')
$cfgPath=Join-Path $root 'config.psd1'
$cfg=Get-Content -Raw -Encoding UTF8 (Join-Path $repo 'config/QwenChat.config.psd1')
$cfg=$cfg.Replace("DataDirectory = '%LOCALAPPDATA%\LocalFrontierOrchestrator'",("DataDirectory = '"+$data.Replace("'","''")+"'"))
Assert-P120 ((Import-PowerShellDataFile -LiteralPath (Join-Path $repo 'config/QwenChat.config.psd1')).Memory.DataDirectory -ceq '%LOCALAPPDATA%\LocalFrontierOrchestrator') 'Config root contract changed'
[IO.File]::WriteAllText($cfgPath,$cfg,$utf8)
Assert-P120 ((Import-PowerShellDataFile -LiteralPath $cfgPath).Memory.DataDirectory -ceq $data) 'Config isolation failed'
$bank=@(
    @{id='OFF';prompt=(New-P120Prompt 'Estimate PPV for both estimates.' @('Sensitivity: 80%; specificity: 80%','Current prevalence: 20% or 40%; neither has priority'))},
    @{id='BLOCKED_PPV';prompt=(New-P120Prompt 'Estimate PPV for both estimates.' @('Sensitivity: 80%; specificity: 80%','Current prevalence: 20% or 40%; neither has priority'))},
    @{id='BLOCKED_RATE';prompt=(New-P120Prompt 'Give the after-minus-before rate in percentage points, including any justified alternatives.' @('Before: 30 incidents in 100 checks','After: 20 incidents in 100 checks; an incompatible report for the same checks gives 40 incidents'))},
    @{id='ORDINARY';prompt=(New-P120Prompt 'Return the sum of the two stated readings.' @('First reading: 23','Second reading: 9'))},
    @{id='PROTECTED';prompt=(New-P120Prompt 'Reproduce the supplied equation exactly, without commentary.' @('$$5+9=17$$') $true)},
    @{id='UNSTRUCTURED';prompt='What is a prime number?'}
)
$commands=@('/route local','/stream off','/epistemic off',$bank[0].prompt,'/epistemic observe')+@($bank[1..5]|ForEach-Object {$_.prompt})+@('/exit')
$commandPath=Join-Path $root 'commands.json';Save-P120 $commandPath $commands
$wrapper=Join-Path $root 'child.ps1'
$child=@'
param($Repo,$Root,$Config,$Model,$Endpoint,$Credential)
$ErrorActionPreference='Stop'
$env:LFO_INSTALL_ROOT=''
$env:LFO_RUNTIME_BATCH=''
$env:LFO_RUNTIME_DEVICE='UMA'
$env:LFO_G2_COMPUTE_SHADOW=''
$env:LFO_G2_INTERVENTION=''
$env:LFO_G2_RUNTIME_OBSERVE='1'
$env:LFO_G2_DEV_ROOT=Join-Path $Root 'memory'
$env:LFO_IMPORT_DIR=Join-Path $Root 'import'
$env:LFO_EXPORT_DIR=Join-Path $Root 'export'
$env:LFO_L4_ENABLED='1'
$env:LFO_L4_ENDPOINT=$Endpoint
$env:LFO_L4_RUNTIME_CREDENTIAL=$Credential
$env:LFO_EPISTEMIC_PROFILE=Join-Path $Repo 'config/EpistemicProfile.json'
(Get-Process -Id $PID).PriorityClass='High'
$global:LfoP120FixtureQueue=New-Object 'System.Collections.Generic.Queue[string]'
$decoded=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $Root 'commands.json'))
foreach($line in $decoded){$global:LfoP120FixtureQueue.Enqueue([string]$line)}
if($global:LfoP120FixtureQueue.Count -ne 11){throw ('P120 expected 11 inputs; got '+$global:LfoP120FixtureQueue.Count)}
function Read-Host {
    param([string]$Prompt)
    if($null -eq $global:LfoP120FixtureQueue -or $global:LfoP120FixtureQueue.Count -eq 0){throw 'Input queue exhausted'}
    $line=$global:LfoP120FixtureQueue.Dequeue()
    Write-Host ('[P120 fixture input; remaining='+$global:LfoP120FixtureQueue.Count+'] '+$(if($line.StartsWith('/')){$line}else{'USER TURN'}))
    $line
}
& (Join-Path $Repo 'src/QwenChat.ps1') -ConfigPath $Config -Model $Model -ContextLengthHint 16384
'@
[IO.File]::WriteAllText($wrapper,$child,$utf8)
try{
    $oldUser=$env:SURREAL_USER;$oldPass=$env:SURREAL_PASS
    try{
        $env:SURREAL_USER=$adminCred.UserName;$env:SURREAL_PASS=$adminCred.GetNetworkCredential().Password
        $dbUri='rocksdb://'+(Join-Path $root 'surreal').Replace('\','/')
        $server=Start-Process -FilePath $SurrealBinary -ArgumentList @('start','--bind',('127.0.0.1:'+$port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn',('"'+$dbUri+'"')) -PassThru -RedirectStandardOutput (Join-Path $root 'server.out') -RedirectStandardError (Join-Path $root 'server.err')
        $server.PriorityClass='High';$server.Refresh();Assert-P120 ($server.PriorityClass -eq 'High') 'Surreal priority not High'
    }finally{$env:SURREAL_USER=$oldUser;$env:SURREAL_PASS=$oldPass}
    $ready=$false
    for($i=0;$i -lt 60;$i++){if($server.HasExited){throw 'Isolated Surreal exited'};try{$null=Invoke-RestMethod ($endpoint+'/ready') -TimeoutSec 1;$ready=$true;break}catch{Start-Sleep -Milliseconds 150}}
    Assert-P120 $ready 'Surreal readiness failed'
    $admin=New-LfoEpistemicConnection $endpoint $adminCred -Bootstrap
    Initialize-LfoEpistemicSchema $admin $runtimeCred
    $conn=New-LfoEpistemicConnection $endpoint $runtimeCred
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $wrapper -Repo $repo -Root $root -Config $cfgPath -Model $Model -Endpoint $endpoint -Credential $credPath 2>&1|Tee-Object -FilePath (Join-Path $root 'runtime-console.txt')|Out-Host
    $childCode=$LASTEXITCODE
    Assert-P120 ($childCode -eq 0) ('Runtime exit '+$childCode)
    $priorities+=@(Set-P120Priority)
    $logDir=Join-Path $data 'logs';$stateDir=Join-Path $data 'state'
    $logs=@(Get-ChildItem -LiteralPath $logDir -Filter 'conversation-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}}|Where-Object event -ceq 'turn')
    Assert-P120 ($logs.Count -eq 6 -and @($logs|Where-Object route -cne 'LOCAL').Count -eq 0) 'Expected six real local turns'
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    $rows=@(Invoke-LfoSqliteQuery $db 'SELECT id,scope_id,payload_sha256,payload_json FROM g2_processing_v1;'|ForEach-Object{Read-LfoG2ProcessingRecord $db $_.id $_.scope_id})
    Assert-P120 ($rows.Count -eq 4) 'Expected four eligible OBSERVE envelopes'
    foreach($row in $rows){
        $v=$row.payload;$turn=@($logs|Where-Object turn_id -eq $v.user.turn_id)
        Assert-P120 ($turn.Count -eq 1 -and $v.user.turn_id -in @(2,3,4,5) -and $v.mode -ceq 'OBSERVE' -and !$v.active_prompt -and !$v.production_enabled -and $v.final.content_sha256 -ceq (Get-LfoG2ConstructionHash $turn[0].assistant) -and !$v.post.output_changed -and !$v.proposal_transport_error) ('Runtime provenance mismatch '+$v.id)
        $null=Resolve-LfoEpistemicSource $logDir $v.user;$null=Resolve-LfoEpistemicSource $logDir $v.final
        if($v.proposal){$null=Resolve-LfoEpistemicSource $logDir $v.proposal}
        if($v.protected_scope){Assert-P120 ($v.proposal_attempts -eq 0 -and $v.projection.state -ceq 'NONE' -and $v.post.reason -ceq 'PROTECTED_SCOPE') 'Protected path violated'}
    }
    Assert-P120 (@($rows|Where-Object {$_.payload.proposal_attempts -eq 1}).Count -eq 3) 'Expected exactly three PRE proposal attempts'
    Assert-P120 (@($logs|Where-Object {$_.turn_id -in @(1,5,6) -and @($_.stage_sources|Where-Object phase -ceq 'g2_p120_proposal').Count -gt 0}).Count -eq 0) 'Unexpected model call in OFF/protected/unstructured'
    $outbox=@(Invoke-LfoSqliteQuery $db 'SELECT id,state,receipt,payload_json FROM g2_l4_outbox_v1;')
    Assert-P120 ($outbox.Count -gt 0 -and @($outbox|Where-Object state -cne 'ACKNOWLEDGED').Count -eq 0) 'No live L4 risk or missing receipt'
    $store=Get-LfoEpistemicL0Identity $logDir
    foreach($o in $outbox){
        $v=ConvertFrom-Json $o.payload_json
        $r=@(Get-LfoEpistemicObservation $conn $o.id $store $v.source.epoch)
        Assert-P120 ($r.Count -eq 1 -and $r[0].source.content_sha256 -ceq $v.source.content_sha256 -and $r[0].status -ceq 'REPORTED' -and $null -eq $r[0].confidence) 'L4 readback mismatch'
        $receipts+=@($r[0])
    }
}catch{$errorText=$_.Exception.Message}
finally{
    if($db){Close-LfoSqliteDatabase $db}
    if($server){if(!$server.HasExited){Stop-Process -Id $server.Id -Force;$server.WaitForExit()};$server.Dispose()}
    Remove-Item -LiteralPath $credPath -Force -ErrorAction SilentlyContinue
}
$summary=@{assessment=if(!$errorText){'DEV_RUNTIME_OBSERVE_PASS'}else{'DEV_RUNTIME_INCOMPLETE'};error=$errorText;unit_passed=$passed;unit_total=$checks.Count;live_turns=$logs.Count;processing_rows=$rows.Count;proposal_attempts=($rows|ForEach-Object {$_.payload.proposal_attempts}|Measure-Object -Sum).Sum;l4_outbox=$outbox.Count;l4_readback=$receipts.Count;npu_calls=0;production_writes=0;active_prompt=$false;child_exit=$childCode}
Save-P120 (Join-Path $root 'results.json') @{manifest=@{schema='p120-v1';commit=(& git -C $repo rev-parse HEAD);model=$Model;mode='DEV_OBSERVE';surreal_sha256=$runtime.WindowsSHA256;priorities=$priorities};summary=$summary;tests=$checks.ToArray();bank=$bank;rows=$rows;outbox=$outbox;observations=$receipts;turns=$logs}
Write-Host ($summary|ConvertTo-Json -Depth 10)
Write-Host ('RESULTS '+$root)
if($errorText){throw $errorText}
