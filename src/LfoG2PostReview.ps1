# Research-only POST orchestrator. Local invariant truth is not claim/world truth.
. (Join-Path $PSScriptRoot 'LfoG2PostArithmetic.ps1')
. (Join-Path $PSScriptRoot 'LfoG2FormalOutput.ps1')
. (Join-Path $PSScriptRoot 'LfoG2FindingAggregation.ps1')
. (Join-Path $PSScriptRoot 'LfoG2RuntimeProvenance.ps1')
function Get-LfoG2PostHash([string]$Text){
    $h=[Security.Cryptography.SHA256]::Create()
    try{([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}finally{$h.Dispose()}
}
function New-LfoG2PostFinding([string]$Scope,[string]$Target,[string]$Invariant,[string]$Source,[string]$Producer,[string]$Version,[string]$State,[string]$Status){
    [pscustomobject][ordered]@{scope_id=$Scope;target_ref=$Target;invariant=$Invariant;source_ref=$Source;producer=$Producer;version=$Version;state=$State;status=$Status}
}
function Invoke-LfoG2PostReview {
    param([string]$Text,[string]$ScopeId,$FormalContract,$RuntimeBinding,$WitnessBinding,[switch]$TrustedEnvelope,[switch]$ProtectedScope)
    $hash=Get-LfoG2PostHash $Text
    $out=[ordered]@{contract='g2-post-review-v1';scope_id=$ScopeId;source_sha256=$hash;state='ABSTAIN';action='INHIBIT';reason='UNTRUSTED_ENVELOPE';findings=@();aggregation=$null;arithmetic=$null;formal=$null;runtime=$null;witness=$null;review_count=0;conflict_count=0;output_changed=$false}
    if(-not $TrustedEnvelope -or [string]::IsNullOrWhiteSpace($ScopeId)){return [pscustomobject]$out}
    if($ProtectedScope){$out.reason='PROTECTED_SCOPE';return [pscustomobject]$out}
    $list=New-Object 'System.Collections.Generic.List[object]'
    $source='sha256:'+$hash
    $ar=Get-LfoG2ArithmeticObservations $Text
    $out.arithmetic=$ar
    foreach($o in $ar.observations){
        $target='span:'+ $o.start + ':'+$o.length+':pair:'+$o.pair_index
        # The checked invariant is the displayed equality, not whether the speaker asserts it.
        $state='UNKNOWN';$status='PROVISIONAL'
        if($o.state -ceq 'CONTRADICTED'){$state='CONTRADICTED';$status='VERIFIED'}
        elseif($o.state -ceq 'EQUAL'){$state='SUPPORTED';$status='VERIFIED'}
        $list.Add((New-LfoG2PostFinding $ScopeId $target 'DISPLAYED_ARITHMETIC_EQUALITY' $source 'arithmetic' $ar.contract $state $status))
    }
    $f=Test-LfoG2FormalContract $Text $FormalContract -TrustedContract:($null -ne $FormalContract)
    $out.formal=$f
    foreach($o in $f.findings){
        $state='UNKNOWN';$status='PROVISIONAL'
        if($o.state -ceq 'VIOLATION'){$state='CONTRADICTED';$status='VERIFIED'}
        elseif($o.state -ceq 'PASS'){$state='SUPPORTED';$status='VERIFIED'}
        $list.Add((New-LfoG2PostFinding $ScopeId $o.source_ref ('FORMAL_'+$o.check) $source 'formal' $f.contract $state $status))
    }
    if($null -ne $RuntimeBinding){
        # Trusted caller must bind the current response, claim target and runtime envelope.
        if($RuntimeBinding.source_sha256 -cne $hash -or $RuntimeBinding.target_ref -isnot [string] -or [string]::IsNullOrWhiteSpace($RuntimeBinding.target_ref)){
            $out.runtime=[pscustomobject]@{state='UNKNOWN';reason='UNBOUND_RUNTIME_TARGET'}
        }else{
            $r=Resolve-LfoG2RuntimeProvenance $RuntimeBinding.runtime $RuntimeBinding.claim -TrustedRuntime:($RuntimeBinding.trusted_runtime -is [bool] -and $RuntimeBinding.trusted_runtime) -TrustedBinding:($RuntimeBinding.trusted_binding -is [bool] -and $RuntimeBinding.trusted_binding)
            $out.runtime=$r
            $state='UNKNOWN';$status='PROVISIONAL'
            switch -CaseSensitive ($r.state){
                'SUPPORTED_OPERATION'{$state='SUPPORTED';$status='VERIFIED'}
                'CONTRADICTED'{$state='CONTRADICTED';$status='VERIFIED'}
                'NOT_APPLICABLE'{$state='NOT_APPLICABLE';$status='VERIFIED'}
            }
            $list.Add((New-LfoG2PostFinding $ScopeId $RuntimeBinding.target_ref 'RUNTIME_OPERATION_SUCCESS' $source 'runtime' $r.contract $state $status))
        }
    }
    if($null -ne $WitnessBinding){
        # No natural-language extraction. Compare exactly bound right-hand value only.
        $out.witness=[pscustomobject]@{state='UNKNOWN';reason='UNBOUND_WITNESS_TARGET'}
        if($WitnessBinding.source_sha256 -ceq $hash -and $WitnessBinding.source_ref -is [string] -and -not [string]::IsNullOrWhiteSpace($WitnessBinding.source_ref) -and $WitnessBinding.start -is [int] -and $WitnessBinding.length -is [int] -and $WitnessBinding.expected_value -is [decimal]){
            $match=@($ar.observations|Where-Object {$_.start -eq $WitnessBinding.start -and $_.length -eq $WitnessBinding.length})
            if($match.Count -eq 1 -and $null -ne $match[0].right_value -and $match[0].state -cin @('EQUAL','CONTRADICTED')){
                $o=$match[0]
                $state=if($o.right_value -eq $WitnessBinding.expected_value){'SUPPORTED'}else{'CONTRADICTED'}
                $target='span:'+$o.start+':'+$o.length+':pair:'+$o.pair_index
                $out.witness=[pscustomobject]@{state=$state;reason='BOUND_RIGHT_VALUE_ONLY';expected=$WitnessBinding.expected_value;actual=$o.right_value}
                # Different invariant: a correct RHS cannot cancel a false equality.
                $list.Add((New-LfoG2PostFinding $ScopeId $target 'BOUND_WITNESS_RIGHT_VALUE' $WitnessBinding.source_ref 'witness' 'g2-post-witness-binding-v1' $state 'VERIFIED'))
            }
        }
    }
    $out.findings=$list.ToArray()
    $agg=Merge-LfoG2Findings $ScopeId $out.findings -TrustedEnvelope
    $out.aggregation=$agg
    if($agg.state -cne 'AGGREGATED'){$out.reason='AGGREGATION_ABSTAIN';return [pscustomobject]$out}
    $out.review_count=@($agg.groups|Where-Object {$_.eligibility -ceq 'REVIEW_FOR_INTERVENTION'}).Count
    $out.conflict_count=@($agg.groups|Where-Object {$_.state -ceq 'CONFLICT'}).Count
    $out.state='REVIEWED_SUBSET';$out.reason='NO_AUTOMATIC_PATCH'
    if($out.conflict_count -gt 0){$out.action='INHIBIT_CONFLICT'}
    elseif($out.review_count -gt 0){$out.action='REVIEW_CANDIDATE'}
    elseif($agg.groups.Count -eq 0){$out.state='ABSTAIN';$out.action='INHIBIT';$out.reason='NO_BOUND_FINDINGS'}
    else{$out.action='NO_INTERVENTION'}
    [pscustomobject]$out
}
