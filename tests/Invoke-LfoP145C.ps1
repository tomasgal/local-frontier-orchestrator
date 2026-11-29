[CmdletBinding()]
param(
    [ValidateSet('Unit','Replay','Live','Complete','Prepare')][string]$Mode = 'Complete',
    [ValidateSet('NO_NPU','WITH_NPU')][string]$DetectorMode = 'NO_NPU',
    [string]$RunDirectory = '',
    [string]$ExportDirectory = 'C:\Transfer\Export\LFO',
    [string]$InstallStatePath = (Join-Path $env:LOCALAPPDATA 'LFO/config/install-state.json'),
    [switch]$Resume
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if ($PSVersionTable.PSEdition -cne 'Desktop' -or $PSVersionTable.PSVersion -lt [version]'5.1') {
    throw 'Use Windows PowerShell 5.1.'
}
if ($Mode -in @('Unit','Complete')) { & (Join-Path $PSScriptRoot 'Test-LfoG2P131B.ps1') }
if ($Mode -eq 'Unit') { return }

$repo = Split-Path -Parent $PSScriptRoot
(Get-Process -Id $PID).PriorityClass = 'High'
if (!$RunDirectory) {
    $RunDirectory = "C:\Work\Codex\P145C-$DetectorMode"
}
$runRoot = [IO.Path]::GetFullPath($RunDirectory)
$exportRoot = [IO.Path]::GetFullPath($ExportDirectory)
$utf8 = [Text.UTF8Encoding]::new($false)
$completedLegacyReplay = $false
. (Join-Path $PSScriptRoot 'LfoP143Checkpoint.ps1')

function Export-P145C([string]$Stage) {
    & python -B (Join-Path $frozenRoot 'tests/Export-LfoP145C.py') $runRoot $exportRoot $Stage
    if ($LASTEXITCODE) { throw "P145C export failed at $Stage." }
}

function Invoke-P145CCase($Cell) {
    $fixture = $Cell.fixture
    $block = $Cell.block
    $variant = $Cell.variant
    $fixtureHash = $fixtureHashes[$block]
    $caseHash = Get-P143BTextHash (ConvertTo-Json $fixture -Depth 12 -Compress)
    $path = Get-P143BCasePath $block $fixture.id $variant
    if (Get-P143BCompleted $path $fixture.id $block $variant $fixtureHash $caseHash) { return }
    $row = New-P143BCaseRecord $fixture $block $variant $fixtureHash $caseHash
    $row.memory_root = New-P143BMemoryRoot $null
    [void](New-Item -ItemType File -Path (Join-Path $row.memory_root 'p144-isolated.marker'))
    $arm = $arms[$variant]
    $pre = if ($fixture.pre_mode) { $fixture.pre_mode } else { $arm[0] }
    $post = if ($fixture.post_mode) { $fixture.post_mode } else { $arm[1] }
    $policy = $arm[2]
    $compression = $variant -ceq 'COMPRESSED'
    $stream = [bool]$fixture.stream -or $variant -ceq 'STREAM'
    $configPath = New-P143BRuntimeConfig $row.memory_root
    $config = [IO.File]::ReadAllText($configPath).Replace("PreMode = 'OBSERVE'; PostMode = 'OBSERVE'; ContextPolicy = 'BASELINE'",
        "PreMode = '$pre'; PostMode = '$post'; ContextPolicy = '$policy'")
    if ($compression) { $config = $config.Replace('ContextCompression = $false','ContextCompression = $true') }
    if (!$fixture.production_defaults) {
        $config = $config.Replace('CompactReadSchemaEnabled = $false','CompactReadSchemaEnabled = $true').
            Replace('LeanReadPolicyEnabled = $false','LeanReadPolicyEnabled = $true')
    } else { $config = $config.Replace('StructuredReadEnabled = $true','StructuredReadEnabled = $false') }
    if ($fixture.l3) {
        $config = $config.Replace('StructuredReadEnabled = $true','StructuredReadEnabled = $true' + "`r`n        L3ReadEnabled = " + '$true' + "`r`n        L3IndexEnabled = " + '$true')
    }
    [IO.File]::WriteAllText($configPath,$config,[Text.UTF8Encoding]::new($true))
    $row.configuration = @{pre=$pre;post=$post;placement=$policy;compression=$compression;stream=$stream;g2=$true
        rendered_config_sha256=(Get-P143BHash $configPath)}
    $session = [ordered]@{root=$row.memory_root;settings=$settings;g2_mode='INTERVENE'
        local_calls=[Collections.Generic.List[object]]::new();provider=$fixture.provider;responses=$null
        replay_payload=$null;last_turn=$null
        install_state=[pscustomobject]@{InstallRoot=$row.memory_root;AppRoot=$frozenRoot;LFO=[pscustomobject]@{
            RuntimeContract='v9.7.1-dev';G2RuntimeEnabled=$true;DefaultProfile=$settings.device;MemoryDirectory=$row.memory_root;ConfigPath=$configPath}}}
    if ($Cell.replay) { $session.responses = Get-P144ReplayResponses $fixture }
    Write-Host "[P145C $($settings.device) $block $($fixture.id) $variant]"
    $clock = [Diagnostics.Stopwatch]::StartNew()
    . (Join-Path $frozenRoot 'src/QwenChat.ps1') -Model $manifest.model -ConfigPath $configPath -ContextLengthHint $settings.num_ctx -P144Session $session
    $row.initialization = @{wall_ms=$clock.Elapsed.TotalMilliseconds;registry=$null}
    if ($script:LfoMetaRegistry) {
        $row.initialization.registry = $script:LfoMetaRegistry | Select-Object -Property * -ExcludeProperty active,snapshot
    } elseif ($pre -ne 'OFF' -or $post -ne 'OFF') { throw 'Selected observer requires the isolated L1-M registry.' }
    $expectedSemantic = if ($settings.detector_mode -ceq 'NO_NPU') {'NOT_EVALUATED'} else {'REFERENCE_READY'}
    $actual = $script:LfoG2Controller.InstalledCompetencies
    if (!$actual.Deterministic -or $actual.D2b -cne 'AVAILABLE' -or $actual.Semantic -cne $expectedSemantic) {
        throw ('Unexpected UMA competencies: '+($actual | ConvertTo-Json -Compress))
    }
    if ($expectedSemantic -ceq 'REFERENCE_READY' -and !$script:LfoG2P128Enabled) { throw 'Semantic adapter did not initialize.' }
    if ($expectedSemantic -ceq 'NOT_EVALUATED' -and $script:LfoG2P128Enabled) { throw 'Semantic adapter unexpectedly enabled.' }
    Initialize-P144CaseMemory $fixture
    $script:LfoRouteMode = $fixture.session_mode
    $script:LfoStreamEnabled = $stream
    $clock.Restart()
    Invoke-Qwen $fixture.prompt
    $row.elapsed_ms = $clock.Elapsed.TotalMilliseconds
    $row.turn = $session.last_turn
    if (!$row.turn) { throw "Missing turn capture for $($fixture.id)." }
    $row.local_calls = $session.local_calls.ToArray()
    $row.raw_responses = @($row.local_calls | ForEach-Object response)
    $row.actual_frontier_provider_invocations = 0
    $row.provider_mode = if ($session.provider) { 'DETERMINISTIC_REPLAY' } else { 'BLOCK_BEFORE_PAYLOAD' }
    $row.replay_payload = $session.replay_payload
    if (!$Cell.replay -and $row.local_calls.Count) {
        try {
            $row.gpu = (Invoke-RestMethod "$base/api/ps" -TimeoutSec 8).models | Where-Object name -CEQ $manifest.model
            $resident = @($row.gpu)
            $placementOk = $false
            if ($resident.Count -eq 1 -and $null -ne $row.gpu -and
                $null -ne $row.gpu.PSObject.Properties['size_vram'] -and
                [long]$row.gpu.size -gt 0) {
                $placementOk = if ($settings.device -ceq 'CPU') {
                    [long]$row.gpu.size_vram -eq 0
                } else {
                    [long]$row.gpu.size_vram -eq [long]$row.gpu.size
                }
            }
            $row.gpu_verified = ($placementOk -and $row.gpu.digest -ceq $manifest.model_digest -and
                [int]$row.gpu.context_length -eq $settings.num_ctx)
        } catch { $row.gpu_verified = $false; $row.gpu_verification_error = $_.Exception.Message }
    }
    $row.l0 = Get-Content -LiteralPath (Get-MonthlyLogPath 'conversation') -Encoding UTF8 -Tail 1 | ConvertFrom-Json
    $row.l0_verified = $row.l0.turn_id -eq 6 -and $row.l0.user -ceq $fixture.prompt -and $row.l0.assistant -ceq $row.turn.answer -and
        $row.l0.external_evidence_status -ceq $row.turn.external_evidence_status -and $row.l0.stage_sources[-1].source_field -ceq 'assistant'
    $row.trace = Get-Content -LiteralPath (Get-MonthlyLogPath 'trace') -Encoding UTF8 -Tail 1 | ConvertFrom-Json
    $db = Open-LfoMemoryReadOnly $script:StructuredMemoryPath
    try {
        $row.readback = [ordered]@{l1_state=(Get-WorkingMemoryRaw);pending=@(Get-PendingNoteRecords)
            l2=@(Invoke-LfoSqliteQuery $db 'SELECT * FROM current_facts ORDER BY id;')
            attribute=@(if ($fixture.subject) {
                Invoke-LfoSqliteQuery $db 'SELECT COALESCE(f.value_text,f.value_integer,f.value_real) AS Value, f.source_turn AS SourceTurn FROM current_facts f JOIN entity_names n ON n.entity_id=f.subject_entity_id WHERE n.normalized_name=? AND f.predicate=? AND f.scope_id=? ORDER BY f.id DESC;' @(
                    (ConvertTo-LfoEntityNameKey $fixture.subject),$fixture.predicate,'conversation:1')
            })}
    } finally { Close-LfoSqliteDatabase $db }
    $row.processing = @()
    $processingPath = Join-Path $script:StateDir 'g2-processing.db'
    if (Test-Path -LiteralPath $processingPath -PathType Leaf) {
        $procDb = Open-LfoMemoryReadOnly $processingPath
        try {
            $row.processing = @(Invoke-LfoSqliteQuery $procDb 'SELECT id,scope_id FROM g2_processing_v1;' |
                ForEach-Object { Read-LfoG2ProcessingRecord $procDb $_.id $_.scope_id })
        } finally { Close-LfoSqliteDatabase $procDb }
    }
    $row.completed_utc = [DateTime]::UtcNow.ToString('o')
    Write-P143BJson $path $row -New
    Export-P145C running
    if ($row.gpu_verified -eq $false) { throw 'Pinned UMA placement could not be verified. The completed case was preserved.' }
}

$arms = [ordered]@{
    OFF=@('OFF','OFF','BASELINE'); PRE_OBSERVE=@('OBSERVE','OFF','BASELINE'); PRE_ACTIVE=@('ACTIVE','OFF','BASELINE')
    POST_OBSERVE=@('OFF','OBSERVE','BASELINE'); POST_ACTIVE=@('OFF','ACTIVE','BASELINE')
    BASELINE=@('OFF','OFF','BASELINE'); SEPARATED=@('OFF','OFF','SEPARATED'); COMPRESSED=@('OFF','OFF','SEPARATED')
    BUFFERED=@('OBSERVE','OBSERVE','BASELINE'); STREAM=@('OBSERVE','OBSERVE','BASELINE'); PROFILE_DEFAULT=@('OBSERVE','OBSERVE','BASELINE')
}
$ctx = 16384
$layers = 99
$settings = [ordered]@{host='MS1';device='UMA';detector_mode=$DetectorMode;num_ctx=$ctx;num_gpu=$layers;seed=14302;think=$false
    temperature=0.10;num_predict=1024;ollama_version='0.40.16';cloud_disabled=$true}
$model = 'lfo-qwen3.5-35b-uma16k:latest'
$digest = '0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954'
$freshPath = Join-Path $PSScriptRoot 'fixtures/p144b/fresh.json'
$priorPath = Join-Path $PSScriptRoot 'fixtures/p144/cases.json'
$olderPath = Join-Path $PSScriptRoot 'fixtures/p143c/live.json'
$fresh = Read-P143BJson $freshPath
$prior = Read-P143BJson $priorPath
$historical = @((Read-P143BJson $olderPath) | Where-Object id -CIn @('l08','l10','l11','l20','l31','l35'))
if ($fresh.Count -lt 24 -or @($fresh.id | Sort-Object -Unique).Count -ne $fresh.Count -or $historical.Count -ne 6) {
    throw 'Missing or duplicate P144B fixtures.'
}
$calibrationHash = (Read-P143BJson (Join-Path $repo 'config/l1m-calibration.json')).calibration_sha256
$fixtureHashes = [ordered]@{
    fresh=(Get-P143BHash $freshPath); p143c_retest=(Get-P143BHash $olderPath)
    p144_retest=(Get-P143BHash $priorPath); p144_matrix_retest=(Get-P143BHash $priorPath); p144_replay=(Get-P143BHash $priorPath)
}
# Identical fixtures in both arms. No simulated model or external provider calls.
$selection = [ordered]@{
    'admission-rail'='PRE_ACTIVE'; 'quoted-forecast'='PRE_ACTIVE'
    'trailing-ban'='POST_ACTIVE'; 'authority-correction'='SEPARATED'
    'authority-continuity'='SEPARATED'
}
$extraPath = Join-Path $PSScriptRoot 'fixtures/p145c/uma.json'
$extra = Read-P143BJson $extraPath
$fixtureHashes['uma'] = Get-P143BHash $extraPath
$plan = @(
    foreach ($id in $selection.Keys) {
        $matches = @($fresh | Where-Object id -CEQ $id)
        if ($matches.Count -ne 1) { throw "Missing or duplicate fixture: $id" }
        @{fixture=$matches[0];block='fresh';variant=$selection[$id];replay=$false}
    }
    foreach ($id in @('ordinary-sum','typed-sum')) {
        $matches = @($prior.matrix | Where-Object id -CEQ $id)
        if ($matches.Count -ne 1) { throw "Missing or duplicate fixture: $id" }
        $fixture = $matches[0] | ConvertTo-Json -Depth 20 -Compress | ConvertFrom-Json
        $fixture | Add-Member -NotePropertyName production_defaults -NotePropertyValue $true -Force
        @{fixture=$fixture;block='p144_matrix_retest';variant='PROFILE_DEFAULT';replay=$false}
    }
    foreach ($fixture in $extra) { @{fixture=$fixture;block='uma';variant='PROFILE_DEFAULT';replay=$false} }
)
if ($plan.Count -ne 10) { throw 'Unexpected P145C cell count.' }
if ($Mode -eq 'Replay') { throw 'P145C is live-only.' }
$planned = [ordered]@{}
foreach ($group in $plan | Group-Object { $_.block }) { $planned[$group.Name] = $group.Count }
$source = [ordered]@{}
$testInputs = @('tests/Invoke-LfoP145C.ps1','tests/Export-LfoP145C.py','tests/Test-LfoP144B.ps1','tests/Export-LfoP144B.py',
    'tests/Invoke-LfoP144.ps1','tests/Export-LfoP144.py','tests/LfoP143Checkpoint.ps1',
    'tests/fixtures/p143c/live.json','tests/fixtures/p144/cases.json','tests/fixtures/p144b/fresh.json','tests/fixtures/p145c/uma.json','tests/Test-LfoG2P131B.ps1')
$runtimeInputs = @(git -C $repo ls-files --cached --others --exclude-standard -- src policy config schema .gitattributes)
if ($LASTEXITCODE -ne 0 -or !$runtimeInputs.Count) { throw 'Cannot enumerate runtime inputs.' }
foreach ($file in (@($runtimeInputs) + $testInputs | Sort-Object -Unique)) { $source[$file] = Get-P143BHash (Join-Path $repo $file) }
$head = git -C $repo rev-parse HEAD
if ((git -C $repo branch --show-current) -cne 'v9.7.1-dev') { throw 'P145C requires v9.7.1-dev.' }
$sourceRevision = $head + '+' + (Get-P143BTextHash (ConvertTo-Json $source -Compress))
$identity = [ordered]@{source_revision=$sourceRevision;settings=$settings;fixture_sha256=$fixtureHashes;arms=$arms
    model=$model;model_digest=$digest;planned=$planned;calibration_sha256=$calibrationHash}
$configHash = Get-P143BTextHash (ConvertTo-Json $identity -Depth 15 -Compress)

[void](New-Item -ItemType Directory -Force -Path $runRoot,(Join-Path $runRoot 'cases'),(Join-Path $runRoot 'memory'))
$lock = [IO.File]::Open((Join-Path $runRoot 'runner.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
$manifest = $null
$service = $null
$oldEnvironment = @{}
try {
    $manifestPath = Join-Path $runRoot 'manifest.json'
    if (Test-Path -LiteralPath $manifestPath) {
        if (!$Resume) { throw 'Existing P145C run requires -Resume.' }
        $priorManifest = Read-P143BJson $manifestPath
        if ($priorManifest.schema -cne 'lfo-p145c-manifest-v1' -or $priorManifest.configuration_sha256 -cne $configHash -or
            $priorManifest.session_id -cnotmatch '^[a-f0-9]{32}$') { throw 'Incompatible P145C resume. Existing artifacts were preserved.' }
        $manifest = $priorManifest
    } else {
        if ($Resume) { throw 'No P145C manifest exists in the requested run directory.' }
        $manifest = [ordered]@{schema='lfo-p145c-manifest-v1';session_id=[guid]::NewGuid().ToString('N');
            source_sha256=$source;configuration_sha256=$configHash;existing_settings_modified=$false}
        foreach ($key in $identity.Keys) { $manifest[$key] = $identity[$key] }
        Write-P143BJson $manifestPath $manifest -New
    }
    $frozenRoot = Join-Path $runRoot 'frozen-source'
    foreach ($relative in $source.Keys) {
        $destination = Join-Path $frozenRoot $relative
        if (!(Test-Path -LiteralPath $destination -PathType Leaf)) {
            [void](New-Item -Force -ItemType Directory -Path (Split-Path -Parent $destination))
            [IO.File]::Copy((Join-Path $repo $relative),$destination)
        }
        if ((Get-P143BHash $destination) -cne $source[$relative]) { throw "Frozen source differs for $relative." }
    }
    if ($Mode -eq 'Prepare') { Export-P145C prepared; return }
    $probe = New-Object Net.Sockets.TcpClient
    $ready = $false
    try {
        $connection = $probe.ConnectAsync('127.0.0.1',52625)
        $ready = $connection.Wait(1000) -and $probe.Connected
    } catch { $ready = $false } finally { $probe.Dispose() }
    if ($ready -ne ($DetectorMode -ceq 'WITH_NPU')) { throw 'FLM listener state does not match DetectorMode.' }

    # Import function definitions only, as in the L0 unit harness. The historical
    # runner's executable top-level code never runs in P144B.
    $tokens = $null; $parseErrors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $frozenRoot 'tests/Invoke-LfoP144.ps1'),[ref]$tokens,[ref]$parseErrors)
    if ($parseErrors.Count) { throw ($parseErrors | Out-String) }
    foreach ($helper in 'New-P144Response','Get-P144ReplayResponses','Initialize-P144CaseMemory') {
        $definition = $ast.EndBlock.Statements | Where-Object {
            $_ -is [Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -ceq $helper }
        if (!$definition) { throw "Missing P144 harness helper $helper." }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $configTemplate = Get-Content -LiteralPath (Join-Path $frozenRoot 'config/QwenChat.config.psd1') -Raw -Encoding UTF8
    $pending = @(
        foreach ($cell in $plan) {
            $path = Get-P143BCasePath $cell.block $cell.fixture.id $cell.variant
            $hash = Get-P143BTextHash (ConvertTo-Json $cell.fixture -Depth 12 -Compress)
            if (Get-P143BCompleted $path $cell.fixture.id $cell.block $cell.variant $fixtureHashes[$cell.block] $hash) { continue }
            if ($Mode -eq 'Complete' -or ($Mode -eq 'Replay' -and $cell.replay) -or ($Mode -eq 'Live' -and !$cell.replay)) { $cell }
        }
    )
    $environment = @{LFO_RUNTIME_DEVICE=$settings.device;LFO_RUNTIME_BATCH=$null;LFO_INSTALL_ROOT=$null;LFO_L4_ENABLED='0'
        LFO_EPISTEMIC_PROFILE=$null;LFO_G2_RUNTIME_OBSERVE=$null;LFO_G2_MODELS_CONFIG=$null;LFO_G2_COMPUTE_SHADOW=$null}
    $base = 'http://127.0.0.1:1'
    $livePending = @($pending | Where-Object { !$_.replay })
    if ($livePending.Count) {
        if ($env:COMPUTERNAME -ine $settings.host) { throw 'Run the pinned live profile on MS1.' }
        $installed = (Read-P143BJson $InstallStatePath).Ollama
        $modelStore = [IO.Path]::GetFullPath($installed.ModelsDirectory)
        $profilePath = Join-Path $runRoot 'live-identity.json'
        $liveIdentity = [ordered]@{executable_sha256=(Get-P143BHash $installed.Executable);model_store=$modelStore}
        if (Test-Path -LiteralPath $profilePath) {
            $pinned = Read-P143BJson $profilePath
            if ($pinned.executable_sha256 -cne $liveIdentity.executable_sha256 -or $pinned.model_store -cne $modelStore) {
                throw 'Live executable or model-store identity differs from the first invocation.'
            }
        }
        $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
        $listener.Start()
        $address = '127.0.0.1:' + $listener.LocalEndpoint.Port
        $listener.Stop()
        $base = 'http://' + $address
        $environment += @{OLLAMA_HOST=$address;OLLAMA_MODELS=$modelStore;OLLAMA_CONTEXT_LENGTH=[string]$settings.num_ctx;OLLAMA_DEBUG='1'
            OLLAMA_NUM_PARALLEL='1';OLLAMA_MAX_LOADED_MODELS='1';OLLAMA_NO_CLOUD='1'}
    }
    foreach ($key in $environment.Keys) {
        $oldEnvironment[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
        [Environment]::SetEnvironmentVariable($key,$environment[$key],'Process')
    }
    Export-P145C running
    foreach ($cell in $pending | Where-Object { $_.replay }) { Invoke-P145CCase $cell }
    if ($livePending.Count) {
        $suffix = [guid]::NewGuid().ToString('N')
        $service = Start-Process -FilePath $installed.Executable -ArgumentList 'serve' -WindowStyle Hidden -PassThru `
            -RedirectStandardOutput (Join-Path $runRoot "ollama-$suffix.out") -RedirectStandardError (Join-Path $runRoot "ollama-$suffix.err")
        try { $service.PriorityClass = 'High' } catch { Write-Warning 'Owned Ollama priority could not be raised.' }
        $deadline = [DateTime]::UtcNow.AddSeconds(35)
        $version = $null
        do {
            if ($service.HasExited) { throw 'Owned Ollama exited during startup.' }
            try { $version = Invoke-RestMethod "$base/api/version" -TimeoutSec 2 } catch { Start-Sleep -Milliseconds 250 }
        } until ($version -or [DateTime]::UtcNow -gt $deadline)
        $tag = (Invoke-RestMethod "$base/api/tags" -TimeoutSec 5).models | Where-Object name -CEQ $model
        if ($version.version -cne $settings.ollama_version -or $tag.digest -cne $digest) { throw 'Pinned Ollama version or model digest unavailable.' }
        $modelInfo = Invoke-RestMethod "$base/api/show" -Method Post -ContentType 'application/json' -Body (ConvertTo-Json @{model=$model} -Compress) -TimeoutSec 5
        if (!(Test-Path -LiteralPath $profilePath)) { Write-P143BJson $profilePath $liveIdentity -New }
        Write-P143BJson (Join-Path $runRoot "profile-$suffix.json") @{version=$version.version;tag=$tag;parameter_defaults=$modelInfo.parameters;endpoint=$base} -New
        foreach ($cell in $livePending) { Invoke-P145CCase $cell }
    }
    $finished = @(Get-ChildItem -LiteralPath (Join-Path $runRoot 'cases') -Filter '*.json' -File).Count -eq $plan.Count
    Export-P145C $(if ($finished) { 'finished' } else { "$Mode finished" })
} catch {
    if ($manifest -and (Test-Path -LiteralPath (Join-Path $frozenRoot 'tests/Export-LfoP145C.py'))) {
        Write-P143BJson (Join-Path $runRoot 'runner-error.json') @{failure=$_.ToString();stack=$_.ScriptStackTrace}
        Export-P145C interrupted
    }
    throw
} finally {
    if ($service -and !$service.HasExited) { Stop-Process -Id $service.Id -Force; $null = $service.WaitForExit(5000) }
    foreach ($key in $oldEnvironment.Keys) { [Environment]::SetEnvironmentVariable($key,$oldEnvironment[$key],'Process') }
    $lock.Dispose()
}
