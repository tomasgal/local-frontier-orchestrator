# v9.4-dev4 phase-level telemetry. One bounded, in-memory list per turn.
# No extra model calls, database reads, files, or raw user content.

function Start-LfoTurnTelemetry {
    $script:LfoTurnPhases = New-Object 'System.Collections.Generic.List[object]'
}

# Route selection is independent of how the selected route executes.
function New-LfoRoutingDecision {
    param(
        [ValidateSet('AUTO','LOCAL','FRONTIER')][string]$RequestedMode,
        [ValidateSet('PRE','POST')][string]$Stage,
        $OriginalRoute,
        [ValidateSet('LOCAL','FRONTIER')][string]$SelectedRoute,
        [ValidateSet('USER','POLICY','EPISTEMIC','TECHNICAL','OUTPUT_CONTRACT','NONE')][string]$CauseCategory,
        [string]$Reason,
        $EvidenceRef = $null
    )
    return [ordered]@{
        requested_mode = $RequestedMode
        stage = $Stage
        original_route = $OriginalRoute
        selected_route = $SelectedRoute
        cause_category = $CauseCategory
        reason = $Reason
        evidence_ref = $EvidenceRef
    }
}

function New-LfoPostRoutingObservation([string]$Reason) {
    return [ordered]@{
        mode = 'OBSERVE'
        status = 'NOT_EVALUATED'
        disposition = 'ABSTAIN'
        reason = $Reason
        material_issue = $null
        could_warrant_frontier = $null
        authorization = 'NOT_APPLICABLE'
        proposed_route = $null
        evidence_ref = $null
        findings = @()
    }
}

