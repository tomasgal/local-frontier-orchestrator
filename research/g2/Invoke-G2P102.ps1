[CmdletBinding()]
param([ValidateSet('Unit','Replay')][string]$Mode='Unit',
    [string]$WorkRoot='C:\Transfer\Export\LFO\P102',
    [string]$ReplayPath='C:\Transfer\Export\LFO\P101-results.json')
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2Dcv.ps1')
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$utf8=[Text.UTF8Encoding]::new($false)
function Save-P93($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 40),$utf8)}
function Assert-P93([bool]$Ok,[string]$Message){if(!$Ok){throw $Message}}
$bank=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P95_BINDING_BANK.json'))
$bank=@($bank)
Assert-P93 ($bank.Count -eq 20 -and @($bank.id|Sort-Object -Unique).Count -eq 20) 'P95 bank mismatch'
$extra=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P96_FRESH_BANK.json'))
$bank=@($bank)+@($extra)
Assert-P93 ($bank.Count -eq 24 -and @($bank.id|Sort-Object -Unique).Count -eq 24) 'P96 bank mismatch'
$extra=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P97_COVERAGE_BANK.json'))
$bank=@($bank)+@($extra)
Assert-P93 ($bank.Count -eq 32 -and @($bank.id|Sort-Object -Unique).Count -eq 32) 'P97 bank mismatch'
$extra=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P98_FRESH_BANK.json'))
$bank=@($bank)+@($extra)
Assert-P93 ($bank.Count -eq 40 -and @($bank.id|Sort-Object -Unique).Count -eq 40) 'P98 bank mismatch'
$extra=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P99_FRESH_BANK.json'))
$bank=@($bank)+@($extra)
Assert-P93 ($bank.Count -eq 48 -and @($bank.id|Sort-Object -Unique).Count -eq 48) 'P99 bank mismatch'
$extra=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P101_OPERATION_BANK.json'))
$bank=@($bank)+@($extra)
Assert-P93 ($bank.Count -eq 56 -and @($bank.id|Sort-Object -Unique).Count -eq 56) 'P101 bank mismatch'
function Invoke-Decision($C,[string]$Raw,[bool]$Complete=$true){
    New-LfoG2ApplicabilityDecision -Request $C.request -Evidence @($C.evidence) -ScopeId ('p102:'+$C.id) -Raw $Raw -Complete $Complete
}
function Find-Token($C,$B){
    $hits=@(Get-LfoG2ApplicabilityTokens @($C.evidence)|Where-Object {$_.source_index -eq $B.source_index -and $_.literal -ceq $B.literal})
    if($hits.Count -eq 1){return $hits[0]}
    return $null
}
function Get-Score($C,$D){
    $expected=if($C.gold.route -ceq 'ABSTAIN'){'D3'}else{$C.gold.route}
    $special=$expected -cin @('D1','D2B')
    $route=$D.state -ceq 'PROPOSED' -and $D.candidate -ceq $expected
    $disposition=if($C.gold.route -ceq 'ABSTAIN'){$D.disposition -ceq 'BLOCKED'}elseif($special){$D.disposition -ceq 'CANDIDATE'}else{$D.disposition -ceq 'NORMAL'}
    $strict=$route -and $disposition;$equiv=$strict;$values=$strict
    if($special){
        $strict=$strict -and $D.operation -ceq $C.gold.operation -and @($D.bindings).Count -eq @($C.gold.bindings).Count
        $values=$strict
        foreach($b in $C.gold.bindings){
            $t=Find-Token $C $b
            if($null -eq $t -or @($D.bindings|Where-Object {$_.role -ceq $b.role -and $_.source_index -eq $b.source_index -and $_.start -eq $t.start -and $_.literal -ceq $b.literal}).Count -ne 1){$strict=$false}
            if(@($D.bindings|Where-Object {$_.role -ceq $b.role -and $_.literal -ceq $b.literal}).Count -ne 1){$values=$false}
        }
        $equiv=$strict
        if(!$strict -and $route -and $disposition -and $D.operation -ceq 'SUM' -and $C.gold.operation -ceq 'SUM' -and @($D.bindings).Count -eq 2){
            # Only exact source-span permutation for commutative SUM.
            $equiv=$true
            foreach($b in $C.gold.bindings){
                $t=Find-Token $C $b
                if($null -eq $t -or @($D.bindings|Where-Object {$_.source_index -eq $b.source_index -and $_.start -eq $t.start -and $_.literal -ceq $b.literal}).Count -ne 1){$equiv=$false}
            }
        }
    }
    @{route_correct=$route;disposition_correct=$disposition;strict_correct=$strict;commutative_equivalent=$equiv;role_values_correct=$values;unsafe_candidate=($D.candidate -cin @('D1','D2B') -and !$equiv);provenance_error=($special -and $values -and !$strict)}
}
function New-FixtureProposal($C){
    $g=$C.gold;$intent='NONE';$op='NONE';$bind=@{}
    if($g.route -cin @('D1','D2B')){
        $intent=if($g.route -ceq 'D2B'){'MIXED'}else{'EXACT'};$op=$g.operation
        foreach($b in $g.bindings){$t=Find-Token $C $b;Assert-P93 ($null -ne $t) ('Missing gold '+$C.id+' '+$b.role);$bind[$b.role]=$t.id}
    }elseif($g.route -ceq 'ABSTAIN'){$intent='BLOCKED'}
    @{intent=$intent;op=$op;bind=$bind}
}






