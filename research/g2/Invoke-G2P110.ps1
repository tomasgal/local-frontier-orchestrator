[CmdletBinding()]
param([ValidateSet('Unit','Replay')][string]$Mode='Unit',
    [string]$WorkRoot='C:\Transfer\Export\LFO\P110',
    [string]$ReplayPath='C:\Transfer\Export\LFO\P109-results.json',
    [string]$SurrealBinary='',
    [switch]$AllowDownload)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2ProcessingStore.ps1')
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$utf8=[Text.UTF8Encoding]::new($false)
function Save-P110($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 55),$utf8)}
$checks=New-Object 'System.Collections.Generic.List[object]'
function Check-P110([string]$Name,[bool]$Pass){$checks.Add([pscustomobject]@{name=$Name;pass=$Pass});if(!$Pass){throw ('FAILED '+$Name)}}
function Reject-P110([string]$Name,[scriptblock]$Action){$rejected=$false;try{& $Action|Out-Null}catch{$rejected=$true};Check-P110 $Name $rejected}
function New-P108Proposal([string[]]$Evidence,[string]$Intent,[string]$Operation,$Roles){
    $p=New-LfoG2RecordEvidence $Evidence;$cover=[ordered]@{};$bind=[ordered]@{}
    foreach($record in $p.records){$cover[$record.record]='A'}
    if($Intent -ceq 'NONE'){foreach($record in $p.records){$cover[$record.record]='I'}}
    if($Intent -ceq 'BLOCKED'){foreach($record in $p.records){$cover[$record.record]='Q'}}
    foreach($k in $Roles.Keys){
        $h=@($p.refs|Where-Object token_id -ceq $Roles[$k])
        Assert-P110 ($h.Count -eq 1) 'Fixture missing token'
        $bind[$k]=$h[0].ref
    }
    [ordered]@{cover=$cover;intent=$Intent;op=$Operation;bind=$bind}|ConvertTo-Json -Depth 8 -Compress
}
function New-P108Exact([string]$Op,[string[]]$Evidence,$Roles,[string]$Task){
    $scope='p108:trusted:'+ $Op
    $sources=@(for($i=0;$i -lt $Evidence.Count;$i++){@{id=('e'+$i);scope_id=$scope;text=$Evidence[$i];unit=if($Op -ceq 'RATE_CHANGE'){'COUNT'}else{'NUMBER'}}})
    $tokens=@(Get-LfoG2ApplicabilityTokens $Evidence)
    $operands=@{}
    foreach($k in $Roles.Keys){
        $t=@($tokens|Where-Object id -ceq $Roles[$k])[0]
        $operands[$k]=@{source_id=('e'+$t.source_index);start=[int]$t.start;length=[int]$t.length;sha256=(Get-LfoG2ConstructionHash $Evidence[$t.source_index])}
    }
    $contract=@{schema='g2-construction-v1';scope_id=$scope;request_sha256=(Get-LfoG2ConstructionHash $Task);coverage='EXACT_OUTPUT';format='DISPLAY_EQUALITY';operator=$Op;operands=$operands}
    [pscustomobject]@{scope=$scope;request=$Task;evidence=$Evidence;sources=$sources;contract=$contract}
}

