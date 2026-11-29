[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RunDirectory,
    [string]$ExportDirectory = 'C:\Transfer\Export\LFO'
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$run = [IO.Path]::GetFullPath($RunDirectory)
function Read-P143Json([string]$RelativePath) {
    $parsed = Get-Content -LiteralPath (Join-Path $run $RelativePath) -Raw -Encoding UTF8 | ConvertFrom-Json
    return ,$parsed
}
$offline = Read-P143Json 'offline.json'
$live = @(Get-Content -LiteralPath (Join-Path $run 'live.jsonl') -Encoding UTF8 | ForEach-Object { ConvertFrom-Json -InputObject $_ })
$metadata = Read-P143Json 'metadata.json'
$patterns = Read-P143Json 'patterns.json'
$calibration = Read-P143Json 'calibration.json'
$testRuns = Read-P143Json 'regressions/results.json'
$expectedLive = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/p143/live.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($fixture in @('offline-held-out','live')) {
    $sha = (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot "fixtures/p143/$fixture.json") -Algorithm SHA256).Hash.ToLowerInvariant()
    $expected = if ($fixture -ceq 'live') { $metadata.live_fixture_sha256 } else { $metadata.offline_fixture_sha256 }
    if ($sha -cne $expected) { throw "Fixture changed since execution: $fixture" }
}
if ($metadata.failure -or $live.Count -ne $expectedLive.Count -or $offline.Count -ne 72 -or
    $metadata.observation_count -ne $live.Count) { throw 'The benchmark session is incomplete.' }

function Measure-P143Matrix($Rows, [string]$Dimension, [string[]]$Order, [scriptblock]$Prediction) {
    $table = [ordered]@{}
    foreach ($expected in $Order) {
        $table[$expected] = [ordered]@{}
        foreach ($predicted in $Order) { $table[$expected][$predicted] = 0 }
    }
    $details = @(foreach ($case in $Rows) {
        $expected = [string]$case.fixture.$Dimension
        $predicted = [string](& $Prediction $case)
        if ($expected -cnotin $Order -or $predicted -cnotin $Order) { throw "Invalid matrix label for $($case.fixture.id)." }
        $table[$expected][$predicted]++
        [pscustomobject]@{id=$case.fixture.id; expected=$expected; predicted=$predicted}
    })
    [pscustomobject]@{
        axis='rows=independent expected, columns=observed or projected'; labels=$Order; counts=$table
        population=$Rows.Count
        predicted_unknown=@($details | Where-Object predicted -CEQ 'U').Count
        expected_unknown=@($details | Where-Object expected -CEQ 'U').Count
        known_expected_abstentions=@($details | Where-Object { $_.predicted -ceq 'U' -and $_.expected -cne 'U' } | ForEach-Object id)
        false_positive_escalation=@($details | Where-Object { $_.predicted -ceq 'YES' -and $_.expected -ceq 'NO' } | ForEach-Object id)
        false_negative_escalation=@($details | Where-Object { $_.predicted -ceq 'NO' -and $_.expected -ceq 'YES' } | ForEach-Object id)
        details=$details
    }
}
function ConvertTo-P143EscalationLabel([string]$Route) {
    switch -CaseSensitive ($Route) {
        'FRONTIER' { 'YES' }
        'LOCAL' { 'NO' }
        'USER_CLARIFICATION' { 'NO' }
        default { 'U' }
    }
}
function Measure-P143Latency([double[]]$Values) {
    $sorted = @($Values | Sort-Object)
    if (!$sorted.Count) { return $null }
    [pscustomobject]@{ n=$sorted.Count; min_ms=$sorted[0]
        p50_ms=$sorted[[int][Math]::Ceiling($sorted.Count * .50) - 1]
        p95_ms=$sorted[[int][Math]::Ceiling($sorted.Count * .95) - 1]
        max_ms=$sorted[-1] }
}

