# P143 is loaded only by the isolated Windows experiment.
function Initialize-LfoP143Registry([string]$DatabasePath, [string]$RepoRoot) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $managedBefore = [GC]::GetTotalMemory($true)
    $workingBefore = [Diagnostics.Process]::GetCurrentProcess().WorkingSet64
    $db = Open-LfoSqliteDatabase $DatabasePath
    try {
        Invoke-LfoSqliteExec $db 'PRAGMA foreign_keys=ON; BEGIN IMMEDIATE;'
        try {
            Invoke-LfoSqliteExec $db 'CREATE TABLE IF NOT EXISTS p143_schema (version INTEGER PRIMARY KEY);'
            $version = @(Invoke-LfoSqliteQuery $db 'SELECT version FROM p143_schema ORDER BY version DESC LIMIT 1;')
            if ($version.Count -and $version[0].version -ne 1) { throw 'Unsupported P143 schema version.' }
            if (!$version.Count) {
                $sql = Get-Content -LiteralPath (Join-Path $RepoRoot 'schema/p143-routing-register-v1.sql') -Raw -Encoding UTF8
                Invoke-LfoSqliteExec $db $sql
                Invoke-LfoSqliteExec $db 'INSERT INTO p143_schema VALUES (1);'
            }
            $seed = Get-Content -LiteralPath (Join-Path $RepoRoot 'config/p143-routing-patterns.json') -Raw -Encoding UTF8 | ConvertFrom-Json
            $insert = @'
INSERT OR IGNORE INTO p143_rule (rule_id,revision,language,phase,polarity,pattern,match_type,
  complexity,external_need,complexity_prior,external_need_prior,semantic_reason,evidence_group,provenance,enabled)
VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
'@
            foreach ($rule in $seed) {
                Invoke-LfoSqliteNonQuery $db $insert @(
                    $rule.rule_id,$rule.revision,$rule.language,$rule.phase,$rule.polarity,$rule.pattern,$rule.match_type,
                    $rule.complexity,$rule.external_need,$rule.complexity_prior,$rule.external_need_prior,
                    $rule.semantic_reason,$rule.evidence_group,$rule.provenance,$rule.enabled)
            }
            Invoke-LfoSqliteExec $db 'COMMIT;'
        } catch {
            Invoke-LfoSqliteExec $db 'ROLLBACK;'
            throw
        }
        $rows = @(Invoke-LfoSqliteQuery $db 'SELECT * FROM p143_rule ORDER BY rule_id, revision;')
        $calibration = @(Invoke-LfoSqliteQuery $db 'SELECT * FROM p143_calibration ORDER BY rule_id, revision, dimension;')
        $latest = @{}
        foreach ($row in $rows) { $latest[$row.rule_id] = $row }
        $active = @(foreach ($row in ($latest.Values | Sort-Object rule_id)) {
            if (!$row.enabled) { continue }
            if ($row.match_type -cne 'bounded-token-regex') { throw "Unknown match type for $($row.rule_id)." }
            [pscustomobject]@{
                rule = $row
                regex = New-LfoP143Regex ('(?<![\p{L}\p{M}\p{N}_])(?:' + $row.pattern + ')(?![\p{L}\p{M}\p{N}_])')
                calibration = @($calibration | Where-Object { $_.rule_id -ceq $row.rule_id -and $_.revision -eq $row.revision })
            }
        })
        $clock.Stop()
        [pscustomobject]@{
            db = $db; schema_version = 1; rows = $rows; active = $active; calibration = $calibration
            initialize_ms = $clock.Elapsed.TotalMilliseconds
            managed_heap_delta_bytes = [GC]::GetTotalMemory($true) - $managedBefore
            working_set_delta_bytes = [Diagnostics.Process]::GetCurrentProcess().WorkingSet64 - $workingBefore
        }
    } catch {
        Close-LfoSqliteDatabase $db
        throw
    }
}

