# P108: in-process research orchestration API. No model calls, writes or production authorization.
. (Join-Path $PSScriptRoot 'LfoG2ClaimOutput.ps1')
. (Join-Path $PSScriptRoot 'LfoG2PostReview.ps1')
. (Join-Path $PSScriptRoot 'LfoG2CesPlan.ps1')

function Get-LfoG2IntegratedSeal($Plan){
    # Detect accidental state mutation; not a signature or authorization boundary.
    $v=[ordered]@{}
    foreach($k in @('schema','scope_id','request','evidence','candidate','route','reason','trusted_construction','packet','protected_scope','allowed_route','production_enabled','semantic_trust','ces','decision')){
        $v[$k]=$Plan.PSObject.Properties[$k].Value
    }
    Get-LfoG2ConstructionHash ($v|ConvertTo-Json -Depth 40 -Compress)
}
function New-LfoG2IntegratedPlan {
    [CmdletBinding()]
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$ProposalRaw,[bool]$ProposalComplete,
          $ExactContract,[object[]]$ExactSources=@(),[ValidateSet('UNKNOWN','CONSISTENT','CONFLICT')][string]$EvidenceState='UNKNOWN',
          [switch]$TrustedExactContract,[switch]$ProtectedScope)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{schema='g2-integrated-plan-v1';scope_id=$ScopeId;request=$Request;evidence=@($Evidence);request_sha256=(Get-LfoG2ConstructionHash $Request);evidence_sha256=@(foreach($e in $Evidence){Get-LfoG2ConstructionHash $e});proposal_sha256=(Get-LfoG2ConstructionHash $ProposalRaw);translation=$null;original=$null;dcv=$null;field=$null;stability=$null;decision=$null;candidate='D3';route='D3';reason='NORMAL_GENERATION';packet=$null;trusted_construction=$null;findings=@();ces=$null;protected_scope=[bool]$ProtectedScope;allowed_route='D3';production_enabled=$false;semantic_trust='UNVERIFIED';seal=$null;ms=0}
    try{
        if([string]::IsNullOrWhiteSpace($ScopeId) -or [string]::IsNullOrWhiteSpace($Request) -or $Request.Length -gt 65536 -or @($Evidence).Count -gt 64 -or @($Evidence|Where-Object {$null -eq $_ -or $_.Length -gt 4096}).Count -gt 0){throw 'INVALID_OR_OVERSIZED_ENVELOPE'}
        if($ProtectedScope){$r.reason='PROTECTED_SCOPE'}
        elseif($null -ne $ExactContract){
            # Only an independently attested in-process typed adapter can use this path.
            # Do not synthesize coverage, source units or trust from a neural proposal.
            if($TrustedExactContract -and $ExactSources.Count -eq $Evidence.Count){
                for($i=0;$i -lt $ExactSources.Count;$i++){
                    if($ExactSources[$i].text -cne $Evidence[$i]){throw 'EXACT_SOURCE_ENVELOPE_MISMATCH'}
                }
                $r.trusted_construction=Invoke-LfoG2ConstructOutput -Request $Request -ScopeId $ScopeId -Contract $ExactContract -Sources $ExactSources -EvidenceState $EvidenceState -TrustedContract
                if($r.trusted_construction.state -ceq 'CONSTRUCTED'){
                    $r.candidate='D1';$r.route='D1';$r.reason='CALLER_ATTESTED_EXACT_CONTRACT'
                }else{$r.reason='EXACT_ABSTAIN: '+$r.trusted_construction.reason}
            }else{$r.reason='EXACT_UNTRUSTED_OR_UNBOUND'}
        }elseif([string]::IsNullOrWhiteSpace($ProposalRaw) -and !$ProposalComplete){$r.reason='NO_COMPLETE_PROPOSAL'}
        else{
            $packet=New-LfoG2RecordEvidence $Evidence
            $r.translation=Convert-LfoG2EvidenceFirstProposal $ProposalRaw $ProposalComplete $packet
            $r.original=New-LfoG2ApplicabilityDecision -Request $Request -Evidence $Evidence -ScopeId $ScopeId -Raw $r.translation.raw -Complete ($r.translation.state -ceq 'TRANSLATED')
            $r.dcv=Invoke-LfoG2Dcv -Request $Request -Evidence $Evidence -ScopeId $ScopeId -Translation $r.translation -Decision $r.original
            $d=New-LfoG2DcvDecision $r.original $r.dcv
            $r.field=Invoke-LfoG2FieldDcv $Request $Evidence $ScopeId $packet $r.translation $r.original $r.dcv $d
            $f=New-LfoG2FieldDcvDecision $d $r.field
            $r.stability=Get-LfoG2Stability $r.original $r.dcv $r.field
            $r.decision=New-LfoG2StabilityDecision $f $r.stability
            $r.candidate=$r.decision.candidate
            $r.reason=$r.decision.reason
            if($r.candidate -cin @('D1','D2B') -and ($r.dcv.state -ceq 'NOT_EVALUATED' -or $r.field.state -ceq 'NOT_EVALUATED' -or $r.stability.evidence -ceq 'NOT_EVALUATED')){
                $r.reason='INCOMPLETE_DETERMINISTIC_REVIEW'
            }elseif($r.candidate -ceq 'D2B'){
                $r.packet=New-LfoG2DeferredPacket $Request $Evidence $r.decision
                $r.route='D2B';$r.reason='DEFERRED_NORMALIZED'
            }elseif($r.candidate -ceq 'D1'){
                $r.reason='D1_PROPOSAL_ONLY_NO_TRUSTED_CONTRACT'
            }
            $r.findings=@(foreach($a in @(
                @{producer='applicability';version='P98';invariant='SPECIALIST_APPLICABILITY';state=if($r.original.candidate -cin @('D1','D2B')){'SUPPORTED'}else{'UNKNOWN'}},
                @{producer='dcv';version='P102';invariant='COUNTERFACTUAL_BINDING';state=if($r.dcv.inhibit){'CONTRADICTED'}else{'UNKNOWN'}},
                @{producer='field';version='P103';invariant='EXPLICIT_FIELD_BINDING';state=if($r.field.inhibit){'CONTRADICTED'}else{'UNKNOWN'}},
                @{producer='stability';version='P104';invariant='EVIDENCE_ALTERNATIVES';state=if($r.stability.inhibit){'CONTRADICTED'}else{'UNKNOWN'}}
            )){
                [pscustomobject]@{scope_id=$ScopeId;target_ref='candidate';invariant=$a.invariant;source_ref=('sha256:'+$r.proposal_sha256);producer=$a.producer;version=$a.version;state=$a.state;status='PROVISIONAL'}
            })
        }
        # The planner aggregates findings but does not apply CES shapes.
        $r.ces=New-LfoG2CesPlan -RequestedShape 'S0' -ScopeId $ScopeId -Findings $r.findings -TrustedEnvelope
        if($r.ces.state -cne 'PLANNED'){throw 'CES_PLAN_FAILED'}
    }catch{
        $r.route='D3';$r.packet=$null;$r.reason='PLAN_DEGRADED: '+$_.Exception.Message
    }finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    $out=[pscustomobject]$r
    $out.seal=Get-LfoG2IntegratedSeal $out
    $out
}
function Complete-LfoG2IntegratedPlan {
    [CmdletBinding()]
    param($Plan,[string]$ResponseScopeId,[string]$ResponsePlanSeal,[string]$Raw,[bool]$Complete)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{schema='g2-integrated-final-v1';scope_id=$ResponseScopeId;route='D3';state='INVALID';reason='UNBOUND_RESPONSE';shadow_output=$null;shadow_data=$null;output_sha256=$null;finalization=$null;post=$null;fallback_required=$false;allowed_route='D3';production_enabled=$false;semantic_trust='UNVERIFIED';ms=0}
    try{
        if($null -eq $Plan -or $Plan.schema -cne 'g2-integrated-plan-v1' -or $Plan.allowed_route -cne 'D3' -or $Plan.production_enabled -or $Plan.semantic_trust -cne 'UNVERIFIED' -or $Plan.scope_id -cne $ResponseScopeId -or $Plan.seal -cne $ResponsePlanSeal -or $Plan.seal -cne (Get-LfoG2IntegratedSeal $Plan)){throw 'UNBOUND_OR_MUTATED_PLAN'}
        $r.route=$Plan.route
        switch -CaseSensitive ($Plan.route){
            'D1' {
                if($Plan.trusted_construction.state -cne 'CONSTRUCTED' -or $Complete -or ![string]::IsNullOrEmpty($Raw)){throw 'UNEXPECTED_D1_RESPONSE'}
                $r.shadow_output=$Plan.trusted_construction.output;$r.state='SHADOW_CONSTRUCTED';$r.reason='TRUSTED_TYPED_D1'
            }
            'D2B' {
                if(!$Complete -and [string]::IsNullOrEmpty($Raw)){$r.state='PENDING';$r.reason='NO_INTERPRETATION';break}
                $f=Complete-LfoG2ClaimOutput $Plan.packet $Raw $Complete 'NORMALIZED'
                $r.finalization=$f
                if($f.state -ceq 'COMPOSED'){
                    $r.state='SHADOW_COMPOSED';$r.reason=$f.reason;$r.shadow_output=$f.output;$r.shadow_data=$f.data
                }elseif($f.state -ceq 'INHIBITED'){
                    $r.route='D3';$r.state='SHADOW_INHIBITED';$r.reason=$f.reason;$r.shadow_output=$f.output
                }else{
                    $r.route='D3';$r.state='DEGRADED';$r.reason=$f.reason;$r.fallback_required=$true
                }
            }
            'D3' {
                if(!$Complete -and [string]::IsNullOrEmpty($Raw)){$r.state='PENDING';$r.reason='NORMAL_GENERATION_REQUIRED';break}
                if(!(Test-LfoG2DeferredDraft $Raw $Complete)){$r.state='DEGRADED';$r.reason='INCOMPLETE_D3_DRAFT';$r.fallback_required=$true;break}
                $r.shadow_output=$Raw;$r.state='SHADOW_GENERATED';$r.reason='D3_PRESERVED'
            }
            default {throw 'UNKNOWN_ROUTE'}
        }
        if($null -ne $r.shadow_output){
            $r.output_sha256=Get-LfoG2ConstructionHash $r.shadow_output
            $r.post=Invoke-LfoG2PostReview -Text $r.shadow_output -ScopeId $Plan.scope_id -TrustedEnvelope -ProtectedScope:($Plan.protected_scope)
            # Review-only; no patch and no claim that unchecked prose is safe.
        }
    }catch{
        $r.route='D3';$r.state='INVALID';$r.reason=$_.Exception.Message;$r.shadow_output=$null;$r.shadow_data=$null;$r.output_sha256=$null;$r.fallback_required=$true
    }finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