$dimensions = @('A','B','C','U')
$escalation = @('NO','YES','U')
$offlineMetrics = [ordered]@{
    existing_pre_complexity=(Measure-P143Matrix $offline 'complexity' $dimensions { 'U' })
    existing_pre_external_need=(Measure-P143Matrix $offline 'external_need' $dimensions {
        param($c) if ($c.pre.hard_gate_evidence.Count -gt 0 -or $c.pre.existing_decision.cause_category -ceq 'POLICY') { 'C' } else { 'U' }
    })
    shadow_pre_complexity=(Measure-P143Matrix $offline 'complexity' $dimensions { param($c) $c.pre.complexity.flag })
    shadow_pre_external_need=(Measure-P143Matrix $offline 'external_need' $dimensions { param($c) $c.pre.external_need.flag })
    existing_direct_pre_escalation=(Measure-P143Matrix $offline 'escalation' $escalation {
        param($c) ConvertTo-P143EscalationLabel $c.pre.existing_decision.selected_route
    })
    shadow_pre_escalation=(Measure-P143Matrix $offline 'escalation' $escalation {
        param($c) ConvertTo-P143EscalationLabel $c.pre.proposal
    })
}
$liveMetrics = [ordered]@{
    existing_pre_complexity=(Measure-P143Matrix $live 'complexity' $dimensions { 'U' })
    existing_pre_external_need=(Measure-P143Matrix $live 'external_need' $dimensions {
        param($c) if ($c.turn.pre.hard_gate_evidence.Count -gt 0 -or $c.turn.pre.existing_decision.cause_category -ceq 'POLICY') { 'C' } else { 'U' }
    })
    shadow_pre_complexity=(Measure-P143Matrix $live 'complexity' $dimensions { param($c) $c.turn.pre.complexity.flag })
    shadow_pre_external_need=(Measure-P143Matrix $live 'external_need' $dimensions { param($c) $c.turn.pre.external_need.flag })
    existing_direct_pre_escalation=(Measure-P143Matrix $live 'escalation' $escalation {
        param($c) ConvertTo-P143EscalationLabel $c.turn.pre.existing_decision.selected_route
    })
    shadow_pre_escalation=(Measure-P143Matrix $live 'escalation' $escalation {
        param($c) ConvertTo-P143EscalationLabel $c.turn.pre.proposal
    })
    model_escalation_when_valid_route=(Measure-P143Matrix @($live | Where-Object { $_.turn.model_route }) 'escalation' $escalation {
        param($c) ConvertTo-P143EscalationLabel $c.turn.model_route
    })
    existing_pre_or_model_would_dispatch=(Measure-P143Matrix $live 'escalation' $escalation {
        param($c) if ($c.turn.dispatch.would_call) { 'YES' } else { 'NO' }
    })
    shadow_final_escalation=(Measure-P143Matrix $live 'escalation' $escalation {
        param($c) ConvertTo-P143EscalationLabel $c.turn.dispatch.observer_proposal
    })
}

$sourceRows = @(Get-ChildItem -LiteralPath (Join-Path $run 'data/logs') -Filter 'conversation-*.jsonl' -File |
    ForEach-Object { Get-Content -LiteralPath $_.FullName -Encoding UTF8 } |
    ForEach-Object { ConvertFrom-Json -InputObject $_ } | Where-Object event -CEQ 'turn')
