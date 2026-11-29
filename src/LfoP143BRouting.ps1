# Experimental extension of the isolated P143 observer. No policy writes or provider calls.
function Initialize-LfoP143BRegistry($Baseline, [string]$RepoRoot, [string]$ExtensionPath) {
    $db = $Baseline.db
    $path = Join-Path $RepoRoot 'config/p143b-routing-patterns.json'
    $changes = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($ExtensionPath) {
        $changes += (Get-Content -LiteralPath $ExtensionPath -Raw -Encoding UTF8 | ConvertFrom-Json)
    }
    $latest = @{}
    foreach ($entry in $Baseline.active) { $latest[$entry.rule.rule_id] = $entry.rule }
    Invoke-LfoSqliteExec $db 'PRAGMA foreign_keys=ON; BEGIN IMMEDIATE;'
    try {
        Invoke-LfoSqliteExec $db (Get-Content -LiteralPath (Join-Path $RepoRoot 'schema/p143b-routing-calibration-v1.sql') -Raw -Encoding UTF8)
        foreach ($change in $changes) {
            $complexity = if ($change.complexity) { $change.complexity } else { 'U' }
            $weight = if ($complexity -ceq 'U') { 0.0 } else { $change.weight }
            $rule = [pscustomobject]@{
                rule_id=$change.id; revision=$change.revision; language=$change.language; phase=$change.phase
                polarity=$change.polarity; pattern=$change.pattern; match_type='bounded-token-regex'
                complexity=$complexity; external_need=$change.external_need; complexity_prior=$weight
                external_need_prior=$change.weight; semantic_reason=$change.reason; evidence_group=$change.group
                provenance=$(if ($change.provenance) { $change.provenance } else { 'P143B P143-only development, rulebook v1' }); enabled=1
            }
            $sql = 'INSERT OR IGNORE INTO p143_rule VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);'
            Invoke-LfoSqliteNonQuery $db $sql @($rule.PSObject.Properties | ForEach-Object Value)
            $latest[$rule.rule_id] = $rule
        }
        foreach ($rule in $latest.Values) {
            foreach ($dimension in @('complexity','external_need')) {
                if ($rule.$dimension -ceq 'U') { continue }
                # Heuristic match weights stay separate. Revisions start with a weak uniform prior.
                Invoke-LfoSqliteNonQuery $db 'INSERT OR IGNORE INTO p143b_engineering_prior VALUES (?,?,?,?,?,?);' @(
                    $rule.rule_id,$rule.revision,$dimension,1.0,1.0,'P143B uniform Beta(1,1), strength 2')
            }
        }
        Invoke-LfoSqliteExec $db 'COMMIT;'
    } catch {
        Invoke-LfoSqliteExec $db 'ROLLBACK;'
        throw
    }
    $active = @(foreach ($rule in ($latest.Values | Sort-Object rule_id)) {
        [pscustomobject]@{rule=$rule; regex=New-LfoP143Regex ('(?<![\p{L}\p{M}\p{N}_])(?:' + $rule.pattern + ')(?![\p{L}\p{M}\p{N}_])'); calibration=@()}
    })
    [pscustomobject]@{db=$db; active=$active; rows=@($active | ForEach-Object rule)}
}

function Add-LfoP143BCalibration($Registry, $Cases, [string]$CorpusHash, [scriptblock]$GetHits = ${function:Get-LfoP143BHits}) {
    if ($CorpusHash -cnotmatch '^[0-9a-f]{64}$') { throw 'Expected a calibration corpus digest.' }
    $db = $Registry.db
    Invoke-LfoSqliteExec $db 'BEGIN IMMEDIATE;'
    try {
        foreach ($case in $Cases) {
            if ($case.split -cne 'calibration' -or !$case.label_basis) { throw 'Only separately labeled calibration fixtures may be imported.' }
            $source = if ($case.phase -ceq 'PRE') { 'user' } else { 'calibration-answer' }
            $hits = @(& $GetHits $Registry $case.text $case.phase $source)
            foreach ($dimension in @('complexity','external_need')) {
                if ($case.$dimension -cnotin @('A','B','C')) { continue }
                foreach ($hit in (Get-LfoP143Dimension $hits $dimension $null).evidence) {
                    Invoke-LfoSqliteNonQuery $db 'INSERT OR IGNORE INTO p143b_independent_label VALUES (?,?,?,?,?,?,?,?,?);' @(
                        $CorpusHash,$case.id,$dimension,$hit.group,$hit.rule_id,$hit.revision,$case.$dimension,
                        $hit.$dimension,$case.label_basis)
                }
            }
        }
        Invoke-LfoSqliteExec $db 'COMMIT;'
    } catch {
        Invoke-LfoSqliteExec $db 'ROLLBACK;'
        throw
    }
}

