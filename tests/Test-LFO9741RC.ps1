# Run in a new Windows PowerShell process beside the verified RC archive.
param([Parameter(Mandatory)][ValidateSet('UMA','GPU','MS1-4B')][string]$Profile,
      [Parameter(Mandatory)][string]$TrustedMs1Endpoint)
$ErrorActionPreference='Stop'
$source='60fc0b15c936622064eec283dba7c5236ace733e'
$zip=Join-Path $PSScriptRoot 'LFO-9.7.4.1.zip'
if ((Get-FileHash -LiteralPath $zip).Hash -ine 'ef61867137caf3dd2bc0d908f9efba2619c5f0c11cbfa05edc26c91401c6b0e6') { throw 'Wrong archive' }
$dir=Join-Path $env:LOCALAPPDATA ('LFO-dev\G23-R09-'+[guid]::NewGuid().ToString('N'))
$app=Join-Path $dir 'app'
[void](New-Item -ItemType Directory -Path $dir)
Expand-Archive -LiteralPath $zip -DestinationPath $app
. "$app/src/LfoConfiguration.ps1"
$base="$app/config/QwenChat.config.psd1"
$r=Get-LfoConfigurationRegistry (Import-PowerShellDataFile -LiteralPath $base) $null $app
$ep=ConvertTo-LfoConfigurationValue $r['Knowledge.Endpoint'] $TrustedMs1Endpoint
if ($Profile -eq 'GPU' -and ([uri]$ep).IsLoopback) { throw 'Core requires the trusted MS1 LAN endpoint' }
$model=if($Profile -eq 'GPU'){'lfo-qwen3.5-4b-gpu8k:latest'}else{'lfo-qwen3.5-35b-uma16k:latest'}
$device=$Profile
if($Profile -eq 'MS1-4B'){ $model='qwen3.5:4b'; $device='UMA' }
$ctx=4096
$env:LFO_RUNTIME_BATCH=$null
$env:LFO_RUNTIME_DEVICE=$device
$env:LFO_L4_ENABLED='0'
$results=@()
Write-Output "Isolated DEV results $dir"
foreach($pair in '00','01','10','11'){
    $root=Join-Path $dir $pair
    [void](New-Item -ItemType Directory -Path "$root/config")
    $env:LFO_INSTALL_ROOT=$root
    $config="$root/config/test.psd1"
    $text=[IO.File]::ReadAllText($base).Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',"$root/data".Replace("'","''"))
    [IO.File]::WriteAllText($config,$text,[Text.UTF8Encoding]::new($true))
    $parsed=Import-PowerShellDataFile -LiteralPath $config
    if ($parsed.Memory.DataDirectory -ne "$root/data" -or $parsed.L4.Enabled -or $parsed.BaseUri -ne 'http://127.0.0.1:11434'){throw 'Unsafe fixture'}
    $state=@{InstallRoot=$root;AppRoot=$app;SourceCommit=$source;CandidateVersion='v9.7.4.1';ReleaseSource=$source
        LFO=@{RuntimeContract='v9.7.4';DefaultProfile=$device;G2RuntimeEnabled=$false;MemoryDirectory="$root/data";ConfigPath=$config}}
    $state|ConvertTo-Json -Depth 6|Set-Content "$root/config/install-state.json" -Encoding UTF8
    $think=$pair[0] -eq '1'
    $stream=$pair[1] -eq '1'
    $settings=@{'Context.Length'=$ctx;'Session.Route'='LOCAL';'Session.Stream'=$(if($stream){'ON'}else{'OFF'});'Session.Think'=$think
        'Knowledge.Enabled'=$true;'Knowledge.Endpoint'=$ep;'Knowledge.Scope'='HOST_LAN_VPN';'Knowledge.TrustedLegacyEndpoint'=$ep
        'Knowledge.Wikipedia'=$true;'Knowledge.Kiwix'=$true;'Knowledge.Semantic'=$true;'Knowledge.Calibre'=$true;'Knowledge.Bibliotheca'=$true}
    @{schemaVersion=1;settings=$settings}|ConvertTo-Json|Set-Content "$root/config/user-settings.json" -Encoding UTF8
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $log=@('/version','What is the maximum speed of Concorde?','/exit') | powershell.exe -NoProfile -File "$app/src/QwenChat.ps1" -ConfigPath $config -Model $model -ContextLengthHint $ctx | Out-String -Width 4096
    $clock.Stop()
    $code=$LASTEXITCODE
    $log|Set-Content "$root/turn.txt" -Encoding UTF8
    $parts=$log -split '\*\*Model synthesis \(interpretation; not source evidence\)\*\*'
    $timing=[regex]::Match($log,'\[(\d+(?:\.\d+)?)s; prompt (\d+) tok; generated (\d+) tok;')
    $loaded=@((Invoke-RestMethod 'http://127.0.0.1:11434/api/ps' -TimeoutSec 5).models | Where-Object name -eq $model)
    $vram=$loaded.Count -eq 1 -and $loaded[0].size_vram -gt 0
    $speed='\b(?:2,?179\s*km/h|1,?354\s*mph|1,?177\s*(?:kn|knots))\b'
    $budget=if($think){180}else{60}
    $actual=if ($loaded.Count -eq 1) { [int]$loaded[0].context_length } else { 0 }
    $trace=Get-ChildItem "$root/data" -Recurse -Filter 'trace-*.jsonl' | Get-Content -Encoding UTF8 | ConvertFrom-Json | Select-Object -Last 1
    $phases=@($trace.dev4_phases | Where-Object { $null -ne $_.prompt_eval_count } |
        Select-Object phase,success,prompt_eval_count,eval_count,prompt_eval_seconds,wall_seconds)
    $grounded=@($trace.routing.project_context.selected | Where-Object { $_.origin -eq 2 -and $_.role -ceq 'SOURCE_EVIDENCE' -and $_.provenance.locator -match '#p\d+:\d+' }).Count -gt 0
    $pass=$grounded -and ($phases.phase -join ",") -ceq "knowledge_planning,local_generation" -and $phases.Count -eq 2 -and $actual -eq $ctx -and $code -eq 0 -and $vram -and $timing.Success -and [double]$timing.Groups[1].Value -le $budget -and $parts.Count -eq 2 -and
        $log.Contains('v9.7.4.1 RC') -and $log.Contains("Streaming: $stream") -and $log.Contains("Thinking is now: $think") -and
        $log -match 'route=LOCAL' -and $log -match 'Web none' -and $log -match 'Independent verification not established' -and
        $log -match 'knowledge_planning=' -and $log -match 'local_generation=' -and $parts[0] -match 'SOURCE_EVIDENCE \| kkm/kkm \| .+#p\d+:\d+' -and
        $parts[0] -match '\[KKM \d+ \| (wikipedia|kiwix) \| reason=' -and $parts[0] -match $speed -and $parts[1] -match $speed -and
        ($Profile -ne 'GPU' -or $log -match 'KKM via LAN/VPN')
    $generation=$phases | Where-Object phase -ceq 'local_generation' | Select-Object -Last 1
    $result=[ordered]@{source=$source;profile=$Profile;phases=$phases;context=$actual;model=$model;thinking=$think;streaming=$stream;vram=$vram
        cli_seconds=[Math]::Round($clock.Elapsed.TotalSeconds,2);grounded_source=$grounded
        seconds=$trace.answer_seconds;generation_input=$generation.prompt_eval_count;generation_output=$generation.eval_count
        length_limit=[bool]($trace.runtime_errors.exception -match 'HOLD LENGTH_LIMIT')
        plans=[regex]::Matches($log,'knowledge_planning=').Count;reads=[regex]::Matches($log,'\[KKM \d+ \| \w+ \| reason=').Count
        budget_s=$budget;status=[regex]::Match($log,'\[Turn (\w+)').Groups[1].Value;pass=$pass}
    $results+=$result
    $results|ConvertTo-Json -Depth 5|Set-Content "$dir/results.json" -Encoding UTF8
    $result|ConvertTo-Json -Depth 5 -Compress
}
if(@($results|Where-Object {!$_.pass}).Count){throw 'Review failed isolated turns locally'}
'PASS four generative turns'