function Assert-P110([bool]$Ok,[string]$Message){if(!$Ok){throw $Message}}
$unitRoot=Join-Path ([IO.Path]::GetTempPath()) ('LFO-P110-unit-'+[guid]::NewGuid().ToString('N'))
$db=Open-LfoG2ProcessingStore (Join-Path $unitRoot 'g2-processing.db')
try{
    $req='Calculate cost per case and compare.';$ev=@('A: cost=200; success=25','B: cost=500; success=25')
    $raw=New-P108Proposal $ev 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t2';b_success='t3'}
    $p=New-LfoG2IntegratedPlan $req $ev 'unit:1' $raw $true
    $main='{"status":"ACCEPT","source":"","quote":"","reason":"Fixture.","interpretation":"A costs 8, B costs 20."}'
    $f=Complete-LfoG2IntegratedPlan $p $p.scope_id $p.seal $main $true
    $r=New-LfoG2ProcessingContext ('a'*64) 'unit' $p $f $raw $main
    Check-P110 'context/provisional-witness' ($r.witness.status -ceq 'PROVISIONAL' -and $r.witness.released -and $r.status -ceq 'UNVERIFIED' -and !$r.handoff.active_prompt)
    Check-P110 'context/exact-source' ($r.sources.Count -eq 2 -and $r.handoff.bindings.Count -eq 4 -and @($r.sources|Where-Object layer -cne 'UNATTESTED').Count -eq 0)
    $hash=Save-LfoG2ProcessingRecord $db $r
    Check-P110 'db/roundtrip' ((Read-LfoG2ProcessingRecord $db $r.id $r.scope_id).sha256 -ceq $hash)
    Check-P110 'db/idempotent' ((Save-LfoG2ProcessingRecord $db $r) -ceq $hash -and @(Invoke-LfoSqliteQuery $db 'SELECT id FROM g2_processing_v1;').Count -eq 1)
    Reject-P110 'db/cross-scope' {Read-LfoG2ProcessingRecord $db $r.id 'wrong'}
    $r.final_state='changed';Reject-P110 'db/id-conflict' {Save-LfoG2ProcessingRecord $db $r};$r.final_state=$f.state
    $r.status='VERIFIED';Reject-P110 'db/no-upgrade' {Save-LfoG2ProcessingRecord $db $r};$r.status='UNVERIFIED'
    Reject-P110 'context/wrong-proposal' {New-LfoG2ProcessingContext ('a'*64) 'unit' $p $f 'wrong' $main}
    Reject-P110 'db/wrong-name' {Open-LfoG2ProcessingStore (Join-Path $unitRoot 'memory.db')}
    $o=[pscustomobject]@{observation_id=('b'*32);status='REPORTED';confidence=$null}
    $null=Save-LfoG2ProcessingRecord $db $r @($o)
    Check-P110 'outbox/pending' (@(Invoke-LfoSqliteQuery $db 'SELECT id FROM g2_l4_outbox_v1 WHERE state=?;' @('PENDING')).Count -eq 1)
    $o.status='VERIFIED';Reject-P110 'outbox/no-upgrade' {Save-LfoG2ProcessingRecord $db $r @($o)}
    Invoke-LfoSqliteNonQuery $db 'UPDATE g2_processing_v1 SET payload_json=? WHERE id=?;' @('{}',$r.id)
    Reject-P110 'db/tamper' {Read-LfoG2ProcessingRecord $db $r.id $r.scope_id}
}finally{Close-LfoSqliteDatabase $db}
$unitPassed=$checks.Count
Write-Host "UNIT $unitPassed/$unitPassed"
if($Mode -ceq 'Unit'){return}