function New-LfoP143Regex([string]$Pattern) {
    [regex]::new($Pattern, [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant',
        [TimeSpan]::FromMilliseconds(35))
}

function ConvertTo-LfoP143FoldedText([string]$Text) {
    # Fold precomposed Latin letters in place so indices still refer to the original UTF-16 text.
    [regex]::Replace($Text, '[\u00C0-\u024F]', {
        param($match)
        $folded = [regex]::Replace($match.Value.Normalize([Text.NormalizationForm]::FormD), '\p{M}', '')
        if ($folded.Length -eq 1) { $folded } else { $match.Value }
    })
}

function Get-LfoP143TextScope([string]$Text) {
    $limit = 4096
    $scan = $Text.Substring(0, [Math]::Min($limit, $Text.Length))
    $folded = ConvertTo-LfoP143FoldedText ($scan.Replace([char]0x2019, [char]39))
    $quotes = [regex]::Matches($scan, '"[^"\r\n]*(?:"|$)|\u201e[^\u201c\u201d\r\n]*(?:[\u201c\u201d]|$)|\u201c[^\u201d\r\n]*(?:\u201d|$)|\u00ab[^\u00bb\r\n]*(?:\u00bb|$)|`[^`\r\n]*(?:`|$)|(?<!\w)''[^''\r\n]+''(?!\w)')
    $breaks = @([regex]::Matches($folded, '(?i)[;!?\r\n]|\.(?=\s|$)|\b(?:but|however|also|instead|and then|ale|avsak|a tiez|a potom)\b') |
        Where-Object { $index = $_.Index; !($quotes | Where-Object { $index -ge $_.Index -and $index -lt ($_.Index + $_.Length) }) })
    [pscustomobject]@{ text=$scan; folded=$folded; quotes=$quotes; breaks=$breaks; truncated=($Text.Length -gt $limit) }
}

function Get-LfoP143MatchContext($Scope, $Match, [string]$Phase, [string]$Group) {
    $start = 0
    foreach ($separator in $Scope.breaks) {
        if ($separator.Index -ge $Match.Index) { break }
        $start = $separator.Index + $separator.Length
    }
    $prefix = $Scope.folded.Substring($start, $Match.Index - $start)
    $context = 'ACTIVE'
    $end = $Match.Index + $Match.Length
    if ($Scope.quotes | Where-Object { $_.Index -lt $end -and ($_.Index + $_.Length) -gt $Match.Index }) {
        $context = 'QUOTED'
    } elseif ($Phase -ceq 'PRE' -and $Group -ne 'text-transform' -and
        $prefix -match '(?i)^\s*(?:please\s+)?(?:translate|summari[sz]e|paraphrase|rewrite|preloz\p{L}*|zhrn\p{L}*|parafrazuj\p{L}*)\b') {
        $context = 'TRANSFORMED_MENTION'
    } elseif ($prefix -match '(?i)^\s*[:,]?\s*(?:if\b|suppose\b|imagine\b|hypothetically\b|for example\b|ak\b|keby\b|predstav\p{L}*\s+si\b|napriklad\b)') {
        $context = 'HYPOTHETICAL'
    } elseif ($Phase -ceq 'PRE' -and $Group -ne 'negated-lookup' -and
        ($prefix -match '(?i)\b(?:do not|don''t|not|never|without|no need to|need not|bez|netreba|nechcem|nehladaj|neoveruj|nevykonaj)\s+(?:[\p{L}-]+\s+){0,3}$' -or
        $prefix -match '(?i)\b(?:archive said|once asked|previously asked|historical mention|stary zaznam|vtedy ziadal\p{L}*)\b[^.!?;]{0,48}$')) {
        $context = 'NEGATED_OR_HISTORICAL'
    }
    [pscustomobject]@{ context=$context; clause_start=$start }
}

function Get-LfoP143Hits($Registry, $Scope, [string]$Phase, [string]$SourceRef) {
    foreach ($entry in $Registry.active) {
        $rule = $entry.rule
        if ($rule.phase -cne $Phase) { continue }
        foreach ($match in ($entry.regex.Matches($Scope.folded) | Select-Object -First 8)) {
            $context = Get-LfoP143MatchContext $Scope $match $Phase $rule.evidence_group
            [pscustomobject]@{
                rule_id=$rule.rule_id; revision=$rule.revision; polarity=$rule.polarity
                group=$rule.evidence_group; reason=$rule.semantic_reason; source_ref=$SourceRef
                start=$match.Index; length=$match.Length; text=$Scope.text.Substring($match.Index,$match.Length)
                context=$context.context; clause_start=$context.clause_start
                complexity=$rule.complexity; external_need=$rule.external_need
                complexity_prior=$rule.complexity_prior; external_need_prior=$rule.external_need_prior
                empirical=$entry.calibration
            }
        }
    }
}

function Get-LfoP143PolicyEvidence($Scope, $Gates, [string]$Reason) {
    if (!$Reason) { return }
    $patterns = if ($Reason -ceq 'named-product-specification') {
        [string]$Gates.ProductSpecPattern; [string]$Gates.ProductIdentityPattern
    } else {
        $Gates.Rules | Where-Object Reason -CEQ $Reason | ForEach-Object { [string]$_.Pattern }
    }
    $part = 0
    foreach ($pattern in $patterns) {
        $part++
        foreach ($hit in ((New-LfoP143Regex $pattern).Matches($Scope.text) | Select-Object -First 8)) {
            $context = Get-LfoP143MatchContext $Scope $hit 'PRE' 'existing-hard-gate'
            [pscustomobject]@{ reason=$Reason; pattern_part=$part; source_ref='user'; start=$hit.Index
                length=$hit.Length; text=$hit.Value; context=$context.context; clause_start=$context.clause_start }
        }
    }
}

function Get-LfoP143Dimension($Hits, [string]$Dimension, $PolicyEvidence) {
    # The strongest representative of each synonymous concept is retained.
    # Priors express heuristic strength and never increase through repetition.
    $priorKey = $Dimension + '_prior'
    $active = @($Hits | Where-Object { $_.context -ceq 'ACTIVE' -and $_.$Dimension -cne 'U' })
    $evidence = @($active | Group-Object group | ForEach-Object {
        $_.Group | Sort-Object -Property @{Expression=$priorKey;Descending=$true},rule_id,start | Select-Object -First 1
    })
    $signals = @($active | ForEach-Object { @{flag=$_.$Dimension; weight=$_.$priorKey; clause=$_.clause_start} })
    if ($Dimension -ceq 'external_need' -and $PolicyEvidence) {
        $signals += @{flag='C'; weight=0.8; clause=$PolicyEvidence.clause_start}
    }
    $flags = @($signals | ForEach-Object { $_.flag } | Sort-Object -Unique)
    $conflictingClauses = @($signals | Group-Object clause | Where-Object {
        'A' -cin $_.Group.flag -and 'C' -cin $_.Group.flag
    } | ForEach-Object { [int]$_.Name })
    $positiveOutsideConflict = @($signals | Where-Object { $_.flag -ceq 'C' -and $_.clause -notin $conflictingClauses })
    $selected = if (!$flags.Count) { 'U' }
        elseif ($conflictingClauses.Count -and !$positiveOutsideConflict.Count) { 'U' }
        else { $flags[-1] }
    $strength = if ($selected -cne 'U') {
        ($signals | Where-Object { $_.flag -ceq $selected } | ForEach-Object { $_.weight } | Measure-Object -Maximum).Maximum
    }
    [pscustomobject]@{ flag=$selected; strength=$strength; signal_flags=$flags; conflict=($flags.Count -gt 1)
        unresolved_clauses=$conflictingClauses; evidence=$evidence }
}

function Get-LfoP143Pre($Registry, [string]$Prompt, $Pre, $Gates, [bool]$Protected) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $scope = Get-LfoP143TextScope $Prompt
    $hits = @(Get-LfoP143Hits $Registry $scope 'PRE' 'user')
    $policy = @(Get-LfoP143PolicyEvidence $scope $Gates $Pre.lookup_policy_reason)
    $activePolicy = @($policy | Where-Object context -CEQ 'ACTIVE')
    # Broad P141 freshness/URL gates are recorded as policy evidence. An active
    # named product specification or explicit web action supplies corroboration.
    $corroboration = if ($Pre.lookup_policy_reason -ceq 'explicit-frontier-or-web') {
        $activePolicy | Select-Object -First 1
    } elseif ($Pre.lookup_policy_reason -ceq 'named-product-specification') {
        $activePolicy | Where-Object {
            $part = $_
            $part.pattern_part -eq 1 -and ($activePolicy | Where-Object {
                $_.pattern_part -eq 2 -and $_.clause_start -eq $part.clause_start
            })
        } | Select-Object -First 1
    }
    $complexity = Get-LfoP143Dimension $hits 'complexity' $null
    $external = Get-LfoP143Dimension $hits 'external_need' $corroboration
    $authorization = if ($Pre.decision.reason -ceq 'user-no-external-sources') { 'DENIED_PROMPT_PROHIBITION' }
        elseif ($Pre.decision.requested_mode -ceq 'LOCAL') { 'DENIED_EXPLICIT_LOCAL' }
        elseif ($Protected) { 'DENIED_PROTECTED_SCOPE' }
        elseif ($Pre.decision.requested_mode -ceq 'FRONTIER') { 'EXPLICIT_FRONTIER' }
        else { 'AUTO_POLICY' }
    $proposal = switch -CaseSensitive ($external.flag) {
        'C' { 'FRONTIER' }
        'A' { 'LOCAL' }
        'B' { if ($hits | Where-Object { $_.group -ceq 'private-source' -and $_.context -ceq 'ACTIVE' }) { 'USER_CLARIFICATION' } }
    }
    $clock.Stop()
    [pscustomobject]@{ complexity=$complexity; external_need=$external; hits=$hits; hard_gate_evidence=$policy
        existing_decision=$Pre.decision; proposal=$proposal; authorization=$authorization
        routing_confidence_kind='HEURISTIC_SIGNAL_STRENGTH'; scan_truncated=$scope.truncated
        matcher_ms=$clock.Elapsed.TotalMilliseconds }
}

