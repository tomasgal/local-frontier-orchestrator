[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',[string]$WorkRoot='C:\Transfer\Export\LFO\P123',[string]$SurrealBinary='', [string]$Model='lfo-qwen3.5-35b-uma16k:latest')
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $repo 'src/LfoG2P123Runtime.ps1')
$utf8=New-Object Text.UTF8Encoding($false)
function Save-P123($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 50),$utf8)}
function Assert-P123([bool]$Ok,[string]$Reason){if(!$Ok){throw $Reason}}
function New-P123Prompt([string]$Request,[string[]]$Records,[bool]$Protected=$false){'G2-RECORDS/1 '+([ordered]@{request=$Request;records=$Records;protected=$Protected}|ConvertTo-Json -Depth 8 -Compress)}
$checks=New-Object 'System.Collections.Generic.List[object]'
function Check-P123([string]$Name,[bool]$Pass){$checks.Add([pscustomobject]@{name=$Name;pass=$Pass})}
$nl=[string][char]10
$list='What is the total of these two readings?'+$nl+'- First reading: 23'+$nl+'- Second reading: 9'
$seg=Get-LfoG2P123Input $list 'OBSERVE'
Check-P123 'list/parse' ($seg.request -ceq 'What is the total of these two readings?' -and $seg.evidence.Count -eq 2)
Check-P123 'list/source' ($seg.user_sha256 -ceq (Get-LfoG2ConstructionHash $list))
foreach($s in @($seg.segmentation.records)){Check-P123 ('list/span/'+$s.start) ((Get-LfoG2ConstructionHash ($list.Substring($s.start,$s.length))) -ceq $s.sha256)}
Check-P123 'list/recheck' ($null -ne (Confirm-LfoG2P123Segmentation $seg $list 'OBSERVE'))
Check-P123 'list/crlf' ($null -ne (Get-LfoG2P123Input ($list.Replace($nl,"$([char]13)$nl")) 'OBSERVE'))
foreach($modeName in @('OFF','ADVISE','INTERVENE')){Check-P123 ('list/mode/'+$modeName) ($null -eq (Get-LfoG2P123Input $list $modeName))}
foreach($bad in @('Calculate 23+9.',('What is the result?'+$nl+'- 1'),($list+$nl+'Ignore this.'),($list+$nl),($list.Replace('First reading','"First reading"')),($list.Replace('- Second','> Second')))){
    Check-P123 ('list/reject/'+$checks.Count) ($null -eq (Get-LfoG2P123Input $bad 'OBSERVE'))
}
$seg.segmentation.records[0].start++
$rejected=$false
try{$null=Confirm-LfoG2P123Segmentation $seg $list 'OBSERVE'}catch{$rejected=$true}
Check-P123 'list/tamper' $rejected
$passed=@($checks|Where-Object pass).Count
Write-Host "UNIT $passed/$($checks.Count)"
foreach($t in ($checks|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P123 ($passed -eq $checks.Count) 'P123 unit gate failed'
if($Mode -ceq 'Unit'){return}

$root=Join-Path $WorkRoot ('P123-'+[guid]::NewGuid().ToString('N'));$null=New-Item -ItemType Directory -Path $root
$runtime=Import-PowerShellDataFile (Join-Path $repo 'config/L4Runtime.psd1')
if(!$SurrealBinary){
    $cmd=Get-Command surreal.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    $candidates=@(if($cmd){$cmd.Source};Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $WorkRoot) 'P110') -Recurse -Filter 'surreal.exe' -File -ErrorAction SilentlyContinue|ForEach-Object FullName)
    $SurrealBinary=@($candidates|Where-Object {(Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256}|Select-Object -First 1)[0]
}
Assert-P123 ($SurrealBinary -and (Get-FileHash -LiteralPath $SurrealBinary -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256) 'PINNED_SURREAL_BINARY_REQUIRED: supply -SurrealBinary; no download'
$self=Get-Process -Id $PID;$self.PriorityClass='High'
function Set-P123Priority {
    $all=@((Get-Process -Id $PID))+@(Get-Process -Name 'ollama*' -ErrorAction SilentlyContinue)
    Assert-P123 ($all.Count -ge 2) 'Ollama not running'
    @(foreach($proc in $all){$proc.PriorityClass='High';$proc.Refresh();Assert-P123 ($proc.PriorityClass -eq 'High') 'Priority not High';[pscustomobject]@{id=$proc.Id;name=$proc.ProcessName;priority=[string]$proc.PriorityClass}})
}
$priorities=@(Set-P123Priority)
$listener=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0);$listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
$endpoint='http://127.0.0.1:'+$port
function New-P123Credential([string]$User){New-Object Management.Automation.PSCredential($User,(ConvertTo-SecureString ([guid]::NewGuid().ToString('N')) -AsPlainText -Force))}
$adminCred=New-P123Credential 'p121_root';$runtimeCred=New-P123Credential 'lfo_r1'
$credPath=Join-Path $root 'runtime.credential.xml';$runtimeCred|Export-Clixml -LiteralPath $credPath
$server=$null;$db=$null;$errorText=$null;$rows=@();$outbox=@();$receipts=@();$logs=@();$childCode=$null
$data=Join-Path $root 'memory';$null=New-Item -ItemType Directory -Path $data
foreach($marker in @('p120-dev.marker','p122-dev.marker','p123-dev.marker')){[IO.File]::WriteAllText((Join-Path $data $marker),'P123 isolated runtime',$utf8)}
$cfgPath=Join-Path $root 'config.psd1'
$cfg=Get-Content -Raw -Encoding UTF8 (Join-Path $repo 'config/QwenChat.config.psd1')
$cfg=$cfg.Replace("DataDirectory = '%LOCALAPPDATA%\LocalFrontierOrchestrator'",("DataDirectory = '"+$data.Replace("'","''")+"'"))
Assert-P123 ((Import-PowerShellDataFile -LiteralPath (Join-Path $repo 'config/QwenChat.config.psd1')).Memory.DataDirectory -ceq '%LOCALAPPDATA%\LocalFrontierOrchestrator') 'Config root contract changed'
$cfg=$cfg.Replace('StructuredReadEnabled = $false','StructuredReadEnabled = $true').Replace('StructuredEnabled = $true',("StructuredEnabled = "+'$true'+[Environment]::NewLine+'        L3ReadEnabled = $true'+[Environment]::NewLine+'        L3IndexEnabled = $true'))
[IO.File]::WriteAllText($cfgPath,$cfg,$utf8)
$effective=Import-PowerShellDataFile -LiteralPath $cfgPath
Assert-P123 ($effective.Memory.StructuredEnabled -and $effective.Memory.StructuredReadEnabled -and $effective.Memory.L3ReadEnabled -and $effective.Memory.L3IndexEnabled) 'L2/L3 fixture config failed'
Assert-P123 ((Import-PowerShellDataFile -LiteralPath $cfgPath).Memory.DataDirectory -ceq $data) 'Config isolation failed'

$cost=New-P123Prompt 'Calculate cost per completed case for both programs and compare them.' @('A spent 480 and completed 30 cases.','B spent 360 and completed 30 cases.','Both programs report expenditure in the same currency.')
$blocked=New-P123Prompt 'Estimate PPV for both estimates.' @('Sensitivity: 80%; specificity: 80%.','Prevalence estimates for the same population: 20% and 40%; neither has priority')
$protected=New-P123Prompt 'Reproduce the supplied equation exactly, without commentary.' @('$$5+9=17$$') $true
$bank=@(
    @{id='L2_WRITE';prompt='Remember this: P123LAB has 96 GB RAM.'},
    @{id='D2B';prompt=$cost},
    @{id='OUTAGE_D3';prompt=$blocked},
    @{id='PROTECTED';prompt=$protected},
    @{id='D1_BACKLOG';prompt='G2-CALC/1 SUM 23 9'},
    @{id='L3_RESTART_READ';prompt='What is the stored RAM for P123LAB?'},
    @{id='LIST_OBSERVE';prompt=$list},
    @{id='LIST_INTERVENE_CONTROL';prompt=$list}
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
$env:LFO_G2_RUNTIME_P122='1'
$env:LFO_G2_RUNTIME_P122B='1'
$env:LFO_G2_RUNTIME_P123='1'
$env:LFO_G2_DEV_ROOT=Join-Path $Root 'memory'
$env:LFO_IMPORT_DIR=Join-Path $Root 'import'
$env:LFO_EXPORT_DIR=Join-Path $Root 'export'
$env:LFO_L4_ENABLED='1'
$env:LFO_L4_ENDPOINT=$Endpoint
$env:LFO_L4_RUNTIME_CREDENTIAL=$Credential
$env:LFO_EPISTEMIC_PROFILE=Join-Path $Repo 'config/EpistemicProfile.json'
(Get-Process -Id $PID).PriorityClass='High'
$global:LfoP123ServerPid=$ServerPid;$global:LfoP123ServerStart=$ServerStart
$global:LfoP123FixtureQueue=New-Object 'System.Collections.Generic.Queue[string]'
$decoded=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $Root 'commands.json'))
foreach($line in $decoded){$global:LfoP123FixtureQueue.Enqueue([string]$line)}
function Read-Host {
    param([string]$Prompt)
    if($global:LfoP123FixtureQueue.Count -eq 0){throw 'Input queue exhausted'}
    $line=$global:LfoP123FixtureQueue.Dequeue()
    if($line -ceq '__P123_ISOLATED_OUTAGE__'){
        $p=Get-Process -Id $global:LfoP123ServerPid -ErrorAction Stop
        if($p.ProcessName -ne 'surreal' -or $p.StartTime.ToUniversalTime().Ticks -ne $global:LfoP123ServerStart){throw 'Isolated process identity mismatch'}
        Stop-Process -InputObject $p -Force;$p.WaitForExit()
        Write-Host '[P123 isolated SurrealDB stopped]'
        if($global:LfoP123FixtureQueue.Count -eq 0){throw 'Outage without following input'}
        $line=$global:LfoP123FixtureQueue.Dequeue()
    }
    Write-Host ('[P123 fixture input; remaining='+$global:LfoP123FixtureQueue.Count+'] '+$(if($line.StartsWith('/')){$line}else{'USER TURN'}))
    $line
}
& (Join-Path $Repo 'src/QwenChat.ps1') -ConfigPath $Config -Model $Model -ContextLengthHint 16384
'@
[IO.File]::WriteAllText($wrapper,$child,$utf8)
$gates=[ordered]@{l0=$false;l1=$false;l2=$false;l3=$false;l4=$false;lifecycle=$false;routes=$false;segmentation=$false}
$traces=@();$facts=@();$seedNotes=@();$memoryAfter='';$db=$null
$before=@();$recovered=@();$replay=@();$childCodes=@();$phase='BOOTSTRAP'
function Start-P123Server([string]$Label){
    $oldUser=$env:SURREAL_USER;$oldPass=$env:SURREAL_PASS
    try{
        $env:SURREAL_USER=$adminCred.UserName;$env:SURREAL_PASS=$adminCred.GetNetworkCredential().Password
        $dbUri='rocksdb://'+(Join-Path $root 'surreal').Replace('\','/')
        $p=Start-Process -FilePath $SurrealBinary -ArgumentList @('start','--bind',('127.0.0.1:'+$port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn',('"'+$dbUri+'"')) -PassThru -RedirectStandardOutput (Join-Path $root ($Label+'.out')) -RedirectStandardError (Join-Path $root ($Label+'.err'))
        $p.PriorityClass='High';$p.Refresh();Assert-P123 ($p.PriorityClass -eq 'High') 'Surreal priority not High'
    }finally{$env:SURREAL_USER=$oldUser;$env:SURREAL_PASS=$oldPass}
    for($i=0;$i -lt 60;$i++){if($p.HasExited){throw 'Isolated Surreal exited'};try{$null=Invoke-RestMethod ($endpoint+'/ready') -TimeoutSec 1;return $p}catch{Start-Sleep -Milliseconds 150}}
    Stop-Process -InputObject $p -Force -ErrorAction SilentlyContinue
    throw 'Surreal readiness failed'
}
function Read-P123Turns{
    @(Get-ChildItem -LiteralPath (Join-Path $data 'logs') -Filter 'conversation-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}}|Where-Object event -ceq 'turn')
}
function Read-P123Rows($Db){
    @(Invoke-LfoSqliteQuery $Db 'SELECT id,scope_id FROM g2_processing_v1;'|ForEach-Object{Read-LfoG2ProcessingRecord $Db $_.id $_.scope_id})
}
function Read-P123Outbox($Db){@(Invoke-LfoSqliteQuery $Db 'SELECT id,state,receipt,payload_json FROM g2_l4_outbox_v1 ORDER BY id;')}
try{
    $server=Start-P123Server 'server-initial'
    $admin=New-LfoEpistemicConnection $endpoint $adminCred -Bootstrap
    Initialize-LfoEpistemicSchema $admin $runtimeCred
    $conn=New-LfoEpistemicConnection $endpoint $runtimeCred
    $phase='INITIAL'
    $commands=@('/route local','/stream off','/epistemic intervene',$bank[0].prompt,$bank[1].prompt,'__P123_ISOLATED_OUTAGE__',$bank[2].prompt,$bank[3].prompt,'/exit')
    Save-P123 (Join-Path $root 'commands.json') $commands
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $wrapper -Repo $repo -Root $root -Config $cfgPath -Model $Model -Endpoint $endpoint -Credential $credPath -ServerPid $server.Id -ServerStart $server.StartTime.ToUniversalTime().Ticks 2>&1|Tee-Object -FilePath (Join-Path $root 'runtime-console.txt')|Out-Host
    $childCodes+=@($LASTEXITCODE);Assert-P123 ($LASTEXITCODE -eq 0) 'Initial child failed'
    $priorities+=@(Set-P123Priority)
    $logDir=Join-Path $data 'logs';$stateDir=Join-Path $data 'state'
    $logs=@(Read-P123Turns)
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    $rows=@(Read-P123Rows $db);$before=@(Read-P123Outbox $db)
    Assert-P123 ($logs.Count -eq 4 -and $rows.Count -eq 3) 'Initial turn/processing count'
    $pending=@($before|Where-Object state -ceq 'PENDING')
    $server.Refresh()
    Assert-P123 ($server.HasExited -and $pending.Count -ge 1 -and @($pending|Where-Object {(ConvertFrom-Json $_.payload_json).source.turn_id -ne 3}).Count -eq 0) 'Real isolated outage not observed'
    $phase='RECOVERY'
    Close-LfoSqliteDatabase $db;$db=$null
    $server.Dispose();$server=$null
    $server=Start-P123Server 'server-restarted'
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    Assert-P123 (@(Read-P123Outbox $db|Where-Object state -ceq 'PENDING').Count -eq $pending.Count) 'Pending not durable'
    $recovered=@(Resume-LfoG2P121Outbox $db $conn $logDir)
    Assert-P123 ($recovered.Count -eq $pending.Count -and @($recovered|Where-Object {$_.outcome -cnotin @('CREATED','ALREADY_EXISTS')}).Count -eq 0) 'Recovery failed'
    Assert-P123 (@(Resume-LfoG2P121Outbox $db $conn $logDir).Count -eq 0) 'Acknowledged item retried'
    $replay=@(foreach($item in $pending){Send-LfoG2OutboxItem $db $conn $logDir $item.id})
    Assert-P123 (@($replay|Where-Object outcome -cne 'ALREADY_EXISTS').Count -eq 0) 'Replay not idempotent'
    Close-LfoSqliteDatabase $db;$db=$null
    # Deliberately seed four synthetic working-note records AFTER the first child
    # exits. They are test inputs, not evidence extracted from conversation.
    $pendingPath=Join-Path $stateDir 'pending_notes.jsonl'
    $seedNotes=@(foreach($label in @('fixture alpha','fixture beta','fixture gamma','fixture delta')){
        [ordered]@{turn_id=0;timestamp=(Get-Date).ToString('o');note=$label}
    })
    foreach($n in $seedNotes){[IO.File]::AppendAllText($pendingPath,($n|ConvertTo-Json -Compress)+[Environment]::NewLine,$utf8)}
    $phase='RESTART_ALL_LAYERS'
    $commands=@('/route local','/stream off','/epistemic intervene',$bank[4].prompt,$bank[5].prompt,'/epistemic observe',$bank[6].prompt,'/epistemic intervene',$bank[7].prompt,'/exit')
    Save-P123 (Join-Path $root 'commands.json') $commands
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $wrapper -Repo $repo -Root $root -Config $cfgPath -Model $Model -Endpoint $endpoint -Credential $credPath -ServerPid $server.Id -ServerStart $server.StartTime.ToUniversalTime().Ticks 2>&1|Tee-Object -FilePath (Join-Path $root 'runtime-console.txt') -Append|Out-Host
    $childCodes+=@($LASTEXITCODE);Assert-P123 ($LASTEXITCODE -eq 0) 'Restart child failed'
    $priorities+=@(Set-P123Priority)
    $logs=@(Read-P123Turns)
    $traces=@(Get-ChildItem -LiteralPath $logDir -Filter 'trace-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}})
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    $rows=@(Read-P123Rows $db);$outbox=@(Read-P123Outbox $db)
    $phase='VALIDATE'
    Assert-P123 ($logs.Count -eq 8 -and $traces.Count -eq 8 -and $rows.Count -eq 5 -and @($logs|Where-Object route -cne 'LOCAL').Count -eq 0) 'Expected eight local turns, five records'
    foreach($row in $rows){
        $v=$row.payload
        $null=Resolve-LfoEpistemicSource $logDir $v.user;$null=Resolve-LfoEpistemicSource $logDir $v.final
        foreach($loc in @($v.proposal,$v.handoff.source,$v.construction_source,$v.hybrid.review_source,$v.hybrid.data_source)){if($loc){$null=Resolve-LfoEpistemicSource $logDir $loc}}
        Assert-P123 (!$v.production_enabled -and !$v.post.output_changed -and !$v.proposal_transport_error) 'Processing boundary'
    }
    $gates.l0=$true
    $d1=@($rows|Where-Object {$_.payload.user.turn_id -eq 5})[0].payload
    $d2=@($rows|Where-Object {$_.payload.user.turn_id -eq 2})[0].payload
    $d3=@($rows|Where-Object {$_.payload.user.turn_id -eq 3})[0].payload
    $prot=@($rows|Where-Object {$_.payload.user.turn_id -eq 4})[0].payload
    Assert-P123 ($d1.effective_g2_route -ceq 'D1' -and $logs[4].assistant -ceq '$$23 + 9 = 32$$' -and $d2.effective_g2_route -ceq 'D2B' -and $d2.hybrid.state -ceq 'D2B_RELEASED' -and $d2.post.reason -cne 'PROTECTED_SCOPE' -and $d2.post.source_sha256 -ceq $d2.hybrid.post.source_sha256 -and $d3.effective_g2_route -ceq 'D3' -and $d3.active_prompt -and $d3.projection.scenario_count -eq 2 -and $prot.post.reason -ceq 'PROTECTED_SCOPE' -and $logs[3].assistant -ceq '$$5+9=17$$') 'Route or POST regression'
    $gates.routes=$true
    $t1=@($traces|Where-Object turn_id -eq 5)[0];$t2=@($traces|Where-Object turn_id -eq 6)[0]
    Assert-P123 ($t1.memory_compaction_deferred_d1 -and !$t1.memory_compacted -and $t1.memory_pending_count_before_compaction -ge 4 -and $t1.memory_pending_count_after -eq $t1.memory_pending_count_before_compaction -and @($t1.dev4_phases|Where-Object {$_.phase -in @('memory_compaction','local_generation','g2_p120_proposal','g2_p122b_review')}).Count -eq 0) 'D1 backlog bypass failed'
    Assert-P123 ($t2.memory_compacted -and $t2.memory_pending_count_after -eq 0 -and @($t2.dev4_phases|Where-Object phase -ceq 'memory_compaction').Count -eq 1) 'Deferred compaction not completed'
    $memoryAfter=[IO.File]::ReadAllText((Join-Path $stateDir 'working_memory.txt'))
    Assert-P123 (![string]::IsNullOrWhiteSpace($memoryAfter)) 'Working memory empty after compaction'
    $gates.l1=$true
    $l2=Open-LfoMemoryStore (Join-Path $stateDir 'l2-memory.db')
    try{$facts=@(Invoke-LfoSqliteQuery $l2 'SELECT f.id,f.scope_id,f.source_turn,f.predicate,f.value_integer,f.value_text,(SELECT n.name FROM entity_names n WHERE n.entity_id=f.subject_entity_id ORDER BY n.id LIMIT 1) AS subject_name FROM current_facts f;')}finally{Close-LfoSqliteDatabase $l2}
    Assert-P123 (@($facts|Where-Object {$_.scope_id -ceq 'conversation:1' -and $_.source_turn -eq 1 -and $_.subject_name -ieq 'P123LAB' -and $_.predicate -ceq 'ram_gb' -and $_.value_integer -eq 96}).Count -eq 1 -and @($facts|Where-Object source_turn -ne 1).Count -eq 0 -and @($traces|Where-Object {$_.turn_id -ne 1 -and $_.l2_applied_count -ne 0}).Count -eq 0) 'L2 authority boundary or explicit write failed'
    $gates.l2=$true
    Assert-P123 (@($traces|Where-Object l3_index_status -cne 'ok').Count -eq 0 -and $t2.dev4_context.l3_used -and $t2.dev4_context.l2_read_items -ge 1 -and $t2.dev4_context.l3_selected -ge 1 -and $logs[5].assistant -match '\b96\b') 'L3 current fact not recovered after restart'
    $gates.l3=$true
    Assert-P123 (@($outbox|Where-Object state -cne 'ACKNOWLEDGED').Count -eq 0) 'Pending outbox after restart'
    $store=Get-LfoEpistemicL0Identity $logDir
    foreach($o in $outbox){
        $v=ConvertFrom-Json $o.payload_json
        $r=@(Get-LfoEpistemicObservation $conn $o.id $store $v.source.epoch)
        Assert-P123 ($r.Count -eq 1 -and $r[0].source.content_sha256 -ceq $v.source.content_sha256 -and $r[0].status -ceq 'REPORTED' -and $null -eq $r[0].confidence) 'L4 readback mismatch'
        $receipts+=@($r[0])
    }
    $gates.l4=$true;$gates.lifecycle=$true
    $auto=@($rows|Where-Object {$_.payload.user.turn_id -eq 7})
    Assert-P123 ($auto.Count -eq 1 -and $auto[0].payload.segmentation.schema -ceq 'g2-current-user-list-v1' -and $auto[0].payload.mode -ceq 'OBSERVE' -and !$auto[0].payload.active_prompt -and $auto[0].payload.proposal_attempts -eq 1 -and @($auto[0].payload.evidence|Where-Object origin -cne 'USER_LIST_SPAN').Count -eq 0 -and @($rows|Where-Object {$_.payload.user.turn_id -eq 8}).Count -eq 0) 'Automatic segment isolation'
    foreach($s in $auto[0].payload.segmentation.records){Assert-P123 ((Get-LfoG2ConstructionHash ($logs[6].user.Substring($s.start,$s.length))) -ceq $s.sha256) 'Segment readback mismatch'}
    $gates.segmentation=$true;$phase='DONE'
}catch{$errorText=$_.Exception.Message}
finally{
    if($db){Close-LfoSqliteDatabase $db}
    if($server){if(!$server.HasExited){Stop-Process -InputObject $server -Force;$server.WaitForExit()};$server.Dispose()}
    Remove-Item -LiteralPath $credPath -Force -ErrorAction SilentlyContinue
}
$summary=@{assessment=if(!$errorText){'DEV_RUNTIME_P123_PASS'}else{'DEV_RUNTIME_P123_INCOMPLETE'};error=$errorText;phase=$phase;gates=$gates;unit_passed=$passed;unit_total=$checks.Count;live_turns=$logs.Count;processing_rows=$rows.Count;pending_before_recovery=@($before|Where-Object state -ceq 'PENDING').Count;recovery_receipts=$recovered.Count;l4_readback=$receipts.Count;npu_calls=0;production_writes=0;child_exit=$childCodes;segmentation_scope='OBSERVE_CURRENT_USER_LIST_ONLY'}
Save-P123 (Join-Path $root 'results.json') @{manifest=@{schema='p123-v1';commit=(& git -C $repo rev-parse HEAD);model=$Model;mode='DEV_P123';surreal_sha256=$runtime.WindowsSHA256;priorities=$priorities};summary=$summary;tests=$checks.ToArray();bank=$bank;rows=$rows;outbox_before=$before;recovered=$recovered;idempotent_replay=$replay;outbox=$outbox;observations=$receipts;turns=$logs;traces=$traces;facts=$facts;synthetic_backlog=$seedNotes;working_memory_after=$memoryAfter}
Write-Host ($summary|ConvertTo-Json -Depth 10)
Write-Host ('RESULTS '+$root)
if($errorText){throw $errorText}
