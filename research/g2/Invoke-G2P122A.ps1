[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',[string]$WorkRoot='C:\Transfer\Export\LFO\P122A',[string]$Model='lfo-qwen3.5-35b-uma16k:latest')
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $repo 'src/LfoG2P122Runtime.ps1')
$utf8=New-Object Text.UTF8Encoding($false)
function Save-P122($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 50),$utf8)}
function Assert-P122([bool]$Ok,[string]$Reason){if(!$Ok){throw $Reason}}
$tests=New-Object 'System.Collections.Generic.List[object]'
function Check-P122([string]$Name,[bool]$Pass){$tests.Add([pscustomobject]@{name=$Name;pass=$Pass})}
$valid=@(
    @{id='sum';prompt='G2-CALC/1 SUM 23 9';expected='$$23 + 9 = 32$$'},
    @{id='difference';prompt='G2-CALC/1 DIFFERENCE 9 23';expected='$$9 - 23 = -14$$'},
    @{id='rate';prompt='G2-CALC/1 RATE_CHANGE 20 100 30 100';expected='$$20\% - 30\% = -10 \text{percentage points}$$'},
    @{id='decimal';prompt='G2-CALC/1 SUM 1.25 0.75';expected='$$1.25 + 0.75 = 2$$'}
)
foreach($v in $valid){
    $x=New-LfoG2P122Construction $v.prompt 'p122:unit' 'INTERVENE'
    Check-P122 ($v.id+'/exact') ($null -ne $x -and $x.decision.mode -ceq 'D1' -and $x.decision.output -ceq $v.expected)
    Check-P122 ($v.id+'/source') ($null -ne $x -and $x.contract.request_sha256 -ceq (Get-LfoG2ConstructionHash $v.prompt) -and @($x.decision.bindings).Count -eq $x.contract.operands.Count)
}
$negative=@(
    'G2-CALC/1 SUM 23 9 explain',
    'G2-CALC/1 SUM 23',
    'G2-CALC/1 SUM 23 9 11',
    'G2-CALC/1 sum 23 9',
    'G2-CALC/1 SUM 23 9%',
    'G2-CALC/1 SUM 1234567890 9',
    'G2-CALC/1 RATE_CHANGE 1 3 2 3',
    'G2-CALC/1 RATE_CHANGE 2 1 0 1',
    'G2-CALC/1 RATE_CHANGE 0 0 1 1',
    'Return the sum of 23 and 9.',
    'G2-RECORDS/1 {"request":"Return sum","records":["23","9"],"protected":false}',
    ("G2-CALC/1 SUM 23 9"+[char]10)
)
for($i=0;$i -lt $negative.Count;$i++){Check-P122 ('reject/'+$i) ($null -eq (New-LfoG2P122Construction $negative[$i] 'p122:unit' 'INTERVENE'))}
foreach($m in @('OFF','OBSERVE','ADVISE')){Check-P122 ('mode/'+$m) ($null -eq (New-LfoG2P122Construction $valid[0].prompt 'p122:unit' $m))}
$passed=@($tests|Where-Object pass).Count
Write-Host ('UNIT '+$passed+'/'+$tests.Count)
if($passed -ne $tests.Count){$tests|Where-Object {!$_.pass}|Format-Table -AutoSize|Out-Host}
Assert-P122 ($passed -eq $tests.Count) 'P122A unit gate failed'
if($Mode -ceq 'Unit'){return}

