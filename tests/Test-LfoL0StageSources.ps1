# TEMP-only orchestration + real JSONL persistence; all model transports stubbed.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$tokens = $null; $errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'src/QwenChat.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw ($errors | Out-String) }
# Load functions without running the interactive application/bootstrap.
foreach ($statement in $ast.EndBlock.Statements) {
    if ($statement -is [Management.Automation.Language.FunctionDefinitionAst]) {
        . ([scriptblock]::Create($statement.Extent.Text))
    }
}
. (Join-Path $repo 'src/LfoStructuredMemory.ps1')
. (Join-Path $repo 'src/LfoTurnTelemetry.ps1')
. (Join-Path $repo 'src/QwenMemory.ps1')
. (Join-Path $repo 'src/LfoL3Runtime.ps1')
function Get-LfoL3L0Locators { return $script:FixtureLocator }
function Assert($Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Refresh-SystemPrompt {}
function Trim-Messages {}
function Start-LfoTurnContext {}
function Get-HardGateContext { return '' }
function Get-RecentConversationText { return '' }
function Get-LfoTurnMemoryBlock { return '' }
function Get-LfoTurnRetrievedOldData { return '' }
function Get-FrontierPolicyReason { if ($script:HardGate) { return 'fixture' }; return '' }
function New-FixtureResponse([string]$Content, [string]$Done = 'stop') {
    return [pscustomobject]@{message=@{content=$Content};done_reason=$Done;eval_count=1;eval_duration=1;prompt_eval_count=1}
}
function Invoke-QwenLocalApi { $script:Calls += 'local'; return (New-FixtureResponse $script:LocalText) }
function Invoke-QwenSynthesis { $script:Calls += 'synthesis'; return (New-FixtureResponse $script:SynthesisText $script:SynthesisDone) }
function Invoke-QwenAnswerRecovery { $script:Calls += 'recovery'; return (New-FixtureResponse $script:RecoveryText) }
function Invoke-CodexReadOnly {
    $script:Calls += 'frontier'
    if ($script:FrontierFails) { throw 'fixture transport failure' }
    return $script:FrontierText
}
function Invoke-QwenMemoryNote { throw 'Unexpected memory-model call' }
function Invoke-MemoryCompaction { throw 'Unexpected compaction-model call' }

$root = Join-Path ([IO.Path]::GetTempPath()) ('LFO-l0-stages-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $root)
$reader = Join-Path $root 'Read-Fixture.ps1'
Set-Content -LiteralPath $reader -Encoding UTF8 -Value 'param([string]$Path) $ErrorActionPreference="Stop"; $r=Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json; if($r.stage_sources_schema -ne 1 -or @($r.stage_sources).Count -lt 3){exit 1}'
$script:Model = 'fixture-local'
$script:ThinkEnabled = $false
$passed = 0
try {
    foreach ($case in @('local','recovery','recovery_failed','synthesis','routed_synthesis','fallback','invalid_synthesis','frontier_failed','malformed','sentinel')) {
        $pair = @()
        foreach ($enabled in @($false, $true)) {
            $script:Config = Import-PowerShellDataFile (Join-Path $repo 'config/QwenChat.config.psd1')
            $script:Config.Memory.DataDirectory = Join-Path $root ($case + '-' + $enabled)
            $script:Config.Memory.L0StageSourcesEnabled = $enabled
            $script:Config.Memory.StructuredEnabled = $false
            $script:Config.ResearchLogging.Enabled = $false
            Initialize-QwenMemoryConfiguration
            $script:RuntimeState = New-DefaultRuntimeState
            $script:Messages = @()
            $script:Calls = @()
            $script:HardGate = $case -in @('synthesis','fallback','invalid_synthesis','frontier_failed')
            $script:FrontierFails = $case -eq 'frontier_failed'
            $script:FrontierText = 'Independent frontier answer.'
            $script:LocalText = '{"route":"LOCAL","answer":"Local answer.","memory_note":"-","memory_ops":[]}'
            $script:SynthesisText = '{"answer":"Synthesized answer.","memory_note":"-","memory_ops":[]}'
            $script:SynthesisDone = $(if ($case -eq 'fallback') { 'length' } else { 'stop' })
            $script:RecoveryText = '{"answer":"Recovered answer."}'
            if ($case -in @('recovery','recovery_failed')) { $script:LocalText = '{"route":"LOCAL","answer":"-","memory_note":"Superseded initial note.","memory_ops":[]}' }
            if ($case -eq 'recovery_failed') { $script:RecoveryText = '{"answer":"-"}' }
            if ($case -eq 'invalid_synthesis') { $script:SynthesisText = '{"answer":"-","memory_note":"Superseded synthesis note.","memory_ops":[]}' }
            if ($case -eq 'routed_synthesis') { $script:LocalText = '{"route":"FRONTIER","answer":"","memory_note":"-","memory_ops":[]}' }
            if ($case -eq 'malformed') { $script:LocalText = 'Unstructured answer.' }
            if ($case -eq 'sentinel') { $script:LocalText = '-' }
            $prompt = 'Explain ' + [char]0x017E + [char]0x00F4 + "`nsecond line?"
            Invoke-Qwen $prompt | Out-Null
            $file = Get-MonthlyLogPath 'conversation'
            $row = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
            Assert ($row.user -ceq $prompt) 'Unicode/newline source changed'
            Assert ($row.turn_id -eq 1 -and $row.epoch -eq 1) 'Turn identity changed'
            $pre = $row.routing.decisions[0]
            $selected = $row.routing.decisions[-1]
            Assert ($pre.stage -ceq 'PRE' -and $pre.requested_mode -ceq 'AUTO' -and
                $null -eq $pre.original_route -and $selected.selected_route -ceq $row.route) ('Route decision mismatch: ' + $case)
            if ($script:HardGate) {
                Assert ($row.routing.decisions.Count -eq 1 -and $pre.cause_category -ceq 'POLICY' -and
                    $pre.reason -ceq 'fixture' -and $pre.evidence_ref -ceq 'user') ('Hard gate attribution: ' + $case)
            }
            if ($case -eq 'routed_synthesis') {
                $expectedRef = if ($enabled) { 's2' }
                Assert ($selected.stage -ceq 'POST' -and $selected.original_route -ceq 'LOCAL' -and
                    $selected.cause_category -ceq 'EPISTEMIC' -and $selected.reason -ceq 'model-requested-frontier' -and
                    $selected.evidence_ref -ceq $expectedRef) 'AUTO model route attribution or stage reference changed'
            }
            if ($case -eq 'frontier_failed') {
                Assert ($row.routing.execution.cause_category -ceq 'TECHNICAL' -and
                    $row.runtime_errors[-1].exception -match 'fixture transport failure') 'Trace-off transport diagnostics lost'
            }
            Assert (@(Get-ChildItem $script:LogDir -Filter 'trace-*').Count -eq 0) 'Research trace unexpectedly required'
            Assert (-not (Test-Path $script:StructuredMemoryPath)) 'Unexpected L2 DB'
            Assert (-not (Test-Path $script:PendingNotesPath)) 'Unexpected L1 note'
            $candidate = [pscustomobject]@{Id=1;SourceLayer='L0';SourceRef='turn:1'}
            $scan = @(Get-LfoL3RuntimeL0Evidence @($candidate) $script:LogDir 1)
            $script:FixtureLocator = [pscustomobject]@{item_id=1;source_file=[IO.Path]::GetFileName($file);byte_offset=0;byte_length=(Get-Item $file).Length}
            $direct = @(Get-LfoL3RuntimeL0Evidence @($candidate) $script:LogDir 1 'fixture')
            Assert ($scan.Count -eq 1 -and $direct.Count -eq 1 -and $scan[0].Text -ceq $direct[0].Text) 'L3 locator/scan evidence differs'
            Assert ($direct[0].Text -notmatch 'stage_sources|memory_ops') 'Stage data leaked into L3 evidence'
            if ($enabled) {
                Assert ($row.stage_sources_schema -eq 1) 'Missing stage schema'
                $sources = @($row.stage_sources)
                Assert ($sources[0].actor -eq 'USER' -and $sources[0].source_field -eq 'user') 'USER reference missing'
                Assert ($sources[-1].actor -eq 'FINAL' -and $sources[-1].source_field -eq 'assistant') 'FINAL reference missing'
                Assert (-not ($sources[0].PSObject.Properties.Name -contains 'content')) 'USER duplicated'
                Assert (-not ($sources[-1].PSObject.Properties.Name -contains 'content')) 'FINAL duplicated'
                for ($i=0; $i -lt $sources.Count; $i++) { Assert ($sources[$i].stage_id -eq ('s' + ($i+1))) 'Stage sequence invalid' }
                if ($case -in @('synthesis','routed_synthesis','fallback','invalid_synthesis')) {
                    $synthesis = @($sources | Where-Object { $_.actor -eq 'LOCAL' -and $_.phase -eq 'synthesis' })
                    Assert ($synthesis.Count -eq 1 -and $synthesis[0].content -ceq $script:SynthesisText) 'Synthesis output lost'
                    $frontier = @($sources | Where-Object actor -eq 'FRONTIER')
                    Assert ($frontier.Count -eq 1 -and $frontier[0].content -ceq $script:FrontierText) 'Frontier output lost'
                }
                if ($case -in @('recovery','recovery_failed')) {
                    $recovery = @($sources | Where-Object { $_.actor -eq 'LOCAL' -and $_.phase -eq 'answer_recovery' })
                    Assert ($recovery.Count -eq 1 -and $recovery[0].content -ceq $script:RecoveryText) 'Recovery output lost'
                    Assert ($sources[1].content -ceq $script:LocalText) 'Original sentinel output lost'
                }
                $producer = switch ($case) {
                    {$_ -in @('fallback','invalid_synthesis')} { 'FRONTIER'; break }
                    {$_ -in @('frontier_failed','malformed','sentinel','recovery_failed')} { 'WRAPPER'; break }
                    default { 'LOCAL' }
                }
                Assert ($sources[-1].producer -eq $producer) ('Wrong final producer: ' + $case)
                if ($case -in @('malformed','sentinel')) {
                    Assert ($sources[-1].phase -ceq 'malformed_output' -and $sources[1].producer -ceq 'LOCAL' -and
                        $sources[1].content -ceq $script:LocalText -and $row.assistant -ne $script:LocalText) 'Malformed source/delivery provenance changed'
                }
                if ($case -eq 'frontier_failed') { Assert ($sources[1].status -eq 'failed' -and $sources[1].producer -eq 'WRAPPER') 'Transport error attributed to model' }
                if ($script:HardGate) { Assert (@($sources | Where-Object phase -eq 'initial').Count -eq 0) 'Invented skipped LOCAL stage' }
                # Read again in a fresh process: actual persisted JSONL, no session state.
                $engineName = if ($PSVersionTable.PSEdition -eq 'Desktop') { 'powershell.exe' } elseif ($env:OS -eq 'Windows_NT') { 'pwsh.exe' } else { 'pwsh' }
                $engine = Join-Path $PSHOME $engineName
                & $engine -NoProfile -ExecutionPolicy Bypass -File $reader -Path $file
                Assert ($LASTEXITCODE -eq 0) 'Fresh-process read failed'
            } else {
                Assert (-not ($row.PSObject.Properties.Name -contains 'stage_sources')) 'OFF added source data'
                Assert (-not ($row.PSObject.Properties.Name -contains 'stage_sources_schema')) 'OFF changed schema'
            }
            $pair += [pscustomobject]@{Answer=$row.assistant;Route=$row.route;Calls=($script:Calls -join ',');Evidence=$direct[0].Text}
        }
        Assert (($pair[0] | ConvertTo-Json -Compress) -ceq ($pair[1] | ConvertTo-Json -Compress)) ('OFF/ON behavior differs: ' + $case)
        $passed++
    }
    # Run the real startup probe and prompt loop against offline transports.
    $script:Config.Memory.DataDirectory = Join-Path $root 'interactive'
    $script:Config.ResearchLogging.Enabled = $true
    Initialize-QwenMemoryConfiguration
    $script:RuntimeState = New-DefaultRuntimeState
    $script:Messages = @()
    $script:Calls = @()
    $script:LfoRouteMode = 'AUTO'
    $script:Inputs = [Collections.Generic.Queue[string]]::new()
    foreach ($entry in @('/paste','/route frontier','Without using external sources, explain.',
        'A frontier handoff fails.','Another frontier handoff succeeds.','/route auto',
        'Explain while local is offline.','Remember this where the fields are malformed.','Explain bad local answer.','Explain final answer.')) {
        $script:Inputs.Enqueue($entry)
    }
    function Read-Host {
        if (-not $script:Inputs.Count) { throw 'fixture-end-of-input' }
        return $script:Inputs.Dequeue()
    }
    function Get-Clipboard { throw "fixture clipboard failure`nsecond diagnostic line" }
    function Get-FrontierPolicyReason { return '' }
    function Invoke-CodexReadOnly {
        $script:Calls += 'frontier'
        if ($script:Messages[-1].content -match 'fails') { throw "fixture frontier failure`nsecond diagnostic line" }
        return 'Research result.'
    }
    function Invoke-RestMethod {
        param($Uri,$Method,$ContentType,$Body,$TimeoutSec)
        if ($Method -eq 'Get') { throw [Net.WebException]::new('fixture startup failure',[Net.WebExceptionStatus]::ConnectFailure) }
        $script:Calls += [string]$Body
        if ($Body -eq 'synthesis') { throw [TimeoutException]::new("fixture synthesis timeout`nsecond diagnostic line") }
        if ($Body -eq 'recovery') { throw [TimeoutException]::new("fixture recovery timeout`nsecond diagnostic line") }
        switch -Wildcard ($script:Messages[-1].content) {
            '*offline*' { throw [Net.WebException]::new('fixture local failure',[Net.WebExceptionStatus]::ConnectFailure) }
            '*malformed*' { return (New-FixtureResponse '{"route":"FRONTIER","answer":42,"memory_note":"Malformed note.","memory_ops":[]}') }
            '*bad local*' { return (New-FixtureResponse '{"route":"LOCAL","answer":"-","memory_note":"Superseded note.","memory_ops":[]}') }
            default { return (New-FixtureResponse '{"route":"LOCAL","answer":"Local answer.","memory_note":"-","memory_ops":[]}') }
        }
    }
    function Invoke-QwenLocalApi { Invoke-LfoChatApi -Phase 'local_generation' -Body 'local' }
    function Invoke-QwenAnswerRecovery { Invoke-LfoChatApi -Phase 'answer_recovery' -Body 'recovery' }
    function Invoke-QwenSynthesis { Invoke-LfoChatApi -Phase 'frontier_synthesis' -Body 'synthesis' }
    function Invoke-QwenMemoryNote { $script:Calls += 'memory'; throw 'Unexpected memory-model call' }
    $loop = $ast.EndBlock.Statements[-1]
    Assert ($loop -is [Management.Automation.Language.WhileStatementAst]) 'Interactive loop not found'
    $console = (& {
        Test-Ollama
        try { . ([scriptblock]::Create($loop.Extent.Text)) } catch {
            if ($_.Exception.Message -cne 'fixture-end-of-input') { throw }
        }
    } *>&1 | Out-String)
    Assert ($console -notmatch 'fixture|second diagnostic line|FullyQualifiedErrorId|CategoryInfo') 'Raw error escaped to the console'
    Assert ($console -match 'Ollama is unavailable' -and $console -match 'clipboard could not be read' -and
        $console -match 'FRONTIER request failed' -and $console -match 'Showing the FRONTIER response' -and
        $console -match 'returned invalid structured output' -and $console -match 'could not produce a usable answer' -and
        $console -match 'Local answer') 'Missing interactive feedback'
    Assert (($script:Calls -join ',') -ceq 'local,frontier,frontier,synthesis,local,local,local,recovery,local') 'Interactive call order or recovery bound changed'
    $rows = @(Get-Content -LiteralPath (Get-MonthlyLogPath 'conversation') -Encoding UTF8 | ConvertFrom-Json)
    $traceRows = @(Get-Content -LiteralPath (Get-MonthlyLogPath 'trace') -Encoding UTF8 | ConvertFrom-Json)
    $traces = @($traceRows | Where-Object event -eq 'turn_trace')
    Assert ($rows.Count -eq 7 -and $traces.Count -eq 7 -and $rows[-1].assistant -ceq 'Local answer.') 'Session did not continue across failures'
    $errors = @($traceRows | Where-Object event -eq 'runtime_error')
    Assert ($errors.Count -eq 2 -and $errors[0].diagnostic.reason -ceq 'ollama-startup-unavailable' -and
        $errors[1].diagnostic.exception -match 'second diagnostic line') 'Standalone errors lost local diagnostics'
    $expected = @(
        @{route='LOCAL'; mode='LOCAL'; stage='PRE'; decision='USER'; reason='user-no-external-sources'; outcome='SUCCEEDED'; cause='NONE'; phase='initial'; producer='LOCAL'; evidence='user'},
        @{route='FRONTIER'; mode='FRONTIER'; stage='PRE'; decision='USER'; reason='user-route-frontier'; outcome='FAILED'; cause='TECHNICAL'; phase='frontier_failed'; producer='WRAPPER'; evidence=$null},
        @{route='FRONTIER'; mode='FRONTIER'; stage='PRE'; decision='USER'; reason='user-route-frontier'; outcome='FALLBACK'; cause='TECHNICAL'; phase='synthesis_fallback'; producer='FRONTIER'; evidence=$null},
        @{route='LOCAL'; mode='AUTO'; stage='PRE'; decision='NONE'; reason='default-local-first'; outcome='FAILED'; cause='TECHNICAL'; phase='local_generation_failed'; producer='WRAPPER'; evidence=$null},
        @{route='LOCAL'; mode='AUTO'; stage='POST'; decision='OUTPUT_CONTRACT'; reason='malformed-structured-output'; outcome='FAILED'; cause='OUTPUT_CONTRACT'; phase='malformed_output'; producer='WRAPPER'; evidence='s2'},
        @{route='LOCAL'; mode='AUTO'; stage='POST'; decision='NONE'; reason='model-selected-local'; outcome='FAILED'; cause='TECHNICAL'; phase='recovery_failed'; producer='WRAPPER'; evidence='s2'},
        @{route='LOCAL'; mode='AUTO'; stage='POST'; decision='NONE'; reason='model-selected-local'; outcome='SUCCEEDED'; cause='NONE'; phase='initial'; producer='LOCAL'; evidence='s2'}
    )
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $row = $rows[$i]
        $e = $expected[$i]
        $selected = $row.routing.decisions[-1]
        $execution = $row.routing.execution
        $final = $row.stage_sources[-1]
        Assert ($row.routing.schema_version -eq 1 -and $row.route -ceq $e.route -and
            $selected.requested_mode -ceq $e.mode -and $selected.stage -ceq $e.stage -and
            $selected.cause_category -ceq $e.decision -and $selected.reason -ceq $e.reason -and
            $selected.selected_route -ceq $e.route -and $selected.evidence_ref -ceq $e.evidence) "Routing decision mismatch for turn $i"
        $original = if ($e.stage -ceq 'POST') { 'LOCAL' }
        Assert ($selected.original_route -ceq $original) "Original route mismatch for turn $i"
        Assert ($execution.outcome -ceq $e.outcome -and $execution.cause_category -ceq $e.cause -and
            $execution.phase -ceq $e.phase -and $final.phase -ceq $e.phase -and $final.producer -ceq $e.producer) "Outcome/provenance mismatch for turn $i"
        Assert (($traces[$i].routing | ConvertTo-Json -Depth 8 -Compress) -ceq ($row.routing | ConvertTo-Json -Depth 8 -Compress)) 'Trace routing differs from L0'
        if ($e.cause -ceq 'TECHNICAL') {
            $detail = $traces[$i].runtime_errors[-1]
            Assert ($detail.exception -match 'fixture' -and $detail.script_stack -and $detail.reason -ceq $execution.reason) "Missing transport diagnostic for turn $i"
            Assert (@($traces[$i].dev4_phases | Where-Object { -not $_.success -and $_.kind -in @('model','frontier') }).Count -eq 1) 'Failed phase not measured'
            Assert ($row.stage_sources[-2].status -ceq 'failed' -and $row.stage_sources[-2].producer -ceq 'WRAPPER') 'Failed transport attributed to model'
        }
        if ($e.outcome -ceq 'FAILED') { Assert ($row.assistant -notmatch '[\r\n]') 'Multiline failure message' }
    }
    Assert ($rows[2].assistant -ceq 'Research result.' -and $rows[1].external_evidence_status -ceq 'REQUESTED') 'Frontier fallback/source access status changed'
    Assert (-not (Test-Path $script:PendingNotesPath)) 'Malformed or superseded output reached L1'
    Assert (-not (Test-Path $script:StructuredMemoryPath)) 'Unexpected L2 DB'

    $oldBatch = $env:LFO_RUNTIME_BATCH
    try {
        $env:LFO_RUNTIME_BATCH = '1'
        $startupFailed = $false
        $batchFailed = $false
        try { Test-Ollama } catch { $startupFailed = $_.Exception.Message -ceq 'fixture startup failure' }
        try { Invoke-Qwen 'Explain while local is offline.' | Out-Null } catch { $batchFailed = $_.Exception.Message -ceq 'fixture local failure' }
        Assert ($startupFailed -and $batchFailed) 'Batch provider failures stopped propagating'
    } finally { $env:LFO_RUNTIME_BATCH = $oldBatch }

    # Old configs and memory-disabled configurations must remain inert.
    $script:Config.Memory.Remove('L0StageSourcesEnabled')
    Initialize-QwenMemoryConfiguration
    Assert (-not $script:L0StageSourcesEnabled) 'Old config enabled capture'
    $script:Config.Memory.L0StageSourcesEnabled = $true
    $script:Config.Memory.Enabled = $false
    Initialize-QwenMemoryConfiguration
    Assert (-not $script:L0StageSourcesEnabled) 'Capture enabled without authoritative L0'
    [pscustomobject]@{PASS=$true;Cases=$passed;Variants=20;InteractiveTurns=7;ModelCalls=0;ProductionMemoryTouched=$false}
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}
