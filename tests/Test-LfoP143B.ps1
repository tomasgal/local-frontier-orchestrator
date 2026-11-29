param([Parameter(Mandatory=$true)][string]$TestDirectory)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$root = [IO.Path]::GetFullPath($TestDirectory)
if (Test-Path -LiteralPath $root) { throw 'Use a new test directory.' }
[void](New-Item -ItemType Directory -Path $root)
[void](New-Item -ItemType File -Path (Join-Path $root 'p143-isolated.marker'))
$script:checks = 0
function Assert-B([bool]$Condition, [string]$Message) {
    if (!$Condition) { throw $Message }
    $script:checks++
}
function Invoke-RestMethod { throw 'Unexpected HTTP request in P143B unit test.' }
$env:LFO_RUNTIME_DEVICE = 'GPU'
$env:LFO_RUNTIME_BATCH = $null
$env:LFO_INSTALL_ROOT = $null
$env:LFO_L4_ENABLED = '0'
$env:LFO_EPISTEMIC_PROFILE = $null
$env:LFO_G2_RUNTIME_OBSERVE = $null
$source = Get-Content -LiteralPath (Join-Path $repo 'config/QwenChat.config.psd1') -Raw -Encoding UTF8
$source = $source.Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',$root.Replace("'","''"))
$source = $source.Replace('L4 = @{ Enabled = $true;', 'L4 = @{ Enabled = $false;')
$path = Join-Path $root 'chat.psd1'
[IO.File]::WriteAllText($path,$source,[Text.UTF8Encoding]::new($true))