$self=Get-Process -Id $PID;$self.PriorityClass='High';$self.Refresh()
Assert-P110 ($self.PriorityClass -eq 'High') 'Runner priority not High'
$ah=(Get-FileHash -LiteralPath $ReplayPath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-P110 ($ah -ceq '0ea4e17810e612a6c45bc204014815058e8b4b847dfeafbb22fc9d4fbd7a3496') 'Unexpected P109 archive bytes'
$a=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 -LiteralPath $ReplayPath)
Assert-P110 ($a.manifest.schema -ceq 'p109-v1' -and $a.manifest.implementation_commit -ceq 'df5292aa2049edf1375fc42a2cd576e6cfcb969a' -and $a.summary.completed_rows -eq 72 -and $a.summary.attempted_calls -eq 99 -and !$a.summary.error -and @($a.rows).Count -eq 72) 'Unexpected P109 archive'
$archiveRows=@($a.rows|Where-Object arm -ceq 'INTEGRATED')
Assert-P110 ($archiveRows.Count -eq 36 -and @($archiveRows.id|Sort-Object -Unique).Count -eq 36) 'Archive row mismatch'
$freshDecoded=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P109_FRESH_BANK.json'))
$fresh=@($freshDecoded)
$root=Join-Path $WorkRoot ('P110-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $root
$logs=Join-Path $root 'l0-replay';$null=New-Item -ItemType Directory -Path $logs
$store=Register-LfoEpistemicL0Store $logs
$file='conversation-2026-11.jsonl';$l0path=Join-Path $logs $file
$dbPath=Join-Path $root 'g2-processing.db'
$manifest=@{schema='p110-v1';implementation_commit=(& git -C $repo rev-parse HEAD);archive_commit=$a.manifest.implementation_commit;archive_sha256=$ah;unit_passed=$unitPassed;unit_total=$unitPassed;mode='ISOLATED_REPLAY';source_store=$store;priority_requested='High';production_enabled=$false;model_calls=0;l0_origin='SYNTHETIC_REPLAY_NOT_DELIVERY';active_prompt=$false}
$rows=New-Object 'System.Collections.Generic.List[object]'
$sourceRows=New-Object 'System.Collections.Generic.List[string]'
$records=New-Object 'System.Collections.Generic.List[object]'
$obs=New-Object 'System.Collections.Generic.List[object]'
$errorText=$null;$db=$null;$script:server=$null;$script:startCount=0
$restartVerified=$false;$outageVerified=$false;$l0hash=$null;$binary=$null;$serverMs=0
try{
    $i=0
    foreach($r in $archiveRows){
        $i++;$proposal='';$main='';$proposalComplete=$false;$mainComplete=$false
        foreach($call in $r.calls){
            if($call.kind -ceq 'PROPOSAL'){$proposal=$call.response.raw;$proposalComplete=[bool]$call.response.complete}
            elseif($call.kind -ceq 'MAIN'){$main=$call.response.raw;$mainComplete=[bool]$call.response.complete}
            else{throw 'UNKNOWN_CALL_KIND'}
        }
        $sw=[Diagnostics.Stopwatch]::StartNew()
        if($r.policy -ceq 'TYPED_D1'){
            $c=@($fresh|Where-Object id -ceq $r.id)[0]
            $roles=@{};foreach($x in $c.exact.roles.PSObject.Properties){$roles[$x.Name]=$x.Value}
            $t=New-P108Exact $c.exact.operation @($c.evidence) $roles $c.request
            $p=New-LfoG2IntegratedPlan -Request $t.request -Evidence $t.evidence -ScopeId $t.scope -ExactContract $t.contract -ExactSources $t.sources -EvidenceState CONSISTENT -TrustedExactContract
        }else{
            $p=New-LfoG2IntegratedPlan -Request $r.request -Evidence @($r.evidence) -ScopeId $r.plan.scope_id -ProposalRaw $proposal -ProposalComplete $proposalComplete -ProtectedScope:([bool]$r.plan.protected_scope)
        }
        $f=Complete-LfoG2IntegratedPlan $p $p.scope_id $p.seal $main $mainComplete
        foreach($k in @('scope_id','request_sha256','proposal_sha256','candidate','route','reason')){
            Assert-P110 ($p.PSObject.Properties[$k].Value -ceq $r.plan.PSObject.Properties[$k].Value) ('PLAN_MISMATCH '+$r.id+' '+$k)
        }
        foreach($k in @('route','state','reason','shadow_output','output_sha256')){
            Assert-P110 ($f.PSObject.Properties[$k].Value -ceq $r.final.PSObject.Properties[$k].Value) ('FINAL_MISMATCH '+$r.id+' '+$k)
        }
        Assert-P110 ($f.output_sha256 -ceq $r.output_sha256 -and $f.shadow_output -ceq $r.output) ('OUTPUT_MISMATCH '+$r.id)
        $v=New-LfoG2ProcessingContext $ah $r.id $p $f $proposal $main
        $sw.Stop()
        $stages=@(@{stage_id='s1';actor='USER';stage='INPUT';phase='replay-input';producer='USER';status='received';model=$null;source_field='user'})
        if($r.proposal_count -eq 1){$stages+=@(@{stage_id='s2';actor='LOCAL';stage='LOCAL_RESPONSE';phase='replay-proposal';producer='LOCAL';status='returned';model=$a.manifest.model;content=$proposal})}
        if($r.main_count -eq 1){$stages+=@(@{stage_id='s3';actor='LOCAL';stage='LOCAL_RESPONSE';phase='replay-main';producer='LOCAL';status='returned';model=$a.manifest.model;content=$main})}
        # Synthetic final stage satisfies R1 source schema, not a claim of real user delivery.
        $stages+=@(@{stage_id='s4';actor='FINAL';stage='FINAL_RESPONSE';phase='replay-shadow-final';producer='WRAPPER';status='delivered';model=$null;source_field='assistant'})
        $sourceRows.Add(([ordered]@{event='turn';epoch=1;turn_id=$i;user=$r.request;assistant=$f.shadow_output;stage_sources_schema=1;stage_sources=$stages;replay=@{archive_sha256=$ah;case_id=$r.id;processing_id=$v.id;not_real_delivery=$true}}|ConvertTo-Json -Depth 12 -Compress))
        $records.Add([pscustomobject]@{record=$v;turn=$i;replay_ms=$sw.Elapsed.TotalMilliseconds})
    }
    [IO.File]::WriteAllLines($l0path,$sourceRows.ToArray(),$utf8)
    $l0hash=(Get-FileHash -LiteralPath $l0path -Algorithm SHA256).Hash.ToLowerInvariant()
    $db=Open-LfoG2ProcessingStore $dbPath
    foreach($x in $records){
        $v=$x.record;$items=@(foreach($risk in $v.handoff.risk){
            $oid=(Get-LfoG2ConstructionHash ($v.id+':'+$risk.kind)).Substring(0,32)
            $o=New-LfoEpistemicObservation -LogDirectory $logs -SourceFile $file -Epoch 1 -TurnId $x.turn -StageId $risk.stage -ObservationType EPISTEMIC_RISK_SIGNAL -Detector 'g2.p110.replay' -DetectorVersion '1' -Id $oid
            Assert-P110 ($o.source.content_sha256 -ceq $risk.source_sha256 -and $o.status -ceq 'REPORTED' -and $null -eq $o.confidence) 'L4 SOURCE OR TRUST MISMATCH'
            $obs.Add($o);$o
        })
        $sw=[Diagnostics.Stopwatch]::StartNew()
        $h=Save-LfoG2ProcessingRecord $db $v $items
        $roundtrip=Read-LfoG2ProcessingRecord $db $v.id $v.scope_id
        Assert-P110 ($roundtrip.sha256 -ceq $h) 'SQLite roundtrip mismatch'
        Assert-P110 ((Save-LfoG2ProcessingRecord $db $v $items) -ceq $h) 'SQLite idempotence mismatch'
        $sw.Stop();$self.Refresh()
        Assert-P110 ($self.PriorityClass -eq 'High') 'Priority changed'
        $rows.Add([pscustomobject]@{case_id=$v.case_id;scope_id=$v.scope_id;processing_id=$v.id;payload_sha256=$h;route=$v.handoff.route;final_state=$v.final_state;source_count=$v.sources.Count;pre_count=$v.handoff.pre_findings.Count;post_count=$v.post_findings.Count;has_witness=($null -ne $v.witness);risk_count=$items.Count;observation_ids=@($items|ForEach-Object {$_.observation_id});replay_ms=$x.replay_ms;sqlite_ms=$sw.Elapsed.TotalMilliseconds;priority=[string]$self.PriorityClass;handoff=$v.handoff})
        Write-Host ('P110 '+$v.case_id+' '+$v.handoff.route+' risk='+$items.Count+' SQLite ms='+$sw.Elapsed.TotalMilliseconds)
        Save-P110 (Join-Path $root 'partial.json') @{manifest=$manifest;rows=$rows.ToArray()}
    }
    Assert-P110 ($rows.Count -eq 36 -and $obs.Count -gt 0 -and @(Invoke-LfoSqliteQuery $db 'SELECT id FROM g2_processing_v1;').Count -eq 36 -and @(Invoke-LfoSqliteQuery $db 'SELECT id FROM g2_l4_outbox_v1;').Count -eq $obs.Count) 'SQLite cardinality'
    Close-LfoSqliteDatabase $db;$db=Open-LfoG2ProcessingStore $dbPath
    foreach($r in $rows){Assert-P110 ((Read-LfoG2ProcessingRecord $db $r.processing_id $r.scope_id).sha256 -ceq $r.payload_sha256) 'SQLite reopen mismatch'}
    $runtime=Import-PowerShellDataFile (Join-Path $repo 'config/L4Runtime.psd1')
    if($SurrealBinary){$binary=(Resolve-Path -LiteralPath $SurrealBinary).Path}
    else{
        $cmd=Get-Command surreal.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
        if($cmd -and (Get-FileHash -LiteralPath $cmd.Source -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256){$binary=$cmd.Source}
        elseif($AllowDownload){
            $binary=Join-Path $root 'surreal.exe'
            Invoke-WebRequest -UseBasicParsing -Uri $runtime.WindowsUrl -OutFile $binary
        }else{throw 'PINNED_SURREAL_BINARY_REQUIRED: supply -SurrealBinary or -AllowDownload'}
    }
    Assert-P110 ((Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256) 'Surreal binary SHA256 mismatch'
    $listener=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0)
    $listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
    $endpoint='http://127.0.0.1:'+$port
    $rootPassword=[guid]::NewGuid().ToString('N');$runtimePassword=[guid]::NewGuid().ToString('N')
    function Credential([string]$User,[string]$Password){New-Object Management.Automation.PSCredential($User,(ConvertTo-SecureString $Password -AsPlainText -Force))}
    $admin=New-LfoEpistemicConnection $endpoint (Credential 'test_root' $rootPassword) -Bootstrap
    $conn=New-LfoEpistemicConnection $endpoint (Credential 'lfo_r1' $runtimePassword)
function Start-FixtureServer {
    $script:startCount++
    $oldUser=$env:SURREAL_USER;$oldPass=$env:SURREAL_PASS
    try {
        $env:SURREAL_USER='test_root';$env:SURREAL_PASS=$rootPassword
        $db='rocksdb://'+(Join-Path $root 'db').Replace('\','/')
        $args=@('start','--bind',('127.0.0.1:'+$port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn',('"'+$db+'"'))
        $script:server=Start-Process -FilePath $binary -ArgumentList $args -PassThru -RedirectStandardOutput (Join-Path $root ('server-'+$script:startCount+'.out')) -RedirectStandardError (Join-Path $root ('server-'+$script:startCount+'.err'))
        $script:server.PriorityClass='High';$script:server.Refresh();Assert-P110 ($script:server.PriorityClass -eq 'High') 'Surreal priority not High'
    } finally { $env:SURREAL_USER=$oldUser;$env:SURREAL_PASS=$oldPass }
    $ready=$false
    for($i=0;$i -lt 60;$i++) {
        if($script:server.HasExited) { throw ('Server failed; see '+$root) }
        try { $null=Invoke-RestMethod ($endpoint+'/ready') -TimeoutSec 1;$ready=$true;break } catch { Start-Sleep -Milliseconds 150 }
    }
    Assert-P110 $ready 'Server readiness timeout'
}
function Stop-FixtureServer {
    if ($script:server -and -not $script:server.HasExited) { Stop-Process -Id $script:server.Id -Force;$script:server.WaitForExit();$script:server.Dispose();$script:server=$null }
}

    Start-FixtureServer
    Initialize-LfoEpistemicSchema $admin (Credential 'lfo_r1' $runtimePassword)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    foreach($o in $obs){
        $receipt=Send-LfoG2OutboxItem $db $conn $logs $o.observation_id
        Assert-P110 ($receipt.outcome -ceq 'CREATED') ('L4 write: '+$receipt.outcome)
        $read=@(Get-LfoEpistemicObservation $conn $o.observation_id $store 1)
        Assert-P110 ($read.Count -eq 1 -and $read[0].status -ceq 'REPORTED' -and $null -eq $read[0].confidence -and $read[0].source.content_sha256 -ceq $o.source.content_sha256) 'L4 readback mismatch'
    }
    $sw.Stop();$serverMs=$sw.Elapsed.TotalMilliseconds
    # Explicit replay of the same ID, not an automatic runtime retry.
    $first=$obs[0].observation_id
    Assert-P110 ((Send-LfoG2OutboxItem $db $conn $logs $first).outcome -ceq 'ALREADY_EXISTS') 'L4 duplicate mismatch'
    Stop-FixtureServer
    $outcome=Send-LfoG2OutboxItem $db $conn $logs $first
    Assert-P110 ($outcome.outcome -ceq 'UNKNOWN') 'Outage incorrectly acknowledged'
    $outageVerified=$true
    Start-FixtureServer
    $read=Find-LfoEpistemicObservations $conn $store 1 -Limit 200
    Assert-P110 ($read.Items.Count -eq $obs.Count) 'L4 restart lost or duplicated rows'
    Assert-P110 ((Send-LfoG2OutboxItem $db $conn $logs $first).outcome -ceq 'ALREADY_EXISTS') 'L4 restart idempotence'
    $restartVerified=$true
    Assert-P110 ((Get-FileHash -LiteralPath $l0path -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $l0hash) 'L0 replay mutated'
}catch{$errorText=$_.Exception.Message}finally{
    if($script:server){if(!$script:server.HasExited){Stop-Process -Id $script:server.Id -Force;$script:server.WaitForExit()};$script:server.Dispose();$script:server=$null}
}
$pending=$null;$acked=$null
if($db){
    $pending=@(Invoke-LfoSqliteQuery $db 'SELECT id FROM g2_l4_outbox_v1 WHERE state=?;' @('PENDING')).Count
    $acked=@(Invoke-LfoSqliteQuery $db 'SELECT id FROM g2_l4_outbox_v1 WHERE state=?;' @('ACKNOWLEDGED')).Count
    Close-LfoSqliteDatabase $db
}
$summary=@{expected=36;replayed=$rows.Count;source_store=$store;l0_sha256=$l0hash;witness_records=@($rows|Where-Object has_witness).Count;pre_findings=($rows|Measure-Object pre_count -Sum).Sum;post_findings=($rows|Measure-Object post_count -Sum).Sum;l4_expected=$obs.Count;l4_acknowledged=$acked;l4_pending=$pending;restart_verified=$restartVerified;outage_verified=$outageVerified;mean_replay_ms=($rows|Measure-Object replay_ms -Average).Average;mean_sqlite_write_read_repeat_ms=($rows|Measure-Object sqlite_ms -Average).Average;l4_total_write_read_ms=$serverMs;model_calls=0;production_writes=0;active_prompt=$false;error=$errorText}
$summary.assessment=if($rows.Count -eq 36 -and $obs.Count -gt 0 -and $acked -eq $obs.Count -and $pending -eq 0 -and $restartVerified -and $outageVerified -and !$errorText){'PERSISTENCE_REPLAY_PASS'}else{'INCOMPLETE_OR_REGRESSION'}
Save-P110 (Join-Path $root 'results.json') @{manifest=$manifest;summary=$summary;tests=$checks.ToArray();rows=$rows.ToArray()}
Write-Host ($summary|ConvertTo-Json -Depth 8)
Write-Host ('RESULTS '+$root)
if($summary.assessment -cne 'PERSISTENCE_REPLAY_PASS'){throw ('P110 failed: '+$errorText)}