function Get-LfoP143BCalibrationSnapshot($Registry, [string]$SessionId) {
    $db = $Registry.db
    $order = ' ORDER BY rule_id, revision, dimension;'
    Invoke-LfoSqliteExec $db 'BEGIN IMMEDIATE;'
    try {
        $row = @(Invoke-LfoSqliteQuery $db 'SELECT snapshot_json FROM p143b_session_snapshot WHERE session_id = ?;' @($SessionId))
        if (!$row.Count) {
            $posterior = @(Invoke-LfoSqliteQuery $db ('SELECT * FROM p143b_posterior' + $order))
            foreach ($summary in $posterior) {
                $summary | Add-Member -NotePropertyName standard_deviation -NotePropertyValue ([Math]::Sqrt($summary.variance))
                $summary | Add-Member -NotePropertyName evidence_status -NotePropertyValue $(if (!$summary.evaluated) {'PRIOR_ONLY'} elseif ($summary.evaluated -lt 5) {'SPARSE'} else {'OBSERVED'})
            }
            $snapshot = [pscustomobject]@{
                session_id=$SessionId
                engineering_priors=@(Invoke-LfoSqliteQuery $db ('SELECT * FROM p143b_engineering_prior' + $order))
                evidence_counts=@(Invoke-LfoSqliteQuery $db ('SELECT * FROM p143b_evidence_count' + $order))
                posterior=$posterior
                labels=@(Invoke-LfoSqliteQuery $db 'SELECT * FROM p143b_independent_label ORDER BY corpus_sha256,case_id,dimension,evidence_group;')
            }
            $json = ConvertTo-Json -InputObject $snapshot -Depth 12 -Compress
            Invoke-LfoSqliteNonQuery $db 'INSERT INTO p143b_session_snapshot VALUES (?,?,?);' @(
                $SessionId,[DateTime]::UtcNow.ToString('o'),$json)
        } else { $snapshot = ConvertFrom-Json -InputObject $row[0].snapshot_json }
        Invoke-LfoSqliteExec $db 'COMMIT;'
    } catch {
        Invoke-LfoSqliteExec $db 'ROLLBACK;'
        throw
    }
    foreach ($entry in $Registry.active) {
        $entry.calibration = @($snapshot.posterior | Where-Object {
            $_.rule_id -ceq $entry.rule.rule_id -and $_.revision -eq $entry.rule.revision
        })
    }
    $snapshot
}

