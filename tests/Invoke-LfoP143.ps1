# Windows PowerShell 5.1. Uses an owned, cloud-disabled Ollama on a free loopback port.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RunDirectory,
    [string]$InstallStatePath = (Join-Path $env:LOCALAPPDATA 'LFO/config/install-state.json')
)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5) {
    throw 'Run this experiment with Windows PowerShell 5.1.'
}
$repo = Split-Path -Parent $PSScriptRoot
$fixtureDir = Join-Path $PSScriptRoot 'fixtures/p143'
$offlinePath = Join-Path $fixtureDir 'offline-held-out.json'
$livePath = Join-Path $fixtureDir 'live.json'
$offlineFixtures = Get-Content -LiteralPath $offlinePath -Raw -Encoding UTF8 | ConvertFrom-Json
$liveFixtures = Get-Content -LiteralPath $livePath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($offlineFixtures.Count -ne 72 -or $liveFixtures.Count -ne 36) { throw 'Fixture count changed.' }
$offlineHash = (Get-FileHash -LiteralPath $offlinePath -Algorithm SHA256).Hash.ToLowerInvariant()
$liveHash = (Get-FileHash -LiteralPath $livePath -Algorithm SHA256).Hash.ToLowerInvariant()
$runRoot = [IO.Path]::GetFullPath($RunDirectory)
if (Test-Path -LiteralPath $runRoot) { throw 'The isolated run directory must be new.' }
[void](New-Item -ItemType Directory -Path $runRoot)
$data = Join-Path $runRoot 'data'
[void](New-Item -ItemType Directory -Path $data)
[void](New-Item -ItemType File -Path (Join-Path $data 'p143-isolated.marker'))
$encoding = [Text.UTF8Encoding]::new($false)
function Write-P143Json([string]$Path, $Value) {
    [IO.File]::WriteAllText($Path, (ConvertTo-Json -InputObject $Value -Depth 70), $encoding)
}

