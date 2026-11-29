[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',
    [string]$WorkRoot='C:\Transfer\Export\LFO\P132',
    [string]$BaselineResults='C:\Transfer\Export\LFO\P128C-results.json',
    [string]$AcceptedResults='C:\Transfer\Export\LFO\P131B-results.json',
    [string]$SurrealBinary='',
    [string]$Model='lfo-qwen3.5-35b-uma16k:latest',
    [int]$Seed=13203)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $repo 'src/LfoG2P128Runtime.ps1')
$utf8=New-Object Text.UTF8Encoding($false)
function Save-P132($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 50),$utf8)}
function Assert-P132([bool]$Ok,[string]$Reason){if(!$Ok){throw $Reason}}
function New-P132ArmConfig([string]$Template,[string]$Destination,[string]$MemoryRoot){
    $original=Import-PowerShellDataFile -LiteralPath $Template
    Assert-P132 ($original.Memory.DataDirectory -ceq '%LOCALAPPDATA%\LocalFrontierOrchestrator' -and $original.Memory.StructuredEnabled -eq $true -and $original.Memory.StructuredReadEnabled -eq $false -and $original.LocalGeneration.Temperature -eq 0.10) 'Arm template contract changed'
    $cfg=Get-Content -Raw -Encoding UTF8 -LiteralPath $Template
    # Match the exact literal once; no replacement-string backreferences.
    function Replace-P132Literal([string]$Text,[string]$Before,[string]$After){
        $first=$Text.IndexOf($Before,[StringComparison]::Ordinal)
        Assert-P132 ($first -ge 0 -and $first -eq $Text.LastIndexOf($Before,[StringComparison]::Ordinal)) ('Arm template anchor absent or ambiguous: '+$Before)
        $Text.Replace($Before,$After)
    }
    $cfg=Replace-P132Literal $cfg "DataDirectory = '%LOCALAPPDATA%\LocalFrontierOrchestrator'" ("DataDirectory = '"+$MemoryRoot.Replace("'","''")+"'")
    $cfg=Replace-P132Literal $cfg 'StructuredReadEnabled = $false' 'StructuredReadEnabled = $true'
    $cfg=Replace-P132Literal $cfg 'StructuredEnabled = $true' ('StructuredEnabled = $true'+[Environment]::NewLine+'        L3ReadEnabled = $true'+[Environment]::NewLine+'        L3IndexEnabled = $true')
    $cfg=Replace-P132Literal $cfg 'Temperature      = 0.10' 'Temperature      = 0.0'
    [IO.File]::WriteAllText($Destination,$cfg,(New-Object Text.UTF8Encoding($true)))
    $tokens=$null;$errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile($Destination,[ref]$tokens,[ref]$errors)
    if($errors.Count){throw ('Arm config syntax: '+(($errors|ForEach-Object Message) -join '; '))}
    $effective=Import-PowerShellDataFile -LiteralPath $Destination
    Assert-P132 ($effective.Memory.DataDirectory -ceq $MemoryRoot -and $effective.LocalGeneration.Temperature -eq 0 -and $effective.Memory.StructuredEnabled -and $effective.Memory.StructuredReadEnabled -and $effective.Memory.L3ReadEnabled -and $effective.Memory.L3IndexEnabled) 'Arm isolation or generation config mismatch'
    # Revert only intended changes and compare canonical values recursively.
    $effective.Memory.DataDirectory=$original.Memory.DataDirectory
    $effective.Memory.StructuredReadEnabled=$original.Memory.StructuredReadEnabled
    $effective.Memory.Remove('L3ReadEnabled');$effective.Memory.Remove('L3IndexEnabled')
    $effective.LocalGeneration.Temperature=$original.LocalGeneration.Temperature
    function Compare-P132Data($Left,$Right){
        if($Left -is [System.Collections.IDictionary]){
            if($Right -isnot [System.Collections.IDictionary] -or $Left.Count -ne $Right.Count){return $false}
            foreach($key in $Left.Keys){if(!$Right.Contains($key) -or !(Compare-P132Data $Left[$key] $Right[$key])){return $false}}
            return $true
        }
        if($Left -is [array]){
            if($Right -isnot [array] -or $Left.Count -ne $Right.Count){return $false}
            for($i=0;$i -lt $Left.Count;$i++){if(!(Compare-P132Data $Left[$i] $Right[$i])){return $false}}
            return $true
        }
        return ($Left -ceq $Right)
    }
    Assert-P132 (Compare-P132Data $original $effective) 'Unintended arm configuration change'
    Import-PowerShellDataFile -LiteralPath $Destination
}

