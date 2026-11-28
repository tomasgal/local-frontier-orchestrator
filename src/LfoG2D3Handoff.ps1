# P111: bounded PRE-only D3 projection. No I/O, model calls or production authorization.
. (Join-Path $PSScriptRoot 'LfoG2IntegratedOrchestrator.ps1')
function New-LfoG2D3Handoff {
    param($Plan,[string]$Request,[string[]]$Evidence,[string]$ProposalRaw)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='NONE';reason='NO_APPLICABLE_PRE_CONTEXT';context=$null;context_sha256=$null;semantic_trust='UNVERIFIED';production_enabled=$false;ms=0}
    try{
        if($Plan.schema -cne 'g2-integrated-plan-v1' -or $Plan.production_enabled -or $Plan.allowed_route -cne 'D3' -or $Plan.semantic_trust -cne 'UNVERIFIED' -or $Plan.seal -cne (Get-LfoG2IntegratedSeal $Plan) -or $Plan.request -cne $Request -or $Plan.request_sha256 -cne (Get-LfoG2ConstructionHash $Request) -or $Plan.proposal_sha256 -cne (Get-LfoG2ConstructionHash $ProposalRaw) -or @($Plan.evidence).Count -ne $Evidence.Count){throw 'UNBOUND_PLAN'}
        for($i=0;$i -lt $Evidence.Count;$i++){
            if($Plan.evidence[$i] -cne $Evidence[$i] -or $Plan.evidence_sha256[$i] -cne (Get-LfoG2ConstructionHash $Evidence[$i])){throw 'UNBOUND_EVIDENCE'}
        }
        if($Plan.route -cne 'D3' -or $Plan.protected_scope){$r.reason='ROUTE_OR_PROTECTED';return [pscustomobject]$r}
        $d=$Plan.decision
        if($null -eq $d -or $d.state -cne 'PROPOSED' -or $d.disposition -cnotin @('CANDIDATE','BLOCKED')){return [pscustomobject]$r}
        foreach($x in $Plan.findings){if($x.status -cne 'PROVISIONAL' -or $x.scope_id -cne $Plan.scope_id -or $x.source_ref -cne ('sha256:'+$Plan.proposal_sha256)){throw 'PRE_PROVENANCE'}}
        $ctx=[ordered]@{status='PROVISIONAL';kind='';source_numbering='e0 is records[0], e1 is records[1], and so on'}
        if($d.candidate -ceq 'D1' -and $Plan.reason -ceq 'D1_PROPOSAL_ONLY_NO_TRUSTED_CONTRACT'){
            if($Plan.dcv.inhibit -or $Plan.field.inhibit -or $Plan.stability.inhibit){throw 'INHIBITED_CANDIDATE'}
            $ctx.kind='CONDITIONAL_ARITHMETIC'
            $ctx.operation=$d.operation
            $ctx.bindings=@(foreach($b in $d.bindings){
                if($b.source_index -lt 0 -or $b.source_index -ge $Evidence.Count -or $b.source_sha256 -cne $Plan.evidence_sha256[$b.source_index] -or $Evidence[$b.source_index].Substring($b.start,$b.length) -cne $b.literal){throw 'UNBOUND_OPERAND'}
                [ordered]@{role=$b.role;source=('e'+$b.source_index);literal=$b.literal}
            })
            $ctx.computed=Get-LfoG2DcvOutcome $Evidence $d
        }elseif($d.disposition -ceq 'BLOCKED'){
            $ctx.kind='UNRESOLVED_APPLICABILITY'
            $ctx.reason=$d.reason
            $packet=New-LfoG2RecordEvidence $Evidence
            $ctx.flagged_records=@(for($i=0;$i -lt $packet.records.Count;$i++){
                $rid=$packet.records[$i].record
                $property=$Plan.translation.coverage.PSObject.Properties[$rid]
                $v=$null
                if($Plan.translation.coverage -is [System.Collections.IDictionary]){$v=$Plan.translation.coverage[$rid]}elseif($null -ne $property){$v=$property.Value}
                if($v -cin @('C','Q','S')){[ordered]@{source=('e'+$i);candidate_status=$v}}
            })
            $ctx.competing_records=@(foreach($a in @($Plan.dcv.alternatives|Where-Object kind -ceq 'SAME_TEMPLATE_SUBSTITUTION')){
                if($a.from_source -lt 0 -or $a.to_source -lt 0 -or $a.from_source -ge $Evidence.Count -or $a.to_source -ge $Evidence.Count){throw 'UNBOUND_ALTERNATIVE'}
                [ordered]@{source=('e'+$a.from_source);alternative=('e'+$a.to_source);numeric_effect=$a.status}
            })
            $ctx.identity_challenges=@(foreach($m in $Plan.dcv.identity_mismatches){
                if($m.source_index -lt 0 -or $m.source_index -ge $Evidence.Count){throw 'UNBOUND_IDENTITY'}
                [ordered]@{source=('e'+$m.source_index);role=$m.role;expected_label=$m.expected_label;observed_label=$m.observed_label}
            })
            # Do not export the inhibited operand assignment or a suggested repair as a result.
        }else{return [pscustomobject]$r}
        $j=$ctx|ConvertTo-Json -Depth 15 -Compress
        if($j.Length -gt 4096){$r.reason='CONTEXT_LIMIT';return [pscustomobject]$r}
        $r.context=[pscustomobject]$ctx;$r.context_sha256=Get-LfoG2ConstructionHash $j
        $r.state='READY';$r.reason=$ctx.kind
    }catch{$r.state='INVALID';$r.reason=$_.Exception.Message;$r.context=$null;$r.context_sha256=$null}
    finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