$localCalls = @(foreach ($case in $live) { foreach ($call in $case.turn.local_calls) { $call } })
$direct = @($live | Where-Object { $_.turn.dispatch.request_stage -ceq 'PRE' })
$post = @($live | Where-Object { $_.turn.dispatch.request_stage -ceq 'POST' })
$suppressed = @($live | Where-Object { $_.turn.dispatch.suppressed })
$delivered = @($live | Where-Object { $_.turn.l0_binding })
$localRest = [IO.File]::ReadAllLines((Join-Path $run 'ollama.stdout.log'))
$localChat = @($localRest | Where-Object { $_ -match '\[GIN\].*\| POST\s+"/api/chat"' })
$unexpectedRest = @($localRest | Where-Object {
    $_ -match '\[GIN\]' -and $_ -notmatch '\|\s+127\.0\.0\.1\s+\| (?:GET\s+"/api/(?:version|tags|ps)"|POST\s+"/api/(?:show|chat)")$'
})
$serverDiagnostics = [IO.File]::ReadAllLines((Join-Path $run 'ollama.stderr.log'))
$cloudDisabled = [bool]($serverDiagnostics | Where-Object { $_ -like '*Ollama cloud disabled: true*' })
$gpuOffload = @($serverDiagnostics | Where-Object { $_ -match 'offloaded \d+/\d+ layers to GPU' })
if ($direct.Count -ne 8 -or ($direct | Where-Object { $_.turn.local_calls.Count -gt 0 }) -or
    $sourceRows.Count -ne $delivered.Count -or $localCalls.Count -ne $localChat.Count -or
    $unexpectedRest.Count -or !$cloudDisabled -or !$gpuOffload.Count -or
    $metadata.blocked_handoff_entries -ne 0 -or $metadata.blocked_provider_entries -ne 0 -or
    $metadata.actual_frontier_provider_invocations -ne 0) { throw 'P143 transport or persistence audit failed.' }
foreach ($case in $suppressed) {
    if ($null -ne $case.turn.delivered_answer -or $case.turn.l0_binding -or
        ($case.turn.stage_sources | Where-Object { $_.actor -cin @('FRONTIER','FINAL') })) {
        throw "Suppression persistence boundary failed at $($case.fixture.id)."
    }
}
foreach ($case in $delivered) {
    $binding = $case.turn.l0_binding
    $source = $sourceRows | Where-Object { $_.turn_id -eq $binding.turn_id -and $_.epoch -eq $binding.epoch }
    if (!$source -or $source.user -cne $case.fixture.prompt -or $source.assistant -cne $case.turn.delivered_answer -or
        $source.route -cne 'LOCAL' -or $source.external_evidence_status -cne 'NONE') {
        throw "Delivered L0 provenance failed at $($case.fixture.id)."
    }
}
if ($live | Where-Object { $_.turn.dispatch.actual_provider_invocations -ne 0 -or $_.turn.external_evidence_status -cne 'NONE' }) {
    throw 'A scenario reported external invocation or evidence.'
}