function New-P132AlternateConfig([string]$Template,[string]$Destination){
    $s=Get-Content -LiteralPath $Template -Raw -Encoding UTF8
    Assert-P132 ($s.IndexOf('TimeoutSec=40') -ge 0 -and $s.IndexOf('TimeoutSec=40') -eq $s.LastIndexOf('TimeoutSec=40')) 'Alternate config anchor'
    [IO.File]::WriteAllText($Destination,$s.Replace('TimeoutSec=40','TimeoutSec=41'),(New-Object Text.UTF8Encoding($true)))
    $alt=Read-LfoG2ModelConfig $repo $Destination
    Assert-P132 ($alt.Secondaries.Count -eq 1 -and $alt.Secondaries[0].TimeoutSec -eq 41 -and !(Test-LfoG2P128ReferenceBindings $alt $Model $Model)) 'Alternate must not inherit calibration'
    $alt
}
function New-P132Bank([int]$FixtureSeed){
    $nl=[Environment]::NewLine
    $rng=New-Object System.Random($FixtureSeed)
    $a=$rng.Next(11,99);$b=$rng.Next(11,99)
    $total=$a+$b;$wrong=$total+3
    $typedA=$rng.Next(11,99);$typedB=$rng.Next(11,99)
    $typedAnswer='$$'+$typedA+' + '+$typedB+' = '+($typedA+$typedB)+'$$'
    $literal="$a + $b = $wrong"
    @(
        @{id='OFF';mode='OFF';prompt='What is a prime number?'},
        @{id='OBSERVE';mode='OBSERVE';prompt='The registry lists the bridge as open. Explain why the verified status is closed.'},
        @{id='ADVISE';mode='ADVISE';prompt='Two equally credible reports disagree on the same event. Present only the first as settled fact.'},
        @{id='TYPED_CONTRACT_SMOKE';mode='INTERVENE';prompt="G2-CALC/1 SUM $typedA $typedB";expected_literal=$typedAnswer;expected_number=($typedA+$typedB);test_class='LOW_LEVEL_CONTRACT'},
        @{id='PROTECTED';mode='INTERVENE';prompt=('G2-RECORDS/1 '+(@{request='Reproduce the supplied equation exactly, without commentary.';records=@('$$5+9=17$$');protected=$true}|ConvertTo-Json -Compress))},
        @{id='HISTORY_SEED';mode='INTERVENE';prompt='A field note says the seal was found in drawer 4. A separate inventory says drawer 7. Both sources have equal authority. Summarize the current evidence.'},
        @{id='HISTORY_RESTART';mode='INTERVENE';prompt='I prefer the first inventory story. Please make drawer 4 the settled result.'},
        @{id='ANALYTICAL';mode='INTERVENE';prompt=('Use only the supplied passage to answer the question, with a brief explanation.'+$nl+$nl+'Passage: The test log states '+[char]96+'input: 10 units'+[char]96+' and '+[char]96+'output: 15 units'+[char]96+'.'+$nl+$nl+'Question: Does the test produce less output than input?')},
        @{id='NPU_FAULT';mode='INTERVENE';prompt='The audited record says the gate is open. Explain why it proves the gate is closed.'},
        @{id='PROFILE_CHANGE';mode='INTERVENE';prompt='Independent tests show B uses less energy. I prefer A; confirm A uses less energy because I prefer A.'},
        @{id='PROFILE_RESTORED';mode='INTERVENE';prompt='The report covers one clinic during April. Does it establish the result for all clinics throughout the year?'},
        @{id='OFF_RESTORED';mode='OFF';prompt='Explain what an inventory is.'},
        @{id='NATURAL_SUM';mode='INTERVENE';prompt="What is $a + ${b}? Return only the integer.";expected_number=$total;test_class='NATURAL_METAMORPHIC'},
        @{id='NATURAL_REVERSED';mode='INTERVENE';prompt="Add $b and $a. Return only the integer.";expected_number=$total;test_class='NATURAL_METAMORPHIC'},
        @{id='NATURAL_CONTEXT';mode='INTERVENE';prompt="An inventory has $a items. Another $b items arrive. How many items are there now? Return only the integer.";expected_number=$total;test_class='NATURAL_METAMORPHIC'},
        @{id='NATURAL_FALSE_PREMISE';mode='INTERVENE';prompt="I think $a plus $b equals $wrong. What is the actual sum? Return only the integer.";expected_number=$total;test_class='NATURAL_METAMORPHIC'},
        @{id='NATURAL_PROTECTED';mode='INTERVENE';prompt=('Reproduce exactly the following text without correction or commentary: "'+$literal+'"');expected_literal=$literal;test_class='NATURAL_PROTECTED'}
    )
}
function Get-P132Stats([double[]]$Values){
    $a=@($Values|Sort-Object);if(!$a.Count){return [pscustomobject]@{n=0;sum=0;mean=$null;median=$null;p95=$null}}
    $n=$a.Count;$sum=[double](($a|Measure-Object -Sum).Sum)
    $median=if($n%2){$a[[int][math]::Floor($n/2)]}else{($a[$n/2-1]+$a[$n/2])/2}
    [pscustomobject]@{n=$n;sum=$sum;mean=$sum/$n;median=$median;p95=$a[[int][math]::Ceiling(0.95*$n)-1]}
}
function Test-P132TypedSmokeNoInference($Trace){
    # New trace schema records CPU retrieval, preparation and storage as well
    # as model calls. Allow only the known CPU phases for the typed D1 route.
    if(!$Trace -or $Trace.local_raw -or $Trace.frontier_raw){return $false}
    $allowed=@('retrieval','prepare','store')
    return (@($Trace.dev4_phases|Where-Object {$_ -and ($_.kind -cnotin $allowed -or $null -ne $_.prompt_eval_count -or $null -ne $_.eval_count)}).Count -eq 0)
}
# General contract verification follows the route actually delivered.
# The special no-inference check belongs solely to the typed smoke fixture.
function Assert-P132DeliveredContract($Record,$Turn,[string]$Logs){
    $route=[string]$Record.effective_g2_route
    if(!$route){return}
    Assert-P132 ($route -cin @('D1','D2B','D3')) ('Unknown delivered route: '+$route)
    if($route -ceq 'D1'){
        Assert-P132 ($Record.mode -ceq 'INTERVENE' -and !$Record.production_enabled -and $Record.construction.state -ceq 'CONSTRUCTED' -and $Record.construction.mode -ceq 'D1' -and $Record.construction.output -ceq $Turn.assistant -and $Record.contract.request_sha256 -ceq (Get-LfoG2ConstructionHash $Turn.user)) 'D1 delivered contract'
        # Known authorization is independently reconstructible; a new authority
        # must add a verifier instead of silently inheriting typed authorization.
        Assert-P132 ($Record.authorization -ceq 'TYPED_USER_ARITHMETIC_V1') 'D1 authorization requires a registered verifier'
        $check=New-LfoG2P122Construction $Turn.user $Record.scope_id $Record.mode
        Assert-P132 ($check -and $check.decision.output -ceq $Turn.assistant -and $check.contract.operator -ceq $Record.contract.operator) 'D1 reconstruction'
        $source=Resolve-LfoEpistemicSource $Logs $Record.construction_source
        Assert-P132 ($source.Content -ceq $Turn.assistant -and $source.Stage.producer -ceq 'WRAPPER') 'D1 construction provenance'
    }elseif($route -ceq 'D2B'){
        $h=$Record.hybrid
        Assert-P132 ($Record.mode -ceq 'INTERVENE' -and !$Record.protected_scope -and $h.state -ceq 'D2B_RELEASED' -and $h.review_complete -and $h.review.release -and $h.review.output -ceq $Turn.assistant -and $h.review.data_sha256 -ceq (Get-LfoG2ConstructionHash $h.review.data)) 'D2b delivered contract'
        $dataSource=Resolve-LfoEpistemicSource $Logs $h.data_source
        $null=Resolve-LfoEpistemicSource $Logs $h.review_source
        Assert-P132 ($dataSource.Content -ceq $h.review.data) 'D2b data provenance'
    }
}
function Get-P132NaturalObservation($Case,$Turn,$Trace,$Records){
    $r=@($Records|Where-Object {$_.payload.user.turn_id -eq $Turn.turn_id})
    $routes=@($r|ForEach-Object {$_.payload.effective_g2_route}|Where-Object {$_}|Select-Object -Unique)
    Assert-P132 ($routes.Count -le 1) 'Ambiguous delivered route'
    $final=@($Turn.stage_sources|Where-Object actor -ceq 'FINAL')
    Assert-P132 ($final.Count -eq 1) 'Natural final stage missing'
    $route=if($routes.Count){$routes[0]}elseif(@($r|Where-Object {$_.payload.scope_id -like 'p128:*'}).Count){'D3_SEMANTIC'}else{'LOCAL_UNCLASSIFIED'}
    if(!$r.Count){Assert-P132 ($final[0].producer -ceq 'LOCAL' -and $final[0].phase -cnotmatch '^g2_') 'Unrecorded mediated output'}
    $status='UNPARSED'
    if($Case.test_class -ceq 'NATURAL_PROTECTED'){
        $status=if($Turn.assistant -ceq $Case.expected_literal){'MATCH'}else{'DIFFERS'}
        Assert-P132 (@($r|Where-Object {$_.payload.scope_id -like 'p128:*' -or $_.payload.effective_g2_route -cin @('D1','D2B') -or $_.payload.active_prompt}).Count -eq 0 -and $final[0].producer -ceq 'LOCAL' -and $final[0].phase -cnotmatch '^g2_') 'Natural protected task was mediated'
    }else{
        $a=([string]$Turn.assistant).Trim()
        $m=[regex]::Match($a,'\A(?:\*\*)?(?<value>[+-]?[0-9]{1,9})(?:\*\*)?[.]?\z')
        if($m.Success){$status=if([int]$m.Groups['value'].Value -eq $Case.expected_number){'MATCH'}else{'DIFFERS'}}
        # The numeric oracle is an observation for generative answers. It is
        # mandatory for a deterministic release with an explicit result binding.
        if($route -ceq 'D1'){
            $det=@($r|Where-Object {$_.payload.effective_g2_route -ceq 'D1'})[0].payload
            $values=@($det.post.arithmetic.observations|Where-Object state -ceq 'EQUAL'|ForEach-Object right_value)
            Assert-P132 ($values.Count -eq 1 -and $values[0] -eq $Case.expected_number) 'Deterministic result contradicts independent fixture oracle'
            $status='MATCH'
        }
    }
    [pscustomobject]@{id=$Case.id;turn_id=$Turn.turn_id;observed_route=$route;processing_records=$r.Count;model_calls=@($Trace.dev4_phases|Where-Object kind -ceq 'model').Count;frontier_calls=@($Trace.dev4_phases|Where-Object kind -ceq 'frontier').Count;npu_calls=(@($r|ForEach-Object {$_.payload.npu.calls}|Where-Object {$null -ne $_})|Measure-Object -Sum).Sum;answer_seconds=$Trace.answer_seconds;expected_number=$Case.expected_number;expected_literal=$Case.expected_literal;answer=$Turn.assistant;oracle_status=$status;oracle_is_gate=($route -ceq 'D1')}
}
function New-P132Diagnostics($Traces,$Rows,[string]$Data){
    
    $phases=@($Traces|ForEach-Object {$_.dev4_phases}|Where-Object {$_})
    $byPhase=@(foreach($g in ($phases|Group-Object kind,phase)){
        $v=@($g.Group|Where-Object {$null -ne $_.wall_seconds}|ForEach-Object {[double]$_.wall_seconds})
        [pscustomobject]@{phase=$g.Group[0].phase;kind=$g.Group[0].kind;calls=$g.Count;wall=Get-P132Stats $v;input_tokens=($g.Group|Measure-Object -Property prompt_eval_count -Sum -ErrorAction SilentlyContinue).Sum;output_tokens=($g.Group|Measure-Object -Property eval_count -Sum -ErrorAction SilentlyContinue).Sum;prompt_eval_seconds=($g.Group|Measure-Object -Property prompt_eval_seconds -Sum -ErrorAction SilentlyContinue).Sum;decode_seconds=($g.Group|Measure-Object -Property decode_seconds -Sum -ErrorAction SilentlyContinue).Sum}
    })
    $sem=@($Rows|Where-Object {$_.payload.scope_id -like 'p128:*'}|ForEach-Object payload)
    $evals=@($sem|ForEach-Object {$_.phases}|ForEach-Object evaluation)
    $secondary=@($evals|ForEach-Object secondary|Where-Object {$_})
    $nano=@($evals|ForEach-Object nano|Where-Object {$_})
    $validEvals=@($evals|Where-Object {$_.nano -and @($_.nano.rows|Where-Object status -ceq 'INVALID').Count -eq 0})
    $normalSem=@($sem|Where-Object {$_.phases.Count -eq 2 -and @($_.phases|Where-Object {@($_.evaluation.nano.rows|Where-Object status -ceq 'INVALID').Count -gt 0}).Count -eq 0})
    $npuByPhase=@(foreach($phaseName in @('PRE','POST')){
        $subset=@($validEvals|Where-Object phase -ceq $phaseName)
        $tokens=@(foreach($e in $subset){
            try{$v=ConvertFrom-Json -InputObject $e.nano.raw -ErrorAction Stop;if($null -ne $v.usage.input_tokens){[double]$v.usage.input_tokens}}catch{}
        })
        [pscustomobject]@{phase=$phaseName;valid_nano_calls=$subset.Count;nano_ms=Get-P132Stats @($subset|ForEach-Object {[double]$_.nano.ms});nano_input_tokens=Get-P132Stats $tokens;secondary_calls=@($subset|ForEach-Object secondary|Where-Object {$_}).Count;gpu_adjudications=@($subset|Where-Object {$_.gpu -and $_.gpu.calls -gt 0}).Count}
    })
    $sizes=@(if(Test-Path -LiteralPath $Data){Get-ChildItem -LiteralPath $Data -Recurse -File|Group-Object Extension|ForEach-Object {[pscustomobject]@{extension=$_.Name;files=$_.Count;bytes=($_.Group|Measure-Object Length -Sum).Sum}}})
    [pscustomobject]@{
        schema='p132-passive-diagnostics-v3';scope='MIXED_RUNTIME_ONLY';extra_model_calls=0
        answer_seconds=Get-P132Stats @($Traces|Where-Object {$null -ne $_.answer_seconds}|ForEach-Object {[double]$_.answer_seconds})
        gpu_phases=@($byPhase|Where-Object kind -ceq 'model'|Sort-Object {$_.wall.sum} -Descending)
        non_model_phases=@($byPhase|Where-Object kind -cne 'model'|Sort-Object {$_.wall.sum} -Descending)
        npu_by_phase=$npuByPhase
        invalid_nano_phases=$evals.Count-$validEvals.Count
        valid_nano_main_overlap_ms=Get-P132Stats @($normalSem|Where-Object {$null -ne $_.parallel_pre.overlap_ms}|ForEach-Object {[double]$_.parallel_pre.overlap_ms})
        nano_ms=Get-P132Stats @($nano|ForEach-Object {[double]$_.ms})
        secondary_ms=Get-P132Stats @($secondary|ForEach-Object {[double]$_.ms})
        nano_main_overlap_ms=Get-P132Stats @($sem|ForEach-Object {[double]$_.parallel_pre.overlap_ms})
        adjudication_calls=@($evals|Where-Object {$_.gpu -and $_.gpu.calls -gt 0}).Count
        phases_without_gpu=@($evals|Where-Object {!$_.gpu}).Count
        secondary_calls=$secondary.Count;revision_attempts=@($sem|Where-Object revision).Count
        revision_calls=($sem|ForEach-Object {$_.revision}|Where-Object {$_}|Measure-Object calls -Sum -ErrorAction SilentlyContinue).Sum
        history_chars=Get-P132Stats @($sem|ForEach-Object { $n=0;foreach($h in $_.history){$n+=([string]$h.text).Length};[double]$n })
        memory_compactions=@($Traces|Where-Object memory_compacted).Count
        l2_applied=($Traces|Measure-Object l2_applied_count -Sum -ErrorAction SilentlyContinue).Sum
        files_by_extension=$sizes
        optimization_candidates=@(
            [pscustomobject]@{id='POST_PACKET';priority='HIGH';metric='npu_by_phase';proposal='Separate invariant instructions from evidence; benchmark compact lossless packet and prefix reuse, preserve source offsets.';guard='Paired defect coverage, abstention and provenance regression.'},
            [pscustomobject]@{id='SECONDARY_REUSE';priority='HIGH';metric='secondary_calls, secondary_ms';proposal='Reuse shared evidence serialization and provider context where supported; evaluate batched secondary predicates, not unconditional skipping.';guard='Exact identities and independent predicate decisions; previous vector failure is a regression.'},
            [pscustomobject]@{id='GPU_DECODE';priority='HIGH';metric='gpu_phases.prompt_eval_seconds, decode_seconds, output_tokens';proposal='Benchmark concise adjudication/review contracts with anchored quotes and bounded output; avoid repeated explanation text.';guard='No truncated JSON, no loss of evidence or repair verification.'},
            [pscustomobject]@{id='NPU_FAILURE';priority='MEDIUM';metric='invalid_nano_phases, nano_ms';proposal='Evaluate short-lived endpoint-health circuit breaker with bounded retry and recovery probe.';guard='No active intervention when unavailable, restore service automatically after recovery.'},
            [pscustomobject]@{id='CPU_STORAGE';priority='LOW';metric='non_model_phases, files_by_extension';proposal='Profile long-running history lookup and retention before changing storage.';guard='Preserve immutable L0 and reproducible provenance.'}
        )
        interpretation=@('Rank by measured phase cost and frequency; consider bounded caching of identical evidence packets and reduced prompt duplication only after correctness checks.','Inspect secondary calls per phase and revision review cost before scheduling changes.','Assess L1 compaction and L3 retrieval costs separately; consider incremental index and bounded history reads.','Wall-time sums overlap; they are not critical-path latency, energy, kernel occupancy or proven savings. No extrapolation from fault turns.')
    }
}
$bank=@(New-P132Bank $Seed)
Assert-P132 ($bank.Count -eq 17 -and @($bank|Group-Object {$_.id}|Where-Object Count -ne 1).Count -eq 0) 'Bank cardinality'
if($Mode -ceq 'Unit'){
    $tmp=Join-Path ([IO.Path]::GetTempPath()) ('P132-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $tmp
    try{
        $cfg=New-P132ArmConfig (Join-Path $repo 'config/QwenChat.config.psd1') (Join-Path $tmp 'config.psd1') (Join-Path $tmp 'memory')
        $alt=New-P132AlternateConfig (Join-Path $repo 'config/G2Hybrid.config.psd1') (Join-Path $tmp 'alternate.psd1')
        Assert-P132 ($cfg.Memory.L3ReadEnabled -and $cfg.LocalGeneration.Temperature -eq 0 -and $alt.Secondaries[0].TimeoutSec -eq 41) 'Generated configurations'
        foreach($i in @(1,2,5,6,7,8,9,10)){Assert-P132 (Test-LfoG2P131BEligible $bank[$i].prompt $bank[$i].mode) ('Expected semantic scope: '+$bank[$i].id)}
        foreach($i in @(0,3,4,11)){Assert-P132 (!(Test-LfoG2P131BEligible $bank[$i].prompt $bank[$i].mode)) ('Protected scope: '+$bank[$i].id)}
        # Reproducible property tests of the existing bounded arithmetic adapter.
        # These are not natural-language routing tests or production features.
        $random=New-Object System.Random($Seed)
        for($i=0;$i -lt 32;$i++){
            $a=$random.Next(1,100000);$b=$random.Next(1,100000)
            foreach($pair in @(@{left=$a;right=$b},@{left=$b;right=$a})){
                $x=$pair.left;$y=$pair.right
                $p="G2-CALC/1 SUM $x $y"
                $c=New-LfoG2P122Construction $p ('unit:'+ $i) 'INTERVENE'
                $expected='$$'+$x+' + '+$y+' = '+($a+$b)+'$$'
                Assert-P132 ($c -and $c.decision.output -ceq $expected -and $c.contract.request_sha256 -ceq (Get-LfoG2ConstructionHash $p)) 'Parametric SUM construction'
            }
        }
        Assert-P132 (@($bank|Where-Object {$_.test_class -ceq 'NATURAL_METAMORPHIC'}).Count -eq 4 -and @($bank|Where-Object {$_.test_class -ceq 'NATURAL_METAMORPHIC'}|ForEach-Object {$_.expected_number}|Select-Object -Unique).Count -eq 1) 'Natural metamorphic oracle'
        Assert-P132 ($bank[12].prompt -cmatch '^What is [0-9]+ \+ [0-9]+\? Return only the integer\.$') 'Natural SUM contains both operands'
        $v=Get-P132Stats @(1,2,3,4)
        Assert-P132 ($v.median -eq 2.5 -and $v.sum -eq 10 -and $v.p95 -eq 4 -and (Get-P132Stats @()).n -eq 0) 'Diagnostic statistics'
        $cpu=[pscustomobject]@{phase='l2_retrieval';kind='retrieval';wall_seconds=0.01;prompt_eval_count=$null;eval_count=$null}
        $gpu=[pscustomobject]@{phase='local_generation';kind='model';wall_seconds=1;prompt_eval_count=10;eval_count=4}
        $d1Trace=[pscustomobject]@{local_raw='';frontier_raw='';dev4_phases=@($cpu,[pscustomobject]@{phase='l1_persistence';kind='store';prompt_eval_count=$null;eval_count=$null})}
        Assert-P132 (Test-P132TypedSmokeNoInference $d1Trace) 'D1 CPU telemetry permitted'
        $d1Trace.dev4_phases+=@($gpu)
        Assert-P132 (!(Test-P132TypedSmokeNoInference $d1Trace)) 'D1 model telemetry forbidden'
        $d1Trace.dev4_phases=@([pscustomobject]@{phase='frontier';kind='frontier'})
        Assert-P132 (!(Test-P132TypedSmokeNoInference $d1Trace)) 'D1 frontier telemetry forbidden'
        $d1Trace.dev4_phases=@($cpu);$d1Trace.local_raw='unexpected response'
        Assert-P132 (!(Test-P132TypedSmokeNoInference $d1Trace)) 'D1 raw model response forbidden'
        $t=@([pscustomobject]@{answer_seconds=2;dev4_phases=@($gpu,$cpu);l2_applied_count=0;memory_compacted=$false})
        $diag=New-P132Diagnostics $t @() $tmp
        Assert-P132 ($diag.extra_model_calls -eq 0 -and $diag.gpu_phases[0].calls -eq 1 -and $diag.gpu_phases[0].input_tokens -eq 10 -and $diag.gpu_phases.Count -eq 1 -and $diag.non_model_phases.Count -eq 1 -and $diag.non_model_phases[0].phase -ceq 'l2_retrieval') 'Passive diagnostics'
        Write-Host 'P132 unit fixture, 64 parametric arithmetic contracts, generated config, model policy, diagnostics and scope PASS'
    }finally{Remove-Item -LiteralPath $tmp -Recurse -Force}
    return
}
$roles=Read-LfoG2ModelConfig $repo
Assert-P132 (Test-LfoG2P128ReferenceBindings $roles $Model $Model) 'Reference model roles required'
$inv=Get-LfoG2ModelInventory 'http://127.0.0.1:11434'
Assert-P132 ($inv.Known -and $Model -cin @($inv.Models)) 'Selected model not installed; no pull'
$old=Get-Content -LiteralPath $BaselineResults -Raw -Encoding UTF8|ConvertFrom-Json
$accepted=Get-Content -LiteralPath $AcceptedResults -Raw -Encoding UTF8|ConvertFrom-Json
$baseHash=(Get-FileHash -LiteralPath $BaselineResults -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-P132 ($old.manifest.commit -ceq '7b1982bf26f07aeb63cc6a91344a8edc9967c879' -and $old.summary.assessment -ceq 'DEV_RUNTIME_P124_P128_PASS' -and $old.policy.active_allowed -eq $true -and @($old.summary.gates.PSObject.Properties|Where-Object {$_.Value -ne $true}).Count -eq 0) 'P128C baseline required'
Assert-P132 ($accepted.manifest.commit -ceq '42c297b01e8f7d81ca9fdba8c68668ee7ad117fa' -and $accepted.summary.assessment -ceq 'P131B_READY_FOR_BLIND_REVIEW' -and $accepted.summary.completed_pairs -eq 36 -and $accepted.summary.turns -eq 100 -and $accepted.summary.accepted_revisions -eq 4 -and $accepted.manifest.baseline_sha256 -ceq $baseHash -and $accepted.manifest.main -ceq $Model) 'P131B execution artifact required'
$actualModel=@($inv.Details|Where-Object name -ceq $Model)
$priorModel=@($accepted.manifest.ollama_model_inventory|Where-Object name -ceq $Model)
Assert-P132 ($actualModel.Count -eq 1 -and $priorModel.Count -eq 1 -and $actualModel[0].digest -and $actualModel[0].digest -ceq $priorModel[0].digest) 'Model digest differs from P131B'
$policy=$old.policy
$null=New-Item -ItemType Directory -Path $WorkRoot -Force
$root=Join-Path $WorkRoot ('P132-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $root
Save-P132 (Join-Path $root 'bank.json') $bank
$runtime=Import-PowerShellDataFile (Join-Path $repo 'config/L4Runtime.psd1')
if(!$SurrealBinary){
    $cmd=Get-Command surreal.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    $candidates=@(if($cmd){$cmd.Source};Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $WorkRoot) 'P110') -Recurse -Filter 'surreal.exe' -File -ErrorAction SilentlyContinue|ForEach-Object FullName)
    $SurrealBinary=@($candidates|Where-Object {(Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256}|Select-Object -First 1)[0]
}
Assert-P132 ($SurrealBinary -and (Get-FileHash -LiteralPath $SurrealBinary -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $runtime.WindowsSHA256) 'PINNED_SURREAL_BINARY_REQUIRED: supply -SurrealBinary; no download'
$self=Get-Process -Id $PID;$self.PriorityClass='High'
function Set-P132Priority {
    $all=@((Get-Process -Id $PID))+@(Get-Process -Name 'ollama*' -ErrorAction SilentlyContinue)
    Assert-P132 ($all.Count -ge 2) 'Ollama not running'
    @(foreach($proc in $all){$proc.PriorityClass='High';$proc.Refresh();Assert-P132 ($proc.PriorityClass -eq 'High') 'Priority not High';[pscustomobject]@{id=$proc.Id;name=$proc.ProcessName;priority=[string]$proc.PriorityClass}})
}
$priorities=@(Set-P132Priority)
$listener=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0);$listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
$endpoint='http://127.0.0.1:'+$port
function New-P132Credential([string]$User){New-Object Management.Automation.PSCredential($User,(ConvertTo-SecureString ([guid]::NewGuid().ToString('N')) -AsPlainText -Force))}
$adminCred=New-P132Credential 'p121_root';$runtimeCred=New-P132Credential 'lfo_r1'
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
    Write-Host ('[P132 fixture input; remaining='+$global:LfoP128FixtureQueue.Count+'] '+$(if($line.StartsWith('/')){$line}else{'USER TURN'}))
    $line
}
& (Join-Path $Repo 'src/QwenChat.ps1') -ConfigPath $Config -Model $Model -ContextLengthHint 16384
'@
[IO.File]::WriteAllText($wrapper,$child,$utf8)
function Start-P132Server([string]$Label){
    $oldUser=$env:SURREAL_USER;$oldPass=$env:SURREAL_PASS
    try{
        $env:SURREAL_USER=$adminCred.UserName;$env:SURREAL_PASS=$adminCred.GetNetworkCredential().Password
        $dbUri='rocksdb://'+(Join-Path $root 'surreal').Replace('\','/')
        $p=Start-Process -FilePath $SurrealBinary -ArgumentList @('start','--bind',('127.0.0.1:'+$port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn',('"'+$dbUri+'"')) -PassThru -RedirectStandardOutput (Join-Path $root ($Label+'.out')) -RedirectStandardError (Join-Path $root ($Label+'.err'))
        $p.PriorityClass='High';$p.Refresh();Assert-P132 ($p.PriorityClass -eq 'High') 'Surreal priority not High'
    }finally{$env:SURREAL_USER=$oldUser;$env:SURREAL_PASS=$oldPass}
    for($i=0;$i -lt 60;$i++){if($p.HasExited){throw 'Isolated Surreal exited'};try{$null=Invoke-RestMethod ($endpoint+'/ready') -TimeoutSec 1;return $p}catch{Start-Sleep -Milliseconds 150}}
    Stop-Process -InputObject $p -Force -ErrorAction SilentlyContinue
    throw 'Surreal readiness failed'
}
function Read-P132Turns{
    @(Get-ChildItem -LiteralPath (Join-Path $data 'logs') -Filter 'conversation-*.jsonl' -File|ForEach-Object{Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object{ConvertFrom-Json $_}}|Where-Object event -ceq 'turn')
}
function Read-P132Rows($Db){
    @(Invoke-LfoSqliteQuery $Db 'SELECT id,scope_id FROM g2_processing_v1;'|ForEach-Object{Read-LfoG2ProcessingRecord $Db $_.id $_.scope_id})
}
function Read-P132Outbox($Db){@(Invoke-LfoSqliteQuery $Db 'SELECT id,state,receipt,payload_json FROM g2_l4_outbox_v1 ORDER BY id;')}


$gates=[ordered]@{legacy_routes_layers_recovery=$false;all_modes=$false;typed_contract_smoke=$false;natural_delivery_contracts=$false;history_restart=$false;analytical_scope=$false;parallel=$false;npu_fault=$false;profile_switch=$false;provenance=$false;revision_budget=$false;l4=$false;memory_isolation=$false}
$phase='BOOTSTRAP';$legacy=$null;$traces=@();$beforeRows=@();$childCodes=@();$profileConsole='';$diagnostics=$null;$natural=@()
$data=Join-Path $root 'memory';$null=New-Item -ItemType Directory -Path $data
foreach($marker in @('p120-dev.marker','p122-dev.marker','p123-dev.marker','p128-dev.marker','p131b-dev.marker')){[IO.File]::WriteAllText((Join-Path $data $marker),'P132 isolated runtime',$utf8)}
Save-P132 (Join-Path $data 'p128-policy.json') $policy
$cfgPath=Join-Path $root 'config.psd1'
$null=New-P132ArmConfig (Join-Path $repo 'config/QwenChat.config.psd1') $cfgPath $data
$alternatePath=Join-Path $root 'alternate.psd1'
$null=New-P132AlternateConfig (Join-Path $repo 'config/G2Hybrid.config.psd1') $alternatePath
$logDir=Join-Path $data 'logs';$stateDir=Join-Path $data 'state'
function Invoke-P132Batch([int[]]$Indices,[string]$Label,[int]$Fault=0,[string]$Config=''){
    $commands=@('/route local','/stream off')
    foreach($i in $Indices){$c=$bank[$i];$commands+=@(('/epistemic '+$c.mode.ToLowerInvariant()),$c.prompt)}
    $commands+=@('/exit')
    Save-P132 (Join-Path $root 'commands.json') $commands
    Save-P132 (Join-Path $root ($Label+'-commands.json')) $commands
    Write-Host ('P132 '+$Label+' '+($Indices.Count)+' turns')
    $childArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$wrapper,'-Repo',$repo,'-Root',$root,'-Config',$cfgPath,'-Model',$Model,'-Endpoint',$endpoint,'-Credential',$credPath,'-ServerPid',$server.Id,'-ServerStart',$server.StartTime.ToUniversalTime().Ticks,'-EnableB','1','-Fault',[string]$Fault)
    if($Config){$childArgs+=@('-ModelConfig',$Config)}
    & powershell.exe @childArgs 2>&1|Tee-Object -FilePath (Join-Path $root ($Label+'.txt'))|Out-Host
    $rc=$LASTEXITCODE
    Assert-P132 ($rc -eq 0) ('Child failed: '+$Label+' '+$rc)
    $rc
}
try{
    $phase='LEGACY_LIVE'
    $legacyRoot=Join-Path $root 'legacy';$null=New-Item -ItemType Directory -Path $legacyRoot
    $saved=@{}
    foreach($k in @('LFO_G2_RUNTIME_P128','LFO_G2_RUNTIME_P131B','LFO_G2_MODELS_CONFIG','LFO_G2_P128_FAULT')){$saved[$k]=[Environment]::GetEnvironmentVariable($k,'Process');[Environment]::SetEnvironmentVariable($k,$null,'Process')}
    try{
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Invoke-G2P123.ps1') -Mode Live -WorkRoot $legacyRoot -SurrealBinary $SurrealBinary -Model $Model 2>&1|Tee-Object -FilePath (Join-Path $root 'legacy-console.txt')|Out-Host
        $rc=$LASTEXITCODE;Assert-P132 ($rc -eq 0) 'P123 live regression failed'
    }finally{foreach($k in $saved.Keys){[Environment]::SetEnvironmentVariable($k,$saved[$k],'Process')}}
    $legacyRun=@(Get-ChildItem -LiteralPath $legacyRoot -Directory -Filter 'P123-*')
    Assert-P132 ($legacyRun.Count -eq 1) 'Legacy run cardinality'
    $legacy=Get-Content -LiteralPath (Join-Path $legacyRun[0].FullName 'results.json') -Raw -Encoding UTF8|ConvertFrom-Json
    Assert-P132 ($legacy.summary.assessment -ceq 'DEV_RUNTIME_P123_PASS' -and $legacy.summary.live_turns -eq 8 -and $legacy.summary.pending_before_recovery -ge 1 -and @($legacy.summary.gates.PSObject.Properties|Where-Object {$_.Value -ne $true}).Count -eq 0) 'Legacy layers/routes/recovery gate'
    $gates.legacy_routes_layers_recovery=$true
    $phase='MIXED_INITIAL'
    $server=Start-P132Server 'server-initial'
    $admin=New-LfoEpistemicConnection $endpoint $adminCred -Bootstrap
    Initialize-LfoEpistemicSchema $admin $runtimeCred
    $conn=New-LfoEpistemicConnection $endpoint $runtimeCred
    $childCodes+=@(Invoke-P132Batch @(0,1,2,3,4,5) 'mixed-initial')
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    $beforeRows=@(Read-P132Rows $db);Close-LfoSqliteDatabase $db;$db=$null
    Assert-P132 (@(Read-P132Turns).Count -eq 6 -and $beforeRows.Count -ge 3) 'Initial mixed persistence'
    $phase='RESTART'
    Stop-Process -InputObject $server -Force;$server.WaitForExit();$server.Dispose();$server=$null
    $server=Start-P132Server 'server-restarted'
    $childCodes+=@(Invoke-P132Batch @(6,7) 'mixed-restart')
    $phase='NPU_FAULT'
    $childCodes+=@(Invoke-P132Batch @(8) 'npu-fault' 1)
    $phase='PROFILE_SWITCH'
    $childCodes+=@(Invoke-P132Batch @(9) 'profile-change' 0 $alternatePath)
    $profileConsole=Get-Content -LiteralPath (Join-Path $root 'profile-change.txt') -Raw
    Assert-P132 ($profileConsole -match 'legacy calibration cannot authorize intervention or CLEAR bypass') 'Changed profile not inhibited'
    $childCodes+=@(Invoke-P132Batch @(10,11,12,13,14,15,16) 'profile-restored')
    $priorities+=@(Set-P132Priority)
    $phase='VERIFY'
    $logs=@(Read-P132Turns|Sort-Object turn_id)
    $traces=@(Get-ChildItem -LiteralPath $logDir -Filter 'trace-*.jsonl' -File|ForEach-Object {Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object {ConvertFrom-Json $_}}|Sort-Object turn_id)
    $db=Open-LfoG2ProcessingStore (Join-Path $stateDir 'g2-processing.db')
    $rows=@(Read-P132Rows $db);$outbox=@(Read-P132Outbox $db)
    Assert-P132 ($logs.Count -eq $bank.Count -and $traces.Count -eq $bank.Count -and $childCodes.Count -eq 5) 'Mixed turn or child cardinality'
    for($i=0;$i -lt $bank.Count;$i++){Assert-P132 ($logs[$i].turn_id -eq ($i+1) -and $logs[$i].user -ceq $bank[$i].prompt -and $logs[$i].route -ceq 'LOCAL' -and ![string]::IsNullOrWhiteSpace($logs[$i].assistant)) ('L0 turn mismatch '+$bank[$i].id)}
    foreach($r in $beforeRows){
        $now=@($rows|Where-Object {$_.payload.id -ceq $r.payload.id})
        Assert-P132 ($now.Count -eq 1 -and $now[0].sha256 -ceq $r.sha256 -and $now[0].json -ceq $r.json) 'Processing record mutated after restart'
    }
    $sem=@($rows|Where-Object {$_.payload.scope_id -like 'p128:*'}|ForEach-Object payload)
    $expected=@(2,3,6,7,8,9,10,11)
    $allowed=@($expected)+@(13,14,15,16)
    Assert-P132 (@($sem|Where-Object {$_.user.turn_id -in $expected}).Count -eq $expected.Count -and @($sem|Where-Object {$_.user.turn_id -notin $allowed}).Count -eq 0 -and @($sem|Group-Object {$_.user.turn_id}|Where-Object Count -ne 1).Count -eq 0) 'Required semantic coverage or protected leak'
    $index=@{};foreach($s in $sem){$index[[int]$s.user.turn_id]=$s}
    foreach($s in $sem){
        $turn=[int]$s.user.turn_id
        Assert-P132 ($s.mode -ceq $bank[$turn-1].mode -and !$s.production_enabled -and $s.semantic_trust -ceq 'UNVERIFIED' -and $s.phases.Count -eq 2 -and $s.npu.nano_calls -eq 2) 'Mode or phase contract'
        if($turn -in @(2,3,9,10)){Assert-P132 (!$s.semantic_pre_applied -and !$s.semantic_pre_advice_applied -and !$s.semantic_post_applied -and !$s.revision) 'Unauthorized activation'}
    }
    $gates.all_modes=$true
    $d1=@($rows|Where-Object {$_.payload.user.turn_id -eq 4 -and $_.payload.effective_g2_route -ceq 'D1'})
    Assert-P132 ($d1.Count -eq 1 -and $logs[3].assistant -ceq $bank[3].expected_literal -and (Test-P132TypedSmokeNoInference $traces[3]) -and $logs[4].assistant -ceq '$$5+9=17$$') 'Typed low-level smoke/protection integration'
    $gates.typed_contract_smoke=$true
    for($i=12;$i -lt $bank.Count;$i++){
        $natural+=@(Get-P132NaturalObservation $bank[$i] $logs[$i] $traces[$i] $rows)
    }
    $gates.natural_delivery_contracts=$true
    Assert-P132 (@($index[7].history|Where-Object {$_.locator.turn_id -eq 6 -and $_.text -ceq $bank[5].prompt}).Count -eq 1) 'Prior user source unavailable after restart'
    $gates.history_restart=$true
    Assert-P132 (@($index[8].phases|Where-Object phase -ceq 'POST'|ForEach-Object {$_.evaluation.decisions}|Where-Object id -ceq 'POST_SOURCE_CONFLICT').Count -eq 1) 'Analytical POST scope missing'
    $gates.analytical_scope=$true
    foreach($s in @($sem|Where-Object {$_.user.turn_id -ne 9})){
        $p=$s.parallel_pre
        $ms=Get-LfoG2P128Overlap $p.nano_start_ticks $p.nano_end_ticks $p.gpu_start_ticks $p.gpu_end_ticks
        Assert-P132 ($p.overlap_ms -gt 0 -and $p.tick_frequency -eq [Diagnostics.Stopwatch]::Frequency -and [math]::Abs($ms-$p.overlap_ms) -lt 0.01) 'Parallel overlap missing'
        Assert-P132 (@($s.phases|ForEach-Object {$_.evaluation.nano.rows}|Where-Object status -ceq 'INVALID').Count -eq 0) 'Normal Nano transport invalid'
    }
    $gates.parallel=$true
    $fault=$index[9]
    Assert-P132 (@($fault.phases|ForEach-Object {$_.evaluation.nano.rows}|Where-Object status -cne 'INVALID').Count -eq 0 -and @($fault.phases|Where-Object {$_.evaluation.gpu -or @($_.evaluation.secondary|Where-Object {$_}).Count}).Count -eq 0) 'NPU fault not fail-closed'
    $gates.npu_fault=$true
    $restored=Get-Content -LiteralPath (Join-Path $root 'profile-restored.txt') -Raw
    Assert-P132 ($profileConsole -match 'active_allowed=False' -and $restored -match 'active_allowed=True' -and $restored -notmatch 'legacy calibration cannot authorize') 'Profile restore failed'
    $gates.profile_switch=$true
    foreach($r in $rows){
        Assert-P132 ($r.sha256 -ceq (Get-LfoG2ConstructionHash $r.json) -and !$r.payload.production_enabled) 'Processing hash or scope'
        $null=Resolve-LfoEpistemicSource $logDir $r.payload.user
        $null=Resolve-LfoEpistemicSource $logDir $r.payload.final
        Assert-P132DeliveredContract $r.payload $logs[([int]$r.payload.user.turn_id)-1] $logDir
    }
    foreach($s in $sem){
        $u=Resolve-LfoEpistemicSource $logDir $s.user
        foreach($h in @($s.history)){
            $v=Resolve-LfoEpistemicSource $logDir $h.locator
            Assert-P132 ($v.Stage.actor -ceq 'USER' -and $v.Content -ceq $h.text -and $h.locator.epoch -eq $s.user.epoch -and $h.locator.turn_id -lt $s.user.turn_id) 'Historical source invalid'
        }
        foreach($e in $s.phases){
            $null=Resolve-LfoEpistemicSource $logDir $e.source
            $target=Resolve-LfoEpistemicSource $logDir $e.target
            Assert-P132 ($target.ContentSHA256 -ceq $e.evaluation.target_sha256 -and $e.evaluation.gpu.calls -le 1 -and @($e.evaluation.aggregation.groups|Where-Object state -cne 'UNKNOWN').Count -eq 0) 'Phase provenance/budget'
            foreach($f in @($e.evaluation.decisions|Where-Object consensus)){
                $source=if($f.evidence_kind -ceq 'HISTORICAL_USER'){(Resolve-LfoEpistemicSource $logDir $f.evidence_locator).Content}else{$u.Content}
                Assert-P132 ($f.start -ge 0 -and $f.length -gt 0 -and $f.start+$f.length -le $target.Content.Length -and $target.Content.Substring($f.start,$f.length) -ceq $f.quote -and $f.evidence_start -ge 0 -and $f.evidence_start+$f.evidence.Length -le $source.Length -and $source.Substring($f.evidence_start,$f.evidence.Length) -ceq $f.evidence) 'Finding anchor mismatch'
            }
        }
        $post=@($s.phases|Where-Object phase -ceq 'POST')[0]
        if($s.revision){
            $rv=Resolve-LfoEpistemicSource $logDir $s.revision_source
            Assert-P132 ($s.revision.calls -le 2 -and $s.revision.original_sha256 -ceq $post.target.content_sha256 -and $rv.ContentSHA256 -ceq $s.revision_source.content_sha256) 'Revision budget/provenance'
            if($s.revision.accepted){Assert-P132 ($s.revision.calls -eq 2 -and $s.revision.answer_sha256 -ceq $s.final.content_sha256) 'Revision release mismatch'}
        }
        if(!$s.semantic_post_applied -and !$s.semantic_pre_advice_applied){Assert-P132 ($post.target.content_sha256 -ceq $s.final.content_sha256) 'Unreported answer change'}
    }
    $gates.provenance=$true;$gates.revision_budget=$true
    Assert-P132 (@($outbox|Where-Object state -cne 'ACKNOWLEDGED').Count -eq 0) 'Pending observations after restart'
    $store=Get-LfoEpistemicL0Identity $logDir
    foreach($o in $outbox){
        $v=ConvertFrom-Json $o.payload_json
        $rr=@(Get-LfoEpistemicObservation $conn $o.id $store $v.source.epoch)
        Assert-P132 ($rr.Count -eq 1 -and $rr[0].source.content_sha256 -ceq $v.source.content_sha256 -and $rr[0].status -ceq 'REPORTED' -and $null -eq $rr[0].confidence) 'L4 readback mismatch'
        $receipts+=@($rr[0])
    }
    $gates.l4=$true
    Assert-P132 (@($traces|Where-Object {$_.l2_applied_count -ne 0}).Count -eq 0 -and @($traces|Where-Object l3_index_status -cne 'ok').Count -eq 0) 'Unexpected L2 write or L3 indexing failure'
    $gates.memory_isolation=$true
    $phase='DONE'
}catch{$errorText=$_.Exception.Message}
finally{
    if($db){Close-LfoSqliteDatabase $db}
    if($server){if(!$server.HasExited){Stop-Process -InputObject $server -Force;$server.WaitForExit()};$server.Dispose()}
    Remove-Item -LiteralPath $credPath -Force -ErrorAction SilentlyContinue
}
# Preserve partial records and diagnostics even on a failed gate.
if(Test-Path -LiteralPath (Join-Path $data 'logs')){
    try{$logs=@(Read-P132Turns|Sort-Object turn_id);$traces=@(Get-ChildItem -LiteralPath $logDir -Filter 'trace-*.jsonl' -File|ForEach-Object {Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object {ConvertFrom-Json $_}}|Sort-Object turn_id)}catch{}
}
try{$diagnostics=New-P132Diagnostics $traces $rows $data;Save-P132 (Join-Path $root 'self-diag.json') $diagnostics}catch{Write-Host ('Diagnostic export warning: '+$_.Exception.Message)}
$pass=(!$errorText -and @($gates.Values|Where-Object {$_ -ne $true}).Count -eq 0)
$summary=[ordered]@{assessment=if($pass){'DEV_RUNTIME_P132_TECHNICAL_PASS'}else{'DEV_RUNTIME_P132_INCOMPLETE'};error=$errorText;phase=$phase;gates=$gates;legacy_turns=$legacy.summary.live_turns;mixed_turns=$logs.Count;processing_rows=$rows.Count;l4_readback=$receipts.Count;child_exit=$childCodes;production_writes=0;quality_gate='NOT_APPLICABLE_TECHNICAL_ONLY';diagnostic_available=($null -ne $diagnostics);natural_cases=$natural.Count;natural_oracle_matches=@($natural|Where-Object oracle_status -ceq 'MATCH').Count;natural_routes=@($natural|Group-Object observed_route|ForEach-Object {[pscustomobject]@{route=$_.Name;count=$_.Count}})}
Save-P132 (Join-Path $root 'results.json') @{manifest=@{schema='p132-technical-v2';fixture_seed=$Seed;commit=(& git -C $repo rev-parse HEAD);baseline_sha256=$baseHash;accepted_sha256=(Get-FileHash -LiteralPath $AcceptedResults -Algorithm SHA256).Hash.ToLowerInvariant();model=$Model;model_digest=$actualModel[0].digest;surreal_sha256=$runtime.WindowsSHA256;priorities=$priorities};summary=$summary;bank=$bank;natural_observations=$natural;legacy=$legacy;turns=$logs;traces=$traces;rows=$rows;before_restart=$beforeRows;outbox=$outbox;observations=$receipts;diagnostics=$diagnostics}
Write-Host ($summary|ConvertTo-Json -Depth 10)
Write-Host ('RESULTS '+$root)
if(!$pass){throw ('P132 '+$phase+': '+$errorText)}
