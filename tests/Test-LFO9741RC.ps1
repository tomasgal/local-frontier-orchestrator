# Isolated Windows PowerShell 5.1 acceptance. Only synthetic turns.
[CmdletBinding(DefaultParameterSetName='Acceptance')]
param([Parameter(Mandatory,ParameterSetName='Acceptance')][ValidateSet('UMA','GPU')][string]$Profile,
 [Parameter(Mandatory,ParameterSetName='Memory')][switch]$MemoryBenchmark,
 [Parameter(Mandatory,ParameterSetName='Acceptance')][string]$TrustedMs1Endpoint,
 [Parameter(Mandatory)][string]$Model,
 [ValidateRange(1,10)][int]$Repeats=2,[ValidateRange(4096,65536)][int]$Context=4096,
 [ValidateSet('1x','1.5x','2x','4x','8x')][string]$Multiplier='1x',
 [ValidateRange(0,32768)][int]$MaxTokens=0,[switch]$Baseline,[switch]$LocalControl,[switch]$Research,[switch]$Consolidated,[Parameter(ParameterSetName='Acceptance')][switch]$Coverage)
$ErrorActionPreference='Stop'
$source='bfba33ab371d108affb72672b23bf988abf4f65c'
$digest='d1a668e547a9e9a860ed8ee7da4ec7fac07267d3381d2bd415dca7c22a20136f'
$zip=Join-Path $PSScriptRoot 'LFO-9.7.4.1.zip'
if ($MemoryBenchmark -and ($Model -cne 'qwen3.5:4b' -or $PSBoundParameters.Count -ne 2)) { 'HOLD use -MemoryBenchmark -Model qwen3.5:4b';exit 2 }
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
function New-LfoAcceptanceFixture($root,$app,$source,$base,$device,$isStable) {
    [void](New-Item -ItemType Directory -Path "$root/config")
    $env:LFO_INSTALL_ROOT=$root
    $config="$root/config/test.psd1"
    $text=[IO.File]::ReadAllText($base).Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',"$root/data".Replace("'","''"))
    if ($MemoryBenchmark) {
        $text=$text.Replace('StructuredReadEnabled = $false','StructuredReadEnabled = $true; L3ReadEnabled = $true; L3IndexEnabled = $true')
    }
    [IO.File]::WriteAllText($config,$text,[Text.UTF8Encoding]::new($true))
    $parsed=Import-PowerShellDataFile -LiteralPath $config
    if ($parsed.Memory.DataDirectory -ne "$root/data" -or $parsed.L4.Enabled -or $parsed.BaseUri -ne 'http://127.0.0.1:11434'){throw 'Unsafe fixture'}
    if ($MemoryBenchmark -and !($parsed.Memory.Enabled -and $parsed.Memory.StructuredEnabled -and
        $parsed.Memory.StructuredReadEnabled -and $parsed.Memory.L3ReadEnabled -and $parsed.Memory.L3IndexEnabled)) {
        throw 'Memory benchmark requires L2 read/write and L3 read/index.'
    }
    $state=@{InstallRoot=$root;AppRoot=$app;SourceCommit=$source;CandidateVersion=$(if($isStable){'v9.7.3.3'}else{'v9.7.4.1'});ReleaseSource=$source
        LFO=@{RuntimeContract=$(if($isStable){'v9.7.3'}else{'v9.7.4'});DefaultProfile=$device;G2RuntimeEnabled=$false;MemoryDirectory="$root/data";ConfigPath=$config}}
    $state|ConvertTo-Json -Depth 6|Set-Content "$root/config/install-state.json" -Encoding UTF8
    return $config
}
if ($MemoryBenchmark) {
    $device='GPU'
    $ctx=16384
    $env:LFO_RUNTIME_BATCH=$null
    $env:LFO_RUNTIME_DEVICE=$device
    $env:LFO_L4_ENABLED='0'
    $env:LFO_EPISTEMIC_PROFILE=$null
    $env:LFO_G2_RUNTIME_OBSERVE=$null
    $env:PYTHONDONTWRITEBYTECODE='1'
    $stable=Join-Path $PSScriptRoot 'LFO-9.7.3.3-app.zip'
    if ((Get-FileHash -LiteralPath $stable).Hash -ne '8933F26C365E9FD4D98B2F82BC4366B42A9AE674DC8FE400F62C74074EBDA362') { 'HOLD stable archive integrity'; exit 2 }
    $candidate=$app
    $candidateSource=$source
    $stableApp=Join-Path $dir 'stable-app'
    Expand-Archive -LiteralPath $stable -DestinationPath $stableApp
    $prompts=@(
        'Remember these project Kestrel facts: the archive seal is ORBIT1019, the depot is Riga, and the lead is Mira. Acknowledge briefly.'
        'What are the Kestrel depot and lead? Give the city and name briefly.'
        'Correction: the Kestrel depot is now Porto. Replace the former city. Acknowledge briefly.'
        'The Kestrel depot is Porto. This repeats the same fact. Acknowledge briefly.'
        'Which city is the current Kestrel depot? Answer briefly.'
        'For the next step only, hold this temporary dispatch tag: LIME47. Acknowledge briefly.'
        'What temporary dispatch tag did I just give you?'
        'From the original Kestrel project facts, what was the archive seal?'
        'Which city was the Kestrel depot before the correction? Give just the former city.'
        'What is the current Kestrel depot and who is the project lead?'
        'Recall the Kestrel archive seal from our earlier conversation.'
        'Remember that ORION has 64 GB RAM.'
        'Correction: ORION now has 96 GB RAM.'
        'ORION has 96 GB RAM.'
        'What is the current RAM in GB for ORION? Give the current capacity only.'
    )
    # Setup turns are measured. Score only factual probes, including reads after process restart.
    $probes=@{
        15=@('structured_restart','96')
        2=@('multiple','riga','mira')
        5=@('corrected_duplicate','porto')
        7=@('working','lime[\s-]*47')
        8=@('historical','orbit[\s-]*1019')
        9=@('superseded','riga')
        10=@('restart_current','porto','mira')
        11=@('restart_history','orbit[\s-]*1019')
    }
    $child=@'
$ErrorActionPreference='Stop'
$root=$env:LFO_INSTALL_ROOT
$app=$env:LFO_BENCH_APP
$null=Set-PSBreakpoint -Script "$app/src/LfoModelControl.ps1" -Line 57 -Action {
    $sent=ConvertFrom-Json -InputObject $Json
    if ($sent.messages -and $sent.options) {
        $text=$sent.messages.content -join "\n"
        $fact=[regex]::Match($text,'(?i)\bORION\.(?:ram_gb|ram)\s*=\s*96(?:\s*GB)?\s*\[scope=([^;\]]+); source_turn=(\d+)\](?: \[o=(\d)\])?')
        [ordered]@{structured_probe=($text -like '*What is the current RAM in GB for ORION?*');current_source=$fact.Groups[2].Value;current_scope=$fact.Groups[1].Value;current_origin=$fact.Groups[3].Value
            phase=$Phase;model=$sent.model;think=$sent.think;temperature=$sent.options.temperature;context=$sent.options.num_ctx;limit=$sent.options.num_predict} |
            ConvertTo-Json -Compress | Add-Content -LiteralPath "$env:LFO_INSTALL_ROOT/requests.jsonl" -Encoding UTF8
    }
}
& "$app/src/QwenChat.ps1" -ConfigPath "$root/config/test.psd1" -Model 'qwen3.5:4b' -ContextLengthHint 16384
'@
    $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($child))
    $runs=[ordered]@{}
    $digestModel=$null
    $summary=@('Core memory | 16384 | L2 read/write + L3 read/index | stable then RC6 | lower cost deltas favor RC6')
    Write-Output "Isolated DEV results $dir"
    foreach ($version in 'v9.7.3.3','RC6') {
        $isStable=$version -eq 'v9.7.3.3'
        $app=if($isStable){$stableApp}else{$candidate}
        $source=if($isStable){'3b511f4f85be5611191214716ca1a5ff18363d3d'}else{$candidateSource}
        Get-ChildItem -LiteralPath $app -Recurse -File | ForEach-Object { $_.IsReadOnly=$true }
        $env:LFO_BENCH_APP=$app
        $base="$app/config/QwenChat.config.psd1"
        $root=Join-Path $dir $version
        $config=New-LfoAcceptanceFixture $root $app $source $base $device $isStable
        $settings=@{'Context.Length'=$ctx;'Generation.MaxTokens'=1024;'Session.Route'='LOCAL';'Session.Stream'='OFF';'Session.Think'=$false}
        if ($isStable) { $settings['Chat.LocalGeneration.Temperature']=0.1 }
        else { $settings['Knowledge.Enabled']=$false; $settings['Sampling.temperature']=0.1 }
        @{schemaVersion=1;settings=$settings}|ConvertTo-Json|Set-Content "$root/config/user-settings.json" -Encoding UTF8
        $sessions=@()
        $rows=@()
        foreach ($session in 1,2,3) {
            $installed=@((Invoke-RestMethod "$api/tags" -TimeoutSec 5).models | Where-Object name -CEQ $Model)
            if ($installed.Count -ne 1 -or !$installed[0].digest -or ($digestModel -and $digestModel -cne $installed[0].digest)) { 'HOLD model changed';exit 2 }
            $digestModel=$installed[0].digest
            $cold=!@((Invoke-RestMethod "$api/ps" -TimeoutSec 5).models | Where-Object name -CEQ $Model).Count
            $indices=@(switch ($session) { 1 {1..9} 2 {10..14} 3 {15} })
            $inputs=@($prompts[($indices[0]-1)..($indices[-1]-1)])+@('/exit')
            Write-Output "$version session=$session cold=$cold"
            $clock=[Diagnostics.Stopwatch]::StartNew()
            $inputs | powershell.exe -NoProfile -EncodedCommand $encoded | Out-File "$root/cli-$session.txt" -Encoding UTF8
            $code=$LASTEXITCODE
            $clock.Stop()
            $loaded=@((Invoke-RestMethod "$api/ps" -TimeoutSec 5).models | Where-Object name -CEQ $Model)
            $sessions+=@{session=$session;cold=$cold;exit=$code;cli_seconds=$clock.Elapsed.TotalSeconds;gpu_context_ok=($loaded.Count -eq 1 -and $loaded[0].context_length -eq $ctx -and $loaded[0].size_vram -gt 0)}
            $turns=@(Get-ChildItem "$root/data" -Recurse -Filter 'trace-*.jsonl' | Sort-Object Name | Get-Content -Encoding UTF8 | ConvertFrom-Json)
            foreach ($n in $indices) {
                $t=$turns | Where-Object user -CEQ $prompts[$n-1] | Select-Object -Last 1
                $p=@($t.dev4_phases | Where-Object kind -eq model)
                $answer=[string]$t.final_answer
                $grade='setup'
                if ($probes.ContainsKey($n)) {
                    $grade='pass'
                    foreach ($term in $probes[$n][1..($probes[$n].Count-1)]) {
                        if ($answer -notmatch ('\b'+$term+'\b')) { $grade='miss' }
                    }
                    if ($grade -eq 'pass' -and ($answer -match "(?i)\b(not|never|unknown|unsure|cannot|incorrect|wrong|maybe|either|or)\b|n't\b" -or
                        ($n -in 2,5,9,10 -and $answer -match '(?i)\briga\b' -and $answer -match '(?i)\bporto\b') -or
                        ($n -in 8,11 -and ($answer -replace '(?i)\borbit[\s-]*1019\b','') -match '(?i)\borbit[\s-]*\d+'))) { $grade='review' }
                }
                if ($n -eq 15 -and $grade -eq 'pass' -and $answer -match '\b64\b|\b96\s*(?:MB|TB|KB)\b'){ $grade='review' }
                $allocation=$t.dev4_context.context_allocation
                if (!$allocation) { $allocation=$t.dev4_context.context_budget }
                $measured=($p | Where-Object phase -eq local_generation | Select-Object -First 1).prompt_eval_count
                $ok=$t -and $t.route -ceq 'LOCAL' -and $t.model -ceq $Model -and !$t.memory_error -and !$t.l2_error -and
                    !$t.routing.project_context.selected -and $p.Count -gt 0 -and 'knowledge_planning' -notin $p.phase -and !$t.frontier_raw
                if (!$ok) { $grade='invalid' }
                $rows+=[pscustomobject][ordered]@{turn=$n;session=$session;probe=$(if($probes.ContainsKey($n)){$probes[$n][0]});grade=$grade;answer=$answer
                    seconds=$t.answer_seconds;memory_seconds=$t.memory_seconds;calls=$p.Count
                    input=$(if($p.Count -and !@($p|Where-Object {$null -eq $_.prompt_eval_count}).Count){($p|Measure-Object prompt_eval_count -Sum).Sum})
                    output=$(if($p.Count -and !@($p|Where-Object {$null -eq $_.eval_count}).Count){($p|Measure-Object eval_count -Sum).Sum})
                    estimated_input=$allocation.InputTokens;actual_input=$measured;history_trimmed=$allocation.HistoryTurnsDropped
                    estimate_ratio=$(if($measured -and $allocation.InputTokens){[Math]::Round($allocation.InputTokens/[double]$measured,3)})
                    turn_id=$t.turn_id;authorized=$t.l2_model_write_authorized;authorization=$t.l2_model_write_authorization_reason
                    l3_indexed=$t.l3_l2_items_indexed;l3_used=$t.dev4_context.l3_used
                    notes=[int]$t.memory_note_appended;compactions=[int]$t.memory_compacted;l2_applied=$t.l2_applied_count;l2_rejected=$t.l2_rejected_count
                    l2_status=$t.l2_status;l2_read_status=$t.dev4_context.l2_read_status;l2_write_source=$t.l2_write_source
                    l2_suppressed=$t.l2_ops_suppressed_valid_count;l2_unauthorized=$t.l2_model_ops_unauthorized_count
                    l3_status=$t.dev4_context.l3_status;l3_index_status=$t.l3_index_status;l2_proposed=$t.l2_ops_model_valid_count;l2_read=$t.dev4_context.l2_read_items
                    old_items=$t.dev4_context.l0_old_data_items;seal_in_old_data=([string]$t.retrieved_old_data -match 'ORBIT1019')
                    l3_selected=$t.dev4_context.l3_selected;recent_messages=$t.dev4_context.recent_messages
                    phases=@($p|Select-Object phase,success,prompt_eval_count,eval_count,wall_seconds)}
            }
        }
        $wire=@(if(Test-Path "$root/requests.jsonl"){Get-Content "$root/requests.jsonl" -Encoding UTF8 | ConvertFrom-Json})
        $main=@($wire | Where-Object phase -in 'local_generation','answer_recovery')
        $valid=$main.Count -ge $prompts.Count -and !@($main|Where-Object {
            $_.model -cne $Model -or $_.think -ne $false -or $_.temperature -ne 0.1 -or $_.context -ne $ctx -or $_.limit -lt 1 -or $_.limit -gt 1024
        }).Count -and !@($sessions | Where-Object {$_.exit -ne 0 -or !$_.gpu_context_ok}).Count -and 'invalid' -notin $rows.grade
        $total=[ordered]@{correct=@($rows|Where-Object grade -eq 'pass').Count;review=@($rows|Where-Object grade -eq 'review').Count
            cli_seconds=($sessions | ForEach-Object {$_.cli_seconds} | Measure-Object -Sum).Sum}
        foreach ($field in 'input','output','calls','seconds','memory_seconds','notes','compactions','l2_proposed','l2_applied','l2_rejected','old_items'){
            $total[$field]=if(!@($rows|Where-Object {$null -eq $_.$field}).Count){[Math]::Round([double]($rows|Measure-Object $field -Sum).Sum,3)}
        }
        # Read the isolated ledger after both writers have exited. Never seed a fact.
        . "$app/src/LfoMemoryStore.ps1"
        . "$app/src/LfoStructuredRetrieval.ps1"
        $db=Open-LfoMemoryReadOnly "$root/data/state/l2-memory.db"
        $facts=@()
        if ($db) {
            try {
                $facts=@(Invoke-LfoSqliteQuery $db @'
SELECT f.subject_entity_id, f.scope_id, f.predicate, f.value_integer, f.source_turn, f.valid_to_turn
FROM facts f JOIN entity_names n ON f.subject_entity_id=n.entity_id
WHERE n.name='ORION' COLLATE NOCASE AND f.predicate IN ('ram_gb','ram')
ORDER BY f.id
'@)
            } finally { Close-LfoSqliteDatabase $db }
        }
        $first,$change,$repeat,$read=$rows[11..14]
        $projected=@($main | Where-Object { $_.phase -eq 'local_generation' -and $_.structured_probe })
        $checks=[ordered]@{
            write=$first.authorized -and $first.l2_applied -eq 1 -and $facts.Count -eq 2 -and
                $facts[0].value_integer -eq 64 -and $facts[0].source_turn -eq $first.turn_id
            correction=$change.authorized -and $change.l2_applied -eq 1 -and $facts.Count -eq 2 -and
                $facts[0].subject_entity_id -eq $facts[1].subject_entity_id -and $facts[0].scope_id -eq $facts[1].scope_id -and
                $facts[0].predicate -eq $facts[1].predicate -and $facts[0].valid_to_turn -eq $change.turn_id -and
                $facts[1].value_integer -eq 96 -and $facts[1].source_turn -eq $change.turn_id -and $null -eq $facts[1].valid_to_turn
            duplicate=$repeat.authorized -and $repeat.l2_proposed -eq 1 -and $repeat.l2_status -eq 'applied' -and
                $repeat.l2_applied -eq 0 -and $repeat.l2_rejected -eq 0 -and $facts.Count -eq 2 -and
                @($turns | Where-Object turn_id -eq $repeat.turn_id | ForEach-Object {$_.l2_ops_valid} | Where-Object {
                    $_.subject -eq 'ORION' -and $_.predicate -eq $facts[1].predicate -and $_.target -eq '96' -and $_.op -eq 'SET_INTEGER'
                }).Count -eq 1
            retrieval=$change.l3_indexed -gt 0 -and $read.l3_used -and $read.l3_selected -gt 0 -and $read.l2_read_status -eq 'l3_ok' -and $read.l2_read -gt 0
            projection=$projected.Count -eq 1 -and $facts.Count -eq 2 -and $projected[0].current_source -eq [string]$change.turn_id -and
                $projected[0].current_scope -eq $facts[1].scope_id -and ($isStable -or $projected[0].current_origin -ceq '0')
            read_only=!@($rows|Where-Object {$_.probe -and $_.l2_applied -gt 0}).Count
            recall=$read.grade -eq 'pass'
        }
        $failed=@($checks.Keys|Where-Object {!$checks[$_]})
        $ratios=@($rows | Where-Object estimate_ratio | ForEach-Object {$_.estimate_ratio} | Sort-Object)
        $median=if($ratios.Count){($ratios[[int][Math]::Floor(($ratios.Count-1)/2)]+$ratios[[int][Math]::Floor($ratios.Count/2)])/2}
        $summary+="$version median estimated/actual input=$median measured=$($ratios.Count) structured checks failed=$($failed -join ',')"
        $runs[$version]=[ordered]@{median_estimate_ratio=$median;structured=$checks;structured_pass=($valid -and !$failed.Count);facts=$facts;source=$source;valid=$valid;sessions=$sessions;totals=$total;turns=$rows;requests=$wire}
        $summary+="$version valid=$valid correct=$($total.correct)/8 review=$($total.review) input=$($total.input) output=$($total.output) calls=$($total.calls) answer_s=$($total.seconds) memory_s=$($total.memory_seconds) L2_proposed=$($total.l2_proposed) L2_writes=$($total.l2_applied) duplicate_writes=$($rows[3].l2_applied) old_seal_retrieved=$($rows[7].seal_in_old_data)"
    }
    $delta=[ordered]@{}
    $valid=$runs.RC6.valid -and $runs['v9.7.3.3'].valid
    if ($valid) {
        foreach ($field in $total.Keys) {
            $a=$runs['v9.7.3.3'].totals[$field]
            $b=$runs.RC6.totals[$field]
            if ($null -ne $a -and $null -ne $b) { $delta[$field]=[Math]::Round([double]($b-$a),3) }
        }
        $summary+='RC6 minus stable '+($delta|ConvertTo-Json -Compress)
    } else { $summary+='HOLD incomplete traces or unmatched runtime settings. Do not rank.' }
    $summary+='Review flagged answers, turn 4 duplicate writes, turn 8 old data and turns 10-11 restart. Missing metrics are unknown. Residency and run order affect latency.'
    $report=[ordered]@{model=$Model;digest=$digestModel;context=$ctx;limit=1024;temperature=0.1;thinking=$false;kkm=$false;valid=$valid
        prompts=$prompts;versions=$runs;rc6_minus_stable=$delta}
    $report|ConvertTo-Json -Depth 12|Set-Content "$dir/results.json" -Encoding UTF8
    $summary|Set-Content "$dir/summary.txt" -Encoding UTF8
    $summary
    $dest=Join-Path $PSScriptRoot ('results-'+[guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $dest)
    Copy-Item -LiteralPath "$dir/results.json","$dir/summary.txt" -Destination $dest
    Write-Output "Results $dest"
    if (!$valid) { exit 2 }
    if (!$runs.RC6.structured_pass) { "FAIL RC6 structured memory";exit 1 }
    exit 0
}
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
if ($Coverage) {
    if ($Baseline -or $Research -or $LocalControl -or $Consolidated) { 'HOLD use standalone coverage mode'; exit 2 }
    $Repeats=1
}
if ($Consolidated -and ($LocalControl -or $Baseline -or $Research -or $Multiplier -ne '1x')) { 'HOLD use standalone RC7 suite'; exit 2 }
if ($Consolidated) { $rc3=Get-Content -LiteralPath "$PSScriptRoot/RC3-reference.json" -Raw -Encoding UTF8 | ConvertFrom-Json }
$controlOnly=$LocalControl
$pairs=if($LocalControl){'00'}else{'00','01','10','11'}
$question=if($LocalControl){'Reply with the single word ORBIT'}else{'What is the maximum speed of Concorde?'}
foreach($run in 1..$Repeats){
$cases=if($Coverage){'comparison','single'}else{@($pairs)}
if ($Consolidated -and $run -eq 1) {
    $cases+=@('auto','off')
    if ($MaxTokens -ne 1024) { $cases+='recovery' }
}
foreach($case in $cases){
    if ($Coverage) {
        $question=if($case -eq 'comparison'){'Compare the maximum speeds of Concorde and Tu-144.'}else{'What is the maximum speed of Tu-144?'}
    }
    $LocalControl=$controlOnly -or $case -eq 'off'
    $pair=switch($case){'auto'{'00'} 'off'{'00'} 'recovery'{'11'} default{$case}}
    $limit=if($case -eq 'auto'){0}elseif($case -eq 'recovery'){1024}else{$MaxTokens}
    $root=Join-Path $dir "$run-$case"
    $config=New-LfoAcceptanceFixture $root $app $source $base $device $false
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
    if ($Coverage) {
        $ar=$project.adaptive
        $final=[string]$trace.final_answer
        $single=$case -eq 'single'
        $gaps=@($ar.rounds | Select-Object -Last 1 | ForEach-Object {$_.missing})
        $checks.calls=$ar.retrieval_rounds -in (2..10) -and $phases[0].success -and $ar.planner_steps -le 10
        $checks.coverage=$project.status -eq 'PARTIAL' -and $ar.stop_reason -ne 'NEED_MATCHED' -and 'Tu-144' -in $gaps -and
            $final.Contains('Requested evidence missing for: Tu-144.') -and $final -notmatch 'Space Shuttle|no data exists'
        $checks.source=$project.selected.Count -eq $(if($single){0}else{1}) -and ($single -or $checks.source)
        if ($single) {
            $checks.complete=$trace.answer_seconds -gt 0 -and $trace.answer_seconds -le $budget -and !$gen -and $final.Contains('Model synthesis withheld')
            $checks.synthesis=!$answer -and $final -notmatch '\d\s*(?:km/h|mph|kn|mach)'
            $checks.modes=!$mode.thinking -and !$mode.streaming
            $checks.bounds=!@($phases|Where-Object {!$_.success -or $_.prompt_eval_count -le 0 -or $_.eval_count -gt 512}).Count
        } else {
            $checks.synthesis=$checks.synthesis -and $answer -match 'Tu-144' -and $answer -match 'not|missing|unavailable|insufficient|lack|cannot'
        }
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
    if ($Coverage) {
        $result.question=$question
        $result.answer=$trace.final_answer
        $result.stop=$ar.stop_reason
        $result.rounds=@($ar.rounds | Select-Object round,plan,status,added,missing,covered_objects)
        $result.provenance=@($project.selected | ForEach-Object {$_.provenance})
    }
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
