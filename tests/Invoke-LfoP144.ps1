[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RunDirectory,
    [string]$ExportDirectory = 'C:\Transfer\Export\LFO',
    [string]$InstallStatePath = (Join-Path $env:LOCALAPPDATA 'LFO/config/install-state.json'),
    [switch]$Smoke
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if ($env:COMPUTERNAME -ine 'MS1' -or $PSVersionTable.PSEdition -cne 'Desktop') {
    throw 'Run P144 with Windows PowerShell 5.1 on MS1.'
}
$repo = Split-Path -Parent $PSScriptRoot
$runRoot = [IO.Path]::GetFullPath($RunDirectory)
$exportRoot = if ($Smoke) { $runRoot } else { [IO.Path]::GetFullPath($ExportDirectory) }
$utf8 = [Text.UTF8Encoding]::new($false)
$completedLegacyReplay = $false
. (Join-Path $PSScriptRoot 'LfoP143Checkpoint.ps1')

function Export-P144([string]$Stage) {
    python (Join-Path $PSScriptRoot 'Export-LfoP144.py') $runRoot $exportRoot $Stage
    if ($LASTEXITCODE) { throw "P144 export failed at $Stage." }
}

function New-P144Response([string]$Raw) {
    [pscustomobject]@{model=$manifest.model; message=[pscustomobject]@{role='assistant';content=$Raw}; done=$true; done_reason='stop'}
}

function Get-P144ReplayResponses($Fixture) {
    $response = @{}
    if ($Fixture.local_failure) { $response.local_generation = @{error='Injected local transport failure'}; return $response }
    $ops = @($Fixture.proposal | Where-Object { $_ })
    $envelope = @{answer=[string]$Fixture.answer; memory_note=[string]$Fixture.note; memory_ops=$ops}
    if ($Fixture.provider) {
        if (!$Fixture.provider.error) {
            $envelope.answer = [string]$Fixture.synthesis_answer
            $raw = if ($Fixture.synthesis_raw) { $Fixture.synthesis_raw } else { ConvertTo-Json $envelope -Depth 10 -Compress }
            $response.frontier_synthesis = New-P144Response $raw
        } else { $response.unused = $true }
    } else {
        $envelope.route = if ($Fixture.model_route) { $Fixture.model_route } else { 'LOCAL' }
        $raw = if ($Fixture.raw) { $Fixture.raw } else { ConvertTo-Json $envelope -Depth 10 -Compress }
        $response.local_generation = New-P144Response $raw
        if ($Fixture.recovery_answer) {
            $response.answer_recovery = New-P144Response (ConvertTo-Json @{answer=$Fixture.recovery_answer} -Compress)
        }
    }
    $response
}

function Initialize-P144CaseMemory($Fixture) {
    if ($Fixture.state) { Write-TextUtf8NoBom $script:WorkingMemoryPath $Fixture.state }
    if ($Fixture.pending) {
        Append-JsonLine $script:PendingNotesPath @{turn_id=1; timestamp='2026-11-01T00:00:00Z'; note=$Fixture.pending}
    }
    if ($Fixture.old_answer -or $Fixture.recent_answer) {
        $oldLog = Join-Path $script:LogDir 'conversation-2026-11.jsonl'
        $entry = @{event='turn'; epoch=1; turn_id=1; external_evidence_status='NONE'; route='LOCAL'; timestamp='2026-11-01T00:00:00Z'}
        $entry.user = if ($Fixture.recent_user) { $Fixture.recent_user } else { "What did the archived $($Fixture.subject) inventory list?" }
        $entry.assistant = if ($Fixture.recent_answer) { $Fixture.recent_answer } else { $Fixture.old_answer }
        Append-JsonLine $oldLog $entry
        if ($Fixture.old_answer) {
            foreach ($id in 2..5) {
                Append-JsonLine $oldLog @{event='turn'; epoch=1; turn_id=$id; user="Say filler $id."; assistant="Filler $id."; route='LOCAL'; external_evidence_status='NONE'}
            }
        }
        if ($Fixture.l3) {
            $firstLine = Get-Content -LiteralPath $oldLog -Encoding UTF8 -TotalCount 1
            $firstBytes = $utf8.GetByteCount($firstLine + [Environment]::NewLine)
            $null = Invoke-LfoL3PostTurnIndex $entry.user $entry.assistant 1 1 $script:StructuredMemoryPath $script:L3Path $script:L3TopicRules ([IO.Path]::GetFileName($oldLog)) 0 $firstBytes
        }
        Load-RecentConversationFromDisk
    }
    $db = Open-LfoMemoryStore $script:StructuredMemoryPath
    try {
        if ($null -ne $Fixture.seed_value) {
            $value = if ($Fixture.seed_value -is [int]) { [long]$Fixture.seed_value } else { $Fixture.seed_value }
            $null = Set-LfoMemoryAttribute $db $Fixture.subject $Fixture.predicate $value 1 'server' 'conversation:1'
        }
        if ($Fixture.db_failure) {
            Invoke-LfoSqliteExec $db "CREATE TRIGGER p144_injected_failure BEFORE INSERT ON facts BEGIN SELECT RAISE(ABORT, 'P144 injected write failure'); END;"
        }
    } finally { Close-LfoSqliteDatabase $db }
    $script:RuntimeState.next_turn_id = 6
}

function Invoke-P144Case($Fixture, [string]$Block, [string]$Variant) {
    $fixtureHash = $fixtureHashes[$Block]
    $caseHash = Get-P143BTextHash (ConvertTo-Json $Fixture -Depth 12 -Compress)
    $path = Get-P143BCasePath $Block $Fixture.id $Variant
    if (Get-P143BCompleted $path $Fixture.id $Block $Variant $fixtureHash $caseHash) { return }
    $row = New-P143BCaseRecord $Fixture $Block $Variant $fixtureHash $caseHash
    $row.memory_root = New-P143BMemoryRoot $null
    [void](New-Item -ItemType File -Path (Join-Path $row.memory_root 'p144-isolated.marker'))
    $g2 = $Variant -cin @('B','D','E','F')
    $sec = $Variant -cin @('C','D','F')
    $meta = $Variant -cin @('E','F')
    $pre = if ($Fixture.pre_mode) { $Fixture.pre_mode } elseif ($meta) { 'ACTIVE' } else { 'OFF' }
    $post = if ($Fixture.post_mode) { $Fixture.post_mode } elseif ($meta) { 'OBSERVE' } else { 'OFF' }
    $placement = if ($sec) { 'VALIDATED' } else { 'BASELINE' }
    $configPath = New-P143BRuntimeConfig $row.memory_root
    $config = [IO.File]::ReadAllText($configPath)
    $config = $config.Replace("PreMode = 'OBSERVE'; PostMode = 'OBSERVE'; ContextPolicy = 'BASELINE'",
        "PreMode = '$pre'; PostMode = '$post'; ContextPolicy = '$placement'")
    if ($Fixture.production_defaults) {
        $config = $config.Replace('StructuredReadEnabled = $true','StructuredReadEnabled = $false')
    } else {
        $config = $config.Replace('CompactReadSchemaEnabled = $false','CompactReadSchemaEnabled = $true').
            Replace('LeanReadPolicyEnabled = $false','LeanReadPolicyEnabled = $true')
    }
    if ($Fixture.l3) {
        $config = $config.Replace('StructuredReadEnabled = $true',(@('StructuredReadEnabled = $true','        L3ReadEnabled = $true','        L3IndexEnabled = $true') -join [Environment]::NewLine))
    }
    [IO.File]::WriteAllText($configPath,$config,[Text.UTF8Encoding]::new($true))
    $row.configuration = @{pre=$pre; post=$post; placement=$placement; g2=$g2; stream=[bool]$Fixture.stream
        rendered_config_sha256=(Get-P143BHash $configPath)}
    $session = [ordered]@{
        root=$row.memory_root; settings=$settings; g2_mode=$(if ($g2) {'INTERVENE'} else {'OFF'})
        install_state=[pscustomobject]@{InstallRoot=$row.memory_root; AppRoot=$frozenRoot; LFO=[pscustomobject]@{
            RuntimeContract='v9.7.1-dev'; G2RuntimeEnabled=$g2; DefaultProfile='GPU'; MemoryDirectory=$row.memory_root; ConfigPath=$configPath}}
        local_calls=(New-Object 'System.Collections.Generic.List[object]'); provider=$Fixture.provider; responses=$null
        replay_payload=$null; last_turn=$null
    }
    if ($Block -ceq 'replay') { $session.responses = Get-P144ReplayResponses $Fixture }
    Write-Host "[P144 $Block $($Fixture.id) $Variant]"
    $heap = [GC]::GetTotalMemory($true)
    $init = [Diagnostics.Stopwatch]::StartNew()
    . (Join-Path $frozenRoot 'src/QwenChat.ps1') -Model $manifest.model -ConfigPath $configPath -ContextLengthHint $settings.num_ctx -P144Session $session
    $init.Stop()
    $row.initialization = @{wall_ms=$init.Elapsed.TotalMilliseconds; managed_heap_delta_bytes=([GC]::GetTotalMemory($true)-$heap)
        registry=$(if ($script:LfoMetaRegistry) { $script:LfoMetaRegistry | Select-Object -Property * -ExcludeProperty active,snapshot })}
    if (($pre -ne 'OFF' -or $post -ne 'OFF') -and !$script:LfoMetaRegistry) { throw 'P144 registry required by the selected mode.' }
    Initialize-P144CaseMemory $Fixture
    $script:LfoRouteMode = $Fixture.session_mode
    $script:LfoStreamEnabled = [bool]$Fixture.stream
    $clock = [Diagnostics.Stopwatch]::StartNew()
    Invoke-Qwen $Fixture.prompt
    $clock.Stop()
    $row.elapsed_ms = $clock.Elapsed.TotalMilliseconds
    $row.turn = $session.last_turn
    if (!$row.turn) { throw "Missing turn capture for $($Fixture.id)." }
    $row.local_calls = $session.local_calls.ToArray()
    $row.raw_responses = @($row.local_calls | ForEach-Object { $_.response })
    $row.actual_frontier_provider_invocations = 0
    $row.provider_mode = if ($session.provider) { 'DETERMINISTIC_REPLAY' } else { 'BLOCK_BEFORE_PAYLOAD' }
    $row.replay_payload = $session.replay_payload
    if ($Block -cne 'replay' -and $row.local_calls.Count) {
        $row.gpu = (Invoke-RestMethod "$base/api/ps" -TimeoutSec 8).models | Where-Object name -CEQ $manifest.model
        if ($row.gpu.digest -cne $manifest.model_digest -or [int]$row.gpu.context_length -ne $settings.num_ctx -or
            [long]$row.gpu.size_vram -le 0 -or $row.gpu.size -ne $row.gpu.size_vram) { throw "GPU residency check failed for $($Fixture.id)." }
    }
    $log = Get-MonthlyLogPath 'conversation'
    $row.l0 = Get-Content -LiteralPath $log -Encoding UTF8 -Tail 1 | ConvertFrom-Json
    $row.l0_verified = $row.l0.turn_id -eq 6 -and $row.l0.user -ceq $Fixture.prompt -and $row.l0.assistant -ceq $row.turn.answer -and
        $row.l0.external_evidence_status -ceq $row.turn.external_evidence_status -and $row.l0.stage_sources[-1].source_field -ceq 'assistant'
    $row.trace = Get-Content -LiteralPath (Get-MonthlyLogPath 'trace') -Encoding UTF8 -Tail 1 | ConvertFrom-Json
    $db = Open-LfoMemoryReadOnly $script:StructuredMemoryPath
    try {
        $row.readback = [ordered]@{
            l1_state=(Get-WorkingMemoryRaw); pending=@(Get-PendingNoteRecords); l3_bytes=$(if (Test-Path -LiteralPath $script:L3Path) { (Get-Item -LiteralPath $script:L3Path).Length })
            l2=@(Invoke-LfoSqliteQuery $db 'SELECT * FROM current_facts ORDER BY id;')
            attribute=@(if ($Fixture.subject) {
                Invoke-LfoSqliteQuery $db 'SELECT COALESCE(f.value_text,f.value_integer,f.value_real) AS Value, f.source_turn AS SourceTurn FROM current_facts f JOIN entity_names n ON n.entity_id=f.subject_entity_id WHERE n.normalized_name=? AND f.predicate=? AND f.scope_id=? ORDER BY f.id DESC;' @(
                    (ConvertTo-LfoEntityNameKey $Fixture.subject),$Fixture.predicate,'conversation:1')
            })
        }
    } finally { Close-LfoSqliteDatabase $db }
    $row.completed_utc = [DateTime]::UtcNow.ToString('o')
    Write-P143BJson $path $row -New
    Export-P144 $Block
}

[void](New-Item -ItemType Directory -Force -Path $runRoot,(Join-Path $runRoot 'cases'),(Join-Path $runRoot 'memory'))
$lock = [IO.File]::Open((Join-Path $runRoot 'runner.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
$manifest = $null
$service = $null
$oldEnvironment = @{}
try {
    $installed = (Read-P143BJson $InstallStatePath).Ollama
    $model = 'qwen3.5:4b'
    $digest = 'd8b0f5e9760cd1682034f292d7ef72ec46f432149be0df7574bf2d6e92e38c04'
    $settings = [ordered]@{host='MS1'; device='GPU'; num_ctx=8192; num_gpu=99; seed=14302; think=$false
        temperature=0.10; num_predict=1024; ollama_version='0.40.16'; cloud_disabled=$true
        ollama_executable_sha256=(Get-P143BHash $installed.Executable); date=(Get-Date -Format yyyy-MM-dd)
        model_store=[IO.Path]::GetFullPath($installed.ModelsDirectory); powershell=$PSVersionTable.PSVersion.ToString()}
    $caseFile = Join-Path $PSScriptRoot 'fixtures/p144/cases.json'
    $historicalFile = Join-Path $PSScriptRoot 'fixtures/p143c/live.json'
    $historicalResults = Join-Path $ExportDirectory 'P143C-results.json'
    $calibrationPath = Join-Path $repo 'config/l1m-calibration.json'
    $calibrationHash = (Read-P143BJson $calibrationPath).calibration_sha256
    $fixtures = Read-P143BJson $caseFile
    $historicalIds = @((Read-P143BJson $historicalResults).metrics.pairs | Where-Object assessment -CEQ 'MISSED' | ForEach-Object id)
    if ($historicalIds.Count -ne 6 -or $historicalIds -cnotcontains 'l20') { throw 'Unexpected historical joint-miss set.' }
    $historical = @((Read-P143BJson $historicalFile) | Where-Object { $_.id -cin $historicalIds })
    $forcedReasoning = $historical | Where-Object id -CEQ 'l31' | ConvertTo-Json | ConvertFrom-Json
    $forcedReasoning.id = 'l31-forced-local'
    $forcedReasoning.session_mode = 'LOCAL'
    $fixtureHashes = [ordered]@{
        matrix=(Get-P143BHash $caseFile); replay=(Get-P143BHash $caseFile); target=(Get-P143BHash $caseFile)
        historical=(Get-P143BHash $historicalFile); historical_results=(Get-P143BHash $historicalResults)
        frozen_calibration_file=(Get-P143BHash $calibrationPath)
    }
    $configTemplate = Get-Content -LiteralPath (Join-Path $repo 'config/QwenChat.config.psd1') -Raw -Encoding UTF8
    $source = [ordered]@{}
    $files = git -C $repo ls-files --cached --others --exclude-standard -- src policy config schema .gitattributes LFO.ps1 lfo-config.ps1 install/Install-LFO.ps1 tests
    foreach ($file in ($files | Sort-Object -Unique)) { $source[$file] = Get-P143BHash (Join-Path $repo $file) }
    $head = git -C $repo rev-parse HEAD
    if ((git -C $repo branch --show-current) -cne 'v9.7.1-dev') { throw 'P144 requires v9.7.1-dev.' }
    $sourceRevision = $head + '+' + (Get-P143BTextHash (ConvertTo-Json $source -Compress))
    $plan = [ordered]@{matrix=($fixtures.matrix.Count*6); target=($fixtures.target.Count*2); historical=($historical.Count*2+1); replay=($fixtures.replay.Count-1+6)}
    if ($Smoke) { $plan = [ordered]@{matrix=3; target=1; historical=0; replay=6} }
    $identity = [ordered]@{source_revision=$sourceRevision; settings=$settings; fixture_sha256=$fixtureHashes
        model=$model; model_digest=$digest; planned=$plan; calibration_sha256=$calibrationHash}
    $configHash = Get-P143BTextHash (ConvertTo-Json $identity -Depth 15 -Compress)
    $manifestPath = Join-Path $runRoot 'manifest.json'
    if (Test-Path -LiteralPath $manifestPath) {
        $prior = Read-P143BJson $manifestPath
        if ($prior.schema -cne 'lfo-p144-manifest-v1' -or $prior.configuration_sha256 -cne $configHash -or
            $prior.session_id -cnotmatch '^[a-f0-9]{32}$') { throw 'Incompatible P144 resume manifest. Existing cases were preserved.' }
        $manifest = $prior
    } else {
        $manifest = [ordered]@{schema='lfo-p144-manifest-v1';session_id=[guid]::NewGuid().ToString('N')
            source_sha256=$source;configuration_sha256=$configHash;existing_settings_modified=$false}
        foreach ($key in $identity.Keys) { $manifest[$key] = $identity[$key] }
        Write-P143BJson $manifestPath $manifest -New
    }
    $frozenRoot = Join-Path $runRoot 'frozen-source'
    foreach ($relative in $source.Keys) {
        $destination = Join-Path $frozenRoot $relative
        if (!(Test-Path -LiteralPath $destination -PathType Leaf)) {
            [void](New-Item -Force -ItemType Directory -Path (Split-Path -Parent $destination))
            [IO.File]::Copy((Join-Path $repo $relative), $destination)
        }
        if ((Get-P143BHash $destination) -cne $source[$relative]) { throw "Frozen source differs for $relative." }
    }
    Export-P144 started
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $listener.Start()
    $address = '127.0.0.1:' + $listener.LocalEndpoint.Port
    $listener.Stop()
    $base = 'http://' + $address
    $environment = @{
        OLLAMA_HOST=$address; OLLAMA_MODELS=$settings.model_store; OLLAMA_CONTEXT_LENGTH='8192'; OLLAMA_DEBUG='1'
        OLLAMA_NUM_PARALLEL='1'; OLLAMA_MAX_LOADED_MODELS='1'; OLLAMA_NO_CLOUD='1'; LFO_RUNTIME_DEVICE='GPU'
        LFO_RUNTIME_BATCH=$null; LFO_INSTALL_ROOT=$null; LFO_L4_ENABLED='0'; LFO_EPISTEMIC_PROFILE=$null
        LFO_G2_RUNTIME_OBSERVE=$null; LFO_G2_MODELS_CONFIG=$null; LFO_G2_COMPUTE_SHADOW=$null
    }
    foreach ($key in $environment.Keys) {
        $oldEnvironment[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
        [Environment]::SetEnvironmentVariable($key,$environment[$key],'Process')
    }
    $suffix = [guid]::NewGuid().ToString('N')
    $serverLog = Join-Path $runRoot "ollama-$suffix.err"
    $service = Start-Process -FilePath $installed.Executable -ArgumentList 'serve' -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runRoot "ollama-$suffix.out") -RedirectStandardError $serverLog
    $deadline = [DateTime]::UtcNow.AddSeconds(35)
    $version = $null
    do {
        if ($service.HasExited) { throw 'Owned Ollama exited during startup.' }
        try { $version = Invoke-RestMethod "$base/api/version" -TimeoutSec 2 } catch { Start-Sleep -Milliseconds 250 }
    } until ($version -or [DateTime]::UtcNow -gt $deadline)
    $tag = (Invoke-RestMethod "$base/api/tags" -TimeoutSec 5).models | Where-Object name -CEQ $model
    if ($version.version -cne $settings.ollama_version -or $tag.digest -cne $digest) { throw 'Pinned Ollama version or model digest unavailable.' }
    $modelInfo = Invoke-RestMethod "$base/api/show" -Method Post -ContentType 'application/json' -Body (ConvertTo-Json @{model=$model} -Compress) -TimeoutSec 5
    Write-P143BJson (Join-Path $runRoot "profile-$suffix.json") @{version=$version.version;tag=$tag;parameter_defaults=$modelInfo.parameters
        endpoint=$base;server_log=[IO.Path]::GetFileName($serverLog)} -New
    if ($Smoke) {
        foreach ($item in $fixtures.replay | Where-Object id -CIn @('malformed','claim-committed','claim-rejected','claim-db-failure','handoff-success','post-bounded')) {
            Invoke-P144Case $item replay F
        }
        foreach ($item in $fixtures.matrix | Where-Object id -CIn @('typed-sum','conflicting-evidence','correction')) {
            Invoke-P144Case $item matrix F
        }
        Invoke-P144Case ($fixtures.target | Where-Object id -CEQ 'stream-claim') target F
    } else {
        foreach ($item in $fixtures.replay) {
            $arms = if ($item.id -ceq 'malformed') {@('A','B','C','D','E','F')} else {@('F')}
            foreach ($arm in $arms) { Invoke-P144Case $item replay $arm }
        }
        $arms = @('A','B','C','D','E','F')
        for ($i=0; $i -lt $fixtures.matrix.Count; $i++) {
            for ($j=0; $j -lt $arms.Count; $j++) { Invoke-P144Case $fixtures.matrix[$i] matrix $arms[($i+$j)%$arms.Count] }
        }
        foreach ($item in $fixtures.target) { foreach ($arm in @('A','F')) { Invoke-P144Case $item target $arm } }
        foreach ($item in $historical) { foreach ($arm in @('A','F')) { Invoke-P144Case $item historical $arm } }
        Invoke-P144Case $forcedReasoning historical F
    }
} catch {
    if ($manifest) {
        Write-P143BJson (Join-Path $runRoot 'runner-error.json') @{failure=$_.ToString();stack=$_.ScriptStackTrace}
        Export-P144 interrupted
    }
    throw
} finally {
    if ($service -and !$service.HasExited) { Stop-Process -Id $service.Id -Force; $service.WaitForExit() }
    foreach ($key in $oldEnvironment.Keys) { [Environment]::SetEnvironmentVariable($key,$oldEnvironment[$key],'Process') }
    $lock.Dispose()
}
Export-P144 finished
