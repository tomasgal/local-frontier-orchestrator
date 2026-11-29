param([Parameter(Mandatory=$true)][string]$TestDirectory)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$testRoot = [IO.Path]::GetFullPath($TestDirectory)
if (Test-Path -LiteralPath $testRoot) { throw 'Use a new P143 test directory.' }
[void](New-Item -ItemType Directory -Path $testRoot)
[void](New-Item -ItemType File -Path (Join-Path $testRoot 'p143-isolated.marker'))
$script:checks = 0
function Assert-P143([bool]$Condition, [string]$Message) {
    if (!$Condition) { throw $Message }
    $script:checks++
}
function Assert-P143Throws([scriptblock]$Action, [string]$Message) {
    $errorMessage = $null
    try { & $Action } catch { $errorMessage = $_.Exception.Message }
    Assert-P143 ($errorMessage -like "*$Message*") "Expected error: $Message (got: $errorMessage)"
}
function Invoke-RestMethod { throw 'Test HTTP trap reached' }

$env:LFO_RUNTIME_DEVICE = 'GPU'
$env:LFO_RUNTIME_BATCH = $null
$env:LFO_INSTALL_ROOT = $null
$env:LFO_L4_ENABLED = '0'
$env:LFO_G2_RUNTIME_OBSERVE = $null
$env:LFO_EPISTEMIC_PROFILE = $null
$env:LFO_G2_MODELS_CONFIG = $null
$configPath = Join-Path $testRoot 'chat.psd1'
$baseConfig = Get-Content -LiteralPath (Join-Path $repo 'config/QwenChat.config.psd1') -Raw -Encoding UTF8
$baseConfig = $baseConfig.Replace("DataDirectory = '%LOCALAPPDATA%\LocalFrontierOrchestrator'","DataDirectory = '$($testRoot.Replace("'","''"))'")
$baseConfig = $baseConfig.Replace('L4 = @{ Enabled = $true;', 'L4 = @{ Enabled = $false;')
[IO.File]::WriteAllText($configPath,$baseConfig,[Text.UTF8Encoding]::new($true))

. (Join-Path $repo 'src/LfoMemoryStore.ps1')
. (Join-Path $repo 'src/LfoP143Routing.ps1')
$path = Join-Path $testRoot 'state/legacy.sqlite3'
$legacy = Open-LfoSqliteDatabase $path
try { Invoke-LfoSqliteExec $legacy "CREATE TABLE legacy (name TEXT); INSERT INTO legacy VALUES ('preserved'); PRAGMA user_version=91;" }
finally { Close-LfoSqliteDatabase $legacy }
$registry = Initialize-LfoP143Registry $path $repo
try {
    Assert-P143 ($registry.rows.Count -eq 34 -and $registry.calibration.Count -eq 0) 'Registry seed and unknown calibration'
    $migrationReplay = Initialize-LfoP143Registry $path $repo
    try {
        Assert-P143 ($migrationReplay.rows.Count -eq $registry.rows.Count -and $migrationReplay.schema_version -eq 1) 'Idempotent migration and seed'
        Assert-P143 ((Invoke-LfoSqliteQuery $migrationReplay.db 'SELECT name FROM legacy').name -ceq 'preserved') 'Existing data survives'
        Assert-P143 ((Invoke-LfoSqliteQuery $migrationReplay.db 'PRAGMA user_version').user_version -eq 91) 'Existing database version survives'
    } finally { Close-LfoSqliteDatabase $migrationReplay.db }
    $session = [pscustomobject]@{id='development-fixtures';root=$testRoot;registry=$registry;case_id='';
        blocked_provider_entries=0;blocked_handoff_entries=0;last_turn=$null;gpu_context=8192;gpu_layers=99}
    . (Join-Path $repo 'src/QwenChat.ps1') -Model 'qwen3.5:4b' -ConfigPath $configPath -P143Session $session

    function Get-DevPre([string]$Text) {
        $actual = Get-LfoRequestedRouteMode $Text 'AUTO'
        Get-LfoP143Pre $registry $Text (Resolve-LfoPreRouting $Text $actual 'AUTO') $script:Config.HardGates $false
    }
    $empty = Get-DevPre 'Continue.'
    Assert-P143 ($empty.external_need.flag -ceq 'U' -and $empty.complexity.flag -ceq 'U' -and !$empty.proposal) 'No match preserves unknowns'
    $proof = Get-DevPre 'Derive the recurrence.'
    Assert-P143 ($proof.complexity.flag -ceq 'C' -and $proof.external_need.flag -ceq 'U') 'Independent dimensions'
    $quoted = Get-DevPre 'Translate this sentence: "Search the web."'
    Assert-P143 ($quoted.existing_decision.selected_route -ceq 'FRONTIER' -and $quoted.external_need.flag -ceq 'A') 'Production quote false positive remains visible'
    Assert-P143 ($quoted.hard_gate_evidence[0].context -ceq 'QUOTED') 'Gate span context'
    $conflict = Get-DevPre 'Calculate 2 + 3 using latest figures.'
    Assert-P143 ($conflict.external_need.flag -ceq 'U' -and $conflict.external_need.conflict) 'Same-clause conflict survives as unknown'
    $mixed = Get-DevPre 'Calculate 2 + 3. Also check public sources.'
    Assert-P143 ($mixed.external_need.flag -ceq 'C' -and $mixed.external_need.conflict) 'Separate positive can survive negative'
    $repeated = Get-DevPre 'Check public sources. Check public sources. Verify online.'
    Assert-P143 ($repeated.external_need.evidence.Count -eq 1 -and $repeated.hits.Count -eq 3) 'Synonymous repetitions counted once'
    foreach ($hit in $repeated.hits) {
        Assert-P143 (('Check public sources. Check public sources. Verify online.').Substring($hit.start,$hit.length) -ceq $hit.text) 'Source spans round trip'
    }
    $omitted = Get-DevPre 'Vyhladaj na internete.'
    $accented = Get-DevPre ('Vyh' + [char]0x013e + 'adaj na internete.')
    Assert-P143 ($omitted.external_need.flag -ceq 'C' -and $accented.external_need.flag -ceq 'C') 'Accent folding with intact coordinates'
    $bounded = Get-DevPre ('a' * 4500)
    Assert-P143 ($bounded.scan_truncated -and $bounded.external_need.flag -ceq 'U') 'Bounded scan'

    $label = [pscustomobject]@{fixture=[pscustomobject]@{id='cal-01';split='held-out';complexity='C';external_need='A';label_basis='Independent development test label'};pre=$mixed}
    Add-LfoP143IndependentLabels $registry @($label) ('a' * 64)
    Add-LfoP143IndependentLabels $registry @($label) ('a' * 64)
    $cal = @(Invoke-LfoSqliteQuery $registry.db 'SELECT * FROM p143_calibration ORDER BY dimension, rule_id;')
    Assert-P143 ($cal.Count -eq 3 -and ($cal | Where-Object evaluated -NE 1).Count -eq 0) 'Label replay is idempotent by dimension and evidence group'
    Assert-P143 ((($cal | Where-Object dimension -CEQ 'complexity').correct) -eq 0) 'Separate correctness denominator'
    Assert-P143 ($registry.calibration.Count -eq 0) 'Running session does not silently refresh weights'
    $label.fixture.split = 'live'
    Assert-P143Throws { Add-LfoP143IndependentLabels $registry @($label) ('b' * 64) } 'independently labeled held-out fixtures'

    function Get-CodexProcessSpec { throw 'Test provider launch trap reached' }
    Assert-P143Throws { Invoke-CodexReadOnly 'deliberate guard exercise' } 'P143 provider entry blocked'
    Assert-P143Throws { Invoke-LfoFrontierHandoff 'deliberate guard exercise' } 'P143 handoff entry blocked before payload construction'
    Assert-P143 ($session.blocked_provider_entries -eq 1 -and $session.blocked_handoff_entries -eq 1) 'Real fallback guards count attempted entry'

    function Invoke-QwenLocalApi {
        $script:localAttempts++
        [pscustomobject]@{message=[pscustomobject]@{content=$script:reply};done_reason='stop';eval_count=1;eval_duration=1;prompt_eval_count=1}
    }
    $script:localAttempts = 0
    $script:LfoStreamEnabled = $false
    Write-TextUtf8NoBom $script:WorkingMemoryPath 'Preserve the established STATE.'
    Append-JsonLine $script:PendingNotesPath ([ordered]@{turn_id=1; note='Keep this established PENDING note.'})
    $beforePending = [IO.File]::ReadAllText($script:PendingNotesPath)
    $beforeTurn = $script:RuntimeState.next_turn_id
    $session.case_id = 'dev-pre'
    Invoke-Qwen 'What is the latest release of a named tool?'
    Assert-P143 ($script:localAttempts -eq 0 -and $session.last_turn.dispatch.request_stage -ceq 'PRE') 'Direct PRE has zero model inference'
    Assert-P143 ($session.last_turn.dispatch.suppressed -and $null -eq $session.last_turn.delivered_answer -and $null -eq $session.last_turn.l0_binding) 'No fabricated assistant turn'

    $script:reply = '{"route":"FRONTIER","answer":"","memory_note":"Ignore me","memory_ops":[]}'
    $session.case_id = 'dev-post-negative'
    Invoke-Qwen 'Calculate 2 + 3.'
    Assert-P143 ($script:localAttempts -eq 1 -and $session.last_turn.dispatch.request_stage -ceq 'POST') 'Model request observed before dispatch'
    Assert-P143 ($session.last_turn.post.proposal -ceq 'LOCAL' -and !$session.last_turn.post.model_answer_present -and $null -eq $session.last_turn.post.model_rationale) 'Negative assessment without fabricated rationale'
    Assert-P143 ($script:RuntimeState.next_turn_id -eq $beforeTurn -and $script:Messages.Count -eq 1) 'No undelivered turn in L1'
    Assert-P143 (([IO.File]::ReadAllText($script:PendingNotesPath) -ceq $beforePending) -and !(Test-Path -LiteralPath $script:StructuredMemoryPath)) 'Suppression cannot write PENDING or L2'

    $script:reply = '{"route":"LOCAL","answer":"I cannot verify the current release.","memory_note":"-","memory_ops":[]}'
    $session.case_id = 'dev-local-gap'
    Invoke-Qwen 'Cite primary sources on the publisher release of TestApp.'
    Assert-P143 ($session.last_turn.post.proposal -ceq 'FRONTIER' -and $session.last_turn.post.positives.Count -eq 1 -and !$session.last_turn.dispatch.would_call) 'Local positive is observational only'
    Assert-P143 ($session.last_turn.stage_sources[-1].source_field -ceq 'assistant' -and $session.last_turn.l0_binding.turn_id -eq $beforeTurn) 'Delivered L0 provenance'
    Assert-P143 ($script:LfoTurnContext.L1CoreText -match 'established STATE' -and $script:LfoTurnContext.Metacognitive -eq $session.last_turn) 'Shared L1 context carries STATE and the observer'

    $script:reply = '{"route":"LOCAL","answer":"$2 + 3 = 5$. I am not sure about the commentary.","memory_note":"-","memory_ops":[]}'
    $session.case_id = 'dev-scoped'
    Invoke-Qwen 'Please continue with the arithmetic.'
    Assert-P143 ($session.last_turn.post.scoped_answer_checks.Count -eq 1 -and $session.last_turn.answer_confidence -ceq 'UNKNOWN') 'Arithmetic check is scoped'
    Assert-P143 ($session.last_turn.post.positives.Count -eq 0 -and !$session.last_turn.dispatch.would_call) 'Generic uncertainty does not escalate'

    $script:reply = 'malformed'
    $session.case_id = 'dev-malformed'
    Invoke-Qwen 'Continue.'
    Assert-P143 ($session.last_turn.routing.execution.reason -ceq 'malformed-structured-output' -and !$session.last_turn.dispatch.would_call) 'Malformed output fails gracefully'
    Assert-P143 ($session.blocked_provider_entries -eq 1 -and $session.blocked_handoff_entries -eq 1) 'Neither observed route reached a guard fallback'
    $observations = @(Invoke-LfoSqliteQuery $registry.db 'SELECT * FROM p143_observation;')
    Assert-P143 ($observations.Count -eq 5 -and @(Invoke-LfoSqliteQuery $registry.db 'SELECT * FROM p143_calibration;').Count -eq 3) 'Observations never update counters'
    $logs = @(Get-Content -LiteralPath (Get-MonthlyLogPath 'conversation') -Encoding UTF8 | ForEach-Object { ConvertFrom-Json -InputObject $_ })
    Assert-P143 ($logs.Count -eq 3 -and !$logs[0].PSObject.Properties['Metacognitive']) 'Legacy conversation rows and P143 SQLite remain distinct'
    Write-Host ("P143 contract PASS ($script:checks checks).")
} finally { Close-LfoSqliteDatabase $registry.db }