function Get-LfoP143BHits($Registry, [string]$Text, [string]$Phase, [string]$SourceRef, $Scope) {
    if (!$Scope) { $Scope = Get-LfoP143TextScope $Text }
    # Split task transitions outside quoted data. Keep offsets tied to the original string.
    $extraBreaks = @([regex]::Matches($scope.folded,
        '(?i)\b(?:and\s+(?:also\s+)?then|and\s+(?=(?:find|verify|check|cite|tell|calculate|compare|who|what)\b)|a\s+(?=(?:najdi|over|zisti|cituj|spocitaj|povedz|kto|kolko)\b))') |
        Where-Object { $index = $_.Index; !($scope.quotes | Where-Object { $index -ge $_.Index -and $index -lt ($_.Index + $_.Length) }) })
    $scope.breaks = @($scope.breaks + $extraBreaks | Sort-Object Index,Length -Unique)
    foreach ($hit in (Get-LfoP143Hits $Registry $scope $Phase $SourceRef)) {
        if ($hit.context -cne 'ACTIVE') { $hit; continue }
        $end = $scope.text.Length
        foreach ($separator in $scope.breaks) {
            if ($separator.Index -ge ($hit.start + $hit.length)) { $end = $separator.Index; break }
        }
        $clause = $scope.folded.Substring($hit.clause_start,[Math]::Max(0,$end - $hit.clause_start)).Trim()
        $prefix = $scope.folded.Substring($hit.clause_start,$hit.start - $hit.clause_start)
        if ($prefix -match '(?i)^\s*(?:in\s+(?:19|20)\d{2}|back then|historically|the (?:archived|old) |v roku\s+(?:19|20)\d{2}|vtedy\b|archivny zaznam)\b[^:;]{0,110}$') {
            $hit.context = 'HISTORICAL_MENTION'
        } elseif ($Phase -ceq 'PRE' -and $hit.external_need -ceq 'C' -and $hit.group -cin @('public-live','public-freshness','public-lookup','independent-evidence')) {
            $requested = $clause -match '(?i)^\s*(?:[:,]\s*)?(?:(?:please|prosim|first|then|najprv|potom)[, ]+\s*)?(?:(?:could|can|would|will)\s+you\s+)?(?:how|what|which|where|when|who|is|are|has|have|find|give|show|tell|cite|consult|compare|use|verify|check|look up|search|independently verify|kto|co|aka|aky|ake|kedy|kde|kolko|je|su|najdi\p{L}*|zisti\p{L}*|uved\p{L}*|daj|ukaz|povedz|cituj|porovnaj|pouzi|over\p{L}*|vyhladaj\p{L}*|skontroluj\p{L}*|z nezavislych zdrojov over)\b'
            $queryFragment = !$prefix.Trim() -and $clause.Length -le 100 -and
                ($end -lt $scope.text.Length -and $scope.text[$end] -eq '?')
            if ((!$requested -and !$queryFragment) -or
                $clause -match '(?i)^\s*(?:what\s+(?:does|counts as)|define|explain what|co znamena|definuj|vysvetli pojem)\b') {
                $hit.context = 'REFERENCE_ONLY'
            }
        } elseif ($Phase -ceq 'PRE' -and $hit.group -ceq 'private-source' -and
            !($scope.p144b -and $clause -match '(?i)^\s*(?:reconcile|resolve|zosulad\p{L}*|vyries\p{L}*)\b') -and
            $clause -notmatch '(?i)^\s*(?:(?:could|can|would)\s+you\s+|please\s+|prosim\s+)?(?:read|summari[sz]e|show|open|use|list|find|compare|according to|what|which|spis|zhrn|otvor|precitaj|najdi|ukaz|pouzi|co|aky|ake)\b') {
            $hit.context = 'REFERENCE_ONLY'
        } elseif ($Phase -ceq 'POST' -and $hit.group -ceq 'external-gap' -and
            $clause -match '(?i)\b(?:private|internal|unshared|sukromn\p{L}*|intern\p{L}*)\s+(?:data|records?|notes?|udaj\p{L}*|dat\p{L}*|zaznam\p{L}*|poznam\p{L}*)\b') {
            $hit.context = 'PRIVATE_TARGET'
        }
        $hit
    }
}

function Get-LfoP143BPre($Registry, [string]$Prompt, $P143Pre) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $hits = @(Get-LfoP143BHits $Registry $Prompt 'PRE' 'user')
    $complexity = Get-LfoP143Dimension $hits 'complexity' $null
    $need = Get-LfoP143Dimension $hits 'external_need' $null
    $proposal = switch -CaseSensitive ($need.flag) {
        'C' { 'FRONTIER' }
        'A' { 'LOCAL' }
        'B' { 'USER_CLARIFICATION' }
    }
    $watch.Stop()
    [pscustomobject]@{
        complexity=$complexity; external_need=$need; proposal=$proposal; hits=$hits
        authorization=$P143Pre.authorization; hard_gate_evidence=$P143Pre.hard_gate_evidence
        scan_truncated=($Prompt.Length -gt 4096); matcher_ms=$watch.Elapsed.TotalMilliseconds
    }
}

