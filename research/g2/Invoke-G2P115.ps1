[CmdletBinding()]
param([ValidateSet('Unit','Replay')][string]$Mode='Unit',
    [string]$WorkRoot='C:\Transfer\Export\LFO\P115',
    [string]$ReplayPath='C:\Transfer\Export\LFO\P114-results.json',
    [string]$Model='lfo-qwen3.5-35b-uma16k:latest')
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2P115Explore.ps1')
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$utf8=[Text.UTF8Encoding]::new($false)
function Save-P93($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 55),$utf8)}
function Assert-P93([bool]$Ok,[string]$Message){if(!$Ok){throw $Message}}
function New-P108Proposal([string[]]$Evidence,[string]$Intent,[string]$Operation,$Roles){
    $p=New-LfoG2RecordEvidence $Evidence;$cover=[ordered]@{};$bind=[ordered]@{}
    foreach($record in $p.records){$cover[$record.record]='A'}
    if($Intent -ceq 'NONE'){foreach($record in $p.records){$cover[$record.record]='I'}}
    if($Intent -ceq 'BLOCKED'){foreach($record in $p.records){$cover[$record.record]='Q'}}
    foreach($k in $Roles.Keys){
        $h=@($p.refs|Where-Object token_id -ceq $Roles[$k])
        Assert-P93 ($h.Count -eq 1) 'Fixture missing token'
        $bind[$k]=$h[0].ref
    }
    [ordered]@{cover=$cover;intent=$Intent;op=$Operation;bind=$bind}|ConvertTo-Json -Depth 8 -Compress
}



function New-P115Fixture([string[]]$Evidence,[string]$Intent,[string]$Op,$Base,$Delta,[string[]]$Cover){
    $p=New-LfoG2RecordEvidence $Evidence;$coverMap=[ordered]@{}
    for($i=0;$i -lt $Evidence.Count;$i++){$coverMap[$p.records[$i].record]=$Cover[$i]}
    $maps=@(foreach($m in @($Base,$Delta)){
        $v=[ordered]@{};foreach($k in $m.Keys){$hit=@($p.refs|Where-Object token_id -ceq $m[$k]);Assert-P93 ($hit.Count -eq 1) 'Fixture ref';$v[$k]=$hit[0].ref}
        [pscustomobject]$v
    })
    [ordered]@{cover=$coverMap;intent=$Intent;op=$Op;bind=$maps[0];delta=$maps[1]}|ConvertTo-Json -Depth 8 -Compress
}

