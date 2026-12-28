# Isolated Windows PowerShell 5.1 acceptance. Only synthetic turns.
param([Parameter(Mandatory)][ValidateSet('UMA','GPU')][string]$Profile,
 [Parameter(Mandatory)][string]$TrustedMs1Endpoint,
 [Parameter(Mandatory)][string]$Model,
 [ValidateRange(1,10)][int]$Repeats=2,[ValidateRange(4096,65536)][int]$Context=4096,
 [ValidateSet('1x','1.5x','2x','4x','8x')][string]$Multiplier='1x',
 [ValidateRange(0,32768)][int]$MaxTokens=0,[switch]$Baseline,[switch]$LocalControl,[switch]$Research,[switch]$Consolidated)
$ErrorActionPreference='Stop'
$source='65f6c6e45e335c73395cd955bf418239ae47cca8'
$digest='62df953c34d05cafc1795e9eea224311744bd67ea7cca30eccb5cbace2345ab8'
$zip=Join-Path $PSScriptRoot 'LFO-9.7.4.1.zip'
if ($Baseline) {
    $source='60fc0b15c936622064eec283dba7c5236ace733e'
    $digest='ef61867137caf3dd2bc0d908f9efba2619c5f0c11cbfa05edc26c91401c6b0e6'
    $zip=Join-Path $PSScriptRoot 'RC2/LFO-9.7.4.1.zip'
}
if (!(Test-Path -LiteralPath $zip) -or (Get-FileHash -LiteralPath $zip).Hash -ine $digest) { Write-Output 'HOLD archive integrity'; exit 2 }
if ($Baseline -and ($Research -or $Multiplier -ne '1x')) { 'HOLD RC2 does not support RC3 options';exit 2 }
$api='http://127.0.0.1:11434/api'
try {
    if ($Model.StartsWith('-') -or $Model -cnotin (Invoke-RestMethod "$api/tags" -TimeoutSec 5).models.name) { Write-Output 'HOLD select an installed model'; exit 2 }
    $caps=(Invoke-RestMethod "$api/show" -Method Post -Body (@{model=$Model}|ConvertTo-Json) -ContentType application/json -TimeoutSec 10).capabilities
    if ('thinking' -notin $caps -or 'completion' -notin $caps) { Write-Output 'HOLD model capabilities'; exit 2 }
} catch [Net.WebException] { Write-Output 'HOLD local Ollama unavailable'; exit 2 }
$dir=Join-Path $env:LOCALAPPDATA ('LFO-dev\G23-R09-'+[guid]::NewGuid().ToString('N'))
$app=Join-Path $dir 'app'
[void](New-Item -ItemType Directory -Path $dir)
Expand-Archive -LiteralPath $zip -DestinationPath $app
. "$app/src/LfoConfiguration.ps1"
$base="$app/config/QwenChat.config.psd1"
$r=Get-LfoConfigurationRegistry (Import-PowerShellDataFile -LiteralPath $base) $null $app
try { $ep=ConvertTo-LfoConfigurationValue $r['Knowledge.Endpoint'] $TrustedMs1Endpoint }
catch { Write-Output 'HOLD endpoint rejected by configuration'; exit 2 }
if (!$ep -or ($MaxTokens -and ($MaxTokens -lt 16 -or $MaxTokens -ge $Context))) { Write-Output 'HOLD invalid endpoint or output ceiling'; exit 2 }
if ($Profile -eq 'GPU' -and ([uri]$ep).IsLoopback) { Write-Output 'HOLD Core requires trusted MS1 LAN'; exit 2 }
$device=$Profile
$ctx=$Context
$env:LFO_RUNTIME_BATCH=$null
$env:LFO_RUNTIME_DEVICE=$device
$env:LFO_L4_ENABLED='0'
$results=@()
Write-Output "Isolated DEV results $dir"
if ($Consolidated -and ($LocalControl -or $Baseline -or $Research -or $Multiplier -ne '1x')) { 'HOLD use standalone RC5 suite'; exit 2 }
if ($Consolidated) { $rc3=Get-Content -LiteralPath "$PSScriptRoot/RC3-reference.json" -Raw -Encoding UTF8 | ConvertFrom-Json }
$controlOnly=$LocalControl
$pairs=if($LocalControl){'00'}else{'00','01','10','11'}
$question=if($LocalControl){'Reply with the single word ORBIT'}else{'What is the maximum speed of Concorde?'}
foreach($run in 1..$Repeats){
$cases=@($pairs)
if ($Consolidated -and $run -eq 1) {
    $cases+=@('auto','off')
    if ($MaxTokens -ne 1024) { $cases+='recovery' }
}
foreach($case in $cases){
    $LocalControl=$controlOnly -or $case -eq 'off'
    $pair=switch($case){'auto'{'00'} 'off'{'00'} 'recovery'{'11'} default{$case}}
    $limit=if($case -eq 'auto'){0}elseif($case -eq 'recovery'){1024}else{$MaxTokens}
    $root=Join-Path $dir "$run-$case"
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
        'Knowledge.Enabled'=!$LocalControl;'Knowledge.Endpoint'=$ep;'Knowledge.Scope'='HOST_LAN_VPN';'Knowledge.TrustedLegacyEndpoint'=$ep
        'Knowledge.Wikipedia'=$true;'Knowledge.Kiwix'=$true;'Knowledge.Semantic'=$true;'Knowledge.Calibre'=$true;'Knowledge.Bibliotheca'=$true}
    if ($Research) { $settings['Research.TurnBudget']='300s' }
    if ($case -eq 'auto') { $settings.Remove('Context.Length') }
    if ($limit) { $settings['Generation.MaxTokens']=$limit }
    if (!$Baseline) { $settings['Generation.ThinkingMultiplier']=$Multiplier }
    $cold=!@((Invoke-RestMethod "$api/ps" -TimeoutSec 5).models | Where-Object name -eq $Model).Count
    @{schemaVersion=1;settings=$settings}|ConvertTo-Json|Set-Content "$root/config/user-settings.json" -Encoding UTF8
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $inputs=@('/version',$question,'/exit')
    if ($case -eq 'off') {
        $word='ORBIT'+(Get-Random -Minimum 1000 -Maximum 9999)
        $inputs=@('/version',"My test code is $word. Reply with just the code.",'What was my test code? Reply with just the code.','/exit')
    }
    $log=$inputs | powershell.exe -NoProfile -File "$app/src/QwenChat.ps1" -ConfigPath $config -Model $model -ContextLengthHint $ctx | Out-String -Width 4096
    $clock.Stop()
    $code=$LASTEXITCODE
    $log|Set-Content "$root/turn.txt" -Encoding UTF8
    $loaded=@((Invoke-RestMethod "$api/ps" -TimeoutSec 5).models | Where-Object name -eq $model)
    $turns=@(Get-ChildItem "$root/data" -Recurse -Filter 'trace-*.jsonl' | Sort-Object Name | Get-Content -Encoding UTF8 | ConvertFrom-Json)
    $trace=$turns[-1]
    $window=if($case -eq 'auto'){[int]$loaded[0].context_length}else{$ctx}
    $phases=@($trace.dev4_phases | Where-Object kind -eq model)
    $gen=$phases | Where-Object phase -eq local_generation | Select-Object -Last 1
    $project=$trace.routing.project_context
    $record=@($project.selected | Where-Object {
        $_.origin -eq 2 -and $_.role -ceq 'SOURCE_EVIDENCE' -and $_.scope -ceq 'kkm/wikipedia' -and
        $_.provenance.provider -ceq 'kkm' -and $_.provenance.source_id -and $_.provenance.revision -and
        $_.provenance.locator -ceq 'Concorde#p144:0' -and
        $_.provenance.content_sha256 -ceq 'ae35a521cdf2ceb5155b3fea45d0bbdb3885702aa1a2feb4ba0a082ed7b7b1af'
    })
    $answer=''
    if ($trace.local_raw) {
        try { $answer=[string]($trace.local_raw|ConvertFrom-Json).answer } catch { $answer='' }
    }
    $speed='\b(?:2,?179\s*km/h|1,?354\s*mph|1,?177\s*(?:kn|knots))\b'
    $other=($answer -replace $speed,'') -match '\d\s*(?:km/h|mph|kn|mach)|\bmach\s*\d|\b(?:not|never|incorrect|unavailable|unknown)\s+(?:the\s+)?\d'
    $budget=if($Research){300}elseif($think -and !$Baseline){120}elseif($think){180}else{60}
    $mode=$trace.routing.generation
    $checks=[ordered]@{
        process=$code -eq 0
        model=$trace.model -ceq $model -and $loaded.Count -eq 1 -and $loaded[0].context_length -eq $window -and $loaded[0].size_vram -gt 0
        route=$trace.route -ceq 'LOCAL' -and $trace.external_evidence_status -ceq 'NONE'
        modes=if ($Baseline) {$log.Contains("Streaming: $stream") -and $log.Contains("Thinking is now: $think")} else {$mode.thinking -eq $think -and $mode.streaming -eq $stream -and $gen.streamed -eq $stream -and $gen.thinking -eq $think -and $mode.multiplier -ceq $Multiplier}
        complete=$trace.routing.execution.outcome -ceq 'SUCCEEDED' -and $gen.success -and $trace.answer_seconds -gt 0 -and $trace.answer_seconds -le $budget
        calls=($phases.phase -join ',') -ceq 'knowledge_planning,local_generation' -and $phases[0].success -and $project.adaptive.retrieval_rounds -eq 1
        source=$record.Count -eq 1 -and ([string]$trace.final_answer).Contains('Maximum speed: 1,354 mph (2,179 km/h, 1,177 kn)') -and $trace.final_answer.Contains('Concorde#p144:0')
        synthesis=$answer -match $speed -and !$other -and ([string]$trace.final_answer).Contains($answer.Trim())
        lan=$Profile -ne 'GPU' -or 'REMOTE_API' -in $project.adaptive.rounds.stores
        disclosure=$log.Contains('Web none') -and $log.Contains('Independent verification not established')
        bounds=$gen.prompt_eval_count -gt 0 -and $gen.eval_count -gt 0 -and ($Baseline -or ($gen.eval_count -le $gen.effective_tokens -and $gen.effective_tokens -le $gen.requested_tokens -and ($gen.effective_tokens+$gen.prompt_eval_count) -le $window))
    }
    if ($Research) {
        $checks.research=$trace.routing.research.seconds -eq 300 -and ($trace.routing.research.targets -join ',') -ceq 'HUMAN,FRONTIER' -and
            $trace.routing.research.assessment -ceq 'NOT_EVALUATED'
    }
    if ($LocalControl) {
        $checks.calls=($phases.phase -join ',') -ceq 'local_generation' -and !$project.adaptive.retrieval_rounds
        $checks.source=!$project.selected
        $checks.synthesis=$answer.Trim() -ceq 'ORBIT' -and $trace.final_answer.Trim() -ceq 'ORBIT'
        $checks.lan=!$project.adaptive.retrieval_rounds
    }
    if ($case -eq 'auto') {
        $checks.auto=$window -gt 0 -and $window -le 65536 -and $gen.requested_tokens -eq 32768
    }
    if ($case -eq 'off') {
        $checks.synthesis=$answer.Trim() -ceq $word -and $trace.final_answer.Trim() -ceq $word
        $checks.memory=$turns.Count -eq 2 -and $turns[0].final_answer.Trim() -ceq $word -and
            $turns[0].route -ceq 'LOCAL' -and !$turns[0].routing.project_context.selected -and
            !@($turns[0].dev4_phases | Where-Object phase -eq knowledge_planning).Count
    }
    $retried=$gen.attempts.Count -eq 2
    if ($limit) { $checks.ceiling=$gen.effective_tokens -le $limit }
    if ($think -and !$Baseline) {
        $a=$gen.attempts
        $checks.recovery=$a.Count -in 1,2 -and $a[0].thinking -and $a[-1].failure -eq 'OK' -and
            (!$retried -or (!$a[1].thinking -and !$gen.final_thinking -and $a[0].failure -ne 'OK' -and
            $a[1].limit -le [Math]::Ceiling($a[0].limit/3) -and (!$limit -or $a[0].limit+$a[1].limit -le $limit)))
    }
    $inputCount=($phases|Measure-Object prompt_eval_count -Sum).Sum
    $outputCount=($phases|Measure-Object eval_count -Sum).Sum
    if ($retried) {
        $inputCount=if ($null -ne $a[0].input) {$inputCount+$a[0].input}
        $outputCount=if ($null -ne $a[0].generated) {$outputCount+$a[0].generated}
    }
    if (!$phases.Count -or @($phases|Where-Object {$null -eq $_.prompt_eval_count}).Count) { $inputCount=$null }
    if (!$phases.Count -or @($phases|Where-Object {$null -eq $_.eval_count}).Count) { $outputCount=$null }
    $failed=@($checks.Keys|Where-Object {!$checks[$_]})
    $result=[ordered]@{scenario=$case;recovered=($retried -and $checks.recovery);input_tokens=$inputCount;output_tokens=$outputCount
        memory_seed=$(if($case -eq 'off'){@{seconds=$turns[0].answer_seconds;phases=$turns[0].dev4_phases}})
        source=$source;profile=$Profile;local_control=[bool]$LocalControl;research=[bool]$Research;run=$run;pair=$pair;cold=$cold;model=$model;context=$loaded.context_length
        resident_bytes=$loaded.size;vram_bytes=$loaded.size_vram;phases=$phases;reads=$project.adaptive.retrieval_rounds
        assembly_seconds=$trace.dev4_context.assembly_seconds;seconds=$trace.answer_seconds;cli_seconds=$clock.Elapsed.TotalSeconds
        data_bytes=(Get-ChildItem "$root/data" -Recurse -File|Measure-Object Length -Sum).Sum
        status=$project.status;reason=$trace.routing.execution.reason;failed=$failed;pass=!$failed.Count}
    if ($Consolidated -and $case -in $pairs) {
        $prior=@($rc3 | Where-Object { $_.model -ceq $model -and $_.context -eq $ctx -and $_.pair -eq $pair -and $_.run -eq $run -and $_.limit -eq $limit })
        if ($prior.Count -eq 1) {
            $ref=$prior[0]
            $result.rc3=[ordered]@{host='MS1';pass=$ref.pass;cold=$ref.cold;seconds=$ref.seconds;input=$ref.input_reported;output=$ref.output_reported
                delta_seconds=([double]$result.seconds-$ref.seconds)
                delta_input=$(if($null -ne $inputCount){$inputCount-$ref.input_reported})
                delta_output=$(if($null -ne $outputCount){$outputCount-$ref.output_reported})}
        }
    }
    $results+=$result
    ConvertTo-Json -InputObject $results -Depth 8|Set-Content "$dir/results.json" -Encoding UTF8
    "run=$run case=$case pair=$pair seconds=$($result.seconds) input=$inputCount output=$outputCount recovered=$($result.recovered) pass=$($result.pass) checks=$($failed -join ',')"
}}
if (@($results|Where-Object {!$_.pass}).Count){Write-Output 'FAIL inspect named checks and synthetic answers locally'; exit 1}
if ($Consolidated -and !@($results | Where-Object recovered).Count) { 'HOLD recovery not exercised'; exit 2 }
'PASS automated checks. Review the synthetic answers and attribution before acceptance.'