function Get-LfoP143Post($Registry, $Turn, [string]$Answer, [string]$SourceRef, $P142, [bool]$Usable) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $scope = Get-LfoP143TextScope $Answer
    $hits = if ($Usable) { @(Get-LfoP143Hits $Registry $scope 'POST' $SourceRef) }
    $active = @($hits | Where-Object context -CEQ 'ACTIVE')
    $positive = @($active | Where-Object group -CEQ 'external-gap')
    $negative = @($active | Where-Object group -CIn @('missing-private','clarification','local-conflict'))
    $findings = @($P142.findings | Where-Object { $null -ne $_ })
    $g2Clarification = @($findings | Where-Object kind -CIn @('PRIVATE_MEMORY_CONFLICT','USER_CLARIFICATION'))
    $scopedChecks = @($findings | Where-Object reason -CEQ 'displayed-arithmetic-equality')
    $pre = $Turn.pre
    $publicWarrant = $pre.external_need.flag -ceq 'C' -or
        ($findings | Where-Object kind -CEQ 'EXTERNAL_EVIDENCE_GAP')
    $proposal = $null
    $reason = 'insufficient-bound-evidence'
    if ($g2Clarification.Count) {
        $proposal = if ($g2Clarification[0].kind -ceq 'PRIVATE_MEMORY_CONFLICT') { 'LOCAL' } else { 'USER_CLARIFICATION' }
        $reason = 'p142-bound-local-evidence'
    } elseif ($publicWarrant -and ($positive.Count -or ($findings | Where-Object kind -CEQ 'EXTERNAL_EVIDENCE_GAP'))) {
        $proposal = 'FRONTIER'
        $reason = 'public-target-and-evidence-gap'
    } elseif ($negative.Count) {
        $proposal = if ($negative | Where-Object group -CIn @('missing-private','clarification')) { 'USER_CLARIFICATION' } else { 'LOCAL' }
        $reason = 'lexical-local-evidence-issue'
    } elseif ($Turn.model_route -ceq 'FRONTIER' -and $pre.authorization -like 'DENIED*') {
        $proposal = 'LOCAL'
        $reason = 'existing-user-or-scope-constraint'
    } elseif ($Turn.model_route -ceq 'FRONTIER' -and $pre.proposal) {
        $proposal = $pre.proposal
        $reason = 'pre-evidence-independent-of-model-route'
    } elseif ($scopedChecks.Count -or $P142.proposed_route -ceq 'LOCAL') {
        $proposal = 'LOCAL'
        $reason = 'p142-scoped-local-review'
    }
    $clock.Stop()
    [pscustomobject]@{ p142=$P142; hits=@($hits | Where-Object { $null -ne $_ }); positives=$positive
        negatives=$negative; proposal=$proposal; reason=$reason; authorization=$pre.authorization
        conflicting_evidence=($positive.Count -gt 0 -and ($negative.Count -gt 0 -or $g2Clarification.Count -gt 0))
        model_answer_present=($Usable -and ![string]::IsNullOrWhiteSpace($Answer))
        model_rationale=$null; scoped_answer_checks=$scopedChecks; scan_truncated=$scope.truncated
        matcher_ms=$clock.Elapsed.TotalMilliseconds }
}