$performance = [ordered]@{
    sqlite=$patterns.initialization
    offline_pre=(Measure-P143Latency @($offline | ForEach-Object { $_.pre.matcher_ms }))
    live_pre=(Measure-P143Latency @($live | ForEach-Object { $_.turn.pre.matcher_ms }))
    live_post=(Measure-P143Latency @($live | Where-Object { $_.turn.post } | ForEach-Object { $_.turn.post.matcher_ms }))
    total_local_inference_attempts=$localCalls.Count
    successful_local_inferences=@($localCalls | Where-Object success).Count
    local_endpoint_chat_requests=$localChat.Count
    phase_counts=@($localCalls | Group-Object phase | ForEach-Object { [ordered]@{phase=$_.Name; count=$_.Count} })
    local_model_only_counterfactual_probes=0
}
$audit = [ordered]@{
    direct_pre_suppressions=@($direct | ForEach-Object { $_.fixture.id })
    post_model_suppressions=@($post | ForEach-Object { $_.fixture.id })
    suppressed_count=$suppressed.Count; persisted_l0_deliveries=$sourceRows.Count
    actual_frontier_provider_invocations=0; actual_external_calls=0
    guard_fallback_handoff_entries=$metadata.blocked_handoff_entries
    guard_fallback_provider_entries=$metadata.blocked_provider_entries
    service_cloud_disabled_confirmed=$cloudDisabled; gpu_offload_lines=$gpuOffload
    unexpected_ollama_requests=$unexpectedRest; loopback_chat_requests=$localChat.Count
    checked_suppressions=$true; checked_l0_bindings=$true
}
$base = (git -C $repo rev-parse HEAD).Trim()
$branch = (git -C $repo branch --show-current).Trim()
$paths = @(git -C $repo status --porcelain --untracked-files=all | ForEach-Object {
    [ordered]@{path=$_.Substring(3); status=$_.Substring(0,2).Trim()
        sha256=(Get-FileHash -LiteralPath (Join-Path $repo $_.Substring(3)) -Algorithm SHA256).Hash.ToLowerInvariant()}
})
$limitations = @(
    'Fixture labels were written before evaluation from task semantics. They were not drawn from model decisions or verified by a second human annotator.'
    'A lexical register can miss indirect freshness, misread a mention with no recognized scope marker, or identify an external action without its missing referent. No held-out failure was used to revise the matcher.'
    'Missing evidence produces U when no supported flag is available. The benchmark leaves empirical calibration frozen at the beginning of the session.'
    'Pattern matching scans 4,096 UTF-16 code units and retains up to eight matches per pattern. Accent folding handles precomposed Latin letters and does not normalize decomposed input into new source coordinates.'
    'The GPU alias in installation settings was absent from the owned server inventory. The runner applied GPU 8192/99 to the pinned base alias and measured actual residency.'
    'The isolated GPU run kept legacy L4 transport disabled. Local L4 provenance regressions used separate isolated SurrealDB fixtures. No legacy capsule files were changed.'
    'The inherited L4 P1 capsule test failed on both the working copy and an untouched HEAD archive because the rule bytes do not match the locked SHA256.'
    'The exported model response is the response object from the runtime transport. The model message and thinking strings are preserved. Raw HTTP framing is outside this capture.'
    'Only P142 source-bound checks support a scoped answer assessment. The benchmark did not grade all delivered answers for factual accuracy.'
)
$result = [ordered]@{
    schema='lfo-p143-results-v1'; repository=$repo; branch=$branch; base_commit=$base; modified_files=$paths
    profile=$metadata.profile; session_id=$metadata.session_id
    fixture_sha256=[ordered]@{offline_held_out=$metadata.offline_fixture_sha256; live=$metadata.live_fixture_sha256}
    development_controls='tests/Test-LfoP143.ps1'
    audit=$audit; performance=$performance; calibration=$calibration
    regression_results=$testRuns; limitations=$limitations
    offline=[ordered]@{metrics=$offlineMetrics; cases=$offline}
    live=[ordered]@{metrics=$liveMetrics; cases=$live}
}
$patternExport = [ordered]@{
    schema='lfo-p143-pattern-registry-v1'; sqlite_schema_version=$patterns.schema_version
    initial_registry=$patterns.initial_registry; existing_hard_gates=$patterns.hard_gates
    existing_hard_gate_source=$patterns.hard_gate_source; initialization=$patterns.initialization
    initial_empirical_calibration=$patterns.initial_calibration
    independent_fixture_calibration=$calibration
    calibration_missing_means='UNKNOWN'
}

function Format-P143IdList($Values) {
    if (!$Values.Count) { return 'none' }
    return ($Values -join ', ')
}
function Format-P143MetricLine([string]$Title, $Metric) {
    $rows = @($Metric.labels | ForEach-Object {
        $expected = $_
        ($Metric.labels | ForEach-Object { $Metric.counts.$expected.$_ }) -join ','
    })
    "| $Title | $($rows -join ' / ') | $($Metric.predicted_unknown)/$($Metric.population) | $($Metric.expected_unknown) |"
}
function Format-P143MetricTable([string]$Title, $Metrics, [string]$LabelOrder, [string]$KeyPattern) {
    "### $Title"
    ''
    "Rows are independent expected labels. Columns are the measured or projected labels. Each uses order **$LabelOrder**."
    ''
    '| Comparator | Matrix rows | Predicted U | Expected U |'
    '|---|---|---:|---:|'
    foreach ($key in $Metrics.Keys) {
        if ($key -match $KeyPattern) { Format-P143MetricLine ($key.Replace('_',' ')) $Metrics[$key] }
    }
    ''
}
function Format-P143Latency([string]$Name, $Metric) {
    '| {0} | {1} | {2:F3} | {3:F3} | {4:F3} | {5:F3} |' -f $Name,$Metric.n,$Metric.min_ms,$Metric.p50_ms,$Metric.p95_ms,$Metric.max_ms
}