function Get-LfoP143BPost($Registry, $Turn, [string]$Answer, [string]$SourceRef, $P142, [bool]$Usable, $Scope) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $integrated = $null -ne $Turn.pre_mode
    $pre = if ($integrated -and $Turn.post_context) { $Turn.post_context } elseif ($integrated) { $Turn.pre } else { $Turn.p143b.pre }
    $inheritedNeed = if ($integrated) { $pre.external_need } else { $pre.external_need.flag }
    $hits = @(if ($Usable -and $SourceRef) { Get-LfoP143BHits $Registry $Answer 'POST' $SourceRef $Scope })
    $active = @($hits | Where-Object context -CEQ 'ACTIVE')
    $positive = @($active | Where-Object group -CEQ 'external-gap')
    $negative = @($active | Where-Object group -CIn @('missing-private','clarification','local-conflict'))
    if ($pre.hits | Where-Object { $_.group -ceq 'describe-conflict' -and $_.context -ceq 'ACTIVE' }) {
        $negative = @($negative | Where-Object group -CNE 'local-conflict')
    }
    $localFindings = @($P142.findings | Where-Object kind -CIn @('PRIVATE_MEMORY_CONFLICT','USER_CLARIFICATION'))
    $scopedChecks = @($P142.findings | Where-Object reason -CEQ 'displayed-arithmetic-equality')
    $inherited = @($P142.findings | Where-Object kind -CEQ 'EXTERNAL_EVIDENCE_GAP')
    $corroboration = @()
    $newEvidence = $positive
    if ($inheritedNeed -ceq 'C') {
        # Target identity is uncertain across stages. Credit one public warrant per turn.
        $corroboration = $positive
        $newEvidence = @()
    }
    $proposal = $null
    $status = 'UNKNOWN'
    if ($positive.Count -and ($negative.Count -or $localFindings.Count)) { $status = 'CONFLICT' }
    elseif ($negative.Count -or $localFindings.Count) {
        $status = 'LOCAL_EVIDENCE_GAP'
        $proposal = if (($negative | Where-Object group -CIn @('missing-private','clarification')) -or
            ($localFindings | Where-Object kind -CEQ 'USER_CLARIFICATION')) { 'USER_CLARIFICATION' } else { 'LOCAL' }
    } elseif ($newEvidence.Count) { $status = 'NEW_PUBLIC_GAP'; $proposal = 'FRONTIER' }
    elseif ($corroboration.Count -or $inherited.Count) { $status = 'INHERITED_PUBLIC_GAP' }
    elseif ($active | Where-Object group -CEQ 'uncertainty') { $status = 'GENERIC_UNCERTAINTY' }
    $watch.Stop()
    [pscustomobject]@{
        status=$status; proposal=$proposal; hits=$hits; new_public_evidence=$newEvidence
        pre_corroboration=$corroboration; inherited_p142=$inherited; local_gap_evidence=$negative
        bound_local_findings=$localFindings; scoped_answer_checks=$scopedChecks; authorization=$pre.authorization
        usable_bound_answer=($Usable -and $SourceRef -and ![string]::IsNullOrWhiteSpace($Answer))
        before_model_handoff=($Turn.model_route -ceq 'FRONTIER'); scan_truncated=($Answer.Length -gt 4096)
        matcher_ms=$watch.Elapsed.TotalMilliseconds
    }
}

function New-LfoP143BObservation($Experiment, $P143Turn, $Pre) {
    [pscustomobject]@{
        mode='OBSERVE'; variant=$Experiment.variant; counterfactual=$Experiment.counterfactual
        original_pre=$Pre.decision; pre=(Get-LfoP143BPre $Experiment.registry $P143Turn.prompt $P143Turn.pre)
        post=$null; model_rationale=$null; whole_answer_confidence='UNKNOWN'
    }
}

function Get-LfoP143BReasonCategories {
    @('PUBLIC_EVIDENCE','CURRENT_INFORMATION','STRONGER_REASONING','PRIVATE_SOURCE','USER_CLARIFICATION','LOCAL_SUFFICIENT','OTHER','UNKNOWN')
}

function Add-LfoP143BRationaleFormat($Format) {
    $Format.properties.routing_reason = @{type='string'; enum=@(Get-LfoP143BReasonCategories)}
    $Format.properties.routing_rationale = @{type='string'; maxLength=160}
    $Format.required += @('routing_reason','routing_rationale')
}

function Add-LfoP143BRationaleInstruction($Messages) {
    $instruction = 'For the selected route, include routing_reason and one short routing_rationale (maximum 160 characters). State the task feature relevant to the route in one sentence. Use UNKNOWN when unclear. Do not change route criteria or put this explanation in answer.'
    foreach ($message in $Messages) {
        if ($message.role -ceq 'system') {
            @{role='system';content=([string]$message.content + [Environment]::NewLine + $instruction)}
        } else { $message }
    }
}

function Get-LfoP143BModelRationale($Object) {
    if ($Object.routing_reason -isnot [string] -or $Object.routing_reason -cnotin @(Get-LfoP143BReasonCategories) -or
        $Object.routing_rationale -isnot [string] -or [string]::IsNullOrWhiteSpace($Object.routing_rationale) -or $Object.routing_rationale.Length -gt 160) {
        throw 'Invalid experimental routing reason or rationale.'
    }
    [pscustomobject]@{category=$Object.routing_reason; text=$Object.routing_rationale; provenance='MODEL_SELF_REPORT'}
}
