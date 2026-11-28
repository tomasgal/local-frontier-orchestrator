# P107: minimal result agreement, with P105 materiality gate and safe root-key normalization.
. (Join-Path $PSScriptRoot 'LfoG2DeferredReview.ps1')
function Get-LfoG2ClaimKeys([string]$Operation){
    switch -CaseSensitive ($Operation){
        'COST_PER_SUCCESS' {@('a_cost_per_success','b_cost_per_success','lower_cost_per_success')}
        'UTILITY' {@('a_utility','b_utility','higher_utility')}
        'PREDICTIVE_VALUE' {@('positive_predictive_value','more_likely_true')}
        'MISSING_BOUNDS' {@('a_lower','a_upper','b_lower','b_upper','a_strictly_higher_guaranteed','b_strictly_higher_guaranteed')}
        'STRATIFIED_RATES' {@('a_easy','b_easy','a_hard','b_hard','a_aggregate','b_aggregate','easy_higher','hard_higher','aggregate_higher')}
        default {throw 'UNSUPPORTED_CLAIM_OPERATION'}
    }
}
function New-LfoG2ClaimPacket($Base){
    $keys=@(Get-LfoG2ClaimKeys $Base.payload.candidate.operation)
    $payload=[ordered]@{}
    foreach($k in $Base.payload.Keys){$payload[$k]=$Base.payload[$k]}
    $payload.claim_keys=$keys
    [pscustomobject]@{payload=$payload;keys=$keys}
}
function Complete-LfoG2ClaimOutput {
    param($Base,[string]$Raw,[bool]$Complete,[ValidateSet('NORMALIZED','CLAIMS')][string]$Arm)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';reason='INVALID_REVIEW';release=$false;status=$null;source=$null;quote=$null;objection=$null;reference_valid=$false;data=$null;data_sha256=$null;interpretation=$null;output=$null;semantic_trust='UNVERIFIED';production_enabled=$false;allowed_route='D3';normalized_keys=$false;claim_conflict=$false;mismatches=@();claims=$null;ms=0}
    try{
        if(!(Test-LfoG2DeferredDraft $Raw $Complete)){throw 'INCOMPLETE_OR_INVALID_DRAFT'}
        $names=@('status','source','quote','reason','interpretation')
        if($Arm -ceq 'CLAIMS'){$names+=@('claims')}
        $a=Convert-LfoG2ReviewJson $Raw $names
        $r.normalized_keys=$a.normalized;$p=$a.value
        $core=[ordered]@{}
        foreach($k in @('status','source','quote','reason','interpretation')){$core[$k]=$p.PSObject.Properties[$k].Value}
        $d=Complete-LfoG2DeferredOutput $Base ($core|ConvertTo-Json -Depth 8 -Compress) $true 'DEFERRED'
        if($d.state -ceq 'INVALID'){throw $d.reason}
        foreach($k in @('state','reason','release','status','source','quote','objection','reference_valid','data','data_sha256','interpretation','output')){$r[$k]=$d.PSObject.Properties[$k].Value}
        if($Arm -ceq 'CLAIMS'){
            if($p.claims -isnot [pscustomobject]){throw 'INVALID_CLAIMS'}
            $r.claims=$p.claims
            if($p.status -cne 'ACCEPT'){
                if(@($p.claims.PSObject.Properties).Count -ne 0){throw 'OBJECTION_WITH_CLAIMS'}
            }else{
                $keys=@(Get-LfoG2ClaimKeys $Base.payload.candidate.operation)
                $props=@($p.claims.PSObject.Properties)
                if($props.Count -ne $keys.Count){throw 'INCOMPLETE_CLAIMS'}
                foreach($prop in $props){if($prop.Name -cnotin $keys){throw 'UNKNOWN_CLAIM_KEY'}}
                $m=@(foreach($k in $keys){
                    $expected=$Base.payload.candidate.computed[$k]
                    $actual=$p.claims.PSObject.Properties[$k].Value
                    if($expected -is [bool]){
                        if($actual -isnot [bool]){throw 'INVALID_CLAIM_TYPE'}
                        if($actual -ne $expected){$k}
                    }elseif($expected -is [string]){
                        if($actual -isnot [string] -or $actual -cnotin @('A','B','TIE')){throw 'INVALID_CLAIM_TYPE'}
                        if($actual -cne $expected){$k}
                    }else{
                        if($null -eq $actual -or $actual -is [bool] -or $actual -is [string] -or $actual -isnot [ValueType]){throw 'INVALID_CLAIM_TYPE'}
                        $v=[double]$actual;$e=[double]$expected
                        if([double]::IsNaN($v) -or [double]::IsInfinity($v)){throw 'INVALID_CLAIM_TYPE'}
                        # Fixed absolute tolerance for six-decimal rounding, not a significance threshold.
                        if([math]::Abs($v-$e) -gt 0.000001){$k}
                    }
                })
                $r.mismatches=$m
                if($m.Count -gt 0){
                    $r.claim_conflict=$true;$r.state='INHIBITED';$r.reason='DECLARED_RESULT_DISAGREEMENT';$r.release=$false
                    $r.data=$null;$r.data_sha256=$null;$r.output=$r.interpretation
                }
            }
        }
    }catch{
        $r.state='INVALID';$r.reason=$_.Exception.Message;$r.release=$false
        $r.data=$null;$r.data_sha256=$null;$r.interpretation=$null;$r.output=$null
    }finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