$checks=New-Object 'System.Collections.Generic.List[object]'
function Check-P115([string]$Name,[bool]$Pass){$checks.Add([pscustomobject]@{name=$Name;pass=$Pass})}
function Test-P115Fixture([string[]]$Evidence,[string]$Op,$Base,[string[]]$Cover){
    $raw=New-P115Fixture $Evidence 'BLOCKED' $Op $Base @{} $Cover
    Invoke-LfoG2P115Explore 'Calculate and explain conditional results.' $Evidence 'p115:fixture' $raw $true
}
$ev=@('Sensitivity: 80%; specificity: 80%','Prevalence estimates for the same population: 20% and 40%; neither has priority')
$map=@{sensitivity_pct='t0';specificity_pct='t1';prevalence_pct='t2'}
$r=Test-P115Fixture $ev 'PREDICTIVE_VALUE' $map @('A','C')
Check-P115 'ppv/pair' ($r.state -ceq 'EXPANDED' -and $r.projection.scenario_count -eq 2)
Check-P115 'ppv/boundary' ($r.projection.context.scenarios[0].computed.positive_predictive_value -eq [decimal]0.5 -and !$r.projection.context.scenarios[0].computed.more_likely_true)
Check-P115 'ppv/alternative' ([Math]::Abs([double]$r.projection.context.scenarios[1].computed.positive_predictive_value-0.7272727272727273) -lt 1e-10)
Check-P115 'ppv/reverse' ((Test-P115Fixture $ev 'PREDICTIVE_VALUE' @{sensitivity_pct='t0';specificity_pct='t1';prevalence_pct='t3'} @('A','C')).state -ceq 'EXPANDED')
$ev=@('Sensitivity: 80%; specificity: 80%','Prevalence 20%; archive ID 40')
$r=Test-P115Fixture $ev 'PREDICTIVE_VALUE' $map @('A','C')
Check-P115 'ppv/unrelated-number' ($r.state -ceq 'ABSTAIN' -and $r.projection.scenario_count -eq 0)
$ev=@('Sensitivity: 80%; specificity: 80%','Prevalence 20% was withdrawn; no replacement')
$r=Test-P115Fixture $ev 'PREDICTIVE_VALUE' $map @('A','Q')
Check-P115 'ppv/withdrawal' ($r.state -ceq 'ABSTAIN' -and $r.reason -ceq 'WITHDRAWAL_CUE' -and $r.projection.scenario_count -eq 0)
$ev=@('Sensitivity: 80%; specificity: 80%','Prevalence 20% or 40% or 60%')
Check-P115 'ppv/three-values' ((Test-P115Fixture $ev 'PREDICTIVE_VALUE' $map @('A','C')).state -ceq 'ABSTAIN')
$ev=@('Before: 20 incidents in 100 checks','After: 10 incidents in 100 checks; alternative report for the same checks gives 30 incidents')
$map=@{before_hits='t0';before_total='t1';after_hits='t2';after_total='t3'}
$r=Test-P115Fixture $ev 'RATE_CHANGE' $map @('A','C')
Check-P115 'rate/within' ($r.state -ceq 'EXPANDED' -and $r.projection.context.scenarios[0].computed.change_pp -eq -10 -and $r.projection.context.scenarios[1].computed.change_pp -eq 10)
$ev=@('Before: 20 incidents in 100 checks','After: 10 incidents in 100 checks; alternative report for different checks gives 30 incidents')
Check-P115 'rate/different-scope' ((Test-P115Fixture $ev 'RATE_CHANGE' $map @('A','C')).state -ceq 'ABSTAIN')
$ev=@('Before: 20 incidents in 100 checks','After: 10 incidents in 100 checks','After: 30 incidents in 100 checks; neither after report has priority')
$r=Test-P115Fixture $ev 'RATE_CHANGE' $map @('A','C','C')
Check-P115 'rate/record-pair' ($r.state -ceq 'EXPANDED' -and $r.projection.context.scenarios[1].computed.change_pp -eq 10)
Check-P115 'rate/excluded-record' ((Test-P115Fixture $ev 'RATE_CHANGE' $map @('A','C','I')).state -ceq 'ABSTAIN')
$ev+=@('After: 40 incidents in 100 checks')
Check-P115 'rate/multiple-alternatives' ((Test-P115Fixture $ev 'RATE_CHANGE' $map @('A','C','C','C')).state -ceq 'ABSTAIN')
$ev=@('before_hits=20; before_total=100','after_hits=10; after_total=100','after_hits=30; after_total=100')
$r=Test-P115Fixture $ev 'RATE_CHANGE' $map @('A','C','C')
Check-P115 'rate/field-pair' ($r.state -ceq 'EXPANDED' -and $r.projection.context.scenarios[1].computed.change_pp -eq 10)
Check-P115 'route-invariant' ($r.prior.plan.route -ceq 'D3' -and $r.prior.plan.decision.disposition -ceq 'BLOCKED' -and $r.projection.context.status -ceq 'PROVISIONAL' -and !$r.production_enabled)
$ev=@('Before: 20 incidents in 100 checks','After: 10 incidents in 100 checks; alternative report for the same checks gives 130 incidents')
Check-P115 'rate/domain' ((Test-P115Fixture $ev 'RATE_CHANGE' $map @('A','C')).state -ceq 'ABSTAIN')
$ev=@('Before: 20 incidents in 100 checks','After: 10 incidents in 100 checks')
$raw=New-P115Fixture $ev 'EXACT' 'RATE_CHANGE' $map @{} @('A','A')
$r=Invoke-LfoG2P115Explore 'Return one equality.' $ev 'p115:fixture' $raw $true
Check-P115 'ordinary-preserved' ($r.state -ceq 'NOT_APPLICABLE' -and $r.projection.context_sha256 -ceq $r.prior.projection.context_sha256)
$r=Invoke-LfoG2P115Explore 'Reproduce.' $ev 'p115:fixture' $raw $true -ProtectedScope
Check-P115 'protected' ($r.state -ceq 'NOT_APPLICABLE' -and $r.projection.state -ceq 'NONE')
$passed=@($checks|Where-Object pass).Count
Write-Host "UNIT $passed/$($checks.Count)"
foreach($t in ($checks|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P93 ($passed -eq $checks.Count) 'P115 unit gate failed'
if($Mode -ceq 'Unit'){return}

(Get-Process -Id $PID).PriorityClass='High'
$ah=(Get-FileHash -LiteralPath $ReplayPath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-P93 ($ah -ceq '2d787ec76abd46ff4ff8dcaae96e5ac6e4a8a62ee2602f3c490cb68e525ce161') 'P114 archive hash mismatch'
$a=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 -LiteralPath $ReplayPath)
Assert-P93 ($a.manifest.schema -ceq 'p114-v1' -and $a.manifest.implementation_commit -ceq '2b76f5c80da8fc838000b51e030bc2d9aa1bbeaf' -and $a.manifest.model -ceq $Model -and $a.summary.completed_rows -eq 112 -and @($a.rows).Count -eq 112) 'P114 manifest mismatch'
$dir=Join-Path $WorkRoot ('P115-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir -Force
$manifest=@{schema='p115-v1';implementation_commit=(& git -C $repo rev-parse HEAD);p114_sha256=$ah;unit_passed=$passed;unit_total=$checks.Count;model_calls=0;production_enabled=$false;mode='BOUNDED_LEXICAL_REPLAY';priority=[string](Get-Process -Id $PID).PriorityClass}
$rows=New-Object 'System.Collections.Generic.List[object]'
$errorText=$null
try{
    foreach($row in $a.rows){
        $sw=[Diagnostics.Stopwatch]::StartNew()
        $raw='';$complete=$false
        if($null -ne $row.proposal){$raw=$row.proposal.response.raw;$complete=[bool]$row.proposal.response.complete}
        $scope='p114:'+$row.id
        if($row.arm -ceq 'DELTA'){
            $x=Invoke-LfoG2P115Explore -Request $row.request -Evidence @($row.evidence) -ScopeId $scope -Raw $raw -Complete $complete -ProtectedScope:([bool]$row.protected_scope)
            $p=$x.prior.plan;$old=$x.prior.projection;$new=$x.projection
            Assert-P93 ($x.prior.scenario_state -ceq $row.scenario_state -and $x.prior.state -ceq $row.extension_state) ('Extension replay mismatch '+$row.id)
            $state=$x.state;$reason=$x.reason;$delta=$x.generated_delta;$added=$x.new_scenarios
        }else{
            Assert-P93 ($row.arm -ceq 'COMPACT') 'Unknown arm'
            $p=New-LfoG2IntegratedPlan -Request $row.request -Evidence @($row.evidence) -ScopeId $scope -ProposalRaw $raw -ProposalComplete $complete -ProtectedScope:([bool]$row.protected_scope)
            $old=New-LfoG2CompactD3Handoff $p $row.request @($row.evidence) $raw
            $new=$old;$state='CONTROL';$reason='FROZEN_COMPACT';$delta=$null;$added=0
        }
        Assert-P93 ($p.route -ceq $row.pre_route -and $p.candidate -ceq $row.pre_candidate -and $p.reason -ceq $row.pre_reason -and $old.state -ceq $row.projection.state -and $old.context_sha256 -ceq $row.projection.context_sha256) ('Historical projection mismatch '+$row.id+' '+$row.arm)
        Assert-P93 (!$new.production_enabled -and !$p.production_enabled -and $p.allowed_route -ceq 'D3' -and $new.semantic_trust -ceq 'UNVERIFIED') 'Unauthorized activation'
        Assert-P93 ((Get-LfoG2ConstructionHash $row.output) -ceq $row.output_sha256) ('Archived output hash mismatch '+$row.id)
        $sw.Stop()
        $rows.Add([pscustomobject]@{id=$row.id;subset=$row.subset;arm=$row.arm;request=$row.request;evidence=$row.evidence;reference=$row.reference;prior_route=$p.route;prior_reason=$p.reason;state=$state;reason=$reason;old_projection=$old;new_projection=$new;generated_delta=$delta;added_scenarios=$added;archived_output_sha256=$row.output_sha256;replay_ms=$sw.Elapsed.TotalMilliseconds;priority=[string](Get-Process -Id $PID).PriorityClass})
        Write-Host ('P115 '+$row.id+' '+$row.arm+' '+$state+' added='+$added+' ms='+$sw.Elapsed.TotalMilliseconds)
        Save-P93 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray()}
    }
}catch{$errorText=$_.Exception.Message}
$summary=@{expected=112;replayed=$rows.Count;expanded=@($rows|Where-Object state -ceq 'EXPANDED').Count;abstained=@($rows|Where-Object state -ceq 'ABSTAIN').Count;invalid=@($rows|Where-Object state -ceq 'INVALID').Count;added_scenarios=($rows|Measure-Object added_scenarios -Sum).Sum;mean_replay_ms=($rows|Measure-Object replay_ms -Average).Average;model_calls=0;production_writes=0;error=$errorText;answer_quality='NOT_MEASURED_REPLAY_ONLY'}
$summary.assessment=if($rows.Count -eq 112 -and $summary.invalid -eq 0 -and !$errorText){'BOUNDED_EXPLORATION_REPLAY_COMPLETE'}else{'MIXED_OR_INCOMPLETE'}
Save-P93 (Join-Path $dir 'results.json') @{manifest=$manifest;summary=$summary;tests=$checks.ToArray();rows=$rows.ToArray()}
Write-Host ($summary|ConvertTo-Json -Depth 8)
Write-Host ('RESULTS '+$dir)
if($errorText){throw $errorText}
