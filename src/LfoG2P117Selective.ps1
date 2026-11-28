# P117: selective abstention; preserve P115 grammar and historical replay semantics.
. (Join-Path $PSScriptRoot 'LfoG2P115Explore.ps1')
function Invoke-LfoG2P117Selective {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$Raw,[bool]$Complete,[switch]$ProtectedScope)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $x=Invoke-LfoG2P115Explore -Request $Request -Evidence $Evidence -ScopeId $ScopeId -Raw $Raw -Complete $Complete -ProtectedScope:$ProtectedScope
    $baselineMs=$sw.Elapsed.TotalMilliseconds
    $r=[ordered]@{baseline=$x;projection=$x.projection;policy='UNCHANGED';reason=$x.reason;baseline_ms=$baselineMs;ms=0;production_enabled=$false;semantic_trust='UNVERIFIED'}
    try{
        # No intervention on invalid/protected/non-D3 or non-provisional projections.
        if(!$ProtectedScope -and $x.prior.plan.route -ceq 'D3' -and !$x.prior.plan.production_enabled -and $x.state -cne 'INVALID' -and $x.projection.state -ceq 'READY' -and $x.projection.context.status -ceq 'PROVISIONAL'){
            $withdrawal=@($Evidence|Where-Object {$_ -match '(?i)\b(?:withdrawn|retracted|rescinded|superseded|revoked)\b'}).Count -gt 0
            # This is a conservative scope-wide veto, not a semantic adjudication.
            # Do not silently drop original evidence or change definitive routing.
            if($withdrawal -and $x.projection.context.kind -ceq 'UNRESOLVED_APPLICABILITY' -and $x.projection.scenario_count -gt 0){
                $h=New-LfoG2CompactD3Handoff $x.prior.plan $Request $Evidence $x.prior.core_raw
                if($h.state -cne 'READY' -or $h.context.kind -cne 'UNRESOLVED_APPLICABILITY'){throw 'NEUTRAL_CONTEXT_UNAVAILABLE'}
                $ctx=[ordered]@{}
                foreach($q in $h.context.PSObject.Properties){
                    if($q.Name -cnotin @('operation','scenario','scenarios','scenario_scope')){$ctx[$q.Name]=$q.Value}
                }
                $j=$ctx|ConvertTo-Json -Depth 20 -Compress
                $h.context=[pscustomobject]$ctx;$h.context_sha256=Get-LfoG2ConstructionHash $j;$h.scenario_count=0
                $r.projection=$h;$r.policy='SUPPRESS_WITHDRAWAL';$r.reason='WITHDRAWAL_CUE_IN_UNRESOLVED_SCENARIOS'
            }elseif($x.state -ceq 'ABSTAIN' -and $x.reason -ceq 'WITHDRAWAL_CUE'){
                $r.policy='SUPPRESS_WITHDRAWAL'
            }elseif(!$withdrawal -and $x.state -ceq 'ABSTAIN' -and $x.reason -ceq 'NO_UNIQUE_BOUNDED_ALTERNATIVE' -and $x.prior.scenario_state -ceq 'COMPUTED' -and @($x.prior.scenarios).Count -eq 1 -and $x.prior.projection.state -ceq 'READY' -and $x.prior.plan.decision.disposition -ceq 'BLOCKED'){
                # Preserve one independently revalidated computation; never assert
                # that its operand interpretation is accepted or all alternatives covered.
                $h=$x.prior.projection|ConvertTo-Json -Depth 25 -Compress|ConvertFrom-Json
                $h.context.scenario_scope='One illustrative conditional calculation only. It has no priority over other evidence; the remaining alternatives have not been computed here. Independently evaluate all materially relevant alternatives, check scope and do not infer completeness or acceptance.'
                if($h.context.operation -ceq 'PREDICTIVE_VALUE'){
                    foreach($s in $h.context.scenarios){$s.computed=Get-LfoG2P115PpvExact $s}
                }
                $j=$h.context|ConvertTo-Json -Depth 20 -Compress
                if($j.Length -le 4096){
                    $h.context_sha256=Get-LfoG2ConstructionHash $j
                    $r.projection=$h;$r.policy='RETAIN_PARTIAL';$r.reason='VALID_SINGLETON_UNRESOLVED_ALTERNATIVES'
                }
            }
        }
    }catch{
        $r.projection=$x.projection;$r.policy='POLICY_ERROR';$r.reason=$_.Exception.Message
    }finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
