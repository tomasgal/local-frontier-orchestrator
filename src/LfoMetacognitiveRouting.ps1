function Initialize-LfoMetacognitiveRegistry([string]$DatabasePath, [string]$RepositoryRoot) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $heap = [GC]::GetTotalMemory($false)
    $workingSet = [Diagnostics.Process]::GetCurrentProcess().WorkingSet64
    $baseline = Initialize-LfoP143Registry $DatabasePath $RepositoryRoot
    try {
        $registry = Initialize-LfoP143BRegistry $baseline $RepositoryRoot (Join-Path $RepositoryRoot 'config/p143c-routing-patterns.json')
        $frozen = Get-Content -LiteralPath (Join-Path $RepositoryRoot 'config/l1m-calibration.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $snapshotId = 'P143C-' + $frozen.calibration_sha256
        $db = $baseline.db
        if (!(Invoke-LfoSqliteQuery $db 'SELECT session_id FROM p143b_session_snapshot WHERE session_id=?;' @($snapshotId))) {
            Invoke-LfoSqliteExec $db 'BEGIN IMMEDIATE;'
            try {
                foreach ($label in $frozen.labels) {
                    Invoke-LfoSqliteNonQuery $db 'INSERT OR IGNORE INTO p143b_independent_label VALUES (?,?,?,?,?,?,?,?,?);' @(
                        $label.corpus_sha256,$label.case_id,$label.dimension,$label.evidence_group,$label.rule_id,
                        $label.revision,$label.expected,$label.predicted,$label.provenance)
                }
                Invoke-LfoSqliteExec $db 'COMMIT;'
            } catch {
                Invoke-LfoSqliteExec $db 'ROLLBACK;'
                throw
            }
        }
        $snapshot = Get-LfoP143BCalibrationSnapshot $registry $snapshotId
        # New qualitative evidence has no empirical labels. The frozen SQLite
        # calibration above continues to describe its original rules.
        $admission = [pscustomobject]@{
            rule_id='P144B-ADMISSION-EN'; revision=1; phase='PRE'; polarity='POSITIVE'
            pattern='does\s+the\s+[^.!?;]{1,75}\b(?:museum|gallery|zoo|aquarium)\s+accept\s+(?:the\s+)?[^.!?;]{1,48}\b(?:card|pass)\s+for\s+admission'
            evidence_group='admission-policy'; semantic_reason='Named venue and pass admission policy'
            complexity='U'; external_need='C'; complexity_prior=0; external_need_prior=0
        }
        $active = @($registry.active) + @([pscustomobject]@{rule=$admission; regex=(New-LfoP143Regex ('\b(?:' + $admission.pattern + ')\b')); calibration=@()})
        # Cost-only markers share the existing matcher but never change dispatch.
        $workRules=foreach($spec in @(
            @{group='exact-attribute';flag='A';pattern="$script:LfoSpeedQualifier speed|maximalna rychlost|date of birth|datum narodenia|population|pocet obyvatelov"},
            @{group='joint-reasoning';flag='C';pattern="$script:LfoCompareVerbs|analy[sz]e|synthesi[sz]e|reconcile|analyzuj|viacer\w*"}
        )){
            $rule=[pscustomobject]@{rule_id=('G23-'+$spec.group);revision=1;phase='PRE';polarity='POSITIVE'
                evidence_group=$spec.group;semantic_reason=$spec.group;complexity=$spec.flag;external_need='U'
                complexity_prior=0.8;external_need_prior=0}
            [pscustomobject]@{rule=$rule;regex=(New-LfoP143Regex ('\b(?:'+$spec.pattern+')\b'));calibration=@()}
        }
        $clock.Stop()
        [pscustomobject]@{
            active=$active; workRules=$workRules; snapshot=$snapshot; calibration_sha256=$frozen.calibration_sha256
            initialize_ms=$clock.Elapsed.TotalMilliseconds; database_bytes=(Get-Item -LiteralPath $DatabasePath).Length
            managed_heap_delta_bytes=([GC]::GetTotalMemory($false)-$heap)
            working_set_delta_bytes=([Diagnostics.Process]::GetCurrentProcess().WorkingSet64-$workingSet)
        }
    } finally { Close-LfoSqliteDatabase $baseline.db }
}

function New-LfoMetacognitiveTurn($Registry, $Settings, [string]$Prompt, $Original, $Gates, $Scope, $Authority, $ScopedEvidence) {
    if (!$Registry) { return }
    $pre = if ($Settings.PreMode -ne 'OFF') {
        if ($ScopedEvidence) { $ScopedEvidence } else { Get-LfoP143CPre $Registry $Prompt $Original $Gates '' $false $Scope $Authority -Integrated }
    } else {
        [pscustomobject]@{action='NOT_EVALUATED'; external_need='U'; complexity=$null; hits=@(); clauses=@()
            authorization=$Authority; dispatch_authorized=($Authority.kind -cnotlike 'DENIED*' -and
                ($Authority.kind -cne 'SCOPED_PROHIBITION' -or $ScopedEvidence.dispatch_authorized))
            scan_truncated=$Scope.truncated}
    }
    $work=@($pre.hits)
    if ($Registry.workRules -and !$pre.scan_truncated -and $Settings.PreMode -ne 'OFF') {
        $work+=@(Get-LfoP143BHits @{active=$Registry.workRules} $Prompt PRE user $Scope)
    }
    $dimension=Get-LfoP143Dimension $work complexity $null
    $difficulty=if ($pre.scan_truncated) {'U'} elseif ('C' -cin $dimension.signal_flags) {'C'} else {$dimension.flag}
    [ordered]@{
        work=[ordered]@{complexity=$difficulty;external_need=$pre.external_need;residual=$difficulty}
        pre_mode=$Settings.PreMode; post_mode=$Settings.PostMode; calibration_sha256=$Registry.calibration_sha256
        pre=$pre; post=$null; post_context=$null; model_route=$null; pre_applied=$null; post_applied=$null
        local_recovery_calls=0; local_recovery_success=$null
    }
}

function Get-LfoSourceClarification($Evidence, $Context) {
    if (!$Evidence -or $Evidence.scan_truncated) { return }
    $emptyHistory = $Context.RecentMessages.Count -eq 1 -and !$Context.RetrievedOldData -and
        !$Context.L2EvidenceText -and !$Context.L1StateText -and !$Context.L1PendingNotes.Count
    foreach ($clause in $Evidence.clauses) {
        if ($clause.state -cne 'UNRESOLVED_REFERENCE') { continue }
        $text = ConvertTo-LfoP143FoldedText $clause.text
        if ($clause.binding -ceq 'UNBOUND' -and $emptyHistory) {
            if ($text -match '^\s*(?:je|su|bude|bol|ako|co)\b') { return 'Ktoré miesto alebo objekt máte na mysli?' }
            return 'Which place or entity do you mean?'
        }
        if ($clause.binding -ceq 'USER_SOURCE' -and ($emptyHistory -or
            $text -match '\b(?:missing|unshared|unattached|neprilozen\w*|chybajuc\w*)\b') -and
            $clause.text -notmatch '[:=]\s*\S') {
            if ($text -match '\b(?:moj\w*|nas\w*|neprilozen\w*|sukromn\w*)\b') {
                return 'Prosím, poskytnite zdroj alebo jeho relevantnú časť.'
            }
            return 'Please provide the source or the relevant excerpt.'
        }
    }
}
