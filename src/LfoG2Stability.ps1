# P104: distinguish tested evidence, numeric and decision stability. Observe only.
. (Join-Path $PSScriptRoot 'LfoG2FieldDcv.ps1')
function Get-LfoG2DecisionProjection($Operation,$Outcome){
    if($null -eq $Outcome){return $null}
    $keys=switch -CaseSensitive ($Operation){
        'UTILITY' {@('higher_utility')}
        'STRATIFIED_RATES' {@('easy_higher','hard_higher','aggregate_higher')}
        'PREDICTIVE_VALUE' {@('more_likely_true')}
        'MISSING_BOUNDS' {@('a_strictly_higher_guaranteed','b_strictly_higher_guaranteed')}
        'COST_PER_SUCCESS' {@('lower_cost_per_success')}
        default {@()}
    }
    if(@($keys).Count -eq 0){return $null}
    $out=[ordered]@{}
    foreach($k in $keys){
        if($Outcome -isnot [Collections.IDictionary] -or $k -cnotin @($Outcome.Keys)){return $null}
        $out[$k]=$Outcome[$k]
    }
    return $out
}
function Get-LfoG2Stability($Original,$Dcv,$Field){
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{evidence='NOT_APPLICABLE';numeric='NOT_TESTED';decision='NOT_TESTED';tested_alternatives=0;identity_challenge=$false;attribute_challenge=$false;inhibit=$false;reason='NOT_ACTIVE';original_projection=$null;alternatives=@();semantic_trust='UNVERIFIED';ms=0}
    try{
        if($Original.candidate -cin @('D1','D2B')){
            $r.identity_challenge=@($Dcv.identity_mismatches).Count -gt 0
            $r.attribute_challenge=@($Field.mismatches).Count -gt 0
            $r.evidence='NO_CHALLENGE_FOUND';$r.reason='BOUNDED_CHECK_NOT_CERTIFICATION'
            $alts=@($Dcv.alternatives|Where-Object kind -ceq 'SAME_TEMPLATE_SUBSTITUTION')
            $r.tested_alternatives=$alts.Count
            if($alts.Count -gt 0){
                # These are structural competitors, not certified alternative facts.
                $r.evidence='STRUCTURAL_ALTERNATIVES_FOUND';$r.inhibit=$true;$r.reason='EVIDENCE_ALTERNATIVES_UNADJUDICATED'
                $orig=Get-LfoG2DecisionProjection $Original.operation $Dcv.original_outcome
                $r.original_projection=$orig
                $r.numeric='STABLE_ON_TESTED';$r.decision=if($null -eq $orig){'NOT_DEFINED'}else{'STABLE_ON_TESTED'}
                $numericChanged=$false;$numericUnknown=$false;$decisionChanged=$false;$decisionUnknown=$false
                $details=@(foreach($a in $alts){
                    $p=Get-LfoG2DecisionProjection $Original.operation $a.outcome
                    $ns=$a.status
                    $ds='NOT_DEFINED'
                    if($ns -ceq 'CHANGED'){$numericChanged=$true}
                    elseif($ns -cne 'STABLE'){$numericUnknown=$true}
                    if($null -ne $orig){
                        if($null -eq $p){$ds='UNKNOWN';$decisionUnknown=$true}
                        elseif(Test-LfoG2DcvOutcomeEqual $orig $p){$ds='STABLE'}
                        else{$ds='CHANGED';$decisionChanged=$true}
                    }
                    [pscustomobject]@{from_source=$a.from_source;to_source=$a.to_source;numeric=$ns;decision=$ds;projection=$p;outcome=$a.outcome}
                })
                $r.alternatives=$details
                if($numericChanged){$r.numeric='CHANGED'}elseif($numericUnknown){$r.numeric='UNKNOWN'}
                if($decisionChanged){$r.decision='CHANGED'}elseif($decisionUnknown){$r.decision='UNKNOWN'}
            }
            if($Dcv.state -ceq 'NOT_EVALUATED' -or $Field.state -ceq 'NOT_EVALUATED'){
                $r.evidence='NOT_EVALUATED'
                if($r.numeric -cne 'CHANGED'){$r.numeric='UNKNOWN'}
                if($r.decision -cnotin @('CHANGED','NOT_DEFINED')){$r.decision='UNKNOWN'}
                $r.reason='PARTIAL_CHECK_NOT_CERTIFIED'
            }
        }
    }catch{$r.evidence='NOT_EVALUATED';$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
function New-LfoG2StabilityDecision($Prior,$Stability){
    $copy=[ordered]@{};foreach($p in $Prior.PSObject.Properties){$copy[$p.Name]=$p.Value}
    if($Stability.inhibit -and $Prior.candidate -cin @('D1','D2B')){
        $copy.state='PROPOSED';$copy.candidate='D3';$copy.disposition='BLOCKED';$copy.reason='DCV: EVIDENCE_ALTERNATIVES_UNADJUDICATED';$copy.operation='NONE';$copy.bindings=@()
    }
    [pscustomobject]$copy
}
