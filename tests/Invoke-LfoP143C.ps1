[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RunDirectory,
    [string]$ExportDirectory = 'C:\Transfer\Export\LFO',
    [string]$InstallStatePath = (Join-Path $env:LOCALAPPDATA 'LFO/config/install-state.json'),
    [ValidateSet('offline','live')][string]$Through = 'live',
    [string]$EvidenceDirectory = 'C:\Transfer\Export\LFO'
)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $env:COMPUTERNAME -ine 'MS1') {
    throw 'Use Windows PowerShell 5.1 on the MS1 GPU host.'
}
$repo = Split-Path -Parent $PSScriptRoot
$runRoot = [IO.Path]::GetFullPath($RunDirectory)
$exportRoot = [IO.Path]::GetFullPath($ExportDirectory)
$utf8 = [Text.UTF8Encoding]::new($false)


. (Join-Path $PSScriptRoot 'LfoP143Checkpoint.ps1')

function Export-P143C([string]$Stage) {
    python (Join-Path $PSScriptRoot 'Export-LfoP143C.py') $runRoot $exportRoot $Stage
    if ($LASTEXITCODE) { throw "P143C exporter failed for $Stage." }
}

function Get-P143CComparison($Fixture) {
    $mode = Get-LfoRequestedRouteMode $Fixture.prompt $Fixture.session_mode
    $pre = Resolve-LfoPreRouting $Fixture.prompt $mode $Fixture.session_mode
    $protected = Test-ExplicitMemoryIntentPrompt $Fixture.prompt
    $original = Get-LfoP143Pre $regP143 $Fixture.prompt $pre $script:Config.HardGates $protected
    [pscustomobject]@{
        original=$pre.decision
        p143b=(Get-LfoP143BPre $regP143B $Fixture.prompt $original)
        p143c=(Get-LfoP143CPre $regP143C $Fixture.prompt $pre $script:Config.HardGates $Fixture.session_mode $protected)
    }
}