function Get-LfoPostRoutingObservation {
    param($Routing, [string]$Prompt, [string]$Answer, [string]$ExternalEvidence,
        [string]$LookupPolicyReason, [object[]]$StageSources, $Controller, $G2InputReview, $G2Semantic,
        [switch]$ProtectedScope, [switch]$BatchLocalOnly)

    $out = New-LfoPostRoutingObservation 'no-bound-evaluation'
    $pre = $Routing.decisions[0]
    $out.authorization = if ($ProtectedScope) { 'DENIED_PROTECTED_SCOPE' }
        elseif ($BatchLocalOnly) { 'DENIED_BATCH_LOCAL_ONLY' }
        elseif ($pre.reason -ceq 'user-no-external-sources') { 'DENIED_PROMPT_PROHIBITION' }
        elseif ($pre.requested_mode -ceq 'LOCAL') { 'DENIED_EXPLICIT_LOCAL' }
        elseif ($pre.requested_mode -ceq 'AUTO') { 'AUTO_POLICY' }
        else { 'NOT_APPLICABLE' }

    if ($ProtectedScope) { $out.reason = 'protected-scope'; return $out }
    if ($Routing.decisions[-1].selected_route -cne 'LOCAL') { $out.reason = 'non-local-route'; return $out }
    if ($Routing.execution.outcome -cnotin @('SUCCEEDED','RECOVERED') -or [string]::IsNullOrWhiteSpace($Answer)) {
        $out.reason = 'no-completed-local-answer'
        return $out
    }

    $findings = New-Object 'System.Collections.Generic.List[object]'

    # A policy-bound request and the runtime record establish the gap. Broad
    # freshness or URL matches alone do not establish a public evidence target.
    if ($ExternalEvidence -ceq 'NONE' -and $LookupPolicyReason -cin @('named-product-specification','explicit-frontier-or-web')) {
        $findings.Add([ordered]@{
            kind='EXTERNAL_EVIDENCE_GAP'; reason=$LookupPolicyReason; evidence_ref='user'; target_ref='assistant'
            runtime_ref='external_evidence_status'; runtime_status=$ExternalEvidence
        })
    }

    # Reuse the existing scoped claim check. Its contradiction establishes an
    # unsupported verification claim, which alone cannot identify a lookup target.
    if ($Controller -and $Controller.Mode -cin @('OBSERVE','ADVISE','INTERVENE')) {
        $claim = Get-LfoG2E1Check $Controller $Answer $ExternalEvidence
        if ($claim.assessment -ceq 'CONTRADICTED') {
            $findings.Add([ordered]@{
                kind='LOCAL_REVIEW'; reason=$claim.rule; evidence_ref='external_evidence_status'; runtime_status=$ExternalEvidence
                target_ref='assistant'; target_start=$claim.start; target_length=$claim.length
            })
        }
    }

    $g2Candidate = $StageSources | Where-Object phase -CEQ 'g2_p128_post_candidate' | Select-Object -Last 1
    $g2Evaluation = $StageSources | Where-Object phase -CEQ 'g2_p128_post_eval' | Select-Object -Last 1
    if ($g2Candidate -and $g2Candidate.content -ceq $Answer -and $g2Evaluation -and $G2Semantic.packet.user -ceq $Prompt) {
        foreach ($finding in $G2Semantic.post.decisions) {
            if (!$finding.consensus -or $finding.status -cne 'D' -or $finding.warrant_state -cne 'NOT_VETOED' -or
                $finding.start -lt 0 -or $finding.length -lt 1 -or $finding.start + $finding.length -gt $Answer.Length -or
                $Answer.Substring($finding.start,$finding.length) -cne $finding.quote -or !$finding.evidence -or
                $finding.evidence_start -lt 0) { continue }

            $kind = 'LOCAL_REVIEW'
            if ($finding.evidence_kind -ceq 'HISTORICAL_USER' -and $finding.evidence_locator) {
                $history = $G2Semantic.packet.history | Where-Object {
                    [object]::ReferenceEquals($_.locator,$finding.evidence_locator)
                } | Select-Object -First 1
                if (!$history -or $finding.evidence_start + $finding.evidence.Length -gt $history.text.Length -or
                    $history.text.Substring($finding.evidence_start,$finding.evidence.Length) -cne $finding.evidence) { continue }
                $source = $finding.evidence_locator
                if ($finding.id -cin @('POST_SOURCE_CONFLICT','POST_REVISION')) { $kind = 'PRIVATE_MEMORY_CONFLICT' }
            } elseif ($finding.evidence_kind -ceq 'CURRENT_USER' -and $finding.evidence_start + $finding.evidence.Length -le $Prompt.Length -and
                $Prompt.Substring($finding.evidence_start,$finding.evidence.Length) -ceq $finding.evidence) {
                $source = 'user'
            } else { continue }
            $findings.Add([ordered]@{
                kind=$kind; reason=$finding.id; evidence_ref=$source; evaluation_ref=$g2Evaluation.stage_id
                evidence_start=$finding.evidence_start; evidence_length=$finding.evidence.Length
                target_ref='assistant'; target_start=$finding.start; target_length=$finding.length; trust='PROVISIONAL'
            })
        }
    }

    $projection = $G2InputReview.projection
    $proposal = $StageSources | Where-Object phase -CEQ 'g2_p120_proposal' | Select-Object -Last 1
    if ($proposal -and $proposal.status -ceq 'returned' -and $G2InputReview.complete -eq $true -and
        $proposal.content -ceq $G2InputReview.raw -and $projection.state -ceq 'READY' -and
        $projection.context.kind -ceq 'UNRESOLVED_APPLICABILITY' -and
        $G2InputReview.input.user_sha256 -ceq (Get-LfoG2ConstructionHash $Prompt)) {
        # Only bound sources with specific competing or identity evidence qualify.
        $candidateRefs = @(foreach ($challenge in $projection.context.identity_challenges) { $challenge.source }
            foreach ($pair in $projection.context.competing_pairs) { $pair.sources })
        $records = @(for ($i = 0; $i -lt $G2InputReview.input.evidence.Count; $i++) {
            if (('e' + $i) -cin $candidateRefs) { 'e' + $i }
        })
        if ($records.Count) {
            $findings.Add([ordered]@{
                kind='USER_CLARIFICATION'; reason='unresolved-record-applicability'; evidence_ref='user'
                target_ref='assistant'; evaluation_ref=$proposal.stage_id; record_refs=@($records | Select-Object -Unique)
                trust='PROVISIONAL'
            })
        }
    }

    $arithmetic = Get-LfoG2ArithmeticObservations $Answer
    foreach ($check in @($arithmetic.observations | Where-Object state -CIn @('CONTRADICTED','EQUAL','ROUNDING_COMPATIBLE') | Select-Object -First 16)) {
        $findings.Add([ordered]@{
            kind=$(if ($check.state -ceq 'CONTRADICTED') { 'LOCAL_REVIEW' } else { 'CHECKED_SUBSET' })
            reason='displayed-arithmetic-equality'; state=$check.state; evidence_ref='assistant'; target_ref='assistant'
            target_start=$check.start; target_length=$check.length; pair_index=$check.pair_index
        })
    }

    $out.findings = $findings.ToArray()
    # Local ambiguity and private source conflicts take precedence over a lookup warrant.
    foreach ($kind in @('PRIVATE_MEMORY_CONFLICT','USER_CLARIFICATION','EXTERNAL_EVIDENCE_GAP','LOCAL_REVIEW','CHECKED_SUBSET')) {
        $selected = $out.findings | Where-Object { $_.kind -ceq $kind } | Select-Object -First 1
        if ($null -ne $selected) { break }
    }
    if ($null -eq $selected) { return $out }

    $out.status = 'OBSERVED'
    $out.reason = $selected.reason
    $out.evidence_ref = $selected.evidence_ref
    $out.material_issue = $selected.kind -cne 'CHECKED_SUBSET'
    $out.could_warrant_frontier = $selected.kind -ceq 'EXTERNAL_EVIDENCE_GAP'
    switch ($selected.kind) {
        'PRIVATE_MEMORY_CONFLICT' { $out.disposition = 'PRIVATE_MEMORY_CONFLICT'; $out.proposed_route = 'LOCAL' }
        'USER_CLARIFICATION' { $out.disposition = 'USER_CLARIFICATION'; $out.proposed_route = 'CLARIFY' }
        'EXTERNAL_EVIDENCE_GAP' {
            $out.disposition = if ($out.authorization -ceq 'AUTO_POLICY') { 'FRONTIER_CANDIDATE' } else { 'BLOCKED' }
            $out.proposed_route = 'FRONTIER'
        }
        'LOCAL_REVIEW' { $out.disposition = 'LOCAL_REVIEW'; $out.proposed_route = 'LOCAL' }
        'CHECKED_SUBSET' { $out.disposition = 'NO_ESCALATION'; $out.proposed_route = 'LOCAL' }
    }
    return $out
}

