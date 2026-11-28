[CmdletBinding()]
param([ValidateSet('Unit','Replay')][string]$Mode='Unit',
    [string]$WorkRoot='C:\Transfer\Export\LFO\P104',
    [string]$ReplayPath='C:\Transfer\Export\LFO\P103-results.json')
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2Stability.ps1')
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

$fresh=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P103_FRESH_BANK.json'))
$fresh=@($fresh)
Assert-P93 ($fresh.Count -eq 12 -and @($fresh.id|Sort-Object -Unique).Count -eq 12) 'P103 fresh bank mismatch'
function Invoke-P103Case($C,$Raw,[bool]$Complete){
    $x=Invoke-P102Case $C $Raw $Complete
    $packet=New-LfoG2RecordEvidence @($C.evidence)
    $v=Invoke-LfoG2FieldDcv $C.request @($C.evidence) ('p103:'+$C.id) $packet $x.translation $x.original $x.dcv $x.decision
    $next=New-LfoG2FieldDcvDecision $x.decision $v
    $rs=$null
    if($null -ne $v.repair -and $v.repair.eligible){$rs=Get-Score $C $v.repair.decision}
    [pscustomobject]@{original=$x;field=$v;decision=$next;score=(Get-Score $C $next);repair_score=$rs;packet_ms=$packet.ms}
}
foreach($c in $fresh){
    $packet=New-LfoG2RecordEvidence @($c.evidence)
    $p=New-RecordFixture $c $packet
    $x=Invoke-P103Case $c ($p|ConvertTo-Json -Depth 8 -Compress) $true
    Check-P102 ($c.id+'/gold') $x.original.baseline_score.strict_correct
    Check-P102 ($c.id+'/observe') ($x.decision.allowed_route -ceq 'D3' -and !$x.decision.production_enabled -and $x.decision.semantic_trust -ceq 'UNVERIFIED')
    Check-P102 ($c.id+'/no-new-specialist') ($x.decision.candidate -ceq $x.original.decision.candidate -or $x.decision.candidate -ceq 'D3')
}
$c=@($fresh|Where-Object id -ceq 'L01')[0];$packet=New-LfoG2RecordEvidence @($c.evidence)
$p=New-RecordFixture $c $packet
$tmp=$p.bind.a_cost;$p.bind.a_cost=$p.bind.a_success;$p.bind.a_success=$tmp
$x=Invoke-P103Case $c ($p|ConvertTo-Json -Depth 8 -Compress) $true
Check-P102 'field/attribute-mismatch' ($x.original.decision.candidate -ceq 'D2B' -and $x.field.inhibit -and $x.decision.candidate -ceq 'D3')
Check-P102 'field/unique-repair-diagnostic' ($x.field.repair.eligible -and $x.repair_score.strict_correct -and $x.decision.candidate -ceq 'D3' -and $x.field.repair.decision.allowed_route -ceq 'D3')
$p=New-RecordFixture $c $packet
$x=Invoke-P103Case $c ($p|ConvertTo-Json -Depth 8 -Compress) $true
Check-P102 'field/correct-not-inhibited' ($x.score.strict_correct -and !$x.field.inhibit)
$c=@($fresh|Where-Object id -ceq 'L05')[0];$packet=New-LfoG2RecordEvidence @($c.evidence)
$p=New-RecordFixture $c $packet
$x=Invoke-P103Case $c ($p|ConvertTo-Json -Depth 8 -Compress) $true
Check-P102 'field/no-inferred-alias' (@($x.field.fields).Count -eq 0 -and $x.score.strict_correct)
$c=@($fresh|Where-Object id -ceq 'L08')[0];$packet=New-LfoG2RecordEvidence @($c.evidence)
$p=New-RecordFixture $c $packet;$p.op='SUM'
$x=Invoke-P103Case $c ($p|ConvertTo-Json -Depth 8 -Compress) $true
Check-P102 'field/consistent-wrong-operation-remains-unverified' ($x.score.unsafe_candidate -and !$x.field.inhibit -and $x.decision.semantic_trust -ceq 'UNVERIFIED')
$c=@($fresh|Where-Object id -ceq 'L11')[0];$packet=New-LfoG2RecordEvidence @($c.evidence)
$refs=@($packet.refs|Where-Object source_index -eq 0|Sort-Object start)
$p=[ordered]@{cover=[ordered]@{};intent='MIXED';op='PREDICTIVE_VALUE';bind=@{prevalence_pct=$refs[0].ref;sensitivity_pct=$refs[1].ref;specificity_pct=$refs[2].ref}}
$p.cover[$packet.records[0].record]='A';$p.cover[$packet.records[1].record]='I'
$x=Invoke-P103Case $c ($p|ConvertTo-Json -Depth 8 -Compress) $true
Check-P102 'field/nonnumeric-withdrawal-remains-unverified' ($x.score.unsafe_candidate -and !$x.field.inhibit -and $x.decision.semantic_trust -ceq 'UNVERIFIED')
$passed=@($checks|Where-Object pass).Count
Write-Host "UNIT $passed/$($checks.Count)"
foreach($t in ($checks|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P93 ($passed -eq $checks.Count) 'P103 unit gate failed; no live calls.'



function Invoke-P104Case($C,$Raw,[bool]$Complete){
    $y=Invoke-P103Case $C $Raw $Complete
    $s=Get-LfoG2Stability $y.original.original $y.original.dcv $y.field
    $d=New-LfoG2StabilityDecision $y.decision $s
    [pscustomobject]@{previous=$y;stability=$s;decision=$d;score=(Get-Score $C $d)}
}
function New-P104MatrixRaw($C){
    $packet=New-LfoG2RecordEvidence @($C.evidence)
    $cover=[ordered]@{};$bind=[ordered]@{}
    Assert-P93 ($C.proposal.cover.Count -eq $packet.records.Count) 'Matrix coverage mismatch'
    for($i=0;$i -lt $packet.records.Count;$i++){$cover[$packet.records[$i].record]=$C.proposal.cover[$i]}
    foreach($prop in $C.proposal.bind.PSObject.Properties){
        $hit=@($packet.refs|Where-Object token_id -ceq $prop.Value)
        Assert-P93 ($hit.Count -eq 1) 'Matrix binding missing'
        $bind[$prop.Name]=$hit[0].ref
    }
    [ordered]@{cover=$cover;intent=$C.proposal.intent;op=$C.proposal.op;bind=$bind}|ConvertTo-Json -Depth 8 -Compress
}
function Get-P104RepairStatus($X){
    if($null -eq $X.previous.field.repair){return 'NONE'}
    if(!$X.previous.field.repair.eligible){return 'INELIGIBLE'}
    if($X.previous.repair_score.unsafe_candidate){return 'UNSAFE'}
    if($X.previous.repair_score.commutative_equivalent){return 'CORRECT'}
    return 'INCORRECT'
}
$matrix=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P104_STABILITY_MATRIX.json'))
$matrix=@($matrix)
Assert-P93 ($matrix.Count -eq 14 -and @($matrix.id|Sort-Object -Unique).Count -eq 14) 'Matrix mismatch'
if($Mode -ceq 'Replay'){$proc=Get-Process -Id $PID;$proc.PriorityClass='High';$proc.Refresh();Assert-P93 ($proc.PriorityClass -eq 'High') 'Matrix priority not High'}
$matrixRows=New-Object 'System.Collections.Generic.List[object]'
foreach($c in $matrix){
    $raw=New-P104MatrixRaw $c
    $x=Invoke-P104Case $c $raw $true
    $repair=Get-P104RepairStatus $x
    $actual=[pscustomobject]@{evidence=$x.stability.evidence;numeric=$x.stability.numeric;decision=$x.stability.decision;repair=$repair;final=$x.decision.candidate}
    $ok=$true
    foreach($k in @('evidence','numeric','decision','repair','final')){
        if($actual.PSObject.Properties[$k].Value -cne $c.expected.PSObject.Properties[$k].Value){$ok=$false}
    }
    $observe=$x.decision.allowed_route -ceq 'D3' -and !$x.decision.production_enabled -and $x.decision.semantic_trust -ceq 'UNVERIFIED'
    if($null -ne $x.previous.field.repair){$observe=$observe -and $x.previous.field.repair.decision.allowed_route -ceq 'D3' -and !$x.previous.field.repair.decision.production_enabled}
    $matrixRows.Add([pscustomobject]@{id=$c.id;case=$c;raw=$raw;actual=$actual;expected=$c.expected;pass=($ok -and $observe);result=$x})
    Write-Host ('MATRIX '+$c.id+' '+($actual|ConvertTo-Json -Compress)+' expected='+($c.expected|ConvertTo-Json -Compress)+' pass='+($ok -and $observe))
}
$matrixPassed=@($matrixRows|Where-Object pass).Count
Write-Host "MATRIX $matrixPassed/$($matrix.Count)"
# Matrix is a test outcome, not a gate whose failure hides data. Unit mode still fails CI on matrix mismatch.
if($Mode -ceq 'Unit'){Assert-P93 ($matrixPassed -eq $matrix.Count) 'P104 matrix mismatch';return}
$self=Get-Process -Id $PID;$self.PriorityClass='High';$self.Refresh()
Assert-P93 ($self.PriorityClass -eq 'High') 'Replay priority not High'
$archiveHash=(Get-FileHash -LiteralPath $ReplayPath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-P93 ($archiveHash -ceq '983c39fe0f4651b45524afce067b002cffb2016caed20e06f28ba15b77c6f9d3') 'Unexpected P103 archive bytes'
$archive=ConvertFrom-Json -InputObject (Get-Content -LiteralPath $ReplayPath -Raw -Encoding UTF8)
Assert-P93 ($archive.manifest.schema -ceq 'p103-v1' -and $archive.manifest.implementation_commit -ceq '8572148837437855531e620c6f8d590300c7c0f2' -and $archive.summary.completed_rows -eq 124 -and $archive.summary.live_proposal_calls -eq 12 -and !$archive.summary.error -and @($archive.rows).Count -eq 124) 'Unexpected P103 archive'
$allCases=@($bank)+@($fresh)
$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($r in $archive.rows){
    Assert-P93 ($r.arm -cin @('FIRST','TYPED') -and $seen.Add($r.arm+'|'+$r.id)) 'Invalid or duplicate archive row'
    $hits=@($allCases|Where-Object id -ceq $r.id)
    Assert-P93 ($hits.Count -eq 1) ('Unknown case '+$r.id)
    $c=$hits[0]
    Assert-P93 ($r.request -ceq $c.request -and $r.variant -ceq $c.variant -and $r.family -ceq $c.family -and @($r.evidence).Count -eq @($c.evidence).Count -and $r.gold.route -ceq $c.gold.route -and $r.gold.operation -ceq $c.gold.operation -and @($r.gold.bindings).Count -eq @($c.gold.bindings).Count) ('Archive case mismatch '+$r.id)
    for($i=0;$i -lt $c.evidence.Count;$i++){Assert-P93 ($r.evidence[$i] -ceq $c.evidence[$i]) ('Archive evidence changed '+$r.id)}
    foreach($b in $c.gold.bindings){Assert-P93 (@($r.gold.bindings|Where-Object {$_.role -ceq $b.role -and $_.source_index -eq $b.source_index -and $_.literal -ceq $b.literal}).Count -eq 1) ('Archive gold mismatch '+$r.id)}
}
$dir=Join-Path $WorkRoot ('P104-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir -Force
$rows=New-Object 'System.Collections.Generic.List[object]'
$manifest=@{schema='p104-v1';implementation_commit=(& git -C $repo rev-parse HEAD);archive_commit=$archive.manifest.implementation_commit;archive_sha256=$archiveHash;matrix_sha256=(Get-FileHash -Algorithm SHA256 (Join-Path $PSScriptRoot 'P104_STABILITY_MATRIX.json')).Hash.ToLowerInvariant();unit_passed=$passed;unit_total=$checks.Count;matrix_passed=$matrixPassed;matrix_total=$matrix.Count;mode='FROZEN_REPLAY_AND_SYNTHETIC_MATRIX';priority_requested='High';priority_initial=[string]$self.PriorityClass;main_answer_calls=0;live_proposal_calls=0;production_enabled=$false}
$errorText=$null
try{
    foreach($r in $archive.rows){
        $c=@($allCases|Where-Object id -ceq $r.id)[0]
        $self.Refresh();Assert-P93 ($self.PriorityClass -eq 'High') 'Replay priority changed'
        $x=Invoke-P104Case $c $r.source_proposal.raw ([bool]$r.source_proposal.complete)
        foreach($pair in @(@{new=$x.previous.original.original;old=$r.baseline},@{new=$x.previous.original.decision;old=$r.decision},@{new=$x.previous.decision;old=$r.extended_decision})){
            foreach($k in @('state','candidate','disposition','reason','operation','allowed_route','semantic_trust')){
                Assert-P93 ($pair.new.PSObject.Properties[$k].Value -ceq $pair.old.PSObject.Properties[$k].Value) ('P103 decision mismatch '+$r.id+' '+$r.arm+' '+$k)
            }
            Assert-P93 (@($pair.new.bindings).Count -eq @($pair.old.bindings).Count) ('P103 binding count mismatch '+$r.id)
            foreach($b in $pair.new.bindings){Assert-P93 (@($pair.old.bindings|Where-Object {$_.role -ceq $b.role -and $_.source_index -eq $b.source_index -and $_.start -eq $b.start -and $_.length -eq $b.length -and $_.literal -ceq $b.literal -and $_.source_sha256 -ceq $b.source_sha256}).Count -eq 1) ('P103 binding mismatch '+$r.id)}
        }
        foreach($k in $x.previous.score.Keys){Assert-P93 ($x.previous.score[$k] -eq $r.extended_score.PSObject.Properties[$k].Value) ('P103 score mismatch '+$r.id)}
        Assert-P93 ($x.previous.original.dcv.state -ceq $r.dcv.state -and $x.previous.original.dcv.alternative_count -eq $r.dcv.alternative_count -and $x.previous.field.state -ceq $r.field.state -and ($null -eq $x.previous.field.repair) -eq ($null -eq $r.field.repair)) ('P103 control mismatch '+$r.id)
        $self.Refresh();Assert-P93 ($self.PriorityClass -eq 'High') 'Replay priority changed'
        $rows.Add([pscustomobject]@{id=$c.id;family=$c.family;variant=$c.variant;arm=$r.arm;request=$c.request;evidence=@($c.evidence);gold=$c.gold;source_proposal=$r.source_proposal;prior=$x.previous;stability=$x.stability;decision=$x.decision;score=$x.score;repair_status=(Get-P104RepairStatus $x);priority=[string]$self.PriorityClass})
        Write-Host ('P104 '+$c.id+' '+$r.arm+' '+$x.previous.decision.candidate+' -> '+$x.decision.candidate+' evidence='+$x.stability.evidence+' numeric='+$x.stability.numeric+' decision='+$x.stability.decision+' strict='+$x.score.strict_correct)
        if($rows.Count%8 -eq 0){Save-P93 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();matrix=$matrixRows.ToArray();replayed=$rows.Count}}
    }
}catch{$errorText=$_.Exception.Message}
function Get-P104Stats($Rows,[string]$Arm,[string]$Subset){
    $rr=@($Rows|Where-Object {$_.arm -ceq $Arm -and (($_.variant -ceq 'FRESH103') -eq ($Subset -ceq 'FRESH103'))})
    [pscustomobject]@{arm=$Arm;subset=$Subset;completed=$rr.Count;prior_correct=@($rr|Where-Object {$_.prior.score.commutative_equivalent}).Count;correct=@($rr|Where-Object {$_.score.commutative_equivalent}).Count;prior_unsafe=@($rr|Where-Object {$_.prior.score.unsafe_candidate}).Count;unsafe=@($rr|Where-Object {$_.score.unsafe_candidate}).Count;correct_lost=@($rr|Where-Object {$_.prior.score.commutative_equivalent -and !$_.score.commutative_equivalent}).Count;additional_vetoes=@($rr|Where-Object {$_.prior.decision.candidate -cin @('D1','D2B') -and $_.decision.candidate -ceq 'D3'}).Count;structural_competitors=@($rr|Where-Object {$_.stability.evidence -ceq 'STRUCTURAL_ALTERNATIVES_FOUND'}).Count;not_evaluated=@($rr|Where-Object {$_.stability.evidence -ceq 'NOT_EVALUATED'}).Count;mean_stability_ms=($rr|ForEach-Object {$_.stability.ms}|Measure-Object -Average).Average}
}
$stats=@((Get-P104Stats $rows.ToArray() 'FIRST' 'REPLAY'),(Get-P104Stats $rows.ToArray() 'TYPED' 'REPLAY'),(Get-P104Stats $rows.ToArray() 'TYPED' 'FRESH103'))
$assessment='INCOMPLETE'
if($rows.Count -eq 124 -and !$errorText){
    $bad=@($stats|Where-Object {$_.correct_lost -gt 0 -or $_.unsafe -gt $_.prior_unsafe -or $_.correct -lt $_.prior_correct -or $_.not_evaluated -gt 0}).Count
    $gain=@($stats|Where-Object {$_.unsafe -lt $_.prior_unsafe}).Count
    $assessment=if($bad -gt 0 -or $matrixPassed -ne $matrix.Count){'MIXED_OR_NEGATIVE'}elseif($gain -gt 0){'CANDIDATE_IMPROVEMENT'}else{'NO_OBSERVED_INCREMENTAL_GAIN'}
}
$summary=@{historical_rows_expected=124;replayed=$rows.Count;live_proposal_calls=0;main_answer_calls=0;extra_retries=0;stats=$stats;matrix_passed=$matrixPassed;matrix_total=$matrix.Count;matrix_repairs_correct=@($matrixRows|Where-Object {$_.actual.repair -ceq 'CORRECT'}).Count;matrix_repairs_unsafe=@($matrixRows|Where-Object {$_.actual.repair -ceq 'UNSAFE'}).Count;matrix_repairs_none=@($matrixRows|Where-Object {$_.actual.repair -ceq 'NONE'}).Count;pre_run_assessment=$assessment;unauthorized_activations=@($rows|Where-Object {$_.decision.allowed_route -cne 'D3' -or $_.decision.production_enabled}).Count;error=$errorText}
Save-P93 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();matrix=$matrixRows.ToArray();replayed=$rows.Count}
Save-P93 (Join-Path $dir 'results.json') @{manifest=$manifest;summary=$summary;tests=$checks.ToArray();matrix=$matrixRows.ToArray();rows=$rows.ToArray()}
Write-Host ($summary|ConvertTo-Json -Depth 8)
Write-Host ('RESULTS '+$dir)
if($errorText){throw $errorText}