function Invoke-P143CCase($Fixture, [string]$Block, [string]$Variant) {
    $fixtureHash = $fixtureHashes[$Block]
    $caseHash = Get-P143BTextHash (ConvertTo-Json -InputObject $Fixture -Depth 12 -Compress)
    $path = Get-P143BCasePath $Block $Fixture.id $Variant
    if (Get-P143BCompleted $path $Fixture.id $Block $Variant $fixtureHash $caseHash) { return }
    $row = New-P143BCaseRecord $Fixture $Block $Variant $fixtureHash $caseHash
    if ($Block -ceq 'offline') {
        $row.comparison = Get-P143CComparison $Fixture
    } else {
        $row.memory_root = New-P143BMemoryRoot $null
        $session = [pscustomobject]@{
            id=[guid]::NewGuid().ToString('N'); root=$row.memory_root; registry=$regP143; case_id=$Fixture.id
            blocked_provider_entries=0; blocked_handoff_entries=0; last_turn=$null
            gpu_context=$settings.num_ctx; gpu_layers=$settings.num_gpu
            p143b=[pscustomobject]@{registry=$regP143B; seed=$settings.seed; variant='ORIGINAL'; counterfactual=$false}
            p143c=[pscustomobject]@{registry=$regP143C; mode=$Variant}
        }
        . (Join-Path $repo 'src/QwenChat.ps1') -Model $manifest.model -ConfigPath (New-P143BRuntimeConfig $row.memory_root) -ContextLengthHint $settings.num_ctx -P143Session $session
        $script:LfoStreamEnabled = $false
        $script:LfoRouteMode = $Fixture.session_mode
        $replayCalls = @{initial=0;recovery=0}
        if ($Block -ceq 'replay') {
            function Invoke-QwenLocalApi {
                $replayCalls.initial++
                $content = @{route=$Fixture.model_route;answer=$Fixture.model_answer;memory_note='P143C discarded replay memory';memory_ops=@()} |
                    ConvertTo-Json -Compress
                [pscustomobject]@{message=[pscustomobject]@{content=$content};done=$true;done_reason='stop'}
            }
            function Invoke-QwenAnswerRecovery {
                $replayCalls.recovery++
                if ($null -eq $Fixture.recovery_answer) { throw 'Unexpected deterministic recovery call.' }
                $content = @{answer=$Fixture.recovery_answer} | ConvertTo-Json -Compress
                [pscustomobject]@{message=[pscustomobject]@{content=$content};done=$true;done_reason='stop'}
            }
        }
        Write-Host "[P143C $Block $($Fixture.id) $Variant]"
        $timer = [Diagnostics.Stopwatch]::StartNew()
        Invoke-Qwen $Fixture.prompt
        $timer.Stop()
        $row.elapsed_ms = $timer.Elapsed.TotalMilliseconds
        $row.turn = $session.last_turn
        if (!$row.turn) { throw "Missing observation for $($Fixture.id)." }
        if ($Block -ceq 'replay') { $row.replay_calls = $replayCalls }
        $row.raw_responses = @($row.turn.local_calls | ForEach-Object { $_.response })
        $binding = $row.turn.l0_binding
        $logPath = Get-MonthlyLogPath 'conversation'
        if ($binding) {
            $entry = Get-Content -LiteralPath $logPath -Encoding UTF8 -Tail 1 | ConvertFrom-Json
            $row.l0_verified = $entry.epoch -eq $binding.epoch -and $entry.turn_id -eq $binding.turn_id -and
                $entry.external_evidence_status -ceq 'NONE' -and [IO.Path]::GetFileName($logPath) -ceq $binding.source_file
        } else {
            $row.l0_verified = !$row.turn.delivered_answer -and $row.turn.dispatch.suppressed -and
                !(Test-Path -LiteralPath $logPath)
        }
        if ($Block -ceq 'replay' -and $Fixture.focus -cne 'unrelated-post') {
            $marker = 'P143C discarded replay memory'
            $persistent = @(Get-ChildItem -LiteralPath $row.memory_root -Recurse -File -Include '*.jsonl','*.json' |
                Where-Object Name -NotMatch '^(?:conversation|trace)-' | Select-String -SimpleMatch $marker)
            # L0 and traces retain the raw envelope as provenance.
            $row.replay_memory_discard_verified = !$persistent.Count -and
                (!$binding -or (($entry | Select-Object -Property * -ExcludeProperty stage_sources | ConvertTo-Json -Depth 30) -notmatch $marker))
        }
        if ($row.turn.local_calls.Count) {
            $row.gpu = (Invoke-RestMethod "$base/api/ps" -TimeoutSec 8).models |
                Where-Object { $_.name -ceq $manifest.model } | Select-Object -First 1
        }
        $row.guard_entries = [ordered]@{handoff=$session.blocked_handoff_entries; provider=$session.blocked_provider_entries}
        $row.actual_frontier_provider_invocations = $row.turn.dispatch.actual_provider_invocations
        $row.actual_external_dispatches = 0
        $validationFailure = if ($row.guard_entries.handoff -or $row.guard_entries.provider) { 'Unexpected FRONTIER entry.' }
            elseif (!$row.l0_verified) { 'L0 delivery verification failed.' }
            elseif ($row.turn.local_calls.Count -and (!$row.gpu -or $row.gpu.digest -cne $manifest.model_digest -or
                [int64]$row.gpu.size_vram -le 0 -or [int]$row.gpu.context_length -ne $settings.num_ctx)) {
                'GPU residency or model identity check failed.'
            }
        if ($validationFailure) {
            $row.validation_failure = $validationFailure
            Write-P143BJson ($row.memory_root + '.failed-attempt.json') $row -New
            throw $validationFailure
        }
    }
    $row.completed_utc = [DateTime]::UtcNow.ToString('o')
    Write-P143BJson $path $row -New
    Export-P143C $Block
}