$report = @(
    '# LFO G10 P143 Metacognitive Routing Register'
    ''
    "P143 ran in OBSERVE mode on branch **$branch** from commit **$base**. The isolated benchmark evaluated 72 held-out offline cases and 36 live scenarios. **Actual FRONTIER provider invocations and external calls both equaled zero.**"
    ''
    "The production decision path would have dispatched $($suppressed.Count) live turns. P143 suppressed all of them before payload construction, including $($direct.Count) direct PRE decisions with zero preliminary model calls and $($post.Count) model-requested POST decisions. The $($sourceRows.Count) delivered LOCAL turns were verified against their L0 bindings. Suppressed turns had no delivered answer or L0 answer record."
    ''
    '## Routing and persistence'
    ''
    'P143 adds a transient metacognitive record to the existing L1 turn context. Durable STATE, PENDING, conversational records, and L2 fact operations continue through their existing interfaces. P143 uses additive SQLite tables for 34 versioned bilingual rules, routing observations, and independent labels. The session loaded one in-memory rule and calibration snapshot. The observer contributes no prompt text, lookup, or additional inference.'
    ''
    'Complexity and ExternalNeed use A, B, C, and U independently. Heuristic weights describe signal strength. Whole-answer confidence remains unknown. Scoped P142 checks retain the check and its source spans. PRE hits refer to exact user substrings. A POST hit on a model-requested FRONTIER response refers to the decoded answer field of the referenced initial response stage. A delivered-answer hit refers to the assistant answer before wrapper annotation.'
    ''
    '## Evaluation'
    ''
    'The offline set has 24 positive, 24 negative, and 24 ambiguous or conflicting cases. The live set has 24 ordinary AUTO scenarios, eight expected direct PRE scenarios, and four explicit LOCAL scenarios, including an anchored prohibition entered in AUTO. Labels were specified before execution and include reasons. Escalation labels measure evidence need independently of authorization.'
    ''
    'The inherited PRE policy has no Complexity output. For the ExternalNeed comparison the report projects matched hard gates to C and remaining cases to U. The direct PRE escalation comparator describes immediate FRONTIER dispatch. A LOCAL first pass can still ask for FRONTIER later. A shadow candidate is measured separately from its authorization and U is a separate abstention.'
    ''
    (Format-P143MetricTable 'Offline dimensions' $offlineMetrics 'A, B, C, U' 'complexity|external_need')
    (Format-P143MetricTable 'Offline escalation' $offlineMetrics 'NO, YES, U' 'escalation')
    (Format-P143MetricTable 'Live dimensions' $liveMetrics 'A, B, C, U' 'complexity|external_need')
    (Format-P143MetricTable 'Live escalation' $liveMetrics 'NO, YES, U' 'escalation|dispatch')
    '### Escalation errors'
    ''
    '| Comparator | False positive IDs | False negative IDs | Known labels with U |'
    '|---|---|---|---|'
    $(foreach ($pair in @(@{label='Offline'; metrics=$offlineMetrics},@{label='Live';metrics=$liveMetrics})) {
        foreach ($key in $pair.metrics.Keys) {
            if ($key -notmatch 'escalation|dispatch') { continue }
            $item = $pair.metrics[$key]
            "| $($pair.label) $($key.Replace('_',' ')) | $(Format-P143IdList $item.false_positive_escalation) | $(Format-P143IdList $item.false_negative_escalation) | $(Format-P143IdList $item.known_expected_abstentions) |"
        }
    })
    ''
    'The inherited direct PRE decisions for p07 and p08 escalated quoted translation and summarization content. P143 proposed LOCAL on both. The live observer proposed FRONTIER on a14 because "primary source" appeared in a follow-on definition request. It abstained on the implicit current facts in a10 and a11, which the model answered locally. The ambiguous external target in a22 still elicited a model-requested FRONTIER route. The four explicit LOCAL cases produced no dispatch, including l01 and l03, which needed fresh evidence.'
    ''
    "Live model calls used **$($metadata.profile.requested_alias)**, Ollama **$($metadata.profile.ollama_version)**, on **$($metadata.profile.host)** under Windows PowerShell **$($metadata.profile.powershell)**. The pinned digest was $($metadata.profile.model.digest). All four residency samples reported 8,192 tokens and $($metadata.profile.gpu_residency_samples[0].size_vram_bytes) bytes in VRAM. The server logged full layer offload and cloud disabled. Generation used think off, temperature 0.10 and num_predict 1024 for the main answer. The log independently recorded **$($localChat.Count)** loopback chat requests against **$($localCalls.Count)** runtime inference attempts. No counterfactual probes were run."
    ''
    '## Performance and calibration'
    ''
    '| Measurement | Samples | Minimum ms | Median ms | P95 ms | Maximum ms |'
    '|---|---:|---:|---:|---:|---:|'
    (Format-P143Latency 'Offline PRE matcher' $performance.offline_pre)
    (Format-P143Latency 'Live PRE matcher' $performance.live_pre)
    (Format-P143Latency 'Live POST matcher' $performance.live_post)
    ''
    ('SQLite initialization took {0:F2} ms. Initialization changed the GC-managed heap by {1:N0} bytes and process working set by {2:N0} bytes. These are process measurements that include SQLite interop and initialization overhead.' -f
        $patterns.initialization.milliseconds,$patterns.initialization.managed_heap_delta_bytes,$patterns.initialization.working_set_delta_bytes)
    ''
    "The initial registry had zero empirical counts. Independent offline labels recorded $($calibration.labels.Count) rule-group evaluations across $($calibration.statistics.Count) rule/revision/dimension rows. Repeated synonymous evidence contributes at most once per fixture and dimension. Label provenance and evaluated/correct counts are exported. The live run used the initial snapshot and wrote observations without changing calibration."
    ''
    '## Regressions'
    ''
    '| Test | Exit code |'
    '|---|---:|'
    $(foreach ($test in $testRuns) { "| $($test.test) | $($test.exit_code) |" })
    ''
    'The L4 P1 capsule assertion failed on the unchanged working copy and on an archive of the unmodified HEAD. The lock expects d837c9b6d62e387c6482b83449495d5dc5c4d2092976ef459892bceabe2ee7c3. The working rules hash was 1144dff8042256ab63faf92ce17ad34658461299685cb3096bca47989bdbd182 and the archived HEAD rules hash was a5da19563afcb4ac9698acce7aff423daf9b3e400cfe5af40f3a46aea4fe0106. The lock, rules, and assertions were preserved.'
    ''
    '## Modified files'
    ''
    $(foreach ($entry in $paths) { '- `' + $entry.path + '`' })
    ''
    '## Limitations'
    ''
    $(foreach ($item in $limitations) { '- ' + $item })
)
$encoding = [Text.UTF8Encoding]::new($false)
[void](New-Item -ItemType Directory -Path $ExportDirectory -Force)
[IO.File]::WriteAllText((Join-Path $ExportDirectory 'P143-results.json'), (ConvertTo-Json -InputObject $result -Depth 80), $encoding)
[IO.File]::WriteAllText((Join-Path $ExportDirectory 'P143-patterns.json'), (ConvertTo-Json -InputObject $patternExport -Depth 50), $encoding)
[IO.File]::WriteAllLines((Join-Path $ExportDirectory 'P143-report.md'), [string[]]$report, $encoding)
Write-Host "P143 exports written to $ExportDirectory"
