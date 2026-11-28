# P112: compact, conditional PRE context. Never promotes a proposed operand to a fact.
. (Join-Path $PSScriptRoot 'LfoG2D3Handoff.ps1')
function Get-LfoG2ConditionalScenario {
    param([string[]]$Evidence,$Decision)
    if($Decision.candidate -cnotin @('D1','D2B') -or $Decision.semantic_trust -cne 'UNVERIFIED'){throw 'NO_BOUND_SCENARIO'}
    $bindings=@(foreach($b in $Decision.bindings){
        if($b.source_index -lt 0 -or $b.source_index -ge $Evidence.Count -or $b.start -lt 0 -or $b.length -lt 1 -or $b.start+$b.length -gt $Evidence[$b.source_index].Length -or $b.source_sha256 -cne (Get-LfoG2ConstructionHash $Evidence[$b.source_index]) -or $Evidence[$b.source_index].Substring($b.start,$b.length) -cne $b.literal){throw 'SCENARIO_SPAN_MISMATCH'}
        [ordered]@{role=$b.role;source=('e'+$b.source_index);value=$b.literal}
    })
    $computed=Get-LfoG2DcvOutcome $Evidence $Decision
    [ordered]@{bindings=$bindings;computed=$computed}
}
function New-LfoG2CompactD3Handoff {
    param($Plan,[string]$Request,[string[]]$Evidence,[string]$ProposalRaw)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $old=New-LfoG2D3Handoff $Plan $Request $Evidence $ProposalRaw
    $r=[ordered]@{state=$old.state;reason=$old.reason;context=$null;context_sha256=$null;semantic_trust='UNVERIFIED';production_enabled=$false;ms=0;scenario_count=0}
    try{
        if($old.state -cne 'READY'){$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds;return [pscustomobject]$r}
        # Derive diagnostics afresh from the bound original proposal: P108's seal does
        # not cover every internal DCV field. Do not rely on mutable cached alternatives.
        $p=New-LfoG2IntegratedPlan -Request $Request -Evidence $Evidence -ScopeId $Plan.scope_id -ProposalRaw $ProposalRaw -ProposalComplete $true
        if($p.route -cne 'D3' -or $p.candidate -cne $Plan.candidate -or $p.reason -cne $Plan.reason -or $p.protected_scope){throw 'PRE_RECONSTRUCTION_MISMATCH'}
        $verified=New-LfoG2D3Handoff $p $Request $Evidence $ProposalRaw
        if($verified.state -cne 'READY' -or $verified.context_sha256 -cne $old.context_sha256){throw 'PRE_CONTEXT_MISMATCH'}
        $ctx=[ordered]@{status='PROVISIONAL';kind=$verified.context.kind}
        if($ctx.kind -ceq 'CONDITIONAL_ARITHMETIC'){
            $ctx.operation=$p.decision.operation
            $ctx.scenario=Get-LfoG2ConditionalScenario $Evidence $p.decision
            $r.scenario_count=1
        }else{
            # Source hints only, not categorical evidence labels or a claim that a
            # record was superseded. Preserve every original record in the main input.
            $ctx.inspect=@($verified.context.flagged_records|ForEach-Object {$_.source}|Sort-Object -Unique)
            $ctx.competing_pairs=@(foreach($x in $verified.context.competing_records){
                [ordered]@{sources=@($x.source,$x.alternative)}
            })
            $ctx.identity_challenges=@(foreach($x in $verified.context.identity_challenges){
                [ordered]@{source=$x.source;role=$x.role;source_label=$x.observed_label}
            })
            $alts=@($p.dcv.alternatives|Where-Object kind -ceq 'SAME_TEMPLATE_SUBSTITUTION')
            # Only bounded single-record substitutions already evaluated by DCV.
            # Do not publish even conditional results from identity/field challenged,
            # incomplete, domain-invalid, or combinatorial alternative assignments.
            if($alts.Count -gt 0 -and $alts.Count -le 4 -and $p.original.candidate -cin @('D1','D2B') -and !$p.field.inhibit -and @($p.dcv.identity_mismatches).Count -eq 0 -and $p.dcv.state -cne 'NOT_EVALUATED' -and $p.field.state -cne 'NOT_EVALUATED' -and $p.stability.evidence -cne 'NOT_EVALUATED' -and @($alts|Where-Object {$_.status -cnotin @('STABLE','CHANGED') -or $_.decision.operation -cne $p.original.operation -or $null -eq $_.outcome}).Count -eq 0){
                $scenarios=New-Object 'System.Collections.Generic.List[object]'
                $s=Get-LfoG2ConditionalScenario $Evidence $p.original
                if(!(Test-LfoG2DcvOutcomeEqual $s.computed $p.dcv.original_outcome)){throw 'ORIGINAL_OUTCOME_MISMATCH'}
                $scenarios.Add($s)
                foreach($a in $alts){
                    $s=Get-LfoG2ConditionalScenario $Evidence $a.decision
                    if(!(Test-LfoG2DcvOutcomeEqual $s.computed $a.outcome)){throw 'ALTERNATIVE_OUTCOME_MISMATCH'}
                    $scenarios.Add($s)
                }
                $ctx.operation=$p.original.operation
                $ctx.scenarios=$scenarios.ToArray()
                $ctx.scenario_scope='Single-record substitutions only; not exhaustive or adjudicated.'
                $r.scenario_count=$scenarios.Count
            }
        }
        $json=$ctx|ConvertTo-Json -Depth 20 -Compress
        if($json.Length -gt 4096){$r.state='NONE';$r.reason='CONTEXT_LIMIT';$r.scenario_count=0}
        else{$r.context=[pscustomobject]$ctx;$r.context_sha256=Get-LfoG2ConstructionHash $json}
    }catch{$r.state='INVALID';$r.reason=$_.Exception.Message;$r.context=$null;$r.context_sha256=$null;$r.scenario_count=0}
    finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
