# P118: four-field external contract, existing deterministic validators reused internally.
. (Join-Path $PSScriptRoot 'LfoG2P117Selective.ps1')
function Convert-LfoG2P118Proposal {
    param([string]$Raw,[bool]$Complete,[switch]$ProtectedScope)
    if($ProtectedScope -or (!$Complete -and [string]::IsNullOrWhiteSpace($Raw))){return ''}
    if(!$Complete -or [string]::IsNullOrWhiteSpace($Raw) -or $Raw.Length -gt 8192){throw 'INCOMPLETE_COMPACT'}
    $q=(Convert-LfoG2ReviewJson $Raw @('cover','intent','op','bind')).value
    if($q.intent -isnot [string] -or $q.intent -cnotin @('NONE','EXACT','MIXED','BLOCKED') -or $q.op -isnot [string] -or $q.bind -isnot [pscustomobject]){throw 'INVALID_CORE_TYPES'}
    if($q.intent -ceq 'NONE' -and ($q.op -cne 'NONE' -or @($q.bind.PSObject.Properties).Count -ne 0)){throw 'NONEMPTY_NONE'}
    # Internal compatibility envelope; no delta is requested from or accepted from a model.
    [ordered]@{cover=$q.cover;intent=$q.intent;op=$q.op;bind=$q.bind;delta=@{}}|ConvertTo-Json -Depth 10 -Compress
}
function Convert-LfoG2P118ExactProjection($Projection){
    if($Projection.state -cne 'READY' -or $Projection.context.operation -cne 'PREDICTIVE_VALUE'){return $Projection}
    $h=$Projection|ConvertTo-Json -Depth 25 -Compress|ConvertFrom-Json
    if($h.context.kind -ceq 'CONDITIONAL_ARITHMETIC'){$h.context.scenario.computed=Get-LfoG2P115PpvExact $h.context.scenario}
    else{foreach($s in @($h.context.scenarios)){$s.computed=Get-LfoG2P115PpvExact $s}}
    $j=$h.context|ConvertTo-Json -Depth 20 -Compress
    if($j.Length -gt 4096){throw 'EXACT_CONTEXT_LIMIT'}
    $h.context_sha256=Get-LfoG2ConstructionHash $j
    $h
}
function Invoke-LfoG2P118Consolidated {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$Raw,[bool]$Complete,[switch]$ProtectedScope)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $expanded='';$err=$null
    try{$expanded=Convert-LfoG2P118Proposal $Raw $Complete -ProtectedScope:$ProtectedScope}catch{$err=$_.Exception.Message}
    $x=Invoke-LfoG2P117Selective -Request $Request -Evidence $Evidence -ScopeId $ScopeId -Raw $expanded -Complete:(!$err -and $Complete) -ProtectedScope:$ProtectedScope
    $projection=$x.projection;$policy=$x.policy
    if($err){$policy='INVALID_CONTRACT'}
    else{
        try{$projection=Convert-LfoG2P118ExactProjection $projection}
        catch{$err=$_.Exception.Message;$policy='POLICY_ERROR';$projection=New-LfoG2CompactD3Handoff $x.baseline.prior.plan $Request $Evidence $x.baseline.prior.core_raw
            # A failed exact witness cannot be exposed via an older arithmetic projection.
            if($projection.state -ceq 'READY' -and $projection.scenario_count -gt 0){$projection.state='NONE';$projection.reason='EXACT_PROJECTION_FAILED';$projection.context=$null;$projection.context_sha256=$null;$projection.scenario_count=0}
        }
    }
    $sw.Stop()
    [pscustomobject]@{plan=$x.baseline.prior.plan;projection=$projection;prior_projection=$x.projection;policy=$policy;reason=if($err){$err}else{$x.reason};extension_state=$x.baseline.prior.state;scenario_state=$x.baseline.prior.scenario_state;exploration_state=$x.baseline.state;generated_delta=$x.baseline.generated_delta;adapter_raw=$expanded;ms=$sw.Elapsed.TotalMilliseconds;production_enabled=$false;semantic_trust='UNVERIFIED'}
}