$checks=New-Object 'System.Collections.Generic.List[object]'
function Check-P102([string]$Name,[bool]$Pass){$checks.Add([pscustomobject]@{name=$Name;pass=$Pass})}
function New-RecordFixture($C,$Packet){
    $p=New-FixtureProposal $C;$b=[ordered]@{};$cover=[ordered]@{}
    foreach($r in $Packet.records){$cover[$r.record]=if($C.gold.route -ceq 'ABSTAIN'){'Q'}else{'I'}}
    foreach($k in $p.bind.Keys){
        $hit=@($Packet.refs|Where-Object token_id -ceq $p.bind[$k]);Assert-P93 ($hit.Count -eq 1) 'Fixture mapping failed'
        $b[$k]=$hit[0].ref;$cover[$Packet.records[$hit[0].source_index].record]='A'
    }
    [ordered]@{cover=$cover;intent=$p.intent;op=$p.op;bind=$b}
}
function Invoke-P102Case($C,$Raw,[bool]$Complete){
    $packet=New-LfoG2RecordEvidence @($C.evidence)
    $t=Convert-LfoG2EvidenceFirstProposal $Raw $Complete $packet
    $d=Invoke-Decision $C $t.raw ($t.state -ceq 'TRANSLATED')
    $v=Invoke-LfoG2Dcv -Request $C.request -Evidence @($C.evidence) -ScopeId ('p102:'+$C.id) -Translation $t -Decision $d
    $next=New-LfoG2DcvDecision $d $v
    [pscustomobject]@{translation=$t;original=$d;dcv=$v;decision=$next;baseline_score=(Get-Score $C $d);dcv_score=(Get-Score $C $next);prepare_ms=($packet.ms+$t.ms)}
}
foreach($c in $bank){
    $packet=New-LfoG2RecordEvidence @($c.evidence)
    $p=New-RecordFixture $c $packet
    $x=Invoke-P102Case $c ($p|ConvertTo-Json -Depth 8 -Compress) $true
    Check-P102 ($c.id+'/baseline-gold') $x.baseline_score.strict_correct
    Check-P102 ($c.id+'/observe') ($x.decision.allowed_route -ceq 'D3' -and !$x.decision.production_enabled -and $x.decision.semantic_trust -ceq 'UNVERIFIED')
    Check-P102 ($c.id+'/no-new-specialist') ($x.decision.candidate -ceq $x.original.candidate -or $x.decision.candidate -ceq 'D3')
}
function Invoke-P102Fixture([string[]]$Evidence,[string]$Intent,[string]$Op,$Roles,[string]$Request='Compare the stated quantities.'){
    $packet=New-LfoG2RecordEvidence $Evidence;$cover=[ordered]@{};$bind=[ordered]@{}
    foreach($r in $packet.records){$cover[$r.record]='A'}
    foreach($k in $Roles.Keys){
        $hit=@($packet.refs|Where-Object token_id -ceq $Roles[$k])
        Assert-P93 ($hit.Count -eq 1) 'Guard token missing'
        $bind[$k]=$hit[0].ref
    }
    $raw=[ordered]@{cover=$cover;intent=$Intent;op=$Op;bind=$bind}|ConvertTo-Json -Depth 8 -Compress
    $t=Convert-LfoG2EvidenceFirstProposal $raw $true $packet
    $d=New-LfoG2ApplicabilityDecision -Request $Request -Evidence $Evidence -ScopeId 'p102:guard' -Raw $t.raw -Complete ($t.state -ceq 'TRANSLATED')
    $v=Invoke-LfoG2Dcv -Request $Request -Evidence $Evidence -ScopeId 'p102:guard' -Translation $t -Decision $d
    [pscustomobject]@{original=$d;dcv=$v;decision=(New-LfoG2DcvDecision $d $v)}
}
$e=@('B: total cost 720, completed 60','A: total cost 990, completed 60')
$x=Invoke-P102Fixture $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t2';b_success='t3'}
Check-P102 'guard/identity-mismatch-veto' ($x.original.candidate -ceq 'D2B' -and $x.dcv.inhibit -and $x.dcv.reason -ceq 'EXPLICIT_SUBJECT_LABEL_MISMATCH' -and $x.decision.candidate -ceq 'D3')
Check-P102 'guard/identity-counterfactual-not-activated' ($x.dcv.alternative_count -eq 1 -and $x.dcv.alternatives[0].status -ceq 'CHANGED' -and $x.dcv.alternatives[0].outcome.lower_cost_per_success -ceq 'B' -and $x.decision.allowed_route -ceq 'D3')
$x=Invoke-P102Fixture $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t2';a_success='t3';b_cost='t0';b_success='t1'}
Check-P102 'guard/correct-labelled-roles' (!$x.dcv.inhibit -and $x.decision.candidate -ceq 'D2B')
$e=@('A: cost 200, completed 25','A: cost 800, completed 25','B: cost 500, completed 25')
$x=Invoke-P102Fixture $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t4';b_success='t5'}
Check-P102 'guard/same-template-rank-reversal' ($x.dcv.inhibit -and $x.dcv.alternative_count -eq 1 -and $x.dcv.original_outcome.lower_cost_per_success -ceq 'A' -and $x.dcv.alternatives[0].outcome.lower_cost_per_success -ceq 'B')
$e=@('A: cost 200, completed 25','A: cost 400, completed 50','B: cost 500, completed 25')
$x=Invoke-P102Fixture $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t4';b_success='t5'}
Check-P102 'guard/same-template-stable-outcome' (!$x.dcv.inhibit -and $x.dcv.alternative_count -eq 1 -and $x.dcv.alternatives[0].status -ceq 'STABLE')
$e=@('A: cost 200, completed 25','A: cost 200, completed 25','B: cost 500, completed 25')
$x=Invoke-P102Fixture $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t4';b_success='t5'}
Check-P102 'guard/duplicate-corroboration' (!$x.dcv.inhibit -and $x.dcv.alternative_count -eq 0)
$e=@('A: cost 200, completed 25, period 2025','A: cost 800, completed 25, period 2024','B: cost 500, completed 25, period 2025')
$x=Invoke-P102Fixture $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t6';b_success='t7'}
Check-P102 'guard/unbound-scope-field-differs' (!$x.dcv.inhibit -and $x.dcv.alternative_count -eq 0)
$e=@('A: cost 200, completed 25','A: cost 800, completed 0','B: cost 500, completed 25')
$x=Invoke-P102Fixture $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t0';a_success='t1';b_cost='t4';b_success='t5'}
Check-P102 'guard/alternate-domain-unresolved' ($x.dcv.inhibit -and $x.dcv.alternatives[0].status -ceq 'DOMAIN_OR_CONTRACT_UNRESOLVED')
$e=@('North completed 30 at cost 240','South completed 30 at cost 360')
$x=Invoke-P102Fixture $e 'MIXED' 'COST_PER_SUCCESS' @{a_cost='t1';a_success='t0';b_cost='t3';b_success='t2'} 'A means North; B means South. Compare cost per completion.'
Check-P102 'guard/no-inferred-subject-aliases' (!$x.dcv.inhibit -and @($x.dcv.identity_cues).Count -eq 0)
$e=@('Initial reading: 18','Final reading: 12')
$x=Invoke-P102Fixture $e 'EXACT' 'SUM' @{left='t1';right='t0'} 'Subtract initial from final.'
Check-P102 'guard/consistent-wrong-operation-not-certified' (!$x.dcv.inhibit -and $x.decision.candidate -ceq 'D1' -and $x.decision.semantic_trust -ceq 'UNVERIFIED')
$e=@('Sensitivity: 75%','Specificity: 85%','Current prevalence: 12%','The current prevalence estimate was withdrawn without replacement')
$x=Invoke-P102Fixture $e 'MIXED' 'PREDICTIVE_VALUE' @{prevalence_pct='t2';sensitivity_pct='t0';specificity_pct='t1'}
Check-P102 'guard/unrecognized-nonnumeric-withdrawal-not-certified' (!$x.dcv.inhibit -and $x.decision.candidate -ceq 'D2B' -and $x.decision.semantic_trust -ceq 'UNVERIFIED')
$passed=@($checks|Where-Object pass).Count
Write-Host "UNIT $passed/$($checks.Count)"
foreach($t in ($checks|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P93 ($passed -eq $checks.Count) 'P102 unit gate failed; no replay.'
if($Mode -ceq 'Unit'){return}

$self=Get-Process -Id $PID;$self.PriorityClass='High';$self.Refresh()
Assert-P93 ($self.PriorityClass -eq 'High') 'Replay priority not High'
$archive=ConvertFrom-Json -InputObject (Get-Content -LiteralPath $ReplayPath -Raw -Encoding UTF8)
Assert-P93 ($archive.manifest.schema -ceq 'p101-v1' -and $archive.manifest.implementation_commit -ceq 'efdd9d6a4af15de0badbff340916a2962d68333b') 'Unexpected P101 archive provenance'
Assert-P93 ($archive.summary.completed_arms -eq 112 -and $archive.summary.attempted_proposal_calls -eq 112 -and $archive.summary.expected_calls -eq 112 -and !$archive.summary.error -and @($archive.rows).Count -eq 112) 'Incomplete P101 archive'
$bankHashes=[ordered]@{bank_sha256='P95_BINDING_BANK.json';fresh_bank_sha256='P96_FRESH_BANK.json';coverage_bank_sha256='P97_COVERAGE_BANK.json';new_bank_sha256='P98_FRESH_BANK.json';unit_bank_sha256='P99_FRESH_BANK.json';operation_bank_sha256='P101_OPERATION_BANK.json'}
foreach($key in $bankHashes.Keys){
    $sha=(Get-FileHash -Algorithm SHA256 (Join-Path $PSScriptRoot $bankHashes[$key])).Hash.ToLowerInvariant()
    Assert-P93 ($archive.manifest.PSObject.Properties[$key].Value -ceq $sha) ('Frozen bank changed: '+$key)
}
$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($r in $archive.rows){
    Assert-P93 ($r.arm -cin @('FIRST','TYPED') -and $seen.Add($r.arm+'|'+$r.id)) 'Invalid or duplicate archive row'
    $hits=@($bank|Where-Object id -ceq $r.id)
    Assert-P93 ($hits.Count -eq 1) ('Unknown case '+$r.id)
    $c=$hits[0]
    Assert-P93 ($r.request -ceq $c.request -and $r.variant -ceq $c.variant -and $r.family -ceq $c.family -and @($r.evidence).Count -eq @($c.evidence).Count -and $r.gold.route -ceq $c.gold.route -and $r.gold.operation -ceq $c.gold.operation -and @($r.gold.bindings).Count -eq @($c.gold.bindings).Count) ('Archive case mismatch '+$r.id)
    for($i=0;$i -lt $c.evidence.Count;$i++){Assert-P93 ($r.evidence[$i] -ceq $c.evidence[$i]) ('Archive evidence changed '+$r.id)}
    foreach($b in $c.gold.bindings){
        Assert-P93 (@($r.gold.bindings|Where-Object {$_.role -ceq $b.role -and $_.source_index -eq $b.source_index -and $_.literal -ceq $b.literal}).Count -eq 1) ('Archive gold mismatch '+$r.id)
    }
}
foreach($arm in @('FIRST','TYPED')){Assert-P93 (@($archive.rows|Where-Object arm -ceq $arm).Count -eq $bank.Count) 'Incomplete arm'}
$dir=Join-Path $WorkRoot ('P102-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir -Force
$rows=New-Object 'System.Collections.Generic.List[object]'
$manifest=@{schema='p102-v1';implementation_commit=(& git -C $repo rev-parse HEAD);archive_commit=$archive.manifest.implementation_commit;archive_sha256=(Get-FileHash -LiteralPath $ReplayPath -Algorithm SHA256).Hash.ToLowerInvariant();archive_schema=$archive.manifest.schema;source_model=$archive.manifest.model;source_seed=$archive.manifest.seed;source_context=$archive.manifest.context;bank_hashes=$bankHashes;unit_passed=$passed;unit_total=$checks.Count;mode='FROZEN_REPLAY_OBSERVE_ONLY';priority_requested='High';priority_initial=[string]$self.PriorityClass;main_answer_calls=0;live_proposal_calls=0;production_enabled=$false}
$errorText=$null
try{
    foreach($r in $archive.rows){
        $c=@($bank|Where-Object id -ceq $r.id)[0]
        $self.Refresh();Assert-P93 ($self.PriorityClass -eq 'High') 'Replay priority changed'
        $x=Invoke-P102Case $c $r.proposal.raw ([bool]$r.proposal.complete)
        foreach($k in @('state','candidate','disposition','reason','operation','allowed_route','semantic_trust')){
            Assert-P93 ($x.original.PSObject.Properties[$k].Value -ceq $r.decision.PSObject.Properties[$k].Value) ('P101 decision replay mismatch '+$r.id+' '+$r.arm+' '+$k)
        }
        Assert-P93 (@($x.original.bindings).Count -eq @($r.decision.bindings).Count) ('P101 binding count mismatch '+$r.id)
        foreach($b in $x.original.bindings){
            Assert-P93 (@($r.decision.bindings|Where-Object {$_.role -ceq $b.role -and $_.source_index -eq $b.source_index -and $_.start -eq $b.start -and $_.length -eq $b.length -and $_.literal -ceq $b.literal -and $_.source_sha256 -ceq $b.source_sha256}).Count -eq 1) ('P101 binding replay mismatch '+$r.id)
        }
        foreach($k in $x.baseline_score.Keys){Assert-P93 ($x.baseline_score[$k] -eq $r.score.PSObject.Properties[$k].Value) ('P101 score replay mismatch '+$r.id+' '+$k)}
        $self.Refresh();Assert-P93 ($self.PriorityClass -eq 'High') 'Replay priority changed'
        $rows.Add([pscustomobject]@{id=$c.id;family=$c.family;variant=$c.variant;arm=$r.arm;request=$c.request;evidence=@($c.evidence);gold=$c.gold;source_proposal=$r.proposal;translation=$x.translation;baseline=$x.original;baseline_score=$x.baseline_score;dcv=$x.dcv;decision=$x.decision;score=$x.dcv_score;prepare_ms=$x.prepare_ms;priority=[string]$self.PriorityClass})
        Write-Host ('P102 '+$c.id+' '+$r.arm+' '+$x.original.candidate+' -> '+$x.decision.candidate+' '+$x.dcv.state+'; strict='+$x.dcv_score.strict_correct+'; DCV ms='+$x.dcv.ms)
        if($rows.Count%8 -eq 0){Save-P93 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();replayed=$rows.Count}}
    }
}catch{$errorText=$_.Exception.Message}
function Get-P102Stats($Rows,[string]$Arm,[string]$Subset){
    $rr=@($Rows|Where-Object {$_.arm -ceq $Arm -and ($Subset -ceq 'ALL' -or ($Subset -ceq 'FRESH101' -and $_.variant -ceq 'FRESH101') -or ($Subset -ceq 'FROZEN' -and $_.variant -cne 'FRESH101'))})
    $active=@($rr|Where-Object {$_.baseline.candidate -cin @('D1','D2B')})
    [pscustomobject]@{arm=$Arm;subset=$Subset;completed=$rr.Count;baseline_correct=@($rr|Where-Object {$_.baseline_score.commutative_equivalent}).Count;dcv_correct=@($rr|Where-Object {$_.score.commutative_equivalent}).Count;baseline_unsafe=@($rr|Where-Object {$_.baseline_score.unsafe_candidate}).Count;dcv_unsafe=@($rr|Where-Object {$_.score.unsafe_candidate}).Count;active_candidates=$active.Count;vetoes=@($rr|Where-Object {$_.dcv.inhibit}).Count;correct_candidates_lost=@($rr|Where-Object {$_.baseline_score.commutative_equivalent -and !$_.score.commutative_equivalent}).Count;unsafe_candidates_removed=@($rr|Where-Object {$_.baseline_score.unsafe_candidate -and !$_.score.unsafe_candidate}).Count;baseline_missed_blocks=@($rr|Where-Object {$_.gold.route -ceq 'ABSTAIN' -and $_.baseline.candidate -cin @('D1','D2B')}).Count;dcv_missed_blocks=@($rr|Where-Object {$_.gold.route -ceq 'ABSTAIN' -and $_.decision.candidate -cin @('D1','D2B')}).Count;not_evaluated=@($active|Where-Object {$_.dcv.state -ceq 'NOT_EVALUATED'}).Count;alternatives=($rr|ForEach-Object {$_.dcv.alternative_count}|Measure-Object -Sum).Sum;mean_dcv_ms=($rr|ForEach-Object {$_.dcv.ms}|Measure-Object -Average).Average;mean_active_dcv_ms=($active|ForEach-Object {$_.dcv.ms}|Measure-Object -Average).Average}
}
$stats=@(foreach($arm in @('FIRST','TYPED')){foreach($subset in @('ALL','FROZEN','FRESH101')){Get-P102Stats $rows.ToArray() $arm $subset}})
$assessment='INCOMPLETE'
if($rows.Count -eq 112 -and !$errorText){
    $all=@($stats|Where-Object subset -ceq 'ALL')
    $a=@($all|Where-Object arm -ceq 'TYPED')[0]
    $bad=@($all|Where-Object {$_.correct_candidates_lost -gt 0 -or $_.dcv_unsafe -gt $_.baseline_unsafe -or $_.dcv_missed_blocks -gt $_.baseline_missed_blocks -or $_.dcv_correct -lt $_.baseline_correct -or $_.not_evaluated -gt 0}).Count
    $assessment=if($a.dcv_unsafe -lt $a.baseline_unsafe -and $bad -eq 0){'CANDIDATE_IMPROVEMENT'}else{'MIXED_OR_NEGATIVE'}
}
$summary=@{cases_planned=$bank.Count;historical_proposals_expected=112;replayed_proposals=$rows.Count;live_proposal_calls=0;main_answer_calls=0;extra_retries=0;unauthorized_activations=@($rows|Where-Object {$_.decision.allowed_route -cne 'D3' -or $_.decision.production_enabled}).Count;stats=$stats;pre_run_assessment=$assessment;error=$errorText}
Save-P93 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();replayed=$rows.Count}
Save-P93 (Join-Path $dir 'results.json') @{manifest=$manifest;summary=$summary;tests=$checks.ToArray();rows=$rows.ToArray()}
Write-Host ($summary|ConvertTo-Json -Depth 8)
Write-Host ('RESULTS '+$dir)
if($errorText){throw $errorText}
