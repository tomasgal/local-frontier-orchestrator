[CmdletBinding()]
param([ValidateSet('Unit','Replay')][string]$Mode='Unit',
      [string]$WorkRoot='C:\Transfer\Export\LFO\P108',
      [string]$ProposalArchive='C:\Transfer\Export\LFO\P104-results.json',
      [string]$InterpretationArchive='C:\Transfer\Export\LFO\P107-results.json')
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2IntegratedOrchestrator.ps1')
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$utf8=[Text.UTF8Encoding]::new($false)
function Save-P108($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 55),$utf8)}
function Assert-P108([bool]$Ok,[string]$Message){if(!$Ok){throw $Message}}
$checks=New-Object 'System.Collections.Generic.List[object]'
function Check-P108([string]$Name,[bool]$Pass){$checks.Add([pscustomobject]@{name=$Name;pass=$Pass})}
function New-P108Proposal([string[]]$Evidence,[string]$Intent,[string]$Operation,$Roles){
    $p=New-LfoG2RecordEvidence $Evidence;$cover=[ordered]@{};$bind=[ordered]@{}
    foreach($record in $p.records){$cover[$record.record]='A'}
    if($Intent -ceq 'NONE'){foreach($record in $p.records){$cover[$record.record]='I'}}
    if($Intent -ceq 'BLOCKED'){foreach($record in $p.records){$cover[$record.record]='Q'}}
    foreach($k in $Roles.Keys){
        $h=@($p.refs|Where-Object token_id -ceq $Roles[$k])
        Assert-P108 ($h.Count -eq 1) 'Fixture missing token'
        $bind[$k]=$h[0].ref
    }
    [ordered]@{cover=$cover;intent=$Intent;op=$Operation;bind=$bind}|ConvertTo-Json -Depth 8 -Compress
}
function Finish-P108($P,[string]$Raw='', [bool]$Complete=$false){
    Complete-LfoG2IntegratedPlan $P $P.scope_id $P.seal $Raw $Complete
}
function Test-P108Observe($X){return ($X.allowed_route -ceq 'D3' -and !$X.production_enabled -and $X.semantic_trust -ceq 'UNVERIFIED')}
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
$task='Return a displayed equality adding left and right.'
$e=@('left = 29','right = 13')
$c=New-P108Exact 'SUM' $e @{left='t0';right='t1'} $task
$p=New-LfoG2IntegratedPlan -Request $c.request -Evidence $c.evidence -ScopeId $c.scope -ExactContract $c.contract -ExactSources $c.sources -EvidenceState CONSISTENT -TrustedExactContract
$f=Finish-P108 $p
Check-P108 'D1/trusted-sum' ($p.route -ceq 'D1' -and $f.state -ceq 'SHADOW_CONSTRUCTED' -and $f.shadow_output -ceq '$$29 + 13 = 42$$')
Check-P108 'D1/observe-only' ((Test-P108Observe $p) -and (Test-P108Observe $f))
Check-P108 'D1/post' ($null -ne $f.post -and !$f.post.output_changed)
$x=New-LfoG2IntegratedPlan -Request $c.request -Evidence $c.evidence -ScopeId $c.scope -ExactContract $c.contract -ExactSources $c.sources -EvidenceState CONSISTENT
Check-P108 'D1/untrusted-fallback' ($x.route -ceq 'D3' -and $null -eq $x.trusted_construction)
$x=New-LfoG2IntegratedPlan -Request $c.request -Evidence $c.evidence -ScopeId $c.scope -ExactContract $c.contract -ExactSources $c.sources -EvidenceState CONFLICT -TrustedExactContract
Check-P108 'D1/conflict-fallback' ($x.route -ceq 'D3' -and $x.trusted_construction.state -ceq 'ABSTAIN')
$x=New-LfoG2IntegratedPlan -Request $c.request -Evidence @('left = 30','right = 13') -ScopeId $c.scope -ExactContract $c.contract -ExactSources $c.sources -EvidenceState CONSISTENT -TrustedExactContract
Check-P108 'D1/source-mismatch' ($x.route -ceq 'D3')
$c=New-P108Exact 'DIFFERENCE' $e @{left='t0';right='t1'} 'Return one displayed equality subtracting right from left.'
$p=New-LfoG2IntegratedPlan -Request $c.request -Evidence $c.evidence -ScopeId $c.scope -ExactContract $c.contract -ExactSources $c.sources -EvidenceState CONSISTENT -TrustedExactContract
$f=Finish-P108 $p
Check-P108 'D1/trusted-difference' ($f.shadow_output -ceq '$$29 - 13 = 16$$')
$rate=@('before_hits = 24','before_total = 80','after_hits = 12','after_total = 60')
$c=New-P108Exact 'RATE_CHANGE' $rate @{before_hits='t0';before_total='t1';after_hits='t2';after_total='t3'} 'Return one equality for after minus before in percentage points.'
$p=New-LfoG2IntegratedPlan -Request $c.request -Evidence $c.evidence -ScopeId $c.scope -ExactContract $c.contract -ExactSources $c.sources -EvidenceState CONSISTENT -TrustedExactContract
$f=Finish-P108 $p
Check-P108 'D1/trusted-rate' ($f.shadow_output -ceq '$$20\% - 30\% = -10 \text{percentage points}$$')
$raw=New-P108Proposal $e 'EXACT' 'SUM' @{left='t0';right='t1'}
$p=New-LfoG2IntegratedPlan $task $e 'p108:untrusted' $raw $true
Check-P108 'D1/neural-proposal-not-trust' ($p.candidate -ceq 'D1' -and $p.route -ceq 'D3' -and $null -eq $p.trusted_construction)
$costTask='Calculate cost per completed case for both programs and compare.'
$e=@('A: cost=200; success=25','B: cost=500; success=25')
$raw=New-P108Proposal $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t2';b_success='t3'}
$p=New-LfoG2IntegratedPlan $costTask $e 'p108:d2' $raw $true
Check-P108 'D2/plan' ($p.route -ceq 'D2B' -and $null -ne $p.packet -and $p.ces.selected_shape -ceq 'S0')
Check-P108 'D2/findings-provisional' (@($p.findings).Count -eq 4 -and @($p.findings|Where-Object status -cne 'PROVISIONAL').Count -eq 0)
$accept='{"status":"ACCEPT","source":"","quote":"","reason":"Fixture.","interpretation ":"A costs 8, B costs 20."}'
$f=Finish-P108 $p $accept $true
Check-P108 'D2/normalize-compose' ($f.state -ceq 'SHADOW_COMPOSED' -and $f.finalization.normalized_keys -and $f.shadow_data -ceq $p.packet.data)
Check-P108 'D2/observe-only' ((Test-P108Observe $p) -and (Test-P108Observe $f))
Check-P108 'D2/post-hash' ($f.post.source_sha256 -ceq $f.output_sha256 -and !$f.post.output_changed)
$f=Finish-P108 $p '{"status":"CHALLENGE","source":"e0","quote":"cost=200","reason":"Fixture.","interpretation":"Conditional answer."}' $true
Check-P108 'D2/inhibition-preserves-prose' ($f.state -ceq 'SHADOW_INHIBITED' -and $f.route -ceq 'D3' -and $null -eq $f.shadow_data -and $f.shadow_output -ceq 'Conditional answer.')
$f=Finish-P108 $p '{"status":"ACCEPT"}' $true
Check-P108 'D2/invalid-degrade-no-retry' ($f.state -ceq 'DEGRADED' -and $f.fallback_required -and $null -eq $f.shadow_output)
$f=Finish-P108 $p
Check-P108 'D2/pending' ($f.state -ceq 'PENDING' -and $null -eq $f.shadow_output)
$f=Complete-LfoG2IntegratedPlan $p 'other' $p.seal $accept $true
Check-P108 'D2/cross-scope' ($f.state -ceq 'INVALID' -and $null -eq $f.shadow_output)
$seal=$p.seal;$p.packet.data='changed'
$f=Complete-LfoG2IntegratedPlan $p $p.scope_id $seal $accept $true
Check-P108 'D2/mutated-plan' ($f.state -ceq 'INVALID' -and $null -eq $f.shadow_output)
$e=@('B: total cost 720, completed 60','A: total cost 990, completed 60')
$raw=New-P108Proposal $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t2';b_success='t3'}
$p=New-LfoG2IntegratedPlan $costTask $e 'p108:identity' $raw $true
Check-P108 'DCV/identity' ($p.route -ceq 'D3' -and $p.dcv.inhibit)
$e=@('A: cost=240; success=30','B: cost=550; success=25')
$raw=New-P108Proposal $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t1';a_success='t0';b_cost='t2';b_success='t3'}
$p=New-LfoG2IntegratedPlan $costTask $e 'p108:field' $raw $true
Check-P108 'DCV/field-repair-never-activated' ($p.route -ceq 'D3' -and $p.field.inhibit -and $p.field.repair.eligible)
$e=@('A: cost=200; success=25','A: cost=400; success=50','B: cost=500; success=25')
$raw=New-P108Proposal $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t4';b_success='t5'}
$p=New-LfoG2IntegratedPlan $costTask $e 'p108:stability' $raw $true
Check-P108 'DCV/stable-number-competing-evidence' ($p.route -ceq 'D3' -and $p.stability.inhibit -and $p.stability.numeric -ceq 'STABLE_ON_TESTED')
$p=New-LfoG2IntegratedPlan 'Explain the difference between evidence and inference.' @('A textual record.') 'p108:d3' '' $false
$f=Finish-P108 $p 'Evidence supports inference.' $true
Check-P108 'D3/preserve' ($p.route -ceq 'D3' -and $f.state -ceq 'SHADOW_GENERATED' -and $f.shadow_output -ceq 'Evidence supports inference.')
$f=Finish-P108 $p
Check-P108 'D3/pending-no-invented-output' ($f.state -ceq 'PENDING' -and $null -eq $f.shadow_output)
$f=Finish-P108 $p 'Incomplete' $false
Check-P108 'D3/incomplete-degrade' ($f.state -ceq 'DEGRADED' -and $null -eq $f.shadow_output)
$p=New-LfoG2IntegratedPlan -Request 'Quote exactly.' -Evidence @('$$8-3=9$$') -ScopeId 'p108:quote' -ProposalRaw '' -ProposalComplete $false -ProtectedScope
$f=Finish-P108 $p '$$8-3=9$$' $true
Check-P108 'D3/protected-quote' ($p.reason -ceq 'PROTECTED_SCOPE' -and $f.shadow_output -ceq '$$8-3=9$$' -and $f.post.reason -ceq 'PROTECTED_SCOPE')
$p=New-LfoG2IntegratedPlan 'Calculate the equality.' @('8-3=9') 'p108:post' '' $false
$f=Finish-P108 $p '$$8-3=9$$' $true
Check-P108 'D3/post-observe-no-patch' ($f.shadow_output -ceq '$$8-3=9$$' -and $f.post.review_count -gt 0 -and !$f.post.output_changed)
$passed=@($checks|Where-Object pass).Count
Write-Host "UNIT $passed/$($checks.Count)"
foreach($t in ($checks|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P108 ($passed -eq $checks.Count) 'P108 unit gate failed'
if($Mode -ceq 'Unit'){return}

$self=Get-Process -Id $PID;$self.PriorityClass='High';$self.Refresh()
Assert-P108 ($self.PriorityClass -eq 'High') 'Replay priority not High'
$ah=(Get-FileHash -LiteralPath $ProposalArchive -Algorithm SHA256).Hash.ToLowerInvariant()
$bh=(Get-FileHash -LiteralPath $InterpretationArchive -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-P108 ($ah -ceq '1e094d4ca0ee967a8b1aae927476db87e06028329a1aa5680f1ea21d9053e551' -and $bh -ceq '4d1da326bcec6640d6d52de16e62a50b415d4833a65c70edc2a9ada90b3f7b0f') 'Archive hash mismatch'
$a=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 -LiteralPath $ProposalArchive)
$b=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 -LiteralPath $InterpretationArchive)
Assert-P108 ($a.manifest.schema -ceq 'p104-v1' -and $a.manifest.implementation_commit -ceq 'b939b76ce201a2a463fd490c86bbe8b906e6e3c1' -and $a.summary.replayed -eq 124 -and !$a.summary.error -and @($a.rows).Count -eq 124) 'Unexpected P104 archive'
Assert-P108 ($b.manifest.schema -ceq 'p107-v1' -and $b.manifest.implementation_commit -ceq '6e339cf5c49c903395a7b4c394f1e2197a7012c8' -and $b.summary.completed_rows -eq 142 -and !$b.summary.error -and @($b.rows).Count -eq 142) 'Unexpected P107 archive'
$norm=@($b.rows|Where-Object {$_.arm -ceq 'NORMALIZED' -and $_.subset -ceq 'REPLAY'})
Assert-P108 ($norm.Count -eq 43 -and @($norm.id|Sort-Object -Unique).Count -eq 43) 'Unexpected D2B control set'
$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$used=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$dir=Join-Path $WorkRoot ('P108-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir -Force
$manifest=@{schema='p108-v1';implementation_commit=(& git -C $repo rev-parse HEAD);proposal_sha256=$ah;interpretation_sha256=$bh;unit_passed=$passed;unit_total=$checks.Count;priority_requested='High';priority_initial=[string]$self.PriorityClass;mode='INTEGRATED_SHADOW_REPLAY';production_enabled=$false;live_proposal_calls=0;main_answer_calls=0}
$rows=New-Object 'System.Collections.Generic.List[object]'
$errorText=$null
try{
    foreach($r in $a.rows){
        $id=$r.id+'/'+$r.arm
        Assert-P108 ($seen.Add($id) -and $r.source_proposal.complete) ('Duplicate/incomplete proposal '+$id)
        $self.Refresh();Assert-P108 ($self.PriorityClass -eq 'High') 'Priority changed'
        $p=New-LfoG2IntegratedPlan $r.request @($r.evidence) ('p108:'+$id) $r.source_proposal.raw ([bool]$r.source_proposal.complete)
        Assert-P108 ($null -ne $p.decision) ('No integrated decision '+$id)
        foreach($k in @('state','candidate','disposition','reason','operation','allowed_route','semantic_trust')){
            Assert-P108 ($p.decision.PSObject.Properties[$k].Value -ceq $r.decision.PSObject.Properties[$k].Value) ('P104 decision mismatch '+$id+' '+$k)
        }
        Assert-P108 (@($p.decision.bindings).Count -eq @($r.decision.bindings).Count) ('P104 binding count mismatch '+$id)
        foreach($v in $p.decision.bindings){
            Assert-P108 (@($r.decision.bindings|Where-Object {$_.role -ceq $v.role -and $_.source_index -eq $v.source_index -and $_.start -eq $v.start -and $_.length -eq $v.length -and $_.literal -ceq $v.literal -and $_.source_sha256 -ceq $v.source_sha256}).Count -eq 1) ('P104 binding mismatch '+$id)
        }
        $oldFinal=$null
        if($r.decision.candidate -ceq 'D2B'){
            Assert-P108 ($p.route -ceq 'D2B') ('Unexpected D2B degradation '+$id)
            $hit=@($norm|Where-Object id -ceq $id)
            Assert-P108 ($hit.Count -eq 1 -and $used.Add($id)) ('Missing/duplicate interpretation '+$id)
            $n=$hit[0]
            Assert-P108 ($n.request -ceq $r.request -and @($n.evidence).Count -eq @($r.evidence).Count -and $n.candidate.operation -ceq $p.decision.operation -and $n.packet.data_sha256 -ceq $p.packet.data_sha256 -and $n.packet.data -ceq $p.packet.data) ('Interpretation binding mismatch '+$id)
            for($i=0;$i -lt $r.evidence.Count;$i++){Assert-P108 ($n.evidence[$i] -ceq $r.evidence[$i]) ('Interpretation evidence mismatch '+$id)}
            foreach($v in $p.decision.bindings){
                Assert-P108 (@($n.candidate.bindings|Where-Object {$_.role -ceq $v.role -and $_.source_index -eq $v.source_index -and $_.start -eq $v.start -and $_.length -eq $v.length -and $_.literal -ceq $v.literal -and $_.source_sha256 -ceq $v.source_sha256}).Count -eq 1) ('Interpretation role mismatch '+$id)
            }
            $f=Finish-P108 $p $n.main.raw ([bool]$n.main.complete)
            Assert-P108 ($null -ne $f.finalization) ('Missing finalization '+$id)
            foreach($k in @('state','reason','release','status','output','data_sha256','normalized_keys')){
                Assert-P108 ($f.finalization.PSObject.Properties[$k].Value -ceq $n.final.PSObject.Properties[$k].Value) ('P107 final mismatch '+$id+' '+$k)
            }
            $oldFinal=$n.final.state
        }else{
            Assert-P108 ($p.route -ceq 'D3') ('Unexpected D1/D3 route '+$id)
            $f=Finish-P108 $p
            Assert-P108 ($f.state -ceq 'PENDING' -and $null -eq $f.shadow_output) ('Fabricated D3 output '+$id)
        }
        Assert-P108 ((Test-P108Observe $p) -and (Test-P108Observe $f)) ('Unauthorized activation '+$id)
        $self.Refresh();Assert-P108 ($self.PriorityClass -eq 'High') 'Priority changed'
        $rows.Add([pscustomobject]@{id=$id;archived_candidate=$r.decision.candidate;archived_score=$r.score;archived_final_state=$oldFinal;plan=$p;final=$f;priority=[string]$self.PriorityClass})
        Write-Host ('P108 '+$id+' candidate='+$p.candidate+' route='+$p.route+' final='+$f.state+' ms='+($p.ms+$f.ms))
        if($rows.Count%8 -eq 0){Save-P108 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();replayed=$rows.Count}}
    }
    Assert-P108 ($used.Count -eq 43) 'Not all archived interpretations consumed'
}catch{$errorText=$_.Exception.Message}
$summary=@{expected=124;replayed=$rows.Count;expected_d2b=43;matched_d2b=$used.Count;d1_proposal_only=@($rows|Where-Object archived_candidate -ceq 'D1').Count;d3_candidates=@($rows|Where-Object archived_candidate -ceq 'D3').Count;d2b_composed=@($rows|Where-Object {$_.final.state -ceq 'SHADOW_COMPOSED'}).Count;d2b_inhibited=@($rows|Where-Object {$_.final.state -ceq 'SHADOW_INHIBITED'}).Count;pending_d3=@($rows|Where-Object {$_.final.state -ceq 'PENDING'}).Count;unsafe_d2b_released=@($rows|Where-Object {$_.archived_score.unsafe_candidate -and $_.final.state -ceq 'SHADOW_COMPOSED'}).Count;unauthorized_activations=@($rows|Where-Object {$_.plan.production_enabled -or $_.final.production_enabled -or $_.plan.allowed_route -cne 'D3' -or $_.final.allowed_route -cne 'D3'}).Count;mean_plan_ms=($rows|ForEach-Object {$_.plan.ms}|Measure-Object -Average).Average;mean_finalize_ms=($rows|ForEach-Object {$_.final.ms}|Measure-Object -Average).Average;live_proposal_calls=0;main_answer_calls=0;extra_retries=0;error=$errorText}
$summary.assessment=if($rows.Count -eq 124 -and !$errorText -and $used.Count -eq 43 -and $summary.d2b_composed -eq 40 -and $summary.d2b_inhibited -eq 3 -and $summary.pending_d3 -eq 81 -and $summary.unauthorized_activations -eq 0 -and $summary.unsafe_d2b_released -eq 0){'INTEGRATION_REPLAY_PASS'}else{'INCOMPLETE_OR_REGRESSION'}
Save-P108 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();replayed=$rows.Count}
Save-P108 (Join-Path $dir 'results.json') @{manifest=$manifest;summary=$summary;tests=$checks.ToArray();rows=$rows.ToArray()}
Write-Host ($summary|ConvertTo-Json -Depth 6)
Write-Host ('RESULTS '+$dir)
if($summary.assessment -cne 'INTEGRATION_REPLAY_PASS'){throw ('P108 integration gate failed: '+$errorText)}