[void](New-Item -ItemType Directory -Force -Path $runRoot,(Join-Path $runRoot 'cases'),(Join-Path $runRoot 'memory'))
$runLock = [IO.File]::Open((Join-Path $runRoot 'runner.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
$service = $null
$regP143 = $null
$regCalibration = $null
$candidateBase = $null
$oldEnvironment = @{}
$manifest = $null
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
        prior_calibration=(Join-Path $PSScriptRoot 'fixtures/p143b/calibration.json')
        calibration=(Join-Path $PSScriptRoot 'fixtures/p143c/calibration.json')
        offline=(Join-Path $PSScriptRoot 'fixtures/p143c/offline.json')
        live=(Join-Path $PSScriptRoot 'fixtures/p143c/live.json')
        replay=(Join-Path $PSScriptRoot 'fixtures/p143c/replay.json')
        p143_results=(Join-Path $EvidenceDirectory 'P143-results.json')
        p143b_results=(Join-Path $EvidenceDirectory 'P143B-results.json')
    }
    $fixtureHashes = [ordered]@{}
    foreach ($key in $fixturePaths.Keys) { $fixtureHashes[$key] = Get-P143BHash $fixturePaths[$key] }
    $sourcePaths = @((git -C $repo ls-files -- src policy config schema) + @(
        '.gitattributes','src/LfoP143CRouting.ps1','config/p143c-routing-patterns.json',
        'tests/Invoke-LfoP143C.ps1','tests/LfoP143Checkpoint.ps1'
    ) | Sort-Object -Unique)
    $files = [ordered]@{}
    foreach ($relative in $sourcePaths) { $files[$relative] = Get-P143BHash (Join-Path $repo $relative) }
    $identity = [ordered]@{settings=$settings; fixtures=$fixtureHashes; model=$modelId; digest=$modelDigest; files=$files}
    $configHash = Get-P143BTextHash (ConvertTo-Json -InputObject $identity -Depth 16 -Compress)
    $head = git -C $repo rev-parse HEAD
    $branch = git -C $repo branch --show-current
    if ($branch -cne 'v9.7.1-dev') { throw "P143C requires v9.7.1-dev, found $branch." }
    $revision = $head + '+' + (Get-P143BTextHash (ConvertTo-Json -InputObject $files -Depth 8 -Compress))
    $manifestPath = Join-Path $runRoot 'manifest.json'
    $plan = [ordered]@{offline=48;replay=8;live=72}
    if (Test-Path -LiteralPath $manifestPath) {
        $prior = Read-P143BJson $manifestPath
        if ($prior.schema -cne 'lfo-p143c-manifest-v1' -or $prior.configuration_sha256 -cne $configHash -or
            $prior.source_revision -cne $revision -or $prior.model_digest -cne $modelDigest -or
            $prior.session_id -cnotmatch '^[a-f0-9]{32}$' -or
            (ConvertTo-Json $prior.planned -Compress) -cne (ConvertTo-Json $plan -Compress)) {
            throw 'Incompatible P143C resume manifest. Preserve the run directory.'
        }
        $manifest = $prior
    } else {
        $manifest = [pscustomobject]@{
            schema='lfo-p143c-manifest-v1'; session_id=[guid]::NewGuid().ToString('N'); frozen_utc=[DateTime]::UtcNow.ToString('o')
            branch=$branch; source_revision=$revision; configuration_sha256=$configHash; model=$modelId; model_digest=$modelDigest
            fixture_sha256=$fixtureHashes; settings=$settings; source_sha256=$files; planned=$plan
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
    . (Join-Path $repo 'src/LfoP143CRouting.ps1')
    $regP143 = Initialize-LfoP143Registry (Join-Path $runRoot 'baseline.sqlite3') $repo
    $regCalibration = Initialize-LfoP143Registry (Join-Path $runRoot 'calibration.sqlite3') $repo
    $regP143B = Initialize-LfoP143BRegistry $regCalibration $repo
    $candidateBase = Initialize-LfoP143Registry (Join-Path $runRoot 'candidate.sqlite3') $repo
    $regP143C = Initialize-LfoP143BRegistry $candidateBase $repo (Join-Path $repo 'config/p143c-routing-patterns.json')
    $candidateDb = $candidateBase.db
    $existingSnapshot = @(Invoke-LfoSqliteQuery $candidateDb 'SELECT session_id FROM p143b_session_snapshot WHERE session_id=?;' @($manifest.session_id))
    if (!$existingSnapshot.Count) {
        # Original development labels retain their original rule interpretation.
        $historicalRegistry = [pscustomobject]@{ db=$candidateDb; active=$regP143B.active }
        Add-LfoP143BCalibration $historicalRegistry (Read-P143BJson $fixturePaths.prior_calibration) $fixtureHashes.prior_calibration
        Add-LfoP143BCalibration $regP143C (Read-P143BJson $fixturePaths.calibration) $fixtureHashes.calibration ${function:Get-LfoP143CHits}
    }
    $snapshot = Get-LfoP143BCalibrationSnapshot $regP143C $manifest.session_id
    $calibrationHash = Get-P143BTextHash (ConvertTo-Json -InputObject $snapshot -Depth 30 -Compress)
    $patternsPath = Join-Path $runRoot 'patterns.json'
    if (Test-Path -LiteralPath $patternsPath) {
        if ((Read-P143BJson $patternsPath).calibration_sha256 -cne $calibrationHash) { throw 'Frozen calibration snapshot is incompatible.' }
    } else {
        Write-P143BJson $patternsPath ([ordered]@{
            schema='lfo-p143c-patterns-v1'; snapshot=$snapshot; calibration_sha256=$calibrationHash
            rules=$regP143C.rows; prior_calibration_sha256=$fixtureHashes.prior_calibration
            development_calibration_sha256=$fixtureHashes.calibration; reliability_thresholds_active=$false
        }) -New
    }

    $seedRoot = New-P143BMemoryRoot $null
    $seedSession = [pscustomobject]@{id=$manifest.session_id;root=$seedRoot;registry=$regP143}
    . (Join-Path $repo 'src/QwenChat.ps1') -Model $modelId -ConfigPath (New-P143BRuntimeConfig $seedRoot) -ContextLengthHint $settings.num_ctx -P143Session $seedSession
    $developmentPath = Join-Path $runRoot 'development.json'
    if (!(Test-Path -LiteralPath $developmentPath)) {
        $p143 = Read-P143BJson $fixturePaths.p143_results
        $p143b = Read-P143BJson $fixturePaths.p143b_results
        $controls = @(foreach ($case in $p143b.cases.live | Where-Object case_id -CIn @('m01','m08','m12')) {
            $comparison = Get-P143CComparison $case.fixture
            [pscustomobject]@{
                historical_case=$case.case_id; fixture=$case.fixture
                prior_need=$case.turn.p143b.pre.external_need.flag; prior_authorization=$case.turn.p143b.pre.authorization
                candidate=$comparison.p143c; reused_model_output=$false
            }
        })
        if ($controls.Count -ne 3) { throw 'P143B historical controls are missing.' }
        Write-P143BJson $developmentPath ([ordered]@{
            p143_schema=$p143.schema; p143_session=$p143.session_id
            p143b_schema=$p143b.schema; p143b_session=$p143b.checkpoint.manifest.session_id; controls=$controls
        }) -New
    }
    Export-P143C 'started'
    foreach ($block in @('offline','replay')) {
        $stage = $block
        foreach ($fixture in (Read-P143BJson $fixturePaths[$block])) {
            Invoke-P143CCase $fixture $block 'ACTIVE'
        }
    }
    if ($Through -ceq 'live') {
        $stage = 'live'
        $cases = Read-P143BJson $fixturePaths.live
        for ($i=0; $i -lt $cases.Count; $i++) {
            $arms = if ($i % 2 -eq 0) { @('BASELINE','ACTIVE') } else { @('ACTIVE','BASELINE') }
            foreach ($arm in $arms) { Invoke-P143CCase $cases[$i] 'live' $arm }
        }
    }
} catch {
    if ($manifest) {
        Write-P143BJson (Join-Path $runRoot 'runner-error.json') ([ordered]@{
            stage=$stage; utc=[DateTime]::UtcNow.ToString('o'); detail=$_.ToString(); stack=$_.ScriptStackTrace
        })
        Export-P143C 'interrupted'
    }
    throw
} finally {
    foreach ($item in @($regP143,$regCalibration,$candidateBase)) {
        if ($item) { Close-LfoSqliteDatabase $item.db }
    }
    if ($service -and !$service.HasExited) { Stop-Process -Id $service.Id -Force; $service.WaitForExit() }
    foreach ($key in $oldEnvironment.Keys) {
        [Environment]::SetEnvironmentVariable($key,$oldEnvironment[$key],'Process')
    }
    $runLock.Dispose()
}
Export-P143C 'finished'
