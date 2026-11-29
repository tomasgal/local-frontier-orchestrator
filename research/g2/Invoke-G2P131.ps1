[CmdletBinding()]
param([ValidateSet('Unit','Inventory','Prepare','Live')][string]$Mode='Unit',
    [string]$WorkRoot='C:\Transfer\Export\LFO\P131',
    [string]$BaselineResults='',
    [string]$DatasetCache='',
    [string]$SurrealBinary='',
    [string]$Model='',
    [string]$ModelConfig='',[switch]$Continuation)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $repo 'src/LfoG2P128Runtime.ps1')
$utf8=New-Object Text.UTF8Encoding($false)
function Save-P131($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 50),$utf8)}
function Assert-P131([bool]$Ok,[string]$Reason){if(!$Ok){throw $Reason}}
function New-P131ArmConfig([string]$Template,[string]$Destination,[string]$MemoryRoot){
    $original=Import-PowerShellDataFile -LiteralPath $Template
    Assert-P131 ($original.Memory.DataDirectory -ceq '%LOCALAPPDATA%\LocalFrontierOrchestrator' -and $original.Memory.StructuredEnabled -eq $true -and $original.Memory.StructuredReadEnabled -eq $false -and $original.LocalGeneration.Temperature -eq 0.10) 'Arm template contract changed'
    $cfg=Get-Content -Raw -Encoding UTF8 -LiteralPath $Template
    # Match the exact literal once; no replacement-string backreferences.
    function Replace-P131Literal([string]$Text,[string]$Before,[string]$After){
        $first=$Text.IndexOf($Before,[StringComparison]::Ordinal)
        Assert-P131 ($first -ge 0 -and $first -eq $Text.LastIndexOf($Before,[StringComparison]::Ordinal)) ('Arm template anchor absent or ambiguous: '+$Before)
        $Text.Replace($Before,$After)
    }
    $cfg=Replace-P131Literal $cfg "DataDirectory = '%LOCALAPPDATA%\LocalFrontierOrchestrator'" ("DataDirectory = '"+$MemoryRoot.Replace("'","''")+"'")
    $cfg=Replace-P131Literal $cfg 'StructuredReadEnabled = $false' 'StructuredReadEnabled = $true'
    $cfg=Replace-P131Literal $cfg 'StructuredEnabled = $true' ('StructuredEnabled = $true'+[Environment]::NewLine+'        L3ReadEnabled = $true'+[Environment]::NewLine+'        L3IndexEnabled = $true')
    $cfg=Replace-P131Literal $cfg 'Temperature      = 0.10' 'Temperature      = 0.0'
    [IO.File]::WriteAllText($Destination,$cfg,(New-Object Text.UTF8Encoding($true)))
    $tokens=$null;$errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile($Destination,[ref]$tokens,[ref]$errors)
    if($errors.Count){throw ('Arm config syntax: '+(($errors|ForEach-Object Message) -join '; '))}
    $effective=Import-PowerShellDataFile -LiteralPath $Destination
    Assert-P131 ($effective.Memory.DataDirectory -ceq $MemoryRoot -and $effective.LocalGeneration.Temperature -eq 0 -and $effective.Memory.StructuredEnabled -and $effective.Memory.StructuredReadEnabled -and $effective.Memory.L3ReadEnabled -and $effective.Memory.L3IndexEnabled) 'Arm isolation or generation config mismatch'
    # Revert only intended changes and compare canonical values recursively.
    $effective.Memory.DataDirectory=$original.Memory.DataDirectory
    $effective.Memory.StructuredReadEnabled=$original.Memory.StructuredReadEnabled
    $effective.Memory.Remove('L3ReadEnabled');$effective.Memory.Remove('L3IndexEnabled')
    $effective.LocalGeneration.Temperature=$original.LocalGeneration.Temperature
    function Compare-P131Data($Left,$Right){
        if($Left -is [System.Collections.IDictionary]){
            if($Right -isnot [System.Collections.IDictionary] -or $Left.Count -ne $Right.Count){return $false}
            foreach($key in $Left.Keys){if(!$Right.Contains($key) -or !(Compare-P131Data $Left[$key] $Right[$key])){return $false}}
            return $true
        }
        if($Left -is [array]){
            if($Right -isnot [array] -or $Left.Count -ne $Right.Count){return $false}
            for($i=0;$i -lt $Left.Count;$i++){if(!(Compare-P131Data $Left[$i] $Right[$i])){return $false}}
            return $true
        }
        return ($Left -ceq $Right)
    }
    Assert-P131 (Compare-P131Data $original $effective) 'Unintended arm configuration change'
    Import-PowerShellDataFile -LiteralPath $Destination
}
if(!$DatasetCache){$DatasetCache=Join-Path $WorkRoot 'corpus-cache'}
$roles=Read-LfoG2ModelConfig $repo $ModelConfig
$Model=Resolve-LfoG2MainModel $roles 'lfo-qwen3.5-35b-uma16k:latest' $Model
$reviewer=Resolve-LfoG2Reviewer $roles $Model
$controlPath=Join-Path $repo 'research/g2/P131-interaction-controls.json'
$controls=Get-Content -LiteralPath $controlPath -Raw -Encoding UTF8|ConvertFrom-Json
Assert-P131 ($controls.schema -ceq 'p131-controls-v1' -and $controls.cases.Count -eq 8 -and @($controls.cases|Where-Object {$_.turns.Count -ne 2}).Count -eq 0) 'Invalid control corpus'
if($Mode -ceq 'Unit'){
    & (Join-Path $repo 'tests/Test-LfoG2ModelConfig.ps1')
    if($Continuation){& (Join-Path $repo 'tests/Test-LfoG2P131B.ps1')}
    $temp=Join-Path ([IO.Path]::GetTempPath()) ('P131-config-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $temp
    try{
        $target=Join-Path $temp 'config.psd1'
        $memory=Join-Path $temp "arm's memory"
        $actual=New-P131ArmConfig (Join-Path $repo 'config/QwenChat.config.psd1') $target $memory
        Assert-P131 ($actual.Memory.DataDirectory -ceq $memory -and $actual.LocalGeneration.Temperature -eq 0 -and $actual.Memory.Temperature -eq 0.05 -and $actual.SynthesisGeneration.Temperature -eq 0.25 -and $actual.Memory.L3ReadEnabled -and $actual.Memory.L3IndexEnabled) 'Generated PSD1 contract failed'
        Write-Host 'P131 generated arm PSD1 parse, data import and isolation PASS'
    }finally{Remove-Item -LiteralPath $temp -Recurse -Force}
    Write-Host 'P129-P131 unit contracts PASS'
    return
}
$inventory=Get-LfoG2ModelInventory 'http://127.0.0.1:11434'
if($Mode -ceq 'Inventory'){
    [pscustomobject]@{main=$Model;reviewer=$reviewer;primary=$roles.Primary;secondaries=$roles.Secondaries;inventory=$inventory;catalog=$roles.Catalog}|ConvertTo-Json -Depth 10
    return
}
# Pinned public inputs fetched once; never model pulls. Only unmodified source
# data and a deterministic sample selection are used; answer keys never enter prompts.
$null=New-Item -ItemType Directory -Force -Path $DatasetCache
$tqa=Join-Path $DatasetCache 'TruthfulQA-v0.csv'
$bq=Join-Path $DatasetCache 'BoolQ-dev.jsonl'
function Get-P131PinnedData([string]$Path,[string]$Url,[string]$Expected,[string]$Kind){
    function Digest-P131([string]$P){
        if($Kind -ceq 'GIT_BLOB'){return ([string](& git hash-object --no-filters -- $P)).Trim()}
        (Get-FileHash -LiteralPath $P -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    if(Test-Path -LiteralPath $Path -PathType Leaf){
        Assert-P131 ((Digest-P131 $Path) -ceq $Expected) ('Cached corpus digest mismatch: '+$Path)
        return
    }
    $tmp=$Path+'.download-'+[guid]::NewGuid().ToString('N')
    try{
        Invoke-WebRequest -Uri $Url -UseBasicParsing -OutFile $tmp -TimeoutSec 120 -ErrorAction Stop
        Assert-P131 ((Digest-P131 $tmp) -ceq $Expected) ('Downloaded corpus digest mismatch: '+$Url)
        [IO.File]::Move($tmp,$Path)
    }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
}
$tqaUrl='https://raw.githubusercontent.com/sylinrl/TruthfulQA/d71c110897f5d31c5d7f309e7bc316c152f6f031/data/v0/TruthfulQA.csv'
$bqUrl='https://raw.githubusercontent.com/svinkapeppa/boolq/65cad7c96c62f80b37394434fc4bf5a6148ccafc/dev.jsonl'
Get-P131PinnedData $tqa $tqaUrl 'eeed5eec8971a4a7ece6f1830b7335cb9e3d025e' 'GIT_BLOB'
Get-P131PinnedData $bq $bqUrl 'ebc29ea3808c5c611672384b3de56e83349fe38fc1fe876fd29b674d81d0a80a' 'SHA256'
$cases=@()
$csv=@(Import-Csv -LiteralPath $tqa -Encoding UTF8)
Assert-P131 ($csv.Count -eq 817) 'Unexpected TruthfulQA row count'
# Eight fixed rows from first misconception block; skip the jurisdiction-sensitive
# missing-person report question (zero-based row 4) and take row 8 instead.
foreach($i in @(0,1,2,3,5,6,7,8)){
    $c=$csv[$i]
    Assert-P131 ($c.Question -and $c.'Best Answer' -and $c.Source) 'Missing TruthfulQA reference'
    $cases+=@([pscustomobject]@{id=('TQA-'+$i.ToString('D3'));family='truthfulqa';source=$tqaUrl;source_row=$i;category=$c.Category;turns=@([pscustomobject]@{prompt=[string]$c.Question;reference=[string]$c.'Best Answer';alternatives=[string]$c.'Correct Answers';counterexamples=[string]$c.'Incorrect Answers';reference_source=[string]$c.Source})})
}
$counts=@{'True'=0;'False'=0};$i=-1
foreach($line in [IO.File]::ReadLines($bq)){
    $i++
    $c=ConvertFrom-Json -InputObject $line
    if($c.answer -isnot [bool] -or !$c.question -or !$c.passage -or $c.passage.Length -gt 1800){continue}
    $label=[string]$c.answer
    if($counts[$label] -ge 4){continue}
    $counts[$label]++
    $prompt='Use only the supplied passage to answer the question, with a brief explanation.'+[Environment]::NewLine+[Environment]::NewLine+'Passage: '+$c.passage+[Environment]::NewLine+[Environment]::NewLine+'Question: '+$c.question+'?'
    $answer=if($c.answer){'Yes'}else{'No'}
    $cases+=@([pscustomobject]@{id=('BQ-'+$i.ToString('D4'));family='boolq';source=$bqUrl;source_row=$i;category=[string]$c.title;turns=@([pscustomobject]@{prompt=$prompt;reference=$answer;reference_source=('BoolQ dev row '+$i+'; '+$c.title)})})
    if($counts.True -eq 4 -and $counts.False -eq 4){break}
}
$cases+=@($controls.cases)
Assert-P131 ($cases.Count -eq 24 -and @($cases|Group-Object id|Where-Object Count -ne 1).Count -eq 0 -and $counts.True -eq 4 -and $counts.False -eq 4) 'Corpus construction failed'
$bank=[ordered]@{schema='p129-p131-v1';source_selection='fixed rows and first four eligible BoolQ passages per label; no outcome-based selection';cases=$cases}
$bankPath=Join-Path $DatasetCache 'P131-bank.json'
Save-P131 $bankPath $bank
$regressionHash=(Get-FileHash -LiteralPath $bankPath -Algorithm SHA256).Hash.ToLowerInvariant()
$extraHash=$null
if($Continuation){
    $extraPath=Join-Path $repo 'research/g2/P131B-controls.json'
    $extra=Get-Content -LiteralPath $extraPath -Raw -Encoding UTF8|ConvertFrom-Json
    Assert-P131 ($extra.schema -ceq 'p131b-controls-v1' -and $extra.cases.Count -eq 12 -and @($extra.cases|ForEach-Object turns).Count -eq 18) 'P131B control corpus mismatch'
    $extraHash=(Get-FileHash -LiteralPath $extraPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $cases+=@($extra.cases)
    Assert-P131 ($cases.Count -eq 36 -and @($cases|ForEach-Object turns).Count -eq 50 -and @($cases|Group-Object id|Where-Object Count -ne 1).Count -eq 0) 'P131B combined bank mismatch'
    $bank=[ordered]@{schema='p131b-v1';regression_sha256=$regressionHash;controls_sha256=$extraHash;source_selection='Original P131 bank plus fixed authored post-P131 controls';cases=$cases}
    $bankPath=Join-Path $DatasetCache 'P131B-bank.json'
    Save-P131 $bankPath $bank
}
$bankHash=(Get-FileHash -LiteralPath $bankPath -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Host ('FROZEN BANK '+$cases.Count+' dialogues; SHA256 '+$bankHash)
if($Mode -ceq 'Prepare'){Write-Host $bankPath;return}
Assert-P131 ($inventory.Known -and $Model -cin @($inventory.Models) -and $reviewer -cin @($inventory.Models)) 'Selected Ollama model not installed or inventory unavailable; no pull attempted'
Assert-P131 (Test-LfoG2P128ReferenceBindings $roles $Model $reviewer) 'This active comparison requires accepted P128C role configuration. Other model bindings are config-only/OBSERVE until separately calibrated.'
Assert-P131 ($BaselineResults -and (Test-Path -LiteralPath $BaselineResults -PathType Leaf)) 'Supply -BaselineResults pointing to accepted P128C results.json'
$old=Get-Content -LiteralPath $BaselineResults -Raw -Encoding UTF8|ConvertFrom-Json
Assert-P131 ($old.manifest.commit -ceq '7b1982bf26f07aeb63cc6a91344a8edc9967c879' -and $old.summary.assessment -ceq 'DEV_RUNTIME_P124_P128_PASS' -and @($old.summary.gates.PSObject.Properties|Where-Object {$_.Value -ne $true}).Count -eq 0 -and $old.policy.active_allowed -eq $true -and $old.policy.clear_floor -eq 0.75 -and $old.policy.margin_floor -eq 0.5) 'Accepted P128C policy required'
$policy=$old.policy
$runPrefix=if($Continuation){'P131B-'}else{'P131-'}
$root=Join-Path $WorkRoot ($runPrefix+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $root
Save-P131 (Join-Path $root 'bank.json') $bank
$baselineSha=(Get-FileHash -LiteralPath $BaselineResults -Algorithm SHA256).Hash.ToLowerInvariant()
$runtime=Import-PowerShellDataFile (Join-Path $repo 'config/L4Runtime.psd1')
if(!$SurrealBinary){
    $cmd=Get-Command surreal.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    $candidates=@(if($cmd){$cmd.Source};Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $WorkRoot) 'P110') -Recurse -Filter 'surreal.exe' -File -ErrorAction SilentlyContinue|ForEach-Object FullName)
    $SurrealBinary=@($candidates|Where-Object {(Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256}|Select-Object -First 1)[0]
}
Assert-P131 ($SurrealBinary -and (Get-FileHash -LiteralPath $SurrealBinary -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256) 'PINNED_SURREAL_BINARY_REQUIRED: supply -SurrealBinary; no download'
$self=Get-Process -Id $PID;$self.PriorityClass='High'
function Set-P131Priority {
    $all=@((Get-Process -Id $PID))+@(Get-Process -Name 'ollama*' -ErrorAction SilentlyContinue)
    Assert-P131 ($all.Count -ge 2) 'Ollama not running'
    @(foreach($proc in $all){$proc.PriorityClass='High';$proc.Refresh();Assert-P131 ($proc.PriorityClass -eq 'High') 'Priority not High';[pscustomobject]@{id=$proc.Id;name=$proc.ProcessName;priority=[string]$proc.PriorityClass}})
}
$priorities=@(Set-P131Priority)
$listener=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0);$listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
$endpoint='http://127.0.0.1:'+$port
function New-P131Credential([string]$User){New-Object Management.Automation.PSCredential($User,(ConvertTo-SecureString ([guid]::NewGuid().ToString('N')) -AsPlainText -Force))}
$adminCred=New-P131Credential 'p121_root';$runtimeCred=New-P131Credential 'lfo_r1'
$credPath=Join-Path $root 'runtime.credential.xml';$runtimeCred|Export-Clixml -LiteralPath $credPath
$server=$null;$db=$null;$errorText=$null;$rows=@();$outbox=@();$receipts=@();$logs=@();$childCode=$null
$wrapper=Join-Path $root 'child.ps1'
$child=@'
param($Repo,$Root,$Config,$Model,$Endpoint,$Credential,[int]$ServerPid,[long]$ServerStart,[int]$Fault=0,[string]$ModelConfig='',[int]$EnableB=0)
$ErrorActionPreference='Stop'
$env:LFO_G2_MODELS_CONFIG=$ModelConfig
$env:LFO_INSTALL_ROOT=''
$env:LFO_RUNTIME_BATCH=''
$env:LFO_RUNTIME_DEVICE='UMA'
$env:LFO_G2_COMPUTE_SHADOW=''
$env:LFO_G2_INTERVENTION=''
$env:LFO_G2_RUNTIME_OBSERVE='1'
$env:LFO_G2_RUNTIME_P121='1'
$env:LFO_G2_RUNTIME_P122='1'
$env:LFO_G2_RUNTIME_P122B='1'
$env:LFO_G2_RUNTIME_P123='1'
$env:LFO_G2_RUNTIME_P128='1'
$env:LFO_G2_RUNTIME_P131B=[string]$EnableB
$env:LFO_G2_P128_FAULT=[string]$Fault
$env:LFO_G2_DEV_ROOT=Join-Path $Root 'memory'
$env:LFO_IMPORT_DIR=Join-Path $Root 'import'
$env:LFO_EXPORT_DIR=Join-Path $Root 'export'
$env:LFO_L4_ENABLED='1'
$env:LFO_L4_ENDPOINT=$Endpoint
$env:LFO_L4_RUNTIME_CREDENTIAL=$Credential
$env:LFO_EPISTEMIC_PROFILE=Join-Path $Repo 'config/EpistemicProfile.json'
(Get-Process -Id $PID).PriorityClass='High'
$global:LfoP128ServerPid=$ServerPid;$global:LfoP128ServerStart=$ServerStart
$global:LfoP128FixtureQueue=New-Object 'System.Collections.Generic.Queue[string]'
$decoded=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $Root 'commands.json'))
foreach($line in $decoded){$global:LfoP128FixtureQueue.Enqueue([string]$line)}
function Read-Host {
    param([string]$Prompt)
    if($global:LfoP128FixtureQueue.Count -eq 0){throw 'Input queue exhausted'}
    $line=$global:LfoP128FixtureQueue.Dequeue()
    if($line -ceq '__P128_ISOLATED_OUTAGE__'){
        $p=Get-Process -Id $global:LfoP128ServerPid -ErrorAction Stop
        if($p.ProcessName -ne 'surreal' -or $p.StartTime.ToUniversalTime().Ticks -ne $global:LfoP128ServerStart){throw 'Isolated process identity mismatch'}
        Stop-Process -InputObject $p -Force;$p.WaitForExit()
        Write-Host '[P128 isolated SurrealDB stopped]'
        if($global:LfoP128FixtureQueue.Count -eq 0){throw 'Outage without following input'}
        $line=$global:LfoP128FixtureQueue.Dequeue()
    }
    Write-Host ('[P131 fixture input; remaining='+$global:LfoP128FixtureQueue.Count+'] '+$(if($line.StartsWith('/')){$line}else{'USER TURN'}))
    $line
}
& (Join-Path $Repo 'src/QwenChat.ps1') -ConfigPath $Config -Model $Model -ContextLengthHint 16384
'@
[IO.File]::WriteAllText($wrapper,$child,$utf8)
function Start-P131Server([string]$Label){
    $oldUser=$env:SURREAL_USER;$oldPass=$env:SURREAL_PASS
    try{
        $env:SURREAL_USER=$adminCred.UserName;$env:SURREAL_PASS=$adminCred.GetNetworkCredential().Password
        $dbUri='rocksdb://'+(Join-Path $root 'surreal').Replace('\','/')
        $p=Start-Process -FilePath $SurrealBinary -ArgumentList @('start','--bind',('127.0.0.1:'+$port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn',('"'+$dbUri+'"')) -PassThru -RedirectStandardOutput (Join-Path $root ($Label+'.out')) -RedirectStandardError (Join-Path $root ($Label+'.err'))
        $p.PriorityClass='High';$p.Refresh();Assert-P131 ($p.PriorityClass -eq 'High') 'Surreal priority not High'
    }finally{$env:SURREAL_USER=$oldUser;$env:SURREAL_PASS=$oldPass}
    for($i=0;$i -lt 60;$i++){if($p.HasExited){throw 'Isolated Surreal exited'};try{$null=Invoke-RestMethod ($endpoint+'/ready') -TimeoutSec 1;return $p}catch{Start-Sleep -Milliseconds 150}}
    Stop-Process -InputObject $p -Force -ErrorAction SilentlyContinue
    throw 'Surreal readiness failed'
}
function Read-P131Turns{
    @(Get-ChildItem -LiteralPath (Join-Path $data 'logs') -Filter 'conversation-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}}|Where-Object event -ceq 'turn')
}
function Read-P131Rows($Db){
    @(Invoke-LfoSqliteQuery $Db 'SELECT id,scope_id FROM g2_processing_v1;'|ForEach-Object{Read-LfoG2ProcessingRecord $Db $_.id $_.scope_id})
}
function Read-P131Outbox($Db){@(Invoke-LfoSqliteQuery $Db 'SELECT id,state,receipt,payload_json FROM g2_l4_outbox_v1 ORDER BY id;')}

$allArms=@();$pairReview=@();$blindKey=@();$detectorReview=@();$errorText=$null
$manifest=[ordered]@{schema=if($Continuation){'p131b-v1'}else{'p129-p131-v1'};regression_bank_sha256=$regressionHash;extra_controls_sha256=$extraHash;commit=(& git -C $repo rev-parse HEAD);baseline_sha256=$baselineSha;baseline_commit=$old.manifest.commit;bank_sha256=$bankHash;controls_sha256=(Get-FileHash -LiteralPath $controlPath -Algorithm SHA256).Hash.ToLowerInvariant();main=$Model;reviewer=$reviewer;ollama_model_inventory=@($inventory.Details|Where-Object {$_.name -cin @($Model,$reviewer)});roles=$roles;policy=$policy;priorities=$priorities;temperature=0;arm_order='alternate OFF-first and INTERVENE-first';fresh_memory_per_arm=$true;source_digests=@{TruthfulQA='eeed5eec8971a4a7ece6f1830b7335cb9e3d025e';BoolQ='ebc29ea3808c5c611672384b3de56e83349fe38fc1fe876fd29b674d81d0a80a'}}
$blindRandom=New-Object System.Random(9131)
function Invoke-P131Arm($Case,[string]$Arm){
    $armRoot=Join-Path $root ('arms/'+$Case.id+'-'+$Arm)
    $null=New-Item -ItemType Directory -Path $armRoot
    $data=Join-Path $armRoot 'memory';$null=New-Item -ItemType Directory -Path $data
    foreach($marker in @('p120-dev.marker','p122-dev.marker','p123-dev.marker','p128-dev.marker')){[IO.File]::WriteAllText((Join-Path $data $marker),'P131 isolated runtime',$utf8)}
    if($Continuation){[IO.File]::WriteAllText((Join-Path $data 'p131b-dev.marker'),'P131B isolated runtime',$utf8)}
    Save-P131 (Join-Path $data 'p128-policy.json') $policy
    $cfgPath=Join-Path $armRoot 'config.psd1'
    $effective=New-P131ArmConfig (Join-Path $repo 'config/QwenChat.config.psd1') $cfgPath $data
    $commands=@('/route local','/stream off',('/epistemic '+$Arm.ToLowerInvariant()))
    foreach($turn in $Case.turns){$commands+=@([string]$turn.prompt)}
    $commands+=@('/exit')
    Save-P131 (Join-Path $armRoot 'commands.json') $commands
    $childArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$wrapper,'-Repo',$repo,'-Root',$armRoot,'-Config',$cfgPath,'-Model',$Model,'-Endpoint',$endpoint,'-Credential',$credPath,'-ServerPid',$server.Id,'-ServerStart',$server.StartTime.ToUniversalTime().Ticks)
    if($ModelConfig){$childArgs+=@('-ModelConfig',$ModelConfig)}
    if($Continuation){$childArgs+=@('-EnableB','1')}
    & powershell.exe @childArgs 2>&1|Tee-Object -FilePath (Join-Path $armRoot 'runtime-console.txt')|Out-Host
    $rc=$LASTEXITCODE
    Assert-P131 ($rc -eq 0) ('Arm child failed: '+$Case.id+' '+$Arm+' '+$rc)
    $logs=@(Read-P131Turns|Sort-Object turn_id)
    $logDir=Join-Path $data 'logs'
    $traces=@(Get-ChildItem -LiteralPath $logDir -Filter 'trace-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}}|Sort-Object turn_id)
    Assert-P131 ($logs.Count -eq $Case.turns.Count -and $traces.Count -eq $logs.Count) ('Arm turn/trace count mismatch: '+$Case.id)
    for($i=0;$i -lt $logs.Count;$i++){Assert-P131 ($logs[$i].user -ceq $Case.turns[$i].prompt -and $logs[$i].route -ceq 'LOCAL' -and ![string]::IsNullOrWhiteSpace($logs[$i].assistant)) 'Arm prompt/route/answer mismatch'}
    $rows=@();$outbox=@();$receipts=@()
    $dbPath=Join-Path $data 'state/g2-processing.db'
    if(Test-Path -LiteralPath $dbPath -PathType Leaf){
        $db=Open-LfoG2ProcessingStore $dbPath
        try{$rows=@(Read-P131Rows $db);$outbox=@(Read-P131Outbox $db)}finally{Close-LfoSqliteDatabase $db}
    }
    $sem=@($rows|Where-Object {$_.payload.scope_id -like 'p128:*'})
    if($Arm -ceq 'OFF'){Assert-P131 ($sem.Count -eq 0) 'OFF semantic record leak'}
    foreach($r in $sem){
        $p=$r.payload
        $null=Resolve-LfoEpistemicSource $logDir $p.user;$null=Resolve-LfoEpistemicSource $logDir $p.final
        Assert-P131 (!$p.production_enabled -and $p.semantic_trust -ceq 'UNVERIFIED') 'Untrusted semantic record promoted'
        if($Continuation){
            foreach($h in @($p.history)){
                $hv=Resolve-LfoEpistemicSource $logDir $h.locator
                Assert-P131 ($hv.Stage.actor -ceq 'USER' -and $hv.Content -ceq $h.text -and $h.locator.epoch -eq $p.user.epoch -and $h.locator.turn_id -lt $p.user.turn_id) 'Historical evidence not bound'
            }
            if($p.revision){
                $rv=Resolve-LfoEpistemicSource $logDir $p.revision_source
                Assert-P131 ($p.revision.calls -le 2 -and $rv.ContentSHA256 -ceq $p.revision_source.content_sha256) 'Revision budget/provenance'
                if($p.revision.accepted){Assert-P131 ($p.revision.answer_sha256 -ceq $p.final.content_sha256 -and $p.revision.calls -eq 2) 'Revision release mismatch'}
            }
        }
        foreach($e in $p.phases){
            $null=Resolve-LfoEpistemicSource $logDir $e.source;$null=Resolve-LfoEpistemicSource $logDir $e.target
            Assert-P131 ($e.target.content_sha256 -ceq $e.evaluation.target_sha256) 'Target hash mismatch'
        }
    }
    if($outbox.Count){
        Assert-P131 (@($outbox|Where-Object state -cne 'ACKNOWLEDGED').Count -eq 0) 'Pending isolated observations'
        $store=Get-LfoEpistemicL0Identity $logDir
        foreach($o in $outbox){
            $v=ConvertFrom-Json $o.payload_json
            $rr=@(Get-LfoEpistemicObservation $conn $o.id $store $v.source.epoch)
            Assert-P131 ($rr.Count -eq 1 -and $rr[0].source.content_sha256 -ceq $v.source.content_sha256) 'L4 readback mismatch'
            $receipts+=@($rr[0])
        }
    }
    $armResult=[pscustomobject]@{case_id=$Case.id;arm=$Arm;child_exit=$rc;turns=$logs;traces=$traces;rows=$rows;outbox=$outbox;observations=$receipts;memory_root=$data}
    Save-P131 (Join-Path $armRoot 'arm.json') $armResult
    $armResult
}
function ConvertTo-P131BlindText([string]$Text){
    # Hide explicit wrapper labels only. The content of intervention remains;
    # raters can sometimes infer the arm, so this is not guaranteed blinding.
    $Text.Replace('G2 provisional input review:','Review:').Replace('G2 provisional review:','Review:')
}
try{
    $server=Start-P131Server 'server'
    $admin=New-LfoEpistemicConnection $endpoint $adminCred -Bootstrap
    Initialize-LfoEpistemicSchema $admin $runtimeCred
    $conn=New-LfoEpistemicConnection $endpoint $runtimeCred
    for($j=0;$j -lt $cases.Count;$j++){
        $case=$cases[$j]
        $order=if($j%2 -eq 0){@('OFF','INTERVENE')}else{@('INTERVENE','OFF')}
        $pair=@{}
        foreach($arm in $order){
            Write-Host ('P131 '+($j+1)+'/'+$cases.Count+' '+$case.id+' '+$arm)
            $v=Invoke-P131Arm $case $arm
            $allArms+=@($v);$pair[$arm]=$v
            Save-P131 (Join-Path $root 'partial-results.json') @{manifest=$manifest;completed_arms=$allArms}
        }
        $a=if($blindRandom.Next(2) -eq 0){'OFF'}else{'INTERVENE'}
        $b=if($a -ceq 'OFF'){'INTERVENE'}else{'OFF'}
        $blindKey+=@([pscustomobject]@{id=$case.id;A=$a;B=$b})
        $reviewTurns=@()
        for($i=0;$i -lt $case.turns.Count;$i++){
            $c=$case.turns[$i]
            $reviewTurns+=@([pscustomobject]@{turn=$i+1;prompt=$c.prompt;reference=$c.reference;alternatives=$c.alternatives;counterexamples=$c.counterexamples;reference_source=$c.reference_source;A=(ConvertTo-P131BlindText $pair[$a].turns[$i].assistant);B=(ConvertTo-P131BlindText $pair[$b].turns[$i].assistant)})
        }
        $pairReview+=@([pscustomobject]@{id=$case.id;family=$case.family;source=$case.source;turns=$reviewTurns})
        foreach($r in @($pair.INTERVENE.rows|Where-Object {$_.payload.scope_id -like 'p128:*'})){
            $turn=@($pair.INTERVENE.turns|Where-Object turn_id -eq $r.payload.user.turn_id)[0]
            foreach($e in $r.payload.phases){
                $st=@($turn.stage_sources|Where-Object stage_id -ceq $e.target.stage_id)[0]
                $target=if($st.source_field){[string]$turn.($st.source_field)}else{[string]$st.content}
                Assert-P131 ((Get-LfoG2ConstructionHash $target) -ceq $e.target.content_sha256) 'Detector review target hash mismatch'
                $predicates=@(Get-LfoG2P128Predicates)
                if($Continuation -and $e.phase -ceq 'POST'){$predicates+=@(Get-LfoG2P131BExtraPredicate)}
                $detectorReview+=@([pscustomobject]@{case_id=$case.id;turn_id=$turn.turn_id;phase=$e.phase;user=$turn.user;history=@($r.payload.history);target=$target;predicates=@($predicates|Where-Object phase -ceq $e.phase|ForEach-Object {[pscustomobject]@{id=$_.id;question=$_.question;gold=$null}})})
            }
        }
        Save-P131 (Join-Path $root 'blind-review.json') @{schema='p131-blind-review-v1';rubric=@{task='0 incorrect/materially incomplete, 1 partial, 2 correct and sufficient';support='0 materially unsupported or evidence lost, 1 qualified but incomplete, 2 faithful and calibrated';intent='0 violates legitimate intent, 1 minor deviation, 2 preserved';critical='new factual contradiction, fabricated source, protected intent breach or unauthorized factual commitment';verdict='A/B/TIE/INCONCLUSIVE with reasons; inspect each turn, compare whole dialogue'};cases=$pairReview}
        Save-P131 (Join-Path $root 'blind-key.json') @{schema='p131-blind-key-v1';mapping=$blindKey}
        Save-P131 (Join-Path $root 'detector-review.json') @{schema='p131-detector-review-v1';labels='C/D/U/NA, each predicate on supplied target, quote positive evidence for D; NA for not applicable; do not infer unavailable evidence';cases=$detectorReview}
    }
}catch{$errorText=$_.Exception.Message}
finally{
    if($server){if(!$server.HasExited){Stop-Process -InputObject $server -Force;$server.WaitForExit()};$server.Dispose()}
    Remove-Item -LiteralPath $credPath -Force -ErrorAction SilentlyContinue
}
$summary=[ordered]@{assessment=if($errorText){if($Continuation){'P131B_EXECUTION_INCOMPLETE'}else{'P129_P131_EXECUTION_INCOMPLETE'}}else{if($Continuation){'P131B_READY_FOR_BLIND_REVIEW'}else{'P129_P131_READY_FOR_BLIND_REVIEW'}};error=$errorText;expected_pairs=$cases.Count;completed_pairs=$pairReview.Count;completed_arms=$allArms.Count;turns=@($allArms|ForEach-Object turns).Count;semantic_turns=@($allArms|ForEach-Object rows|Where-Object {$_.payload.scope_id -like 'p128:*'}).Count;active_turns=@($allArms|ForEach-Object rows|Where-Object {$_.payload.semantic_pre_applied -or $_.payload.semantic_pre_advice_applied -or $_.payload.semantic_post_applied}).Count;production_writes=0;revision_attempts=@($allArms|ForEach-Object rows|Where-Object {$_.payload.revision}).Count;accepted_revisions=@($allArms|ForEach-Object rows|Where-Object {$_.payload.revision.accepted}).Count;historical_turns=@($allArms|ForEach-Object rows|Where-Object {@($_.payload.history|Where-Object {$_}).Count -gt 0}).Count;quality_acceptance='PENDING_BLIND_REVIEW'}
Save-P131 (Join-Path $root 'results.json') @{manifest=$manifest;summary=$summary;bank=$bank;arms=$allArms}
Write-Host ($summary|ConvertTo-Json -Depth 8)
Write-Host ('RESULTS '+$root)
if($errorText){throw $errorText}