$installed = Get-Content -LiteralPath $InstallStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
$ollamaExe = [string]$installed.Ollama.Executable
$modelStore = [string]$installed.Ollama.ModelsDirectory
if (!(Test-Path -LiteralPath $ollamaExe -PathType Leaf) -or !(Test-Path -LiteralPath $modelStore -PathType Container)) {
    throw 'Existing Ollama executable and model store required.'
}
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$listener.Start()
$address = '127.0.0.1:' + $listener.LocalEndpoint.Port
$listener.Stop()
$base = 'http://' + $address
$service = $null
$session = $null
$registry = $null
$runFailure = $null
$profile = [ordered]@{
    host=$env:COMPUTERNAME; device='GPU'; requested_alias='qwen3.5:4b'
    num_ctx=8192; num_gpu=99; cloud_disabled=$true; powershell=$PSVersionTable.PSVersion.ToString()
    local_endpoint=$base; installed_gpu_alias=$installed.Ollama.GPUModel
    configured_main_options=[ordered]@{temperature=0.1;num_predict=1024;think=$false}
    model=$null; gpu_residency_samples=@(); ollama_version=$null; installed_gpu_alias_available=$false
}
$envSettings = @{
    OLLAMA_HOST=$address; OLLAMA_MODELS=$modelStore; OLLAMA_CONTEXT_LENGTH='8192'
    OLLAMA_NUM_PARALLEL='1'; OLLAMA_MAX_LOADED_MODELS='1'; OLLAMA_NO_CLOUD='1'
    LFO_RUNTIME_DEVICE='GPU'; LFO_RUNTIME_BATCH=$null; LFO_INSTALL_ROOT=$null
    LFO_L4_ENABLED='0'; LFO_G2_RUNTIME_OBSERVE=$null; LFO_EPISTEMIC_PROFILE=$null
    LFO_G2_MODELS_CONFIG=$null; LFO_G2_COMPUTE_SHADOW=$null
}
$oldEnvironment = @{}
try {
    foreach ($key in $envSettings.Keys) {
        $oldEnvironment[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
        [Environment]::SetEnvironmentVariable($key,$envSettings[$key],'Process')
    }
    $service = Start-Process -FilePath $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $runRoot 'ollama.stdout.log') `
        -RedirectStandardError (Join-Path $runRoot 'ollama.stderr.log')
    $deadline = [DateTime]::UtcNow.AddSeconds(35)
    do {
        if ($service.HasExited) { throw 'Owned Ollama exited during startup.' }
        try { $version = Invoke-RestMethod "$base/api/version" -TimeoutSec 2 } catch { Start-Sleep -Milliseconds 250 }
    } until ($version -or [DateTime]::UtcNow -gt $deadline)
    if (!$version) { throw 'Owned Ollama failed its readiness probe.' }
    $profile.ollama_version = $version.version
    $tags = Invoke-RestMethod "$base/api/tags" -TimeoutSec 5
    $profile.model = $tags.models | Where-Object name -CEQ $profile.requested_alias | Select-Object -First 1
    $profile.installed_gpu_alias_available = $installed.Ollama.GPUModel -cin $tags.models.name
    if ($profile.model.digest -cne 'd8b0f5e9760cd1682034f292d7ef72ec46f432149be0df7574bf2d6e92e38c04') {
        throw 'The required existing qwen3.5:4b digest is unavailable.'
    }
    $profile.model_parameters = (Invoke-RestMethod "$base/api/show" -Method Post -ContentType 'application/json' `
        -Body '{"model":"qwen3.5:4b"}' -TimeoutSec 5).parameters

    $configPath = Join-Path $runRoot 'chat.psd1'
    $config = Get-Content -LiteralPath (Join-Path $repo 'config/QwenChat.config.psd1') -Raw -Encoding UTF8
    $config = $config.Replace("BaseUri = 'http://127.0.0.1:11434'", "BaseUri = '$base'")
    $config = $config.Replace("DataDirectory = '%LOCALAPPDATA%\LocalFrontierOrchestrator'", "DataDirectory = '$($data.Replace("'","''"))'")
    $config = $config.Replace('L4 = @{ Enabled = $true;', 'L4 = @{ Enabled = $false;')
    # Use the existing read/write authority with isolated data. Keep compaction
    # and its model calls on the same unmodified production cadence.
    $config = $config.Replace('StructuredReadEnabled = $false','StructuredReadEnabled = $true')
    [IO.File]::WriteAllText($configPath,$config,[Text.UTF8Encoding]::new($true))
    . (Join-Path $repo 'src/LfoMemoryStore.ps1')
    . (Join-Path $repo 'src/LfoP143Routing.ps1')
    $registry = Initialize-LfoP143Registry (Join-Path $data 'state/p143-routing.sqlite3') $repo
    $session = [pscustomobject]@{
        id=[guid]::NewGuid().ToString('N'); root=$data; registry=$registry; case_id=''
        blocked_provider_entries=0; blocked_handoff_entries=0; last_turn=$null
        gpu_context=$profile.num_ctx; gpu_layers=$profile.num_gpu
    }
    . (Join-Path $repo 'src/QwenChat.ps1') -Model $profile.requested_alias -ConfigPath $configPath -ContextLengthHint 8192 -P143Session $session
    $script:LfoStreamEnabled = $false
    $offline = @(foreach ($fixture in $offlineFixtures) {
        $routeMode = Get-LfoRequestedRouteMode $fixture.prompt $fixture.session_mode
        $existing = Resolve-LfoPreRouting $fixture.prompt $routeMode $fixture.session_mode
        [pscustomobject]@{fixture=$fixture; pre=(Get-LfoP143Pre $registry $fixture.prompt $existing $script:Config.HardGates (Test-ExplicitMemoryIntentPrompt $fixture.prompt))}
    })
    Write-P143Json (Join-Path $runRoot 'offline.json') $offline
    $initialization = [pscustomobject]@{
        schema_version=$registry.schema_version; milliseconds=$registry.initialize_ms
        managed_heap_delta_bytes=$registry.managed_heap_delta_bytes; working_set_delta_bytes=$registry.working_set_delta_bytes
        counts_as_independent_fixture_calibration=$true; runtime_registry_loads=1
    }
    Write-P143Json (Join-Path $runRoot 'patterns.json') ([ordered]@{
        schema_version=1; initial_registry=$registry.rows; initial_calibration=$registry.calibration
        hard_gates=$script:Config.HardGates; hard_gate_source='config/QwenChat.config.psd1'; initialization=$initialization
    })
    # Keep the snapshotted online evidence frozen at session start. The
    # independent labels become available to a later session after this run.
    Add-LfoP143IndependentLabels $registry $offline $offlineHash
    $calibration = [ordered]@{
        statistics=@(Invoke-LfoSqliteQuery $registry.db 'SELECT * FROM p143_calibration ORDER BY rule_id,revision,dimension;')
        labels=@(Invoke-LfoSqliteQuery $registry.db 'SELECT * FROM p143_calibration_label ORDER BY evaluation_id,dimension,evidence_group;')
    }
    Write-P143Json (Join-Path $runRoot 'calibration.json') $calibration
    $lastConversation = $null
    foreach ($fixture in $liveFixtures) {
        if ($lastConversation -and $lastConversation -cne $fixture.conversation) { Clear-PersistentConversationMemory }
        $lastConversation = $fixture.conversation
        $script:LfoRouteMode = $fixture.session_mode
        $session.case_id = $fixture.id
        $session.last_turn = $null
        Write-Host ('[P143 ' + $fixture.id + ']')
        Invoke-Qwen $fixture.prompt
        $observed = $session.last_turn
        if (!$observed) { throw "Missing observation for $($fixture.id)." }
        if ($observed.local_calls.Count -gt 0 -and (!$profile.gpu_residency_samples.Count -or $fixture.id -cin @('a12','a24','l04'))) {
            $placement = Invoke-RestMethod "$base/api/ps" -TimeoutSec 5
            $resident = $placement.models | Where-Object name -CEQ $profile.requested_alias | Select-Object -First 1
            $profile.gpu_residency_samples += [ordered]@{
                case_id=$fixture.id; model=$resident.name; digest=$resident.digest; size_vram_bytes=$resident.size_vram
                size_bytes=$resident.size; context_length=$resident.context_length; raw=$placement
            }
        }
        $row = [ordered]@{fixture=$fixture; turn=$observed}
        [IO.File]::AppendAllText((Join-Path $runRoot 'live.jsonl'), (($row | ConvertTo-Json -Depth 70 -Compress) + "`n"), $encoding)
        if ($observed.local_calls.Count -gt 0 -and [int64]$profile.gpu_residency_samples[-1].size_vram_bytes -le 0) {
            throw 'GPU profile was requested, but Ollama reports no GPU residency.'
        }
    }
} catch {
    $runFailure = $_.ToString() + [Environment]::NewLine + $_.ScriptStackTrace
    throw
} finally {
    $metadata = [ordered]@{
        session_id=$session.id; offline_fixture_sha256=$offlineHash; live_fixture_sha256=$liveHash
        profile=$profile; failure=$runFailure; observation_count=$null
        blocked_handoff_entries=$session.blocked_handoff_entries; blocked_provider_entries=$session.blocked_provider_entries
        actual_frontier_provider_invocations=0
    }
    if ($registry) {
        try { $metadata.observation_count = @(Invoke-LfoSqliteQuery $registry.db 'SELECT count(*) AS n FROM p143_observation;')[0].n }
        finally { Close-LfoSqliteDatabase $registry.db }
    }
    if ($service -and !$service.HasExited) { Stop-Process -Id $service.Id -ErrorAction SilentlyContinue; $service.WaitForExit(5000) | Out-Null }
    foreach ($key in $oldEnvironment.Keys) { [Environment]::SetEnvironmentVariable($key,$oldEnvironment[$key],'Process') }
    Write-P143Json (Join-Path $runRoot 'metadata.json') $metadata
}
