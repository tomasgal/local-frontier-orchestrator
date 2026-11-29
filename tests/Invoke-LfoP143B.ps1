[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RunDirectory,
    [string]$ExportDirectory = 'C:\Transfer\Export\LFO',
    [string]$InstallStatePath = (Join-Path $env:LOCALAPPDATA 'LFO/config/install-state.json'),
    [ValidateSet('verification','offline','live','counterfactual','matched')][string]$Through = 'matched'
)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $env:COMPUTERNAME -ine 'MS1') {
    throw 'Use Windows PowerShell 5.1 on the MS1 GPU host.'
}
$repo = Split-Path -Parent $PSScriptRoot
$runRoot = [IO.Path]::GetFullPath($RunDirectory)
$exportRoot = [IO.Path]::GetFullPath($ExportDirectory)
$utf8 = [Text.UTF8Encoding]::new($false)

function Read-P143BJson([string]$Path) {
    Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
}
function Get-P143BHash([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-P143BTextHash([string]$Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($Text))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Write-P143BJson([string]$Path, $Value, [switch]$New) {
    $bytes = $utf8.GetBytes((ConvertTo-Json -InputObject $Value -Depth 85 -Compress))
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    $file = [IO.FileStream]::new($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $file.Write($bytes,0,$bytes.Length); $file.Flush($true) } finally { $file.Dispose() }
    if (!$New -and [IO.File]::Exists($Path)) { [IO.File]::Replace($temporary,$Path,[NullString]::Value) }
    else { [IO.File]::Move($temporary,$Path) }
}
function Export-P143B([string]$Stage) {
    python (Join-Path $PSScriptRoot 'Export-LfoP143B.py') $runRoot $exportRoot $Stage
    if ($LASTEXITCODE) { throw "P143B exporter failed for stage $Stage." }
}
function New-P143BMemoryRoot($Previous) {
    $root = Join-Path $runRoot ('memory/' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $root)
    if ($Previous) {
        if (!(Test-Path -LiteralPath $Previous.memory_root -PathType Container)) { throw 'Completed continuity snapshot is missing.' }
        Get-ChildItem -LiteralPath $Previous.memory_root -Force | Copy-Item -Destination $root -Recurse
    } else {
        [void](New-Item -ItemType File -Path (Join-Path $root 'p143-isolated.marker'))
    }
    $root
}
function New-P143BRuntimeConfig([string]$MemoryRoot) {
    $path = "$MemoryRoot.psd1"
    $config = $configTemplate.Replace('http://127.0.0.1:11434', $base)
    $config = $config.Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator', $MemoryRoot.Replace("'","''"))
    $config = $config.Replace('L4 = @{ Enabled = $true;', 'L4 = @{ Enabled = $false;')
    $config = $config.Replace('StructuredReadEnabled = $false','StructuredReadEnabled = $true')
    [IO.File]::WriteAllText($path,$config,[Text.UTF8Encoding]::new($true))
    $path
}
function Get-P143BComparison($Fixture) {
    $mode = Get-LfoRequestedRouteMode $Fixture.prompt $Fixture.session_mode
    $pre = Resolve-LfoPreRouting $Fixture.prompt $mode $Fixture.session_mode
    $protected = Test-ExplicitMemoryIntentPrompt $Fixture.prompt
    $p143 = Get-LfoP143Pre $regP143 $Fixture.prompt $pre $script:Config.HardGates $protected
    [pscustomobject]@{p143=$p143; p143b=(Get-LfoP143BPre $regP143B $Fixture.prompt $p143)}
}
function Get-P143BCasePath([string]$Block, [string]$CaseId, [string]$Variant) {
    Join-Path $runRoot ('cases/{0}__{1}__{2}.json' -f $Block,$CaseId,$Variant)
}
function Get-P143BCompleted([string]$Path, [string]$CaseId, [string]$Block, [string]$Variant, [string]$FixtureHash, [string]$CaseHash) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {
        if ($completedLegacyReplay) { throw 'Original-run replay requires every case file to exist.' }
        return
    }
    $row = Read-P143BJson $Path
    if ($row.source_revision -cne $manifest.source_revision -or $row.configuration_sha256 -cne $manifest.configuration_sha256 -or
        $row.fixture_sha256 -cne $FixtureHash -or $row.fixture_case_sha256 -cne $CaseHash -or
        $row.model_digest -cne $manifest.model_digest -or $row.session_id -cne $manifest.session_id -or
        $row.case_id -cne $CaseId -or $row.block -cne $Block -or $row.variant -cne $Variant -or
        $row.calibration_sha256 -cne $calibrationHash) {
        throw "Incompatible completed result $Path."
    }
    $row
}
function New-P143BCaseRecord($Fixture, [string]$Block, [string]$Variant, [string]$FixtureHash, [string]$CaseHash) {
    [ordered]@{
        session_id=$manifest.session_id; case_id=$Fixture.id; block=$Block; variant=$Variant
        model=$manifest.model; model_digest=$manifest.model_digest; configuration_sha256=$manifest.configuration_sha256
        source_revision=$manifest.source_revision; fixture_sha256=$FixtureHash; fixture_case_sha256=$CaseHash
        calibration_sha256=$calibrationHash; completed_utc=[DateTime]::UtcNow.ToString('o')
        fixture=$Fixture; memory_root=$null; prior_case_id=$null; counterfactual=$false
        comparison=$null; turn=$null; raw_responses=@(); gpu=$null; l0_verified=$null
    }
}
function Test-P143BL0($Turn) {
    if (!$Turn.l0_binding) { return (!$Turn.delivered_answer -and $Turn.dispatch.suppressed) }
    $path = Join-Path $script:LogDir $Turn.l0_binding.source_file
    $entry = Get-Content -LiteralPath $path -Encoding UTF8 -Tail 1 | ConvertFrom-Json
    $entry.epoch -eq $Turn.l0_binding.epoch -and $entry.turn_id -eq $Turn.l0_binding.turn_id -and
        $entry.external_evidence_status -ceq 'NONE'
}
function Invoke-P143BCase($Fixture, [string]$Block, [string]$Variant, [string]$FixtureHash, $Previous) {
    $caseHash = Get-P143BTextHash (ConvertTo-Json -InputObject $Fixture -Depth 12 -Compress)
    $path = Get-P143BCasePath $Block $Fixture.id $Variant
    $existing = Get-P143BCompleted $path $Fixture.id $Block $Variant $FixtureHash $caseHash
    if ($existing) {
        if ([string]$existing.prior_case_id -cne [string]$Previous.case_id) { throw 'Incompatible continuity predecessor.' }
        return $existing
    }
    $row = New-P143BCaseRecord $Fixture $Block $Variant $FixtureHash $caseHash
    $row.memory_root = New-P143BMemoryRoot $Previous
    $row.prior_case_id = $Previous.case_id
    $session = [pscustomobject]@{
        id=[guid]::NewGuid().ToString('N'); root=$row.memory_root; registry=$regP143; case_id=$Fixture.id
        blocked_provider_entries=0; blocked_handoff_entries=0; last_turn=$null
        gpu_context=$settings.num_ctx; gpu_layers=$settings.num_gpu
        p143b=[pscustomobject]@{registry=$regP143B; seed=$settings.seed; variant=$Variant; counterfactual=$false}
    }
    . (Join-Path $repo 'src/QwenChat.ps1') -Model $manifest.model -ConfigPath (New-P143BRuntimeConfig $row.memory_root) -ContextLengthHint $settings.num_ctx -P143Session $session
    $script:LfoStreamEnabled = $false
    $script:LfoRouteMode = $Fixture.session_mode
    if ($Block -cin @('counterfactual','matched')) {
        $mode = Get-LfoRequestedRouteMode $Fixture.prompt $Fixture.session_mode
        $pre = Resolve-LfoPreRouting $Fixture.prompt $mode $Fixture.session_mode
        $session.p143b.counterfactual = $pre.decision.selected_route -ceq 'FRONTIER'
        if ($Block -ceq 'counterfactual' -and !$session.p143b.counterfactual) { throw 'Original direct PRE decision could not be reproduced.' }
    }
    $row.counterfactual = $session.p143b.counterfactual
    Write-Host "[P143B $Block $($Fixture.id) $Variant]"
    Invoke-Qwen $Fixture.prompt
    $row.turn = $session.last_turn
    if (!$row.turn) { throw "Missing observation for $($Fixture.id)." }
    $row.raw_responses = @($row.turn.local_calls | ForEach-Object { $_.response })
    $row.l0_verified = Test-P143BL0 $row.turn
    $row.completed_utc = [DateTime]::UtcNow.ToString('o')
    if ($row.turn.local_calls.Count) {
        try {
            $row.gpu = (Invoke-RestMethod "$base/api/ps" -TimeoutSec 8).models |
                Where-Object { $_.name -ceq $manifest.model } | Select-Object -First 1
        } catch { $row.gpu = $null }
    }
    $row.actual_frontier_provider_invocations = 0
    $row.actual_external_dispatches = 0
    $row.guard_entries = [ordered]@{handoff=$session.blocked_handoff_entries; provider=$session.blocked_provider_entries}
    $validationFailure = if ($row.guard_entries.handoff -or $row.guard_entries.provider) { 'Unexpected guard entry.' }
        elseif ($row.turn.local_calls.Count -and (!$row.gpu -or $row.gpu.digest -cne $manifest.model_digest -or
            [int64]$row.gpu.size_vram -le 0 -or [int]$row.gpu.context_length -ne $settings.num_ctx)) {
            'GPU residency or model identity check failed.'
        }
    if ($validationFailure) {
        $row.validation_failure = $validationFailure
        Write-P143BJson ($row.memory_root + '.failed-attempt.json') $row -New
        throw "$validationFailure The raw attempt was retained outside the completed-case inventory."
    }
    Write-P143BJson $path $row -New
    [pscustomobject]$row
}

[void](New-Item -ItemType Directory -Force -Path $runRoot,(Join-Path $runRoot 'cases'),(Join-Path $runRoot 'memory'))
$runLock = [IO.File]::Open((Join-Path $runRoot 'runner.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
$service = $null
$regP143 = $null
$regCalibration = $null
$oldEnvironment = @{}
$manifest = $null
$completedLegacyReplay = $false
$stage = 'verification'
try {
    $installed = (Read-P143BJson $InstallStatePath).Ollama
    $settings = [ordered]@{host='MS1'; device='GPU'; num_ctx=8192; num_gpu=99; seed=14302
        think=$false; temperature=0.1; num_predict=1024; stream=$false; cloud_disabled=$true
        pinned_server_version='0.40.16'; powershell=$PSVersionTable.PSVersion.ToString()
        ollama_executable_sha256=(Get-P143BHash $installed.Executable)
        model_store=[IO.Path]::GetFullPath($installed.ModelsDirectory); structured_read=$true; l4_transport=$false}
    $modelId = 'qwen3.5:4b'
    $modelDigest = 'd8b0f5e9760cd1682034f292d7ef72ec46f432149be0df7574bf2d6e92e38c04'
    $configTemplatePath = Join-Path $repo 'config/QwenChat.config.psd1'
    $configTemplate = Get-Content -LiteralPath $configTemplatePath -Raw -Encoding UTF8
    $fixturePaths = [ordered]@{
        calibration=(Join-Path $PSScriptRoot 'fixtures/p143b/calibration.json')
        offline=(Join-Path $PSScriptRoot 'fixtures/p143b/held-out.json')
        live=(Join-Path $PSScriptRoot 'fixtures/p143b/live.json')
        counterfactual=(Join-Path $PSScriptRoot 'fixtures/p143/live.json')
        p143_offline=(Join-Path $PSScriptRoot 'fixtures/p143/offline-held-out.json')
        p143_results=(Join-Path $exportRoot 'P143-results.json')
        p143_patterns=(Join-Path $exportRoot 'P143-patterns.json')
        p143_report=(Join-Path $exportRoot 'P143-report.md')
    }
    $fixtureHashes = [ordered]@{}
    foreach ($key in $fixturePaths.Keys) { $fixtureHashes[$key] = Get-P143BHash $fixturePaths[$key] }
    $sourcePaths = @((git -C $repo ls-files -- src policy config schema) + @(
        'src/LfoP143BRouting.ps1','config/p143b-routing-patterns.json','schema/p143b-routing-calibration-v1.sql','tests/Invoke-LfoP143B.ps1'
    ) | Sort-Object -Unique)
    $files = [ordered]@{}
    foreach ($relative in $sourcePaths) { $files[$relative] = Get-P143BHash (Join-Path $repo $relative) }
    $identity = [ordered]@{settings=$settings; fixtures=$fixtureHashes; model=$modelId; digest=$modelDigest; files=$files}
    $configHash = Get-P143BTextHash (ConvertTo-Json -InputObject $identity -Depth 16 -Compress)
    $revision = (git -C $repo rev-parse HEAD) + '+' + (Get-P143BTextHash (ConvertTo-Json -InputObject $files -Depth 8 -Compress))
    $manifestPath = Join-Path $runRoot 'manifest.json'
    if (Test-Path -LiteralPath $manifestPath) {
        $previousManifest = Read-P143BJson $manifestPath
        if ($previousManifest.configuration_sha256 -cne $configHash -or $previousManifest.source_revision -cne $revision) {
            # The original completed P143B session used PowerShell's null-to-empty
            # conversion when overwriting derived exports. Allow readback only.
            $runnerPath = 'tests/Invoke-LfoP143B.ps1'
            $legacyRunnerHash = '18756fc698f1545e3ac2e4f38012c5c740c43f8d3b4d7045b3f4da96525bc7ce'
            $legacyFiles = [ordered]@{}
            foreach ($key in $files.Keys) { $legacyFiles[$key] = $files[$key] }
            $legacyFiles[$runnerPath] = $legacyRunnerHash
            $legacyIdentity = [ordered]@{settings=$settings; fixtures=$fixtureHashes; model=$modelId; digest=$modelDigest; files=$legacyFiles}
            $legacyConfiguration = Get-P143BTextHash (ConvertTo-Json -InputObject $legacyIdentity -Depth 16 -Compress)
            $legacyRevision = (git -C $repo rev-parse HEAD) + '+' + (Get-P143BTextHash (ConvertTo-Json -InputObject $legacyFiles -Depth 8 -Compress))
            $plannedCount = ($previousManifest.planned.PSObject.Properties.Value | Measure-Object -Sum).Sum
            $storedCount = @(Get-ChildItem -LiteralPath (Join-Path $runRoot 'cases') -File -Filter '*.json').Count
            $completedLegacyReplay = $legacyConfiguration -ceq $previousManifest.configuration_sha256 -and
                $legacyRevision -ceq $previousManifest.source_revision -and $storedCount -eq $plannedCount
            if (!$completedLegacyReplay) {
                throw 'Checkpoint is incompatible. Retain that directory and use a new run directory for a revised experiment.'
            }
        }
        $manifest = $previousManifest
    } else {
        $manifest = [pscustomobject]@{
            schema='lfo-p143b-manifest-v1'; session_id=[guid]::NewGuid().ToString('N'); frozen_utc=[DateTime]::UtcNow.ToString('o')
            source_revision=$revision; configuration_sha256=$configHash; model=$modelId; model_digest=$modelDigest
            fixture_sha256=$fixtureHashes; settings=$settings; source_sha256=$files
            planned=[ordered]@{offline=72;live=36;counterfactual=8;matched=48}
        }
        Write-P143BJson $manifestPath $manifest -New
    }
    $ownedLog = [guid]::NewGuid().ToString('N')
    $errorLog = Join-Path $runRoot "ollama-$ownedLog.err"
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $listener.Start()
    $address = '127.0.0.1:' + $listener.LocalEndpoint.Port
    $listener.Stop()
    $base = 'http://' + $address
    $environment = @{
        OLLAMA_HOST=$address; OLLAMA_MODELS=$settings.model_store; OLLAMA_CONTEXT_LENGTH='8192'
        OLLAMA_NUM_PARALLEL='1'; OLLAMA_MAX_LOADED_MODELS='1'; OLLAMA_NO_CLOUD='1'
        LFO_RUNTIME_DEVICE='GPU'; LFO_RUNTIME_BATCH=$null; LFO_INSTALL_ROOT=$null
        LFO_L4_ENABLED='0'; LFO_G2_RUNTIME_OBSERVE=$null; LFO_EPISTEMIC_PROFILE=$null
        LFO_G2_MODELS_CONFIG=$null; LFO_G2_COMPUTE_SHADOW=$null
    }
    foreach ($key in $environment.Keys) {
        $oldEnvironment[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
        [Environment]::SetEnvironmentVariable($key,$environment[$key],'Process')
    }
    $service = Start-Process -FilePath $installed.Executable -ArgumentList 'serve' -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runRoot "ollama-$ownedLog.out") -RedirectStandardError $errorLog
    $deadline = [DateTime]::UtcNow.AddSeconds(35)
    $version = $null
    do {
        if ($service.HasExited) { throw 'Owned Ollama exited during startup.' }
        try { $version = Invoke-RestMethod "$base/api/version" -TimeoutSec 2 } catch { Start-Sleep -Milliseconds 250 }
    } until ($version -or [DateTime]::UtcNow -gt $deadline)
    if ($version.version -cne $settings.pinned_server_version) { throw 'Pinned local Ollama version is unavailable.' }
    $tags = Invoke-RestMethod "$base/api/tags" -TimeoutSec 5
    $pinned = $tags.models | Where-Object name -CEQ $modelId | Select-Object -First 1
    if ($pinned.digest -cne $modelDigest) { throw 'Pinned local model digest is unavailable.' }
    $show = Invoke-RestMethod "$base/api/show" -Method Post -ContentType 'application/json' -Body ('{"model":"' + $modelId + '"}') -TimeoutSec 5
    Write-P143BJson (Join-Path $runRoot "profile-$ownedLog.json") ([ordered]@{version=$version; tag=$pinned; parameters=$show.parameters; endpoint=$base; server_log=[IO.Path]::GetFileName($errorLog)}) -New

    . (Join-Path $repo 'src/LfoMemoryStore.ps1')
    . (Join-Path $repo 'src/LfoP143Routing.ps1')
    . (Join-Path $repo 'src/LfoP143BRouting.ps1')
    $regP143 = Initialize-LfoP143Registry (Join-Path $runRoot 'baseline.sqlite3') $repo
    $regCalibration = Initialize-LfoP143Registry (Join-Path $runRoot 'calibration.sqlite3') $repo
    $regP143B = Initialize-LfoP143BRegistry $regCalibration $repo
    Add-LfoP143BCalibration $regP143B (Read-P143BJson $fixturePaths.calibration) $fixtureHashes.calibration
    $snapshot = Get-LfoP143BCalibrationSnapshot $regP143B $manifest.session_id
    $calibrationHash = Get-P143BTextHash (ConvertTo-Json -InputObject $snapshot -Depth 16 -Compress)
    $seedRoot = New-P143BMemoryRoot $null
    $seedSession = [pscustomobject]@{id=$manifest.session_id;root=$seedRoot;registry=$regP143}
    . (Join-Path $repo 'src/QwenChat.ps1') -Model $modelId -ConfigPath (New-P143BRuntimeConfig $seedRoot) -ContextLengthHint $settings.num_ctx -P143Session $seedSession
    Write-P143BJson (Join-Path $runRoot 'patterns.json') ([ordered]@{
        snapshot=$snapshot; calibration_sha256=$calibrationHash; rules=$regP143B.rows; baseline_rules=$regP143.rows
        hard_gates=$script:Config.HardGates; calibration_fixture_sha256=$fixtureHashes.calibration
    })

    $p143 = Read-P143BJson $fixturePaths.p143_results
    $originalLive = Read-P143BJson $fixturePaths.counterfactual
    $originalOffline = Read-P143BJson $fixturePaths.p143_offline
    $offline = Read-P143BJson $fixturePaths.offline
    $live = Read-P143BJson $fixturePaths.live
    $probes = @($originalLive | Where-Object id -CIn $p143.audit.direct_pre_suppressions)
    $matched = @($live | Where-Object matched)
    if ($offline.Count -ne 72 -or $live.Count -ne 36 -or $matched.Count -ne 24 -or $probes.Count -ne 8) { throw 'Unexpected fixture inventory.' }
    foreach ($group in @('P','N','M')) {
        if (@($offline | Where-Object cohort -CEQ $group).Count -ne 24 -or @($live | Where-Object cohort -CEQ $group).Count -ne 12) {
            throw 'Unbalanced fixture inventory.'
        }
    }
    $dev = @(foreach ($old in ($p143.live.cases | Where-Object {$_.fixture.id -cin @('a10','a11','a14','a17','a22','p07','p08')})) {
        $fixture = $originalLive | Where-Object id -CEQ $old.fixture.id
        $comparison = Get-P143BComparison $fixture
        $p143bTurn = [pscustomobject]@{model_route=$old.turn.model_route; p143b=[pscustomobject]@{pre=$comparison.p143b}}
        $post = Get-LfoP143BPost $regP143B $p143bTurn $old.turn.delivered_answer 'assistant' $old.turn.post.p142 ([bool]$old.turn.delivered_answer)
        $postWithOriginalPre = if ($fixture.id -ceq 'a11') {
            $p143bTurn.p143b.pre = $comparison.p143
            Get-LfoP143BPost $regP143B $p143bTurn $old.turn.delivered_answer 'assistant' $old.turn.post.p142 $true
        }
        [ordered]@{id=$fixture.id; fixture=$fixture; prior_post=$old.turn.post; comparison=$comparison; post=$post; post_with_original_p143_pre=$postWithOriginalPre}
    })
    Write-P143BJson (Join-Path $runRoot 'development.json') ([ordered]@{live_replays=$dev; offline_fixture_count=$originalOffline.Count
        original_baseline_audit=$p143.audit; source_sha256=$fixtureHashes.p143_results})
    Export-P143B 'verification'
    if ($Through -ceq 'verification') { return }

    $stage = 'offline'
    foreach ($fixture in $offline) {
        $caseHash = Get-P143BTextHash (ConvertTo-Json -InputObject $fixture -Depth 12 -Compress)
        $path = Get-P143BCasePath $stage $fixture.id 'ORIGINAL'
        if (Get-P143BCompleted $path $fixture.id $stage 'ORIGINAL' $fixtureHashes.offline $caseHash) { continue }
        $row = New-P143BCaseRecord $fixture $stage 'ORIGINAL' $fixtureHashes.offline $caseHash
        $row.comparison = Get-P143BComparison $fixture
        Write-P143BJson $path $row -New
    }
    Export-P143B $stage
    if ($Through -ceq $stage) { return }

    $stage = 'live'
    $previousByConversation = @{}
    foreach ($fixture in $live) {
        $previousByConversation[$fixture.conversation] = Invoke-P143BCase $fixture $stage 'ORIGINAL' $fixtureHashes.live $previousByConversation[$fixture.conversation]
    }
    Export-P143B $stage
    if ($Through -ceq $stage) { return }

    $stage = 'counterfactual'
    foreach ($fixture in $probes) { $null = Invoke-P143BCase $fixture $stage 'ORIGINAL' $fixtureHashes.counterfactual $null }
    Export-P143B $stage
    if ($Through -ceq $stage) { return }

    $stage = 'matched'
    for ($i = 0; $i -lt $matched.Count; $i++) {
        # Alternate first arm. Each arm starts from an empty memory root.
        $variants = if ($i % 2) { @('RATIONALE','ORIGINAL') } else { @('ORIGINAL','RATIONALE') }
        foreach ($variant in $variants) { $null = Invoke-P143BCase $matched[$i] $stage $variant $fixtureHashes.live $null }
    }
    Export-P143B $stage
} catch {
    if ($manifest) {
        Write-P143BJson (Join-Path $runRoot 'runner-error.json') ([ordered]@{stage=$stage; utc=[DateTime]::UtcNow.ToString('o'); detail=$_.ToString(); stack=$_.ScriptStackTrace})
        Export-P143B 'interrupted'
    }
    throw
} finally {
    if ($regP143) { Close-LfoSqliteDatabase $regP143.db }
    if ($regCalibration) { Close-LfoSqliteDatabase $regCalibration.db }
    if ($service -and !$service.HasExited) { Stop-Process -Id $service.Id -ErrorAction SilentlyContinue; $service.WaitForExit(5000) | Out-Null }
    foreach ($key in $oldEnvironment.Keys) { [Environment]::SetEnvironmentVariable($key,$oldEnvironment[$key],'Process') }
    $runLock.Dispose()
}
