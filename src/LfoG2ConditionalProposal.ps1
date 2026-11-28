# P113: separate definitive applicability from conditional computability.
. (Join-Path $PSScriptRoot 'LfoG2CompactD3Handoff.ps1')
. (Join-Path $PSScriptRoot 'LfoG2DeferredReview.ps1')

function Convert-LfoG2ConditionalProposal {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$Raw,[bool]$Complete,[switch]$ProtectedScope)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';reason='INVALID_EXTENDED_PROPOSAL';core_raw='';core_complete=$false;scenarios=@();scenario_state='NONE';scenario_operation='NONE';plan=$null;projection=$null;ms=0;semantic_trust='UNVERIFIED';production_enabled=$false}
    try{
        if($ProtectedScope -or (!$Complete -and [string]::IsNullOrWhiteSpace($Raw))){
            $r.state='SKIPPED';$r.reason='PROTECTED_OR_NO_PROPOSAL'
        }else{
            if(!$Complete -or [string]::IsNullOrWhiteSpace($Raw) -or $Raw.Length -gt 8192){throw 'INCOMPLETE_EXTENDED_PROPOSAL'}
            $parsed=Convert-LfoG2ReviewJson $Raw @('cover','intent','op','bind','conditional_op','scenario1','scenario2')
            $p=$parsed.value
            $core=[ordered]@{cover=$p.cover;intent=$p.intent;op=$p.op;bind=$p.bind}
            $r.core_raw=$core|ConvertTo-Json -Depth 8 -Compress
            $r.core_complete=$true
            $r.state='PARSED';$r.reason='CORE_EXTRACTED'
            # A malformed optional extension cannot authorize a deterministic route.
            # Validate inactive/blocked core schema even if P98 would veto before checking bindings.
            if($p.intent -isnot [string] -or $p.op -isnot [string] -or $p.bind -isnot [pscustomobject]){throw 'INVALID_CORE_TYPES'}
            if($p.intent -cin @('NONE','BLOCKED') -and ($p.op -cne 'NONE' -or @($p.bind.PSObject.Properties).Count -ne 0)){throw 'NONEMPTY_INACTIVE_CORE'}
            $packet=New-LfoG2RecordEvidence $Evidence
            $t=Convert-LfoG2EvidenceFirstProposal $r.core_raw $true $packet
            if($t.state -cne 'TRANSLATED'){throw ('INVALID_CORE: '+$t.reason)}
            try{
                if($p.conditional_op -isnot [string] -or $p.scenario1 -isnot [pscustomobject] -or $p.scenario2 -isnot [pscustomobject]){throw 'INVALID_SCENARIO_TYPES'}
                $n1=@($p.scenario1.PSObject.Properties).Count;$n2=@($p.scenario2.PSObject.Properties).Count
                if($p.conditional_op -ceq 'NONE'){
                    if($n1 -ne 0 -or $n2 -ne 0){throw 'NONEMPTY_INACTIVE_SCENARIO'}
                }else{
                    if($p.intent -cne 'BLOCKED' -or $p.op -cne 'NONE' -or @($p.cover.PSObject.Properties|Where-Object Value -cin @('C','Q')).Count -eq 0){throw 'SCENARIOS_REQUIRE_EXPLICIT_ABSTENTION'}
                    if($p.conditional_op -cnotin @((Get-LfoG2ObserveRoles).Keys) -or $n1 -eq 0){throw 'INVALID_SCENARIO_OPERATION'}
                    $op=$p.conditional_op
                    $intent=if($op -cin @('SUM','DIFFERENCE','RATE_CHANGE')){'EXACT'}else{'MIXED'}
                    $list=New-Object 'System.Collections.Generic.List[object]'
                    $decisions=New-Object 'System.Collections.Generic.List[object]'
                    foreach($map in @($p.scenario1,$p.scenario2)){
                        if(@($map.PSObject.Properties).Count -eq 0){continue}
                        $uncertain=$false
                        foreach($b in $map.PSObject.Properties){
                            if($b.Value -isnot [string]){throw 'INVALID_SCENARIO_REF'}
                            $hit=@($packet.refs|Where-Object ref -ceq $b.Value)
                            if($hit.Count -ne 1){throw 'UNKNOWN_SCENARIO_REF'}
                            $rid=$packet.records[$hit[0].source_index].record
                            $status=$p.cover.PSObject.Properties[$rid].Value
                            if($status -cnotin @('A','C','Q')){throw 'EXCLUDED_SCENARIO_SOURCE'}
                            if($status -cin @('C','Q')){$uncertain=$true}
                        }
                        if(!$uncertain){throw 'NO_UNCERTAIN_OPERAND'}
                        $rawMap=[ordered]@{intent=$intent;op=$op;bind=$map}|ConvertTo-Json -Depth 8 -Compress
                        $v=Convert-LfoG2RecordProposal $rawMap $true $packet
                        if($v.state -cne 'TRANSLATED'){throw ('SCENARIO_REF: '+$v.reason)}
                        $d=New-LfoG2ApplicabilityDecision $Request $Evidence $ScopeId $v.raw $true
                        if($d.candidate -cnotin @('D1','D2B')){throw ('SCENARIO_DOMAIN: '+$d.reason)}
                        # DCV is used only to detect explicit identity cues and incomplete checks.
                        # Its alternative veto cannot adjudicate a deliberately conditional scenario.
                        $dcv=Invoke-LfoG2Dcv $Request $Evidence $ScopeId ([pscustomobject]@{state='TRANSLATED';core_validated=$true;raw=$v.raw}) $d
                        if($dcv.state -ceq 'NOT_EVALUATED' -or @($dcv.identity_mismatches).Count -gt 0){throw 'SCENARIO_IDENTITY_OR_CHECK_FAILED'}
                        $fields=@(Get-LfoG2ExplicitFields $Evidence $op)
                        foreach($b in $d.bindings){
                            $hit=@($fields|Where-Object {$_.source_index -eq $b.source_index -and $_.start -eq $b.start -and $_.length -eq $b.length})
                            if($hit.Count -eq 1 -and $hit[0].role -cne $b.role){throw 'SCENARIO_FIELD_MISMATCH'}
                        }
                        $list.Add((Get-LfoG2ConditionalScenario $Evidence $d))
                        $decisions.Add($d)
                    }
                    if($decisions.Count -eq 2){
                        $changes=@(foreach($b in $decisions[0].bindings){
                            $q=@($decisions[1].bindings|Where-Object role -ceq $b.role)
                            if($q.Count -ne 1){throw 'SCENARIO_ROLE_MISMATCH'}
                            if($b.source_index -ne $q[0].source_index -or $b.start -ne $q[0].start -or $b.length -ne $q[0].length){
                                [pscustomobject]@{from=$b.source_index;to=$q[0].source_index}
                            }
                        })
                        if($changes.Count -eq 0){throw 'DUPLICATE_SCENARIO'}
                        if(@($changes.from|Sort-Object -Unique).Count -ne 1 -or @($changes.to|Sort-Object -Unique).Count -ne 1){throw 'MULTI_SOURCE_SUBSTITUTION'}
                    }
                    $r.scenarios=$list.ToArray();$r.scenario_operation=$op;$r.scenario_state='COMPUTED'
                }
            }catch{$r.scenario_state='REJECTED';$r.reason=$_.Exception.Message;$r.scenarios=@();$r.scenario_operation='NONE'}
        }
    }catch{$r.state='INVALID';$r.reason=$_.Exception.Message;$r.core_raw='';$r.core_complete=$false;$r.scenarios=@();$r.scenario_state='NONE';$r.scenario_operation='NONE'}
    # Core continues through the original, unmodified routing policy.
    $r.plan=New-LfoG2IntegratedPlan -Request $Request -Evidence $Evidence -ScopeId $ScopeId -ProposalRaw $r.core_raw -ProposalComplete $r.core_complete -ProtectedScope:$ProtectedScope
    $r.projection=New-LfoG2CompactD3Handoff $r.plan $Request $Evidence $r.core_raw
    if($r.scenario_state -ceq 'COMPUTED'){
        if($r.plan.route -cne 'D3' -or $r.plan.decision.disposition -cne 'BLOCKED' -or $r.projection.state -cne 'READY' -or $r.projection.context.kind -cne 'UNRESOLVED_APPLICABILITY'){
            $r.scenario_state='REJECTED';$r.reason='SCENARIO_CORE_NOT_BLOCKED';$r.scenarios=@();$r.scenario_operation='NONE'
        }else{
            $ctx=[ordered]@{}
            foreach($q in $r.projection.context.PSObject.Properties){$ctx[$q.Name]=$q.Value}
            $ctx.operation=$r.scenario_operation
            $ctx.scenarios=$r.scenarios
            $ctx.scenario_scope='Illustrative conditional proposals only; neither adjudicated nor exhaustive. Do not select or aggregate them without evidence.'
            $j=$ctx|ConvertTo-Json -Depth 20 -Compress
            if($j.Length -gt 4096){
                $r.scenario_state='REJECTED';$r.reason='SCENARIO_CONTEXT_LIMIT';$r.scenarios=@();$r.scenario_operation='NONE'
            }else{
                $r.projection.context=[pscustomobject]$ctx
                $r.projection.context_sha256=Get-LfoG2ConstructionHash $j
                $r.projection.scenario_count=$r.scenarios.Count
            }
        }
    }
    $sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds
    [pscustomobject]$r
}