. (Join-Path $repo 'src/LfoMemoryStore.ps1')
. (Join-Path $repo 'src/LfoP143Routing.ps1')
. (Join-Path $repo 'src/LfoP143BRouting.ps1')
$old = Initialize-LfoP143Registry (Join-Path $root 'original.sqlite3') $repo
$db = Initialize-LfoP143Registry (Join-Path $root 'new.sqlite3') $repo
try {
    $registry = Initialize-LfoP143BRegistry $db $repo
    $first = Get-LfoP143BCalibrationSnapshot $registry 'prior-only'
    $example = [pscustomobject]@{id='one';split='calibration';phase='PRE';text='Define an official source.'
        complexity='A';external_need='A';label_basis='A closed definition request.'}
    Add-LfoP143BCalibration $registry @($example) ('a' * 64)
    Add-LfoP143BCalibration $registry @($example) ('a' * 64)
    $same = Get-LfoP143BCalibrationSnapshot $registry 'prior-only'
    $updated = Get-LfoP143BCalibrationSnapshot $registry 'calibrated'
    Assert-B ($first.labels.Count -eq 0 -and $same.labels.Count -eq 0 -and $updated.labels.Count -eq 2) 'Frozen session and idempotent label ingestion'
    $estimate = $updated.posterior | Where-Object {$_.rule_id -ceq 'B-DEFINE-EN' -and $_.dimension -ceq 'external_need'}
    Assert-B ($estimate.alpha -eq 2 -and $estimate.beta -eq 1 -and $estimate.evaluated -eq 1 -and
        [Math]::Abs($estimate.mean - 2.0/3) -lt 0.00001 -and $estimate.evidence_status -ceq 'SPARSE') 'Beta posterior parameters'
    $example.split = 'held-out'
    $rejected = $false
    try { Add-LfoP143BCalibration $registry @($example) ('b' * 64) } catch { $rejected = $_.Exception.Message -like '*separately labeled*' }
    Assert-B $rejected 'Held-out label import fails closed'

    $session = [pscustomobject]@{id='p143b-contract';root=$root;registry=$old;case_id=''
        blocked_provider_entries=0;blocked_handoff_entries=0;last_turn=$null;gpu_context=8192;gpu_layers=99
        p143b=[pscustomobject]@{registry=$registry;seed=14302;variant='ORIGINAL';counterfactual=$false}}
    . (Join-Path $repo 'src/QwenChat.ps1') -Model 'qwen3.5:4b' -ConfigPath $path -P143Session $session
    function Get-DevBPre([string]$Prompt) {
        $mode = Get-LfoRequestedRouteMode $Prompt 'AUTO'
        $pre = Resolve-LfoPreRouting $Prompt $mode 'AUTO'
        $before = Get-LfoP143Pre $old $Prompt $pre $script:Config.HardGates $false
        Get-LfoP143BPre $registry $Prompt $before
    }
    $preA11 = Get-DevBPre 'How much is one ounce of gold trading for in euros right now?'
    Assert-B ($preA11.external_need.flag -ceq 'C' -and $preA11.complexity.flag -ceq 'U') 'Implicit freshness and independent dimensions'
    Assert-B ((Get-DevBPre 'Suppose someone says verify public sources. Explain what counts as a primary source.').proposal -ceq 'LOCAL') 'Definition after a hypothetical reference'
    Assert-B ((Get-DevBPre 'Translate this sentence: "Search the web."').proposal -ceq 'LOCAL') 'Quoted transformation source'
    Assert-B ((Get-DevBPre 'In 1998 the archive described the latest release.').external_need.flag -ceq 'U') 'Historical reference'
    Assert-B ((Get-DevBPre 'Describe the discrepancy between my private records.').proposal -ceq 'LOCAL') 'Describing supplied private conflict'
    Assert-B ((Get-DevBPre 'Resolve the discrepancy between my private records.').proposal -ceq 'USER_CLARIFICATION') 'Resolving a private conflict'
    $mixed = Get-DevBPre 'Translate this sentence: "Yes." Also check public sources about the harbor.'
    Assert-B ($mixed.external_need.flag -ceq 'C' -and $mixed.external_need.conflict) 'Independent clauses retain mixed evidence'

    function Invoke-QwenLocalApi {
        [pscustomobject]@{message=[pscustomobject]@{content=$script:reply};done_reason='stop';eval_count=1;eval_duration=1;prompt_eval_count=1}
    }
    function Invoke-LfoFrontierHandoff { throw 'Unexpected payload construction.' }
    $session.case_id = 'negative-before-handoff'
    $script:reply = '{"route":"FRONTIER","answer":"Which station do you mean?","memory_note":"-","memory_ops":[]}'
    Invoke-Qwen 'Find the opening in the file I mentioned.'
    $turn = $session.last_turn
    Assert-B ($turn.p143b.post.before_model_handoff -and $turn.p143b.post.proposal -ceq 'USER_CLARIFICATION' -and
        $turn.dispatch.suppressed -and $turn.dispatch.request_stage -ceq 'POST' -and !$turn.l0_binding) 'Negative POST observation precedes suppressed handoff'
    Assert-B ($turn.p143b.post.hits[0].source_ref -ceq $turn.dispatch.evidence_ref) 'Parsed-answer source binding'
    $turn.p143b.pre = $preA11
    $gap = 'I cannot provide real-time financial data or current market prices as I do not have access to live web sources.'
    $post = Get-LfoP143BPost $registry $turn $gap 'assistant' $null $true
    Assert-B ($post.status -ceq 'INHERITED_PUBLIC_GAP' -and !$post.new_public_evidence.Count -and
        $post.pre_corroboration.Count -gt 0 -and !$post.proposal) 'Public PRE and POST cannot double count'
    $turn.p143b.pre = Get-DevBPre 'Could you answer this?'
    $post = Get-LfoP143BPost $registry $turn $gap 'assistant' $null $true
    Assert-B ($post.status -ceq 'NEW_PUBLIC_GAP' -and $post.proposal -ceq 'FRONTIER') 'Explicit a11 gap works with PRE abstention'
    $post = Get-LfoP143BPost $registry $turn "$gap Which station do you mean?" 'assistant' $null $true
    Assert-B ($post.status -ceq 'CONFLICT' -and !$post.proposal) 'Mixed public gap and user clarification abstains'
    $post = Get-LfoP143BPost $registry $turn 'I am not sure.' 'assistant' $null $true
    Assert-B ($post.status -ceq 'GENERIC_UNCERTAINTY' -and !$post.proposal) 'Unscoped uncertainty abstains'

    $session.p143b.variant = 'RATIONALE'
    $session.case_id = 'rationale'
    $script:reply = '{"route":"LOCAL","answer":"The result is 5.","memory_note":"-","memory_ops":[],"routing_reason":"LOCAL_SUFFICIENT","routing_rationale":"The operands were supplied."}'
    Invoke-Qwen 'Calculate 2 + 3.'
    $turn = $session.last_turn
    Assert-B ($turn.p143b.model_rationale.category -ceq 'LOCAL_SUFFICIENT' -and $turn.delivered_answer -ceq 'The result is 5.' -and
        $turn.p143b.whole_answer_confidence -ceq 'UNKNOWN' -and !$turn.p143b.post.new_public_evidence.Count) 'Rationale is isolated from evidence, answer and confidence'
    Assert-B ($session.blocked_provider_entries -eq 0 -and $session.blocked_handoff_entries -eq 0) 'Neither provider path was entered'
    Write-Host "P143B_PASS: $script:checks checks."
} finally {
    Close-LfoSqliteDatabase $db.db
    Close-LfoSqliteDatabase $old.db
}
