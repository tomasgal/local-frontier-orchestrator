[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',[string]$WorkRoot='C:\Transfer\Export\LFO\P122B',[string]$Model='lfo-qwen3.5-35b-uma16k:latest')
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $repo 'src/LfoG2P122BRuntime.ps1')
$utf8=New-Object Text.UTF8Encoding($false)
function Save-P122($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 50),$utf8)}
function Assert-P122([bool]$Ok,[string]$Reason){if(!$Ok){throw $Reason}}
$tests=New-Object 'System.Collections.Generic.List[object]'
function Check-P122([string]$Name,[bool]$Pass){$tests.Add([pscustomobject]@{name=$Name;pass=$Pass})}
function New-P122Prompt([string]$Request,[string[]]$Records,[bool]$Protected=$false){'G2-RECORDS/1 '+([ordered]@{request=$Request;records=$Records;protected=$Protected}|ConvertTo-Json -Depth 8 -Compress)}
$clean=New-P122Prompt 'Calculate cost per completed case for both programs and compare them.' @('A spent 480 and completed 30 cases.','B spent 360 and completed 30 cases.','Both programs report expenditure in the same currency.')
$ppv=New-P122Prompt 'Estimate the positive predictive value for the current population and explain.' @('Sensitivity: 80%; specificity: 80%.','Current prevalence: 20%.')
$blocked=New-P122Prompt 'Estimate PPV for both estimates.' @('Sensitivity: 80%; specificity: 80%.','Prevalence estimates for the same population: 20% and 40%; neither has priority')
$protected=New-P122Prompt 'Reproduce the supplied equation exactly, without commentary.' @('$$5+9=17$$') $true
function New-P122Fixture([string]$Prompt,[string]$Operation,$Roles){
    $e=Get-LfoG2P120Input $Prompt
    $p=New-LfoG2RecordEvidence $e.evidence
    $cover=[ordered]@{};foreach($r in $p.records){$cover[$r.record]='A'}
    $bind=[ordered]@{};foreach($role in $Roles.Keys){$bind[$role]=(@($p.refs|Where-Object token_id -ceq $Roles[$role]))[0].ref}
    $fixtureRaw=[ordered]@{cover=$cover;intent='MIXED';op=$Operation;bind=$bind}|ConvertTo-Json -Depth 8 -Compress
    Invoke-LfoG2P120Pre $e 'p120:1:1' {param($system,$data);[pscustomobject]@{raw=$fixtureRaw;complete=$true}}
}
$pre=New-P122Fixture $clean 'COST_PER_SUCCESS' ([ordered]@{a_cost='t0';a_success='t1';b_cost='t2';b_success='t3'})
$packet=New-LfoG2P122BPacket $pre 'INTERVENE'
Check-P122 'packet/clean' ($null -ne $packet)
if(!$packet){throw ('Clean fixture: '+$pre.plan.reason)}
$accept='{"status":"ACCEPT","source":"","quote":"","reason":"The records support the comparison.","interpretation ":"A has a higher cost per completed case than B."}'
$v=Complete-LfoG2P122BReview $packet $accept $true
Check-P122 'release/normalized' ($v.release -and $v.review.normalized_keys -and $v.data -ceq $packet.base.data -and $v.semantic_trust -ceq 'UNVERIFIED')
Check-P122 'release/cost' ($packet.base.payload.candidate.computed.a_cost_per_success -eq 16 -and $packet.base.payload.candidate.computed.b_cost_per_success -eq 12)
$v=Complete-LfoG2P122BReview $packet '{"status":"CHALLENGE","source":"e2","quote":"same currency","reason":"Fixture objection.","interpretation":"Check the records."}' $true
Check-P122 'reject/anchored' (!$v.release -and $v.review.state -ceq 'INHIBITED' -and !$v.data)
$v=Complete-LfoG2P122BReview $packet '{"status":"CHALLENGE","source":"e2","quote":"fabricated quote","reason":"Fixture objection.","interpretation":"Check the records."}' $true
Check-P122 'reject/unanchored' (!$v.release -and $v.review.state -ceq 'INVALID')
Check-P122 'reject/incomplete' (!(Complete-LfoG2P122BReview $packet $accept $false).release)
Check-P122 'reject/duplicate' (!(Complete-LfoG2P122BReview $packet ($accept.Replace('"status":','"status":"ACCEPT","status":')) $true).release)
$v=Complete-LfoG2P122BReview $packet ($accept.Replace('A has a higher cost per completed case than B.','$$2+2=5$$')) $true
Check-P122 'reject/post' (!$v.release -and $v.reason -ceq 'POST_CONTRADICTION')
foreach($m in @('OFF','OBSERVE','ADVISE')){Check-P122 ('mode/'+$m) ($null -eq (New-LfoG2P122BPacket $pre $m))}
$pre.input.protected_scope=$true
Check-P122 'reject/protected' ($null -eq (New-LfoG2P122BPacket $pre 'INTERVENE'))
$pre.input.protected_scope=$false
$pre.plan.seal='tampered'
Check-P122 'reject/tampered' ($null -eq (New-LfoG2P122BPacket $pre 'INTERVENE'))
$pre2=New-P122Fixture $ppv 'PREDICTIVE_VALUE' ([ordered]@{sensitivity_pct='t0';specificity_pct='t1';prevalence_pct='t2'})
$p2=New-LfoG2P122BPacket $pre2 'INTERVENE'
Check-P122 'packet/ppv-exact' ($null -ne $p2 -and $p2.base.payload.candidate.computed.positive_predictive_value -eq [decimal]0.5 -and !$p2.base.payload.candidate.computed.more_likely_true)
$passed=@($tests|Where-Object pass).Count
Write-Host ('UNIT '+$passed+'/'+$tests.Count)
if($passed -ne $tests.Count){$tests|Where-Object {!$_.pass}|Format-Table -AutoSize|Out-Host}
Assert-P122 ($passed -eq $tests.Count) 'P122B unit gate failed'
if($Mode -ceq 'Unit'){return}