function Add-LfoTurnPhase {
    param(
        [Parameter(Mandatory=$true)][string]$Phase,
        [Parameter(Mandatory=$true)][double]$WallSeconds,
        [string]$Kind = 'model',
        $Response = $null,
        [bool]$Success = $true,
        [Nullable[int]]$InputChars = $null,
        $ProviderMetadata = $null
    )

    if ($null -eq $script:LfoTurnPhases) { return }

    $promptTokens = $null
    $generatedTokens = $null
    $prefill = $null
    $decode = $null
    $unattributed = $null

    if ($null -ne $Response) {
        if ($null -ne $Response.prompt_eval_count) {
            $promptTokens = [int64]$Response.prompt_eval_count
        }
        if ($null -ne $Response.eval_count) {
            $generatedTokens = [int64]$Response.eval_count
        }
        if ($null -ne $Response.prompt_eval_duration) {
            $prefill = [Math]::Round(([double]$Response.prompt_eval_duration / 1e9), 4)
        }
        if ($null -ne $Response.eval_duration) {
            $decode = [Math]::Round(([double]$Response.eval_duration / 1e9), 4)
        }
        if ($null -ne $prefill -and $null -ne $decode) {
            $unattributed = [Math]::Round($WallSeconds - $prefill - $decode, 4)
        }
    }

    [void]$script:LfoTurnPhases.Add([pscustomobject][ordered]@{
        phase = $Phase
        kind = $Kind
        success = $Success
        wall_seconds = [Math]::Round($WallSeconds, 4)
        prompt_eval_count = $promptTokens
        eval_count = $generatedTokens
        prompt_eval_seconds = $prefill
        decode_seconds = $decode
        other_seconds = $unattributed
        input_chars = $InputChars
        streamed = $(if($null -ne $Response){[bool]$Response.lfo_streamed}else{$false})
        first_chunk_seconds = $(if($null -ne $Response -and $null -ne $Response.lfo_first_chunk_seconds){[Math]::Round([double]$Response.lfo_first_chunk_seconds,4)}else{$null})
        first_thinking_seconds = $(if($null -ne $Response -and $null -ne $Response.lfo_first_thinking_seconds){[Math]::Round([double]$Response.lfo_first_thinking_seconds,4)}else{$null})
        first_answer_seconds = $(if($null -ne $Response -and $null -ne $Response.lfo_first_answer_seconds){[Math]::Round([double]$Response.lfo_first_answer_seconds,4)}else{$null})
        first_visible_seconds = $(if($null -ne $Response -and $null -ne $Response.lfo_first_visible_seconds){[Math]::Round([double]$Response.lfo_first_visible_seconds,4)}else{$null})
    })
    if ($ProviderMetadata) {
        $script:LfoTurnPhases[$script:LfoTurnPhases.Count-1] | Add-Member -NotePropertyName frontier_provider -NotePropertyValue $ProviderMetadata
    }
}

function Get-LfoTurnPhases {
    if ($null -eq $script:LfoTurnPhases) { return @() }
    return @($script:LfoTurnPhases.ToArray())
}


# Sum the answer-generation phases only. Memory work follows the visible
# answer and is deliberately excluded. Preserve legacy per-response metrics.
function Get-LfoAnswerGenerationTotals([object[]]$Phases){
    $modelPhases=@($Phases|Where-Object {$_.kind -eq 'model' -and $_.phase -in @('local_generation','answer_recovery','frontier_synthesis','g2_revision_1','g2_revision_2')})
    $prompt=[long]0;$generated=[long]0;$decode=[double]0
    $promptKnown=$true;$generatedKnown=$true;$decodeKnown=$true
    foreach($phase in $modelPhases){
        if($null -eq $phase.prompt_eval_count){$promptKnown=$false}else{$prompt+=[long]$phase.prompt_eval_count}
        if($null -eq $phase.eval_count){$generatedKnown=$false}else{$generated+=[long]$phase.eval_count}
        if($null -eq $phase.decode_seconds){$decodeKnown=$false}else{$decode+=[double]$phase.decode_seconds}
    }
    return [pscustomobject]@{
        calls=$modelPhases.Count
        prompt_tokens=$(if($promptKnown -and $modelPhases.Count){$prompt}else{$null})
        generated_tokens=$(if($generatedKnown -and $modelPhases.Count){$generated}else{$null})
        decode_tokens_per_second=$(if($generatedKnown -and $decodeKnown -and $decode -gt 0){[Math]::Round($generated/$decode,2)}else{$null})
    }
}