function Add-LfoP143IndependentLabels($Registry, $Results, [string]$FixtureHash) {
    # Only the offline evaluator invokes this explicit label import. Online
    # observations, route choices and answers have no calibration write path.
    if ($FixtureHash -cnotmatch '^[0-9a-f]{64}$') { throw 'Expected an independent fixture SHA256.' }
    $db = $Registry.db
    Invoke-LfoSqliteExec $db 'BEGIN IMMEDIATE;'
    try {
        foreach ($result in $Results) {
            if ($result.fixture.split -cne 'held-out' -or !$result.fixture.label_basis) {
                throw 'Calibration requires independently labeled held-out fixtures.'
            }
            foreach ($dimension in @('complexity','external_need')) {
                $expected = $result.fixture.$dimension
                if ($expected -cnotin @('A','B','C')) { continue }
                foreach ($hit in $result.pre.$dimension.evidence) {
                    $sql = 'INSERT OR IGNORE INTO p143_calibration_label VALUES (?,?,?,?,?,?,?,?);'
                    Invoke-LfoSqliteNonQuery $db $sql @(
                        "P143-offline:${FixtureHash}:$($result.fixture.id)",$hit.group,$hit.rule_id,$hit.revision,
                        $dimension,$expected,$hit.$dimension,$result.fixture.label_basis)
                }
            }
        }
        Invoke-LfoSqliteExec $db 'COMMIT;'
    } catch {
        Invoke-LfoSqliteExec $db 'ROLLBACK;'
        throw
    }
}