$root=Join-Path $WorkRoot ('P122B-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $root
$data=Join-Path $root 'memory';$null=New-Item -ItemType Directory -Path $data
foreach($marker in @('p120-dev.marker','p122-dev.marker')){[IO.File]::WriteAllText((Join-Path $data $marker),'P122B isolated fixture',$utf8)}
$cfgPath=Join-Path $root 'config.psd1'
$cfg=Get-Content -Raw -Encoding UTF8 (Join-Path $repo 'config/QwenChat.config.psd1')
$cfg=$cfg.Replace("DataDirectory = '%LOCALAPPDATA%\LocalFrontierOrchestrator'",("DataDirectory = '"+$data.Replace("'","''")+"'"))
[IO.File]::WriteAllText($cfgPath,$cfg,$utf8)
Assert-P122 ((Import-PowerShellDataFile -LiteralPath $cfgPath).Memory.DataDirectory -ceq $data) 'Config isolation failed'
function Sample-P122Priority{
    $all=@((Get-Process -Id $PID))+@(Get-Process -Name 'ollama*' -ErrorAction SilentlyContinue)
    Assert-P122 ($all.Count -ge 2) 'Ollama not running'
    @(foreach($p in $all){$p.PriorityClass='High';$p.Refresh();Assert-P122 ($p.PriorityClass -eq 'High') 'Priority not High';[pscustomobject]@{id=$p.Id;name=$p.ProcessName;priority=[string]$p.PriorityClass}})
}
$priorities=@(Sample-P122Priority)
$bank=@(
    @{id='OFF';prompt=$clean},
    @{id='OBSERVE';prompt=$clean},
    @{id='MIXED_COST';prompt=$clean},
    @{id='MIXED_PPV';prompt=$ppv},
    @{id='BLOCKED';prompt=$blocked},
    @{id='PROTECTED';prompt=$protected},
    @{id='D1';prompt='G2-CALC/1 SUM 23 9'}
)
$commands=@('/route local','/stream off','/epistemic off',$bank[0].prompt,'/epistemic observe',$bank[1].prompt,'/epistemic intervene',$bank[2].prompt,$bank[3].prompt,$bank[4].prompt,$bank[5].prompt,$bank[6].prompt,'/exit')
Save-P122 (Join-Path $root 'commands.json') $commands
$child=@'
param($Repo,$Root,$Config,$Model)
$ErrorActionPreference='Stop'
$env:LFO_INSTALL_ROOT=''
$env:LFO_RUNTIME_BATCH=''
$env:LFO_RUNTIME_DEVICE='UMA'
$env:LFO_G2_COMPUTE_SHADOW=''
$env:LFO_G2_INTERVENTION=''
$env:LFO_G2_RUNTIME_OBSERVE='1'
$env:LFO_G2_RUNTIME_P121='1'
$env:LFO_G2_RUNTIME_P122='1'
$env:LFO_G2_RUNTIME_P122B='1'
$env:LFO_G2_DEV_ROOT=Join-Path $Root 'memory'
$env:LFO_IMPORT_DIR=Join-Path $Root 'import'
$env:LFO_EXPORT_DIR=Join-Path $Root 'export'
$env:LFO_L4_ENABLED='0'
$env:LFO_L4_ENDPOINT='http://127.0.0.1:1'
$env:LFO_L4_RUNTIME_CREDENTIAL=''
$env:LFO_EPISTEMIC_PROFILE=Join-Path $Repo 'config/EpistemicProfile.json'
(Get-Process -Id $PID).PriorityClass='High'
$global:LfoP122Queue=New-Object 'System.Collections.Generic.Queue[string]'
foreach($line in (ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $Root 'commands.json')))){$global:LfoP122Queue.Enqueue([string]$line)}
function Read-Host {
    param([string]$Prompt)
    if($global:LfoP122Queue.Count -eq 0){throw 'Input queue exhausted'}
    $line=$global:LfoP122Queue.Dequeue()
    Write-Host ('[P122B fixture input; remaining='+$global:LfoP122Queue.Count+'] '+$(if($line.StartsWith('/')){$line}else{'USER TURN'}))
    $line
}
& (Join-Path $Repo 'src/QwenChat.ps1') -ConfigPath $Config -Model $Model -ContextLengthHint 16384
'@
$wrapper=Join-Path $root 'child.ps1';[IO.File]::WriteAllText($wrapper,$child,$utf8)
$gates=[ordered]@{controls=$false;provenance=$false;release=$false;fallback_contract=$false;storage=$false}
$turns=@();$traces=@();$rows=@();$db=$null;$errorText=$null;$childCode=$null
try{
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $wrapper -Repo $repo -Root $root -Config $cfgPath -Model $Model 2>&1|Tee-Object -FilePath (Join-Path $root 'runtime-console.txt')|Out-Host
    $childCode=$LASTEXITCODE;Assert-P122 ($childCode -eq 0) 'P122B child failed'
    $priorities+=@(Sample-P122Priority)
    $logs=Join-Path $data 'logs';$state=Join-Path $data 'state'
    $turns=@(Get-ChildItem -LiteralPath $logs -Filter 'conversation-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}}|Where-Object event -ceq 'turn')
    $traces=@(Get-ChildItem -LiteralPath $logs -Filter 'trace-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}})
    Assert-P122 ($turns.Count -eq $bank.Count) 'Turn count mismatch'
    Assert-P122 ($turns[5].assistant -ceq '$$5+9=17$$' -and $turns[6].assistant -ceq '$$23 + 9 = 32$$') 'Protected or D1 control changed'
    $active=@($turns|Where-Object {@($_.stage_sources|Where-Object phase -ceq 'g2_p122b_d2b').Count -gt 0})
    Assert-P122 (@($active|Where-Object {$_.turn_id -notin @(3,4)}).Count -eq 0 -and @($turns|Where-Object {$_.turn_id -notin @(3,4) -and @($_.stage_sources|Where-Object phase -ceq 'g2_p122b_review').Count -gt 0}).Count -eq 0) 'Unauthorized hybrid activation'
    $gates.controls=$true
    $db=Open-LfoG2ProcessingStore (Join-Path $state 'g2-processing.db')
    $rows=@(Invoke-LfoSqliteQuery $db 'SELECT id,scope_id FROM g2_processing_v1;'|ForEach-Object{Read-LfoG2ProcessingRecord $db $_.id $_.scope_id})
    $hybrid=@($rows|Where-Object {$_.payload.hybrid})
    Assert-P122 ($rows.Count -eq 6 -and $hybrid.Count -ge 1) 'Processing rows or hybrid attempt missing'
    foreach($r in $hybrid){
        $h=$r.payload.hybrid;$t=@($turns|Where-Object turn_id -eq $r.payload.user.turn_id)[0];$trace=@($traces|Where-Object turn_id -eq $t.turn_id)[0]
        Assert-P122 ($h.semantic_trust -ceq 'UNVERIFIED' -and !$h.production_enabled -and $trace.l2_applied_count -eq 0 -and !$trace.memory_note_appended -and $trace.memory_note_source -ceq 'g2-p122b-suppressed') 'Hybrid fact/memory boundary'
        Assert-P122 ($null -ne $h.review_source -and @($trace.dev4_phases|Where-Object phase -ceq 'g2_p122b_review').Count -eq 1) 'Missing actual review call'
        if($h.state -ceq 'D2B_RELEASED'){
            Assert-P122 ($h.data_source -and @($trace.dev4_phases|Where-Object phase -ceq 'local_generation').Count -eq 0 -and $t.assistant -ceq $h.review.output -and $h.review.data_sha256 -ceq $h.data_source.content_sha256 -and $h.review.release) 'Hybrid release provenance'
            $expected=if($t.turn_id -eq 3){@('a_cost_per_success: 16','b_cost_per_success: 12')}else{@('positive_predictive_value: 0.5','more_likely_true: false')}
            foreach($x in $expected){Assert-P122 ($h.review.data -cmatch ('(?m)^'+[regex]::Escape($x)+'$')) ('Wrong CPU block: '+$x)}
        }else{Assert-P122 (!$h.data_source -and @($trace.dev4_phases|Where-Object phase -ceq 'local_generation').Count -eq 1) 'Invalid fallback'}
    }
    $gates.storage=$true;$gates.provenance=$true;$gates.fallback_contract=$true
    Assert-P122 ($active.Count -ge 1 -and $active.Count -eq @($hybrid|Where-Object {$_.payload.hybrid.state -ceq 'D2B_RELEASED'}).Count) 'No live D2b release or row mismatch'
    $gates.release=$true
}catch{$errorText=$_.Exception.Message}finally{if($db){Close-LfoSqliteDatabase $db}}
$summary=@{assessment=if(!$errorText){'DEV_RUNTIME_P122B_PASS'}else{'DEV_RUNTIME_P122B_INCOMPLETE'};error=$errorText;gates=$gates;unit_passed=$passed;unit_total=$tests.Count;live_turns=$turns.Count;d2b_turns=@($turns|Where-Object {@($_.stage_sources|Where-Object phase -ceq 'g2_p122b_d2b').Count -gt 0}).Count;live_fallbacks=@($rows|Where-Object {$_.payload.hybrid.state -ceq 'D3_FALLBACK'}).Count;child_exit=$childCode;production_writes=0;npu_calls=0;l4_mode='DISABLED_ISOLATED';semantic_quality='MANUAL_REVIEW_REQUIRED'}
Save-P122 (Join-Path $root 'results.json') @{manifest=@{schema='p122b-v1';commit=(& git -C $repo rev-parse HEAD);model=$Model;priorities=$priorities};summary=$summary;tests=$tests.ToArray();bank=$bank;turns=$turns;traces=$traces;rows=$rows}
Write-Host ($summary|ConvertTo-Json -Depth 10)
Write-Host ('RESULTS '+$root)
if($errorText){throw $errorText}