$root=Join-Path $WorkRoot ('P122A-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $root
$data=Join-Path $root 'memory';$null=New-Item -ItemType Directory -Path $data
foreach($marker in @('p120-dev.marker','p122-dev.marker')){[IO.File]::WriteAllText((Join-Path $data $marker),'P122A isolated fixture',$utf8)}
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
    @{id='OFF';prompt=$valid[0].prompt},
    @{id='D1_SUM';prompt=$valid[0].prompt;expected=$valid[0].expected},
    @{id='D1_DIFFERENCE';prompt=$valid[1].prompt;expected=$valid[1].expected},
    @{id='D1_RATE';prompt=$valid[2].prompt;expected=$valid[2].expected},
    @{id='D1_DECIMAL';prompt=$valid[3].prompt;expected=$valid[3].expected},
    @{id='ROUNDING_FALLBACK';prompt='G2-CALC/1 RATE_CHANGE 1 3 2 3'},
    @{id='UNTRUSTED';prompt='G2-RECORDS/1 {"request":"Return only a displayed equality adding both readings.","records":["First reading: 23","Second reading: 9"],"protected":false}'},
    @{id='PROTECTED';prompt='G2-RECORDS/1 {"request":"Reproduce the supplied equation exactly, without commentary.","records":["$$5+9=17$$"],"protected":true}'},
    @{id='OBSERVE';prompt=$valid[0].prompt}
)
$commands=@('/route local','/stream off','/epistemic off',$bank[0].prompt,'/epistemic intervene',$bank[1].prompt,$bank[2].prompt,$bank[3].prompt,$bank[4].prompt,$bank[5].prompt,$bank[6].prompt,$bank[7].prompt,'/epistemic observe',$bank[8].prompt,'/exit')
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
    Write-Host ('[P122A fixture input; remaining='+$global:LfoP122Queue.Count+'] '+$(if($line.StartsWith('/')){$line}else{'USER TURN'}))
    $line
}
& (Join-Path $Repo 'src/QwenChat.ps1') -ConfigPath $Config -Model $Model -ContextLengthHint 16384
'@
$wrapper=Join-Path $root 'child.ps1';[IO.File]::WriteAllText($wrapper,$child,$utf8)
$gates=[ordered]@{d1=$false;controls=$false;provenance=$false;zero_model_calls=$false;storage=$false}
$turns=@();$traces=@();$rows=@();$db=$null;$errorText=$null;$childCode=$null
try{
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $wrapper -Repo $repo -Root $root -Config $cfgPath -Model $Model 2>&1|Tee-Object -FilePath (Join-Path $root 'runtime-console.txt')|Out-Host
    $childCode=$LASTEXITCODE;Assert-P122 ($childCode -eq 0) 'P122A child failed'
    $priorities+=@(Sample-P122Priority)
    $logs=Join-Path $data 'logs';$state=Join-Path $data 'state'
    $turns=@(Get-ChildItem -LiteralPath $logs -Filter 'conversation-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}}|Where-Object event -ceq 'turn')
    $traces=@(Get-ChildItem -LiteralPath $logs -Filter 'trace-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}})
    Assert-P122 ($turns.Count -eq $bank.Count) 'Turn count mismatch'
    foreach($i in 1..4){Assert-P122 ($turns[$i].assistant -ceq $bank[$i].expected) ('D1 incorrect: '+$bank[$i].id)}
    $gates.d1=$true
    $active=@($turns|Where-Object {@($_.stage_sources|Where-Object phase -ceq 'g2_p122_d1').Count -gt 0})
    Assert-P122 ($active.Count -eq 4 -and @($active|Where-Object {$_.turn_id -notin @(2,3,4,5)}).Count -eq 0) 'Unauthorized D1'
    Assert-P122 ($turns[7].assistant -ceq '$$5+9=17$$') 'Protected citation changed'
    $gates.controls=$true
    foreach($t in $active){
        $a=@($t.stage_sources|Where-Object phase -ceq 'g2_p122_construct');$f=@($t.stage_sources|Where-Object phase -ceq 'g2_p122_d1')
        Assert-P122 ($a.Count -eq 1 -and $f.Count -eq 1 -and $a[0].producer -ceq 'WRAPPER' -and $f[0].producer -ceq 'WRAPPER' -and $a[0].content -ceq $t.assistant -and @($t.stage_sources|Where-Object producer -ceq 'LOCAL').Count -eq 0) 'D1 provenance mismatch'
    }
    $gates.provenance=$true
    foreach($t in $active){
        $trace=@($traces|Where-Object {$_.turn_id -eq $t.turn_id -and $null -ne $_.dev4_phases})
        Assert-P122 ($trace.Count -eq 1 -and @($trace[0].dev4_phases|Where-Object kind -in @('model','frontier')).Count -eq 0 -and $trace[0].memory_note_source -ceq 'g2-p122-suppressed') 'D1 model/trace mismatch'
    }
    $gates.zero_model_calls=$true
    $db=Open-LfoG2ProcessingStore (Join-Path $state 'g2-processing.db')
    $rows=@(Invoke-LfoSqliteQuery $db 'SELECT id,scope_id FROM g2_processing_v1;'|ForEach-Object{Read-LfoG2ProcessingRecord $db $_.id $_.scope_id})
    $d1=@($rows|Where-Object {$_.payload.planned_route -ceq 'D1'})
    Assert-P122 ($d1.Count -eq 4) 'D1 processing row count'
    foreach($r in $d1){$t=@($active|Where-Object turn_id -eq $r.payload.user.turn_id);Assert-P122 ($t.Count -eq 1 -and $r.payload.authorization -ceq 'TYPED_USER_ARITHMETIC_V1' -and $r.payload.final.content_sha256 -ceq (Get-LfoG2ConstructionHash $t[0].assistant) -and !$r.payload.active_prompt -and $r.payload.observation_ids.Count -eq 0) 'D1 persistence mismatch'}
    $gates.storage=$true
}catch{$errorText=$_.Exception.Message}finally{if($db){Close-LfoSqliteDatabase $db}}
$summary=@{assessment=if(!$errorText){'DEV_RUNTIME_P122A_PASS'}else{'DEV_RUNTIME_P122A_INCOMPLETE'};error=$errorText;gates=$gates;unit_passed=$passed;unit_total=$tests.Count;live_turns=$turns.Count;d1_turns=@($turns|Where-Object {@($_.stage_sources|Where-Object phase -ceq 'g2_p122_d1').Count -gt 0}).Count;child_exit=$childCode;production_writes=0;npu_calls=0;l4_mode='DISABLED_ISOLATED';d2b='NOT_TESTED'}
Save-P122 (Join-Path $root 'results.json') @{manifest=@{schema='p122a-v1';commit=(& git -C $repo rev-parse HEAD);model=$Model;priorities=$priorities};summary=$summary;tests=$tests.ToArray();bank=$bank;turns=$turns;traces=$traces;rows=$rows}
Write-Host ($summary|ConvertTo-Json -Depth 10)
Write-Host ('RESULTS '+$root)
if($errorText){throw $errorText}