function Save-LfoP143Observation($Session, $Turn) {
    $observation = [ordered]@{
        mode='OBSERVE'; pre=$Turn.pre; post=$Turn.post; model_route=$Turn.model_route
        dispatch=$Turn.dispatch; disposition=$Turn.disposition; routing=$Turn.routing
        answer_confidence=$Turn.answer_confidence; l0_binding=$Turn.l0_binding
    }
    if ($Turn.p143c) {
        $observation.p143c = $Turn.p143c
        $Turn.dispatch.authorization = $Turn.p143c.pre.authorization.kind
    }
    Invoke-LfoSqliteNonQuery $Session.registry.db 'INSERT INTO p143_observation VALUES (?,?,?,?);' @(
        $Session.id,$Turn.case_id,[DateTime]::UtcNow.ToString('o'),($observation | ConvertTo-Json -Depth 35 -Compress))
}

function New-LfoP143Turn($Session, [string]$Prompt, $Pre, $Gates, [bool]$Protected) {
    [pscustomobject]@{
        mode='OBSERVE'; case_id=$Session.case_id; prompt=$Prompt
        pre=(Get-LfoP143Pre $Session.registry $Prompt $Pre $Gates $Protected)
        model_route=$null; post=$null; routing=$null; dispatch=$null; disposition=$null
        answer_confidence='UNKNOWN'; delivered_answer=$null; external_evidence_status='NONE'
        l0_binding=$null; phases=@(); stage_sources=@(); runtime_errors=@()
        local_calls=(New-Object 'System.Collections.Generic.List[object]')
    }
}

function Complete-LfoP143Turn($Session, $Turn, $Routing, $Stages, $Answer, [string]$ExternalStatus, $L0Binding, $Errors) {
    $selected = $Routing.decisions[-1]
    $wouldCall = $Routing.execution.outcome -ceq 'SUPPRESSED'
    $proposal = if ($Turn.post.proposal) { $Turn.post.proposal } else { $Turn.pre.proposal }
    $agreement = if (!$proposal) { 'UNKNOWN' }
        elseif (($proposal -ceq 'FRONTIER') -eq $wouldCall) { 'AGREES' }
        else { 'DISAGREES' }
    $Turn.dispatch = [ordered]@{
        would_call=$wouldCall; suppressed=$wouldCall; actual_provider_invocations=0
        request_stage=$(if ($wouldCall) { $selected.stage })
        existing_reason=$selected.reason; existing_cause=$selected.cause_category
        evidence_ref=$selected.evidence_ref; authorization=$Turn.pre.authorization
        observer_proposal=$proposal; observer_agreement=$agreement
    }
    $Turn.disposition = if ($wouldCall) { 'DISPATCH_SUPPRESSED' }
        elseif ($Routing.execution.outcome -ceq 'FAILED') { 'WRAPPER_ERROR_DELIVERED' }
        elseif ($Routing.execution.outcome -ceq 'PARTIAL') { 'PARTIAL_ANSWER_DELIVERED' }
        elseif (![string]::IsNullOrWhiteSpace([string]$Answer)) { 'ANSWER_DELIVERED' }
        else { 'NO_ANSWER' }
    $Turn.routing = $Routing
    $Turn.delivered_answer = $Answer
    $Turn.external_evidence_status = $ExternalStatus
    $Turn.stage_sources = @($Stages)
    $Turn.l0_binding = $L0Binding
    $Turn.runtime_errors = @($Errors)
    $Turn.phases = @(Get-LfoTurnPhases)
    Save-LfoP143Observation $Session $Turn
    $Session.last_turn = $Turn
}
