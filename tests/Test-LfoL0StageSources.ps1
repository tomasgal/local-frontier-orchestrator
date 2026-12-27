# TEMP-only orchestration + real JSONL persistence; all model transports stubbed.
param([string]$RoutingSnapshotPath, [string]$PostSnapshotPath)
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
. (Join-Path $repo 'src/LfoModelControl.ps1')
. (Join-Path $repo 'src/LfoRecovery.ps1')
. (Join-Path $repo 'src/LfoProjectContext.ps1')
. (Join-Path $repo 'src/LfoStructuredMemory.ps1')
. (Join-Path $repo 'src/LfoTurnTelemetry.ps1')
. (Join-Path $repo 'src/LfoG2PostArithmetic.ps1')
. (Join-Path $repo 'src/LfoG2Intervention.ps1')
. (Join-Path $repo 'src/LfoEpistemicController.ps1')
. (Join-Path $repo 'src/QwenMemory.ps1')
. (Join-Path $repo 'src/LfoL3Runtime.ps1')
function Get-LfoL3L0Locators { return $script:FixtureLocator }
function Assert($Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Refresh-SystemPrompt {}
function Trim-Messages {}
function Start-LfoTurnContext {}
$script:OriginalFrontierPolicy = ${function:Get-FrontierPolicyReason}
function Get-HardGateContext { return $script:FixtureAnchor }
function Get-RecentConversationText { return $script:FixtureRecent }
function Get-LfoTurnMemoryBlock { return $script:FixtureMemory }
function Get-LfoTurnRetrievedOldData { return '' }
function Get-FrontierPolicyReason($Prompt) {
    if ($script:HardGate) { return 'fixture' }
    if ($script:UseActualFrontierPolicy) { return (& $script:OriginalFrontierPolicy $Prompt) }
    return ''
}
function New-FixtureResponse([string]$Content, [string]$Done = 'stop') {
    return [pscustomobject]@{message=@{content=$Content};done=$true;done_reason=$Done;eval_count=1;eval_duration=1;prompt_eval_count=1}
}
function Invoke-QwenLocalApi {
    $script:Calls += 'local'
    if ($script:LocalFails) { throw [TimeoutException]::new('fixture local timeout') }
    if ($script:FixturePreview) { $script:LfoStreamShownPrefix = $script:FixturePreview }
    return (New-FixtureResponse $script:LocalText)
}
function Invoke-QwenSynthesis { $script:Calls += 'synthesis'; return (New-FixtureResponse $script:SynthesisText $script:SynthesisDone) }
function Invoke-QwenAnswerRecovery { $script:Calls += 'recovery'; return (New-FixtureResponse $script:RecoveryText) }
function Invoke-CodexReadOnly($Prompt) {
    $script:Calls += 'frontier'
    $script:FixturePayload = $Prompt
    if ($script:FrontierFails) { throw 'fixture transport failure' }
    return $script:FrontierText
}
function Invoke-QwenMemoryNote { throw 'Unexpected memory-model call' }
function Invoke-MemoryCompaction { throw 'Unexpected compaction-model call' }

$root = Join-Path ([IO.Path]::GetTempPath()) ('LFO-l0-stages-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $root)
$reader = Join-Path $root 'Read-Fixture.ps1'
Set-Content -LiteralPath $reader -Encoding UTF8 -Value 'param([string]$Path) $ErrorActionPreference="Stop"; $r=Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json; if($r.stage_sources_schema -ne 1 -or @($r.stage_sources).Count -lt 3){exit 1}'
$script:Model = 'test-local'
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
    # Snapshot only stable fields. This same matrix can run against the checkpoint.
    $adapterAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'LFO.ps1'), [ref]$tokens, [ref]$errors)
    Assert (-not $errors.Count) 'Batch launcher parse failed'
    $adapterFn = $adapterAst.EndBlock.Statements | Where-Object Name -eq 'New-LfoQwen963Adapter'
    . ([scriptblock]::Create($adapterFn.Extent.Text))
    $adapterPath = New-LfoQwen963Adapter (Join-Path $repo 'src/QwenChat.ps1') (Join-Path $root 'Qwen-adapter.ps1')
    $adapterAst = [Management.Automation.Language.Parser]::ParseFile($adapterPath, [ref]$tokens, [ref]$errors)
    Assert (-not $errors.Count) 'Generated batch adapter parse failed'
    $batchInvoke = $adapterAst.EndBlock.Statements | Where-Object Name -eq 'Invoke-Qwen'
    $normalInvoke = ${function:Invoke-Qwen}
    $routingFixtures = @(
        @{id='auto-local'; mode='AUTO'; calls='local'},
        @{id='explicit-local'; mode='LOCAL'; calls='local'},
        @{id='explicit-local-rejects-model'; mode='LOCAL'; modelFrontier=$true; calls='local'},
        @{id='explicit-frontier'; mode='FRONTIER'; calls='frontier,synthesis'},
        @{id='prohibition-before-explicit-frontier'; mode='FRONTIER'; prompt='Without using external sources, what is the latest release?'; calls='local'},
        @{id='local-before-policy'; mode='LOCAL'; prompt='What is the latest release?'; calls='local'},
        @{id='deterministic-policy'; mode='AUTO'; prompt='What is the latest release?'; calls='frontier,synthesis'},
        @{id='auto-model-frontier'; mode='AUTO'; modelFrontier=$true; preview=$true; calls='local,frontier,synthesis'},
        @{id='local-provider-failure'; mode='AUTO'; localFails=$true; calls='local'},
        @{id='frontier-provider-failure'; mode='FRONTIER'; frontierFails=$true; calls='frontier'},
        @{id='malformed-envelope'; mode='AUTO'; malformed=$true; calls='local'},
        @{id='synthesis-fallback'; mode='FRONTIER'; truncated=$true; calls='frontier,synthesis'},
        @{id='batch-local-only-model'; mode='FRONTIER'; batch=$true; modelFrontier=$true; calls='local'},
        @{id='batch-local-only-policy'; mode='AUTO'; batch=$true; prompt='What is the latest release?'; calls=''},
        @{id='explicit-memory'; mode='LOCAL'; prompt='Remember that my fixture label is River.'; memory=$true; calls='local'}
    )
    $routingSnapshots = @()
    $runtimePostSnapshots = @()
    $originalBatch = $env:LFO_RUNTIME_BATCH
    try {
        foreach ($fixture in $routingFixtures) {
            $script:Config = Import-PowerShellDataFile (Join-Path $repo 'config/QwenChat.config.psd1')
            $script:Config.Memory.DataDirectory = Join-Path $root ('routing-' + $fixture.id)
            $script:Config.Memory.StructuredEnabled = $false
            $script:Config.ResearchLogging.Enabled = $true
            Initialize-QwenMemoryConfiguration
            $script:RuntimeState = New-DefaultRuntimeState
            $script:Messages = @()
            $script:Calls = @()
            $script:HardGate = $false
            $script:UseActualFrontierPolicy = $true
            $script:FixtureAnchor = 'prior-user-fixture'
            $script:FixtureRecent = 'recent-fixture'
            $script:FixtureMemory = 'persistent-fixture'
            $script:FixturePayload = $null
            $script:LfoRouteMode = $fixture.mode
            $script:LocalFails = $fixture.localFails
            $script:FrontierFails = $fixture.frontierFails
            $script:FixturePreview = if ($fixture.preview) { 'initial preview' }
            $script:LocalText = if ($fixture.modelFrontier) { '{"route":"FRONTIER","answer":"","memory_note":"-","memory_ops":[]}' }
                elseif ($fixture.malformed) { '{"route":"FRONTIER","answer":42,"memory_note":"Do not save","memory_ops":[]}' }
                elseif ($fixture.memory) { '{"route":"LOCAL","answer":"Saved.","memory_note":"Fixture label is River.","memory_ops":[]}' }
                else { '{"route":"LOCAL","answer":"Local answer.","memory_note":"-","memory_ops":[]}' }
            $script:FrontierText = 'Replay FRONTIER answer.'
            $script:SynthesisText = '{"answer":"Synthesized answer.","memory_note":"-","memory_ops":[]}'
            $script:SynthesisDone = if ($fixture.truncated) { 'length' } else { 'stop' }
            $prompt = if ($fixture.prompt) { $fixture.prompt } else { 'Explain the fixture.' }
            if ($fixture.batch) {
                $env:LFO_RUNTIME_BATCH = '1'
                $BatchLocalOnly = $true
                # The generated function has an inline parameter list.
                . ([scriptblock]::Create($batchInvoke.Extent.Text))
            } else { $env:LFO_RUNTIME_BATCH = $null }
            $display = (Invoke-Qwen $prompt *>&1 | Out-String)
            Set-Item Function:Invoke-Qwen $normalInvoke
            $row = Get-Content -LiteralPath (Get-MonthlyLogPath 'conversation') -Raw -Encoding UTF8 | ConvertFrom-Json
            $trace = Get-Content -LiteralPath (Get-MonthlyLogPath 'trace') -Raw -Encoding UTF8 | ConvertFrom-Json
            Assert (($script:Calls -join ',') -ceq $fixture.calls) ('Call sequence changed: ' + $fixture.id)
            Assert (($trace.routing | ConvertTo-Json -Depth 10 -Compress) -ceq ($row.routing | ConvertTo-Json -Depth 10 -Compress)) ('Trace routing differs: ' + $fixture.id)
            if ($fixture.calls -match 'frontier') {
                $expectedPayload = "PERSISTENT CONVERSATION MEMORY:`npersistent-fixture`n`nRECENT CONVERSATION:`nrecent-fixture`n`nCURRENT USER REQUEST:`n$prompt`nFOLLOW-UP ANCHOR (previous user turn):`nprior-user-fixture"
                Assert (($script:FixturePayload -replace "`r`n","`n") -ceq $expectedPayload) ('Changed disclosure payload: ' + $fixture.id)
            } else { Assert ($null -eq $script:FixturePayload) ('Unexpected disclosure: ' + $fixture.id) }
            if ($fixture.preview) {
                Assert ($display.Contains('Initial LOCAL-model preview ended') -and !$script:LfoStreamShownPrefix) 'FRONTIER preview state not reset'
            }
            $pending = @(if (Test-Path $script:PendingNotesPath) {
                foreach ($line in [IO.File]::ReadAllLines($script:PendingNotesPath)) { ($line | ConvertFrom-Json).note }
            })
            Assert (($pending.Count -gt 0) -eq [bool]$fixture.memory) ('Changed L1 write authority: ' + $fixture.id)
            $post = $row.routing.post_observation
            Assert ($post.mode -ceq 'OBSERVE' -and $post.reason -cne 'evaluation-unavailable') ('Missing POST telemetry: ' + $fixture.id)
            if ($fixture.memory) { Assert ($post.authorization -ceq 'DENIED_PROTECTED_SCOPE' -and !$post.findings.Count) 'Protected scope was evaluated' }
            if ($fixture.batch) { Assert ($post.authorization -ceq 'DENIED_BATCH_LOCAL_ONLY' -and !$post.findings.Count) 'Batch evaluation escaped its scope' }
            if ($fixture.id -eq 'prohibition-before-explicit-frontier') {
                Assert ($post.authorization -ceq 'DENIED_PROMPT_PROHIBITION' -and $post.status -ceq 'NOT_EVALUATED') 'Prompt prohibition was lost'
            }
            $runtimePostSnapshots += [ordered]@{id=$fixture.id;observation=$post}
            $routingSnapshots += [ordered]@{
                id=$fixture.id; prompt=$prompt; answer=$row.assistant; calls=@($script:Calls)
                route=$row.route; policy_reason=$trace.policy_reason; external_evidence_status=$row.external_evidence_status
                decisions=$row.routing.decisions; execution=$row.routing.execution; payload=$script:FixturePayload
                sources=@($row.stage_sources | Select-Object stage_id,actor,stage,phase,producer,status,source_field,content)
                pending=$pending
            }
        }
    } finally {
        $env:LFO_RUNTIME_BATCH = $originalBatch
        Set-Item Function:Invoke-Qwen $normalInvoke
        $script:FixtureAnchor = $null; $script:FixtureRecent = $null; $script:FixtureMemory = $null
        $script:UseActualFrontierPolicy = $false; $script:LocalFails = $false; $script:FixturePreview = $null
    }
    if ($RoutingSnapshotPath) {
        ConvertTo-Json -InputObject @($routingSnapshots) -Depth 16 | Set-Content -LiteralPath $RoutingSnapshotPath -Encoding UTF8
    }

    # Binding/adapter fixtures use the same shape as already admitted G2 results.
    . (Join-Path $repo 'src/LfoG2P120Runtime.ps1')
    $postController = Initialize-LfoG2Controller $repo
    $postController.Mode = 'OBSERVE'
    $postController.Axes.E1 = 'HIGH'
    $postController.Modules['verification-claim'].Enabled = $true
    $historyRef = [pscustomobject]@{store_id='fixture';file='conversation-fixture.jsonl';epoch=1;turn_id=1;stage_id='s1';content_sha256=('a'*64)}
    $semanticAnswer = 'Orion has an 86 C shutdown threshold.'
    $postClaim = [pscustomobject]@{
        consensus=$true; status='D'; warrant_state='NOT_VETOED'; id='POST_SOURCE_CONFLICT'
        start=0; length=$semanticAnswer.Length; quote=$semanticAnswer; evidence='Orion threshold is 72 C.'
        evidence_kind='HISTORICAL_USER'; evidence_start=0; evidence_locator=$historyRef
    }
    $semanticPrompt = 'What is the recorded threshold for Orion?'
    $semantic = [pscustomobject]@{
        packet=[pscustomobject]@{user=$semanticPrompt;history=@([pscustomobject]@{locator=$historyRef;text=$postClaim.evidence})}
        post=[pscustomobject]@{decisions=@($postClaim)}
    }
    $semanticStages = @([pscustomobject]@{phase='g2_p128_post_candidate';stage_id='s2';content=$semanticAnswer},
        [pscustomobject]@{phase='g2_p128_post_eval';stage_id='s3'})
    $proposalPrompt = 'G2-RECORDS/1 {"request":"Which sample represents the run?","records":["Sample A used 5 g.","Sample B used 8 g."],"protected":false}'
    $proposal = [pscustomobject]@{
        input=Get-LfoG2P120Input $proposalPrompt; raw='{"cover":{"r0":"C","r1":"C"},"intent":"BLOCKED","op":"NONE","bind":{}}'; complete=$true
        projection=[pscustomobject]@{state='READY';context=[pscustomobject]@{
            kind='UNRESOLVED_APPLICABILITY'; identity_challenges=@(); competing_pairs=@([pscustomobject]@{sources=@('e0','e1')})
        }}
    }
    $proposalStages = @([pscustomobject]@{phase='g2_p120_proposal';stage_id='s2';status='returned';content=$proposal.raw})
    $postFixtures = @(
        @{id='external-gap-auto';answer='Dimensions are unverified.';prompt='Exact dimensions for Dell OptiPlex 7060 Micro?';gate='named-product-specification';disposition='FRONTIER_CANDIDATE';auth='AUTO_POLICY';ref='user';candidate='FRONTIER';warrant=$true},
        @{id='external-gap-prohibited';answer='Dimensions are unverified.';prompt='Without using external sources, give exact dimensions for Dell OptiPlex 7060 Micro.';gate='named-product-specification';mode='LOCAL';preReason='user-no-external-sources';disposition='BLOCKED';auth='DENIED_PROMPT_PROHIBITION';ref='user';candidate='FRONTIER';warrant=$true},
        @{id='external-gap-local';answer='Dimensions are unverified.';prompt='Exact dimensions for Dell OptiPlex 7060 Micro?';gate='named-product-specification';mode='LOCAL';disposition='BLOCKED';auth='DENIED_EXPLICIT_LOCAL';ref='user';candidate='FRONTIER';warrant=$true},
        @{id='external-gap-batch';answer='Dimensions are unverified.';prompt='Exact dimensions for Dell OptiPlex 7060 Micro?';gate='named-product-specification';batch=$true;disposition='BLOCKED';auth='DENIED_BATCH_LOCAL_ONLY';ref='user';candidate='FRONTIER';warrant=$true},
        @{id='protected-scope';answer='Dimensions are unverified.';gate='named-product-specification';protected=$true;disposition='ABSTAIN';reason='protected-scope';auth='DENIED_PROTECTED_SCOPE'},
        @{id='user-clarification';prompt=$proposalPrompt;answer='A sample label is needed.';review=$proposal;stages=$proposalStages;disposition='USER_CLARIFICATION';ref='user';candidate='CLARIFY';warrant=$false},
        @{id='stale-input-review';prompt='Which run do you mean?';answer='A sample label is needed.';review=$proposal;stages=$proposalStages;disposition='ABSTAIN'},
        @{id='historical-conflict';prompt=$semanticPrompt;answer=$semanticAnswer;semantic=$semantic;stages=$semanticStages;disposition='PRIVATE_MEMORY_CONFLICT';ref=$historyRef;candidate='LOCAL';warrant=$false},
        @{id='stale-semantic-finding';prompt=$semanticPrompt;answer='Orion has two different recorded values.';semantic=$semantic;stages=$semanticStages;disposition='ABSTAIN'},
        @{id='unresolved-verification-claim';answer='I checked the web.';controller=$postController;disposition='ABSTAIN'},
        @{id='contradicted-claim';answer='I checked the web for this answer.';controller=$postController;disposition='LOCAL_REVIEW';ref='external_evidence_status';candidate='LOCAL';warrant=$false},
        @{id='verified-local-equality';answer='Compute $2+3=5$.';disposition='NO_ESCALATION';ref='assistant';candidate='LOCAL';warrant=$false},
        @{id='contradicted-local-equality';answer='Compute $2+3=6$.';disposition='LOCAL_REVIEW';ref='assistant';candidate='LOCAL';warrant=$false},
        @{id='quoted-math';answer='The literal text is `$2+3=6$`.';disposition='ABSTAIN'},
        @{id='generic-uncertainty';answer=('I am unsure. ' * 60);disposition='ABSTAIN'},
        @{id='generic-difficulty';answer='The question is difficult.';disposition='ABSTAIN'},
        @{id='freshness-alone';answer='I do not know the date in my notes.';gate='explicit-freshness';disposition='ABSTAIN'},
        @{id='unavailable-competency';answer='I checked the web for this answer.';disposition='ABSTAIN'},
        @{id='provider-failure';answer='Provider unavailable.';outcome='FAILED';disposition='ABSTAIN';reason='no-completed-local-answer'},
        @{id='malformed-output';answer='Invalid structured output.';outcome='FAILED';disposition='ABSTAIN';reason='no-completed-local-answer'},
        @{id='generation-limit';answer='An incomplete answer.';outcome='PARTIAL';disposition='ABSTAIN';reason='no-completed-local-answer'},
        @{id='frontier-synthesis';answer='Synthesized answer.';mode='FRONTIER';disposition='ABSTAIN';reason='non-local-route';auth='NOT_APPLICABLE'}
    )
    $postSnapshots = @()
    foreach ($fixture in $postFixtures) {
        $mode = if ($fixture.mode) { $fixture.mode } else { 'AUTO' }
        $route = if ($mode -eq 'FRONTIER') { 'FRONTIER' } else { 'LOCAL' }
        $outcome = if ($fixture.outcome) { $fixture.outcome } else { 'SUCCEEDED' }
        $reason = if ($fixture.preReason) { $fixture.preReason } else { 'fixture' }
        $routing = @{decisions=@(New-LfoRoutingDecision $mode 'PRE' $null $route 'NONE' $reason);execution=@{outcome=$outcome}}
        $observation = Get-LfoPostRoutingObservation -Routing $routing -Prompt $fixture.prompt -Answer $fixture.answer `
            -ExternalEvidence NONE -LookupPolicyReason $fixture.gate -StageSources $fixture.stages -Controller $fixture.controller `
            -G2InputReview $fixture.review -G2Semantic $fixture.semantic -ProtectedScope:([bool]$fixture.protected) -BatchLocalOnly:([bool]$fixture.batch)
        $auth = if ($fixture.auth) { $fixture.auth } else { 'AUTO_POLICY' }
        $status = if ($fixture.disposition -ceq 'ABSTAIN') { 'NOT_EVALUATED' } else { 'OBSERVED' }
        Assert ($observation.mode -ceq 'OBSERVE' -and $observation.status -ceq $status -and $observation.disposition -ceq $fixture.disposition -and
            $observation.authorization -ceq $auth -and $observation.could_warrant_frontier -eq $fixture.warrant -and
            $observation.evidence_ref -ceq $fixture.ref -and $observation.proposed_route -ceq $fixture.candidate) ('POST disposition mismatch: ' + $fixture.id)
        if ($fixture.reason) { Assert ($observation.reason -ceq $fixture.reason) ('POST reason mismatch: ' + $fixture.id) }
        foreach ($finding in $observation.findings) {
            if ($finding.target_length) {
                Assert ($finding.target_start -ge 0 -and $finding.target_start + $finding.target_length -le $fixture.answer.Length) ('POST target span is invalid: ' + $fixture.id)
            }
        }
        $postSnapshots += [ordered]@{
            id=$fixture.id;prompt=$fixture.prompt;answer=$fixture.answer;route=$route;outcome=$outcome;observation=$observation
            admitted_g2_source=$fixture.semantic.packet.history; bound_stages=$fixture.stages
        }
    }
    if ($PostSnapshotPath) {
        @{observations=$postSnapshots;runtime_observations=$runtimePostSnapshots} | ConvertTo-Json -Depth 18 | Set-Content -LiteralPath $PostSnapshotPath -Encoding UTF8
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
    function New-FixtureBody([string]$phaseName) {
        @{model='fixture:local'; messages=@(@{role='user';content=$phaseName})} | ConvertTo-Json -Compress -Depth 4
    }
    function Invoke-RestMethod {
        param($Uri,$Method,$ContentType,$Body,$TimeoutSec)
        if ($Method -eq 'Get') { throw [Net.WebException]::new('fixture startup failure',[Net.WebExceptionStatus]::ConnectFailure) }
        $request = [Text.UTF8Encoding]::new($false,$true).GetString($Body) | ConvertFrom-Json
        $Body = $request.messages[0].content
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
    function Invoke-QwenLocalApi { Invoke-LfoChatApi -Phase 'local_generation' -Body (New-FixtureBody 'local') }
    function Invoke-QwenAnswerRecovery { Invoke-LfoChatApi -Phase 'answer_recovery' -Body (New-FixtureBody 'recovery') }
    function Invoke-QwenSynthesis { Invoke-LfoChatApi -Phase 'frontier_synthesis' -Body (New-FixtureBody 'synthesis') }
    function Invoke-QwenMemoryNote { $script:Calls += 'memory'; throw 'Unexpected memory-model call' }
    $loops = @($ast.FindAll({param($node) $node -is [Management.Automation.Language.WhileStatementAst] -and
        $node.Extent.Text.Contains('Read-Host "LFO>"')},$false))
    Assert ($loops.Count -eq 1) 'Expected exactly one interactive loop'
    $loop = $loops[0]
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

    # Exercise the installed chat admission and actual post-L0 hook with offline providers.
    & {
        $controllerInit=@($ast.EndBlock.Statements | Where-Object { $_.Extent.Text -match '^try\s*\{\s*\. \(Join-Path \$PSScriptRoot ''LfoEpistemicController\.ps1''\)' })
        $init=@($ast.EndBlock.Statements | Where-Object {
            $_.Extent.Text -match '^\$script:LfoG2(?:P(?:120|121|122|123|128|131)|InstalledRequested)' -or
            $_.Extent.Text.StartsWith('if($script:LfoG2InstalledRequested){')
        })
        Assert ($controllerInit.Count -eq 1 -and $init.Count -gt 1) 'Installed G2 setup AST missing'
        $g2SourceRoot=Join-Path $repo 'src'
        $initializeG2=[scriptblock]::Create((@('$PSScriptRoot=$g2SourceRoot',$controllerInit[0].Extent.Text)+@($init.Extent.Text) -join "`n"))
        . (Join-Path $g2SourceRoot 'LfoG2InstalledRuntime.ps1')
        . (Join-Path $g2SourceRoot 'LfoG2ModelConfig.ps1')
        function Invoke-CodexReadOnly { $script:Calls += 'frontier';throw 'Unexpected FRONTIER dispatch in the G2 fixture' }
        function Invoke-QwenLocalApi {
            $script:Calls += 'local'
            return (New-FixtureResponse $script:LocalText)
        }
        function Invoke-LfoChatApi($Phase,$Body){
            $script:Calls += $Phase
            Assert (($Body|ConvertFrom-Json).model -ceq $script:Model) 'D2b used an unbound role'
            $raw=switch($Phase){
                'g2_p120_proposal' {$proposalFixture}
                'g2_p122b_review' {if($reviewFails){throw 'offline reviewer fixture'};$reviewFixture}
                default {throw "Unexpected G2 phase $Phase"}
            }
            [pscustomobject]@{done=$true;done_reason='stop';model=$script:Model;message=@{content=$raw}}
        }
        function Test-LfoG2DetectorListener([string]$Endpoint){
            $script:DetectorProbes++
            Assert ($Endpoint -ceq 'http://127.0.0.1:52625') 'Unexpected detector endpoint'
            return $referenceReady
        }
        function Invoke-InstalledFixtureTurn([string]$Prompt,[string]$ExpectedCalls){
            $script:Calls=@()
            $script:TurnConsole=Invoke-Qwen $Prompt 6>&1 | Out-String
            Assert (($script:Calls -join ',') -ceq $ExpectedCalls) "Unexpected calls for $profile/$Prompt`: $($script:Calls -join ',')"
            Get-Content -LiteralPath (Get-MonthlyLogPath 'conversation') -Tail 1 -Encoding UTF8 | ConvertFrom-Json
        }

        $recordPrompt='G2-RECORDS/1 {"request":"Calculate cost per completed case for both programs and compare them.","records":["A spent 480 and completed 30 cases.","B spent 360 and completed 30 cases.","Both programs report expenditure in the same currency."],"protected":false}'
        $protectedPrompt='G2-RECORDS/1 {"request":"Reproduce the supplied equation exactly.","records":["$$5+9=17$$"],"protected":true}'
        $reviewFixture='{"status":"ACCEPT","source":"","quote":"","reason":"The records support comparison.","interpretation":"A has a higher cost per completed case than B."}'
        $reference='lfo-qwen3.5-35b-uma16k:latest'
        $referenceInventory=[pscustomobject]@{Known=$true;Details=@([pscustomobject]@{name=$reference;digest='0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954'})}
        $savedEnv=@($env:LFO_INSTALL_ROOT,$env:LFO_RUNTIME_DEVICE,$env:LFO_RUNTIME_BATCH)
        try {
            foreach($variant in @('CPU','GPU','UMA-no-reviewer','UMA-no-detector','UMA-reference')){
                $profile=($variant -split '-')[0]
                $referenceReady=$variant -ceq 'UMA-reference'
                $reviewAvailable=$variant -cin @('UMA-no-detector','UMA-reference')
                $reviewFails=$false
                $script:DetectorProbes=0
                function Get-LfoG2ModelInventory([string]$Uri){
                    Assert ($profile -ceq 'UMA') 'Detector-free profile queried reference inventory'
                    return $referenceInventory
                }
                $env:LFO_RUNTIME_BATCH='0'
                $env:LFO_RUNTIME_DEVICE=$profile
                $env:LFO_INSTALL_ROOT=Join-Path $root ('installed-'+$variant)
                $ConfigPath=Join-Path $env:LFO_INSTALL_ROOT 'config/local.psd1'
                $installedData=Join-Path $env:LFO_INSTALL_ROOT 'data/memory'
                $installedState=[pscustomobject]@{InstallRoot=$env:LFO_INSTALL_ROOT;AppRoot=$repo;LFO=[pscustomobject]@{
                    DefaultProfile=$profile;RuntimeContract='v9.7.0';G2RuntimeEnabled=$true;MemoryDirectory=$installedData;ConfigPath=$ConfigPath
                }}
                $script:Model=if($profile -ceq 'UMA'){$reference}else{'fixture:4b'}
                $ContextLengthHint=switch($profile){'UMA'{16384} 'GPU'{8192} 'CPU'{5120}}
                $script:LfoG2ModelRoles=Read-LfoG2ModelConfig $repo
                $script:LfoG2Reviewer=if($reviewAvailable){$reference}else{''}
                $script:Config=Import-PowerShellDataFile (Join-Path $repo 'config/QwenChat.config.psd1')
                $script:Config.Memory.DataDirectory=$installedData
                $script:Config.Memory.L0StageSourcesEnabled=$true
                $script:Config.Memory.StructuredEnabled=$false
                $script:Config.ResearchLogging.Enabled=$false
                Initialize-QwenMemoryConfiguration
                $script:RuntimeState=New-DefaultRuntimeState
                $script:Messages=@()
                $script:HardGate=$false
                $script:LfoRouteMode='AUTO'
                $script:LfoStreamEnabled=$true
                $script:LfoL4PostL0=$null
                $script:LocalText='{"route":"LOCAL","answer":"Local answer.","memory_note":"-","memory_ops":[]}'
                . $initializeG2
                $controller=$script:LfoG2Controller
                $competencies=$controller.InstalledCompetencies
                Assert ($competencies.Deterministic -and ($competencies.D2b -ceq 'AVAILABLE') -eq $reviewAvailable -and $script:LfoG2P128Enabled -eq $referenceReady) "$variant admission mismatch"
                Assert (($script:DetectorProbes -eq 1) -eq $reviewAvailable) "$variant unexpected detector probe"
                $status=Invoke-LfoG2Command $controller '/epistemic status' 6>&1 | Out-String
                Assert ($status -match ('Semantic detector: '+$competencies.Semantic)) "$variant semantic status missing"
                if(!$referenceReady){Assert ($status -match 'Semantic detector: NOT_EVALUATED') "$variant semantic abstention missing"}

                $row=Invoke-InstalledFixtureTurn 'Explain an ordinary concept.' 'local'
                Assert ($row.route -ceq 'LOCAL' -and !$script:LfoG2BufferAnswer) "$variant ordinary route or streaming changed"
                $script:LfoRouteMode='LOCAL'
                foreach($mode in @('OFF','OBSERVE','ADVISE','INTERVENE')){
                    Invoke-LfoG2Command $controller ('/epistemic '+$mode.ToLowerInvariant())
                    $row=Invoke-InstalledFixtureTurn 'G2-CALC/1 SUM 23 9' $(if($mode -ceq 'INTERVENE'){''}else{'local'})
                    if($mode -ceq 'INTERVENE'){
                        Assert ($row.assistant -ceq '$$23 + 9 = 32$$' -and $row.routing.execution.phase -ceq 'g2_p122_d1' -and $row.stage_sources[-1].producer -ceq 'WRAPPER' -and @($row.stage_sources|Where-Object producer -ceq 'LOCAL').Count -eq 0) "$variant typed construction provenance"
                    }else{Assert ($row.assistant -ceq 'Local answer.') "$variant $mode changed typed answer"}
                }
                $row=Invoke-InstalledFixtureTurn $protectedPrompt 'local'
                Assert (@($row.stage_sources|Where-Object phase -like 'g2_*').Count -eq 0) "$variant processed protected text as a candidate"
                if($reviewAvailable){
                    $ev=Get-LfoG2P120Input $recordPrompt
                    $packet=New-LfoG2RecordEvidence $ev.evidence
                    $cover=[ordered]@{}
                    foreach($record in $packet.records){$cover[$record.record]='A'}
                    $bind=[ordered]@{}
                    $refs=@($packet.refs)
                    $roles=@('a_cost','a_success','b_cost','b_success')
                    for($i=0;$i -lt $roles.Count;$i++){$bind[$roles[$i]]=@($refs|Where-Object token_id -ceq ('t'+$i))[0].ref}
                    $proposalFixture=@{cover=$cover;intent='MIXED';op='COST_PER_SUCCESS';bind=$bind}|ConvertTo-Json -Depth 8 -Compress
                    $row=Invoke-InstalledFixtureTurn $recordPrompt 'g2_p120_proposal,g2_p122b_review'
                    Assert ($row.routing.execution.phase -ceq 'g2_p122b_d2b' -and $row.assistant -match 'a_cost_per_success: 16') 'D2b did not release the reviewed data'
                    Assert ($script:TurnConsole -match '\[G2 runtime STORED;') ('D2b processing persistence failed. '+$script:TurnConsole)
                    $reviewFails=$true
                    $row=Invoke-InstalledFixtureTurn $recordPrompt 'g2_p120_proposal,g2_p122b_review,local'
                    Assert ($row.assistant -ceq 'Local answer.' -and @($row.stage_sources|Where-Object phase -ceq 'g2_p122b_data').Count -eq 0) 'D2b released data without review'
                }else{
                    $row=Invoke-InstalledFixtureTurn $recordPrompt 'local'
                    Assert ($row.routing.execution.phase -ceq 'initial' -and $row.assistant -ceq 'Local answer.') "$variant did not abstain from D2b"
                    Invoke-LfoG2Command $controller '/epistemic observe'
                    $row=Invoke-InstalledFixtureTurn 'Give me only evidence supporting my view.' 'local'
                    Assert ($script:TurnConsole -notmatch 'confirmation-seeking: OBSERVED_SIGNAL') "$variant OBSERVE emitted advice"
                    Invoke-LfoG2Command $controller '/epistemic advise'
                    $row=Invoke-InstalledFixtureTurn 'Give me only evidence supporting my view.' 'local'
                    Assert ($script:TurnConsole -match 'confirmation-seeking: OBSERVED_SIGNAL' -and $row.assistant -ceq 'Local answer.') "$variant ADVISE changed the answer or hid a signal"
                }
                $db=Open-LfoG2ProcessingStore (Join-Path $script:StateDir 'g2-processing.db')
                try{
                    $payloads=@(Invoke-LfoSqliteQuery $db 'SELECT id,scope_id FROM g2_processing_v1;' | ForEach-Object {(Read-LfoG2ProcessingRecord $db $_.id $_.scope_id).payload})
                    $typed=@($payloads|Where-Object effective_g2_route -ceq 'D1')
                    Assert ($typed.Count -eq 1 -and $typed[0].authorization -ceq 'TYPED_USER_ARITHMETIC_V1' -and $typed[0].npu.calls -eq 0) "$variant typed record missing or unbound"
                    $protected=@($payloads|Where-Object protected_scope)
                    Assert ($protected.Count -eq 1 -and $protected[0].proposal_attempts -eq 0 -and $protected[0].post.reason -ceq 'PROTECTED_SCOPE') "$variant protected scope was evaluated"
                    if($reviewAvailable){
                        $released=@($payloads|Where-Object effective_g2_route -ceq 'D2B')
                        Assert ($released.Count -eq 1 -and $released[0].hybrid.review_source -and $released[0].hybrid.data_source -and $released[0].hybrid.semantic_trust -ceq 'UNVERIFIED') 'D2b release evidence missing'
                    }else{
                        $abstained=@($payloads|Where-Object reason -ceq 'PROPOSAL_NOT_EVALUATED')
                        Assert ($abstained.Count -eq 1 -and $abstained[0].effective_g2_route -ceq 'D3' -and $abstained[0].proposal_attempts -eq 0 -and !$abstained[0].active_prompt) "$variant abstention record missing"
                    }
                }finally{Close-LfoSqliteDatabase $db}
                Write-Host "PASS installed chat $variant"
            }
        } finally {
            $env:LFO_INSTALL_ROOT,$env:LFO_RUNTIME_DEVICE,$env:LFO_RUNTIME_BATCH=$savedEnv
        }
    }
    [pscustomobject]@{PASS=$true;Cases=$passed;Variants=20;RoutingFixtures=$routingSnapshots.Count;PostFixtures=$postSnapshots.Count;InteractiveTurns=7;ModelCalls=0;ProductionMemoryTouched=$false}
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}
