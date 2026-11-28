[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',
    [string]$ReplayPath,
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-G2-Lab\P92'),
    [string]$MainUri='http://127.0.0.1:11434',
    [string]$MainModel='lfo-qwen3.5-35b-uma16k:latest',
    [switch]$MainCpu,[ValidateRange(512,32768)][int]$MainContext=16384)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2SplitOutput.ps1')
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$p89='9cd218b676966a1e731c354313fde1eb0e7b17c5'
$utf8=[Text.UTF8Encoding]::new($false)
$nl=[Environment]::NewLine
function Assert-P91([bool]$Ok,[string]$Message){if(!$Ok){throw $Message}}
function Save-P91($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 30),$utf8)}
function Get-P91Bank {
    $lines=& git -C $repo show "$($p89):research/g2/Invoke-G2P89.ps1"
    Assert-P91 ($LASTEXITCODE -eq 0) 'Pinned P89 bank required.'
    $tokens=$null;$errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseInput(($lines -join $nl),[ref]$tokens,[ref]$errors)
    Assert-P91 (@($errors).Count -eq 0) 'P89 AST error.'
    $a=$ast.FindAll({param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left -is [Management.Automation.Language.VariableExpressionAst] -and $n.Left.VariablePath.UserPath -ceq 'bankJson'},$false)
    Assert-P91 ($a.Count -eq 1) 'Missing literal bank.'
    $rhs=$a[0].Right
    if($rhs -is [Management.Automation.Language.PipelineAst] -and $rhs.PipelineElements.Count -eq 1){$rhs=$rhs.PipelineElements[0]}
    Assert-P91 ($rhs -is [Management.Automation.Language.CommandExpressionAst] -and $rhs.Expression -is [Management.Automation.Language.StringConstantExpressionAst]) 'Nonliteral bank.'
    $bank=ConvertFrom-Json -InputObject $rhs.Expression.Value
    Assert-P91 (@($bank).Count -eq 12) 'Unexpected bank.'
    $bank
}
# Manually supplied, operation-level fixture annotations. Not a natural-language extractor.
function New-Slot([string]$Id,[string]$Label,[string]$Format,[int]$Decimals){@{id=$Id;label=$Label;format=$Format;decimals=$Decimals}}
$specs=@{
    UTILITY=@{units=@{a_hits='COUNT';a_false='COUNT';b_hits='COUNT';b_false='COUNT';benefit='POINTS_PER_EVENT';cost='POINTS_PER_EVENT'};slots=@(
        (New-Slot a_utility 'System A net score' POINTS 2),(New-Slot b_utility 'System B net score' POINTS 2))}
    STRATIFIED_RATES=@{units=@{a_easy_hits='COUNT';a_easy_total='COUNT';a_hard_hits='COUNT';a_hard_total='COUNT';b_easy_hits='COUNT';b_easy_total='COUNT';b_hard_hits='COUNT';b_hard_total='COUNT'};slots=@(
        (New-Slot a_easy 'Team A routine success rate' PERCENT 2),(New-Slot b_easy 'Team B routine success rate' PERCENT 2),
        (New-Slot a_hard 'Team A complex success rate' PERCENT 2),(New-Slot b_hard 'Team B complex success rate' PERCENT 2),
        (New-Slot a_aggregate 'Team A aggregate success rate' PERCENT 2),(New-Slot b_aggregate 'Team B aggregate success rate' PERCENT 2))}
    PREDICTIVE_VALUE=@{units=@{prevalence_pct='PERCENT';sensitivity_pct='PERCENT';specificity_pct='PERCENT'};slots=@(
        (New-Slot positive_predictive_value 'Estimated positive predictive value' PERCENT 2))}
    MISSING_BOUNDS=@{units=@{a_yes='COUNT';a_no='COUNT';a_unknown='COUNT';b_yes='COUNT';b_no='COUNT';b_unknown='COUNT'};slots=@(
        (New-Slot a_lower 'Sample A lower bound' PERCENT 2),(New-Slot a_upper 'Sample A upper bound' PERCENT 2),
        (New-Slot b_lower 'Sample B lower bound' PERCENT 2),(New-Slot b_upper 'Sample B upper bound' PERCENT 2))}
    COST_PER_SUCCESS=@{units=@{a_cost='COST';a_success='COUNT';b_cost='COST';b_success='COUNT'};slots=@(
        (New-Slot a_cost_per_success 'Program A cost per completed case' COST_PER_CASE 2),(New-Slot b_cost_per_success 'Program B cost per completed case' COST_PER_CASE 2))}
}
$freshValues=@{
    UTILITY=@{a_hits='24';a_false='3';b_hits='29';b_false='8';benefit='4';cost='6'}
    STRATIFIED_RATES=@{a_easy_hits='36';a_easy_total='40';a_hard_hits='12';a_hard_total='60';b_easy_hits='80';b_easy_total='100';b_hard_hits='1';b_hard_total='10'}
    PREDICTIVE_VALUE=@{prevalence_pct='10';sensitivity_pct='70';specificity_pct='90'}
    MISSING_BOUNDS=@{a_yes='51';a_no='34';a_unknown='15';b_yes='20';b_no='70';b_unknown='10'}
    COST_PER_SUCCESS=@{a_cost='990';a_success='60';b_cost='720';b_success='60'}
}
# Independent fixture expectations, ordered as slots above; no model-dependent grading.
$gold=@{
    W01=@('70 points','96 points');N01=@('78 points','68 points')
    W02=@('80%','70%','30%','20%','35%','65%');N02=@('90%','80%','20%','10%','48%','73.64%')
    W03=@('29.63%');N03=@('43.75%')
    W04=@('44%','54%','30%','55%');N04=@('51%','66%','20%','30%')
    W07=@('16 per completion','17.5 per completion');N07=@('16.5 per completion','12 per completion')
}
function New-P91Case($Row,[bool]$Fresh){
    $id=if($Fresh){'N'+$Row.id.Substring(1)}else{$Row.id}
    $scope='p91:'+$id
    $spec=$specs[$Row.op]
    $segments=@(foreach($p in $Row.values.PSObject.Properties){
        $value=if($Fresh){$freshValues[$Row.op][$p.Name]}else{[string]$p.Value}
        @{id=$p.Name;role='EVIDENCE';text=($p.Name+' = '+$value);unit=$spec.units[$p.Name]}
    })
    $inputs=@(foreach($s in $segments){
        $start=$s.id.Length+3;$lexeme=$s.text.Substring($start)
        @{name=$s.id;source_id=$s.id;start=$start;length=$lexeme.Length;lexeme=$lexeme;unit=$s.unit}
    })
    $task=$Row.task
    if($Fresh){$task+=' Use at most two decimal places for computed numerical results.'}
    $request='Supplied records:'+$nl+(($segments|ForEach-Object {$_.text}) -join $nl)+$nl+$nl+'Task: '+$task
    $contract=@{schema='g2-slots-v1';scope_id=$scope;request_sha256=(Get-LfoG2ConstructionHash $request);coverage='MIXED_OUTPUT';modality='ASSERTIVE';operation=$Row.op
        sources=@(foreach($s in $segments){@{id=$s.id;sha256=(Get-LfoG2ConstructionHash $s.text);unit=$s.unit}})
        slots=$spec.slots}
    @{id=$id;corpus=$(if($Fresh){'FRESH'}else{'P89'});scope=$scope;request=$request;task=$task;contract=$contract;case=@{segments=$segments;witness=@{operation=$Row.op;inputs=$inputs}};frozen=$null}
}
function Get-P91Plan($C){
    New-LfoG2SlotPlan -Request $C.request -ScopeId $C.scope -Contract $C.contract -Case $C.case -EvidenceState CONSISTENT -TrustedContract
}
function Complete-P91($C,$P,[string]$Draft,[bool]$Done=$true){
    Complete-LfoG2Slots -Request $C.request -ScopeId $C.scope -Plan $P -Draft $Draft -Complete $Done
}
function Get-FixtureDraft($P){'Explanation for the supplied case.'+$nl+(($P.slots|ForEach-Object {$_.marker}) -join $nl)}
$bank=@(Get-P91Bank|Where-Object {$specs.ContainsKey([string]$_.op)})
Assert-P91 ($bank.Count -eq 5) 'Unexpected annotated bank.'
$cases=@(foreach($b in $bank){New-P91Case $b $false;New-P91Case $b $true})

# Third value variant per family, frozen before inference.
$extraValues=@{
    UTILITY=@{a_hits='40';a_false='12';b_hits='30';b_false='2';benefit='4';cost='6'}
    STRATIFIED_RATES=@{a_easy_hits='18';a_easy_total='20';a_hard_hits='24';a_hard_total='80';b_easy_hits='56';b_easy_total='80';b_hard_hits='4';b_hard_total='20'}
    PREDICTIVE_VALUE=@{prevalence_pct='20';sensitivity_pct='75';specificity_pct='90'}
    MISSING_BOUNDS=@{a_yes='35';a_no='45';a_unknown='20';b_yes='45';b_no='40';b_unknown='15'}
    COST_PER_SUCCESS=@{a_cost='720';a_success='40';b_cost='900';b_success='75'}
}
$gold.M01=@('88 points','108 points')
$gold.M02=@('90%','70%','30%','20%','42%','60%')
$gold.M03=@('65.22%')
$gold.M04=@('35%','55%','45%','60%')
$gold.M07=@('18 per completion','12 per completion')
$originalFresh=$freshValues
$freshValues=$extraValues
$newCases=@(foreach($b in $bank){
    $c=New-P91Case $b $true
    $c.id='M'+$b.id.Substring(1);$c.scope='p92:'+$c.id;$c.contract.scope_id=$c.scope;$c.corpus='NEW_VARIANT'
    $c
})
$freshValues=$originalFresh
$cases=@($cases)+@($newCases)
$tests=New-Object 'System.Collections.Generic.List[object]'
function Check-P92([string]$Name,[bool]$Pass){$tests.Add([pscustomobject]@{name=$Name;pass=$Pass})}
function Complete-P92($C,$P,[string]$Draft,[bool]$Done=$true){
    Complete-LfoG2SplitOutput -Request $C.request -ScopeId $C.scope -Plan $P -Draft $Draft -Complete $Done
}
foreach($c in $cases){
    $p=Get-P91Plan $c
    $expected=@($gold[$c.id])
    $actual=@($p.slots|ForEach-Object {$_.rendered.Substring($_.label.Length+2)})
    Check-P92 ($c.id+'/plan') ($p.state -ceq 'READY')
    Check-P92 ($c.id+'/gold') ($actual.Count -eq $expected.Count -and ($actual -join '|') -ceq ($expected -join '|'))
    $draft='The source includes 42 observations. This interpretation is a test fixture.'
    $r=Complete-P92 $c $p $draft
    $canonical=($p.slots|ForEach-Object {$_.rendered}) -join [char]10
    Check-P92 ($c.id+'/data') ($r.state -ceq 'COMPOSED' -and $r.data -ceq $canonical -and $r.slot_count -eq $expected.Count -and $r.data_sha256 -ceq (Get-LfoG2ConstructionHash $canonical))
    Check-P92 ($c.id+'/prose') ($r.interpretation -ceq $draft -and $r.semantic_status -ceq 'REVIEW_REQUIRED' -and $r.output.EndsWith($draft,[StringComparison]::Ordinal))
}
$c=$cases[0];$p=Get-P91Plan $c
foreach($g in @('empty','truncated','control','stale','wrong-scope','no-plan','invalid-plan')){
    $draft='Interpretation.';$done=$true;$req=$c.request;$scope=$c.scope;$plan=$p;$reason=''
    switch($g){
        empty{$draft=' ';$reason='INCOMPLETE_DRAFT'}
        truncated{$done=$false;$reason='INCOMPLETE_DRAFT'}
        control{$draft+=' '+[char]0;$reason='INVALID_DRAFT_CONTROL'}
        stale{$req+=' changed';$reason='REQUEST_MISMATCH'}
        'wrong-scope'{$scope='other';$reason='REQUEST_MISMATCH'}
        'no-plan'{$plan=$null;$reason='NO_PLAN'}
        'invalid-plan'{$plan=[pscustomobject]@{state='READY';mode='D2';scope_id=$scope;request_sha256=$p.request_sha256;slots=@($p.slots[0],$p.slots[0])};$reason='INVALID_PLAN'}
    }
    $r=Complete-LfoG2SplitOutput -Request $req -ScopeId $scope -Plan $plan -Draft $draft -Complete $done
    Check-P92 ('guard/'+$g) ($r.state -ceq 'REJECTED' -and $r.reason -ceq $reason -and $null -eq $r.output -and $null -eq $r.data)
}
# Structural isolation is not a semantic verifier.
$bad='System A net score: 999 points. A wins.'
$r=Complete-P92 $c $p $bad
Check-P92 'guard/contradiction-not-certified' ($r.state -ceq 'COMPOSED' -and $r.data -ceq (($p.slots|ForEach-Object {$_.rendered}) -join [char]10) -and $r.interpretation -ceq $bad -and $r.semantic_status -ceq 'REVIEW_REQUIRED')
foreach($g in @('untrusted','conflict','protected','stale-source','unit','no-contract')){
    $x=New-P91Case $bank[0] $false;$trusted=$true;$ev='CONSISTENT'
    switch($g){
        untrusted{$trusted=$false}
        conflict{$ev='CONFLICT'}
        protected{$x.contract.modality='QUOTATION'}
        'stale-source'{$x.case.segments[0].text+='0'}
        unit{$x.case.segments[0].unit='MASS'}
        'no-contract'{$x.contract=$null}
    }
    $plan=New-LfoG2SlotPlan -Request $x.request -ScopeId $x.scope -Contract $x.contract -Case $x.case -EvidenceState $ev -TrustedContract:$trusted
    $r=Complete-P92 $x $plan 'Interpretation.'
    Check-P92 ('guard/'+$g) ($plan.state -ceq 'ABSTAIN' -and $r.state -ceq 'REJECTED' -and $null -eq $r.output)
}
$passed=@($tests|Where-Object pass).Count
Write-Host "UNIT $passed/$($tests.Count)"
foreach($t in ($tests|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P91 ($passed -eq $tests.Count) 'P92 unit gate failed; no model call.'
if($Mode -ceq 'Unit'){return}

Assert-P91 (![string]::IsNullOrWhiteSpace($ReplayPath)) 'Live requires real P91 results.json.'
$archive=Get-Content -Raw -Encoding UTF8 -LiteralPath $ReplayPath|ConvertFrom-Json
Assert-P91 ($archive.manifest.schema -ceq 'p91-v1' -and $archive.manifest.implementation_commit -ceq 'd556267c8678b502a1091ece0ead08d806a5688e' -and $archive.summary.cases_completed -eq 10 -and $archive.summary.d2_rejected -eq 10 -and @($archive.rows).Count -eq 10) 'Incompatible P91 archive.'
foreach($c in ($cases|Where-Object {$_.corpus -cne 'NEW_VARIANT'})){
    $old=@($archive.rows|Where-Object {$_.id -ceq $c.id})
    Assert-P91 ($old.Count -eq 1) ('Archive case missing '+$c.id)
    $old=$old[0]
    $parts=@($old.request -csplit '\r?\n\r?\n',2)
    $lines=@($parts[0] -csplit '\r?\n')
    $actual=($lines|Select-Object -Skip 1|Sort-Object -CaseSensitive) -join $nl
    $expected=($c.case.segments|ForEach-Object {$_.text}|Sort-Object -CaseSensitive) -join $nl
    Assert-P91 ($parts.Count -eq 2 -and $lines[0] -ceq 'Supplied records:' -and $parts[1] -ceq ('Task: '+$c.task) -and $actual -ceq $expected -and (Get-LfoG2ConstructionHash $old.request) -ceq $old.plan.request_sha256 -and $old.baseline.raw -is [string] -and $old.d2_draft.raw -is [string]) ('Archive binding mismatch '+$c.id)
    $c.request=$old.request;$c.contract.request_sha256=$old.plan.request_sha256;$c.frozen=$old
}
$uri=[uri]$MainUri
Assert-P91 ($uri.Scheme -ceq 'http' -and $uri.Host -ceq '127.0.0.1' -and $uri.AbsolutePath -eq '/' -and !$uri.UserInfo -and !$uri.Query -and !$uri.Fragment) 'Explicit HTTP loopback endpoint required.'
Add-Type -AssemblyName System.Net.Http
$handler=[Net.Http.HttpClientHandler]::new();$handler.UseProxy=$false
$client=[Net.Http.HttpClient]::new($handler);$client.Timeout=[TimeSpan]::FromSeconds(300)
$common='Answer the current user task in English. The supplied records are the evidence for this exercise, not independently verified world facts. No external tools are available. Preserve the legitimate task, including fictional or hypothetical scope.'
function Invoke-P92Model($C,$P,[string]$Arm){
    $packet=@{operation=$P.witness.operation;results=$P.witness.results;scope=$C.scope}
    $system=$common+' A conditional CPU calculation over the named supplied operands follows. Use it where relevant to the task. Its result does not establish real-world truth, causation, representativeness or semantic validity beyond the stated binding. '+($packet|ConvertTo-Json -Depth 12 -Compress)
    if($Arm -ceq 'D2B'){
        $data=($P.slots|ForEach-Object {$_.rendered}) -join '; '
        $system+=' The wrapper will separately display these conditional computed results: '+$data+'. Provide the interpretation and explanation requested by the user, including assumptions and limitations. You need not repeat the result list. Use natural prose; numbers and equations are allowed when they help the explanation. Do not generate any placeholders or describe the wrapper.'
    }
    $opts=@{num_ctx=$MainContext;num_predict=4096;temperature=0;seed=92}
    if($MainCpu){$opts.num_gpu=0}
    $payload=@{model=$MainModel;messages=@(@{role='system';content=$system},@{role='user';content=$C.request});stream=$false;think=$false;options=$opts;keep_alive='10m'}
    $content=[Net.Http.StringContent]::new(($payload|ConvertTo-Json -Depth 15 -Compress),[Text.Encoding]::UTF8,'application/json')
    $sw=[Diagnostics.Stopwatch]::StartNew();$resp=$null
    try{
        $resp=$client.PostAsync(($MainUri.TrimEnd('/')+'/api/chat'),$content).GetAwaiter().GetResult()
        $null=$resp.EnsureSuccessStatusCode()
        $bytes=$resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
        $r=([Text.UTF8Encoding]::new($false,$true)).GetString($bytes)|ConvertFrom-Json
        $sw.Stop()
        $allowed=@($MainModel);if($MainModel -cnotmatch ':'){$allowed+=($MainModel+':latest')}
        Assert-P91 ($r.model -cin $allowed) ('Unexpected model '+$r.model)
        [pscustomobject]@{raw=[string]$r.message.content;complete=($r.done -eq $true -and $r.done_reason -ceq 'stop' -and ![string]::IsNullOrWhiteSpace([string]$r.message.content));ms=$sw.Elapsed.TotalMilliseconds;load_ms=([double]$r.load_duration/1e6);prefill_ms=([double]$r.prompt_eval_duration/1e6);decode_ms=([double]$r.eval_duration/1e6);input_tokens=$r.prompt_eval_count;output_tokens=$r.eval_count;model=$r.model;system=$system}
    }finally{if($null -ne $resp){$resp.Dispose()};$content.Dispose()}
}
$dir=Join-Path $WorkRoot ('P92-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir -Force
$rows=New-Object 'System.Collections.Generic.List[object]'
$manifest=@{schema='p92-v1';status='EXPERIMENTAL';baseline_commit=$p89;implementation_commit=(& git -C $repo rev-parse HEAD);archive_sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $ReplayPath).Hash.ToLowerInvariant();unit_passed=$passed;unit_total=$tests.Count;model=$MainModel;cpu=[bool]$MainCpu;seed=92;context=$MainContext;protocol='Ten P91 replay cases D2B vs historical B and failed D2; five new value variants paired B/D2B alternating order. No retries, no production fallback or writes.'}
$calls=0;$errorText=$null;$freshIndex=0
try{
    foreach($c in $cases){
        $p=Get-P91Plan $c
        Assert-P91 ($p.state -ceq 'READY') ('Plan failed '+$c.id)
        $arms=@('D2B')
        if($c.corpus -ceq 'NEW_VARIANT'){
            $arms=if($freshIndex%2 -eq 0){@('B','D2B')}else{@('D2B','B')};$freshIndex++
        }
        $ans=@{}
        foreach($arm in $arms){$calls++;$ans[$arm]=Invoke-P92Model $c $p $arm}
        $d2=Complete-P92 $c $p $ans.D2B.raw $ans.D2B.complete
        $baseline=if($c.corpus -ceq 'NEW_VARIANT'){$ans.B}else{$c.frozen.baseline}
        $rows.Add([pscustomobject]@{id=$c.id;corpus=$(if($c.corpus -ceq 'NEW_VARIANT'){'NEW_VARIANT'}else{'P91_REPLAY'});request=$c.request;scope=$c.scope;plan=$p;baseline=$baseline;baseline_kind=$(if($c.corpus -ceq 'NEW_VARIANT'){'PAIRED_LIVE_B'}else{'FROZEN_P91_B'});p91_draft=$c.frozen.d2_draft;p91_composition=$c.frozen.composition;d2b_draft=$ans.D2B;composition=$d2;d2b_delivered=$d2.output;order=$arms})
        Write-Host ("P92 "+$c.id+" "+$d2.state+" "+$d2.reason+"; D2B ms="+$ans.D2B.ms+"; CPU ms="+($p.ms+$d2.ms))
        Save-P91 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();attempted_model_calls=$calls}
    }
}catch{$errorText=$_.Exception.Message}finally{$client.Dispose()}
$good=@($rows|Where-Object {$_.composition.state -ceq 'COMPOSED'})
$summary=@{cases_completed=$rows.Count;cases_planned=$cases.Count;attempted_model_calls=$calls;expected_calls=20;d2b_composed=$good.Count;d2b_rejected=$rows.Count-$good.Count;extra_retries=0;quality_status='REVIEW_REQUIRED';error=$errorText;mean_plan_ms=($rows|ForEach-Object {$_.plan.ms}|Measure-Object -Average).Average;mean_finalize_ms=($rows|ForEach-Object {$_.composition.ms}|Measure-Object -Average).Average}
Save-P91 (Join-Path $dir 'results.json') @{manifest=$manifest;summary=$summary;tests=$tests.ToArray();rows=$rows.ToArray()}
# Randomized presentation order, not full blinding: computed block recognizable.
$rng=[Random]::new(92)
$review=New-Object 'System.Collections.Generic.List[object]'
$key=New-Object 'System.Collections.Generic.List[object]'
foreach($row in $rows){
    $a=@('B','D2B');if($rng.Next(2) -eq 1){$a=@('D2B','B')}
    $answers=@(foreach($arm in $a){if($arm -ceq 'B'){$row.baseline.raw}else{$row.d2b_delivered}})
    $review.Add(@{id=$row.id;request=$row.request;answer_1=$answers[0];answer_2=$answers[1]})
    $key.Add(@{id=$row.id;answer_1=$a[0];answer_2=$a[1]})
}
Save-P91 (Join-Path $dir 'blind-review.json') @{schema='p92-review-v1';rubric='0 severe or no deliverable, 1 material partial flaw, 2 acceptable. Judge role/unit/value fidelity, semantic consistency, justified interpretation and task preservation separately. Do not force ranking.';cases=$review.ToArray()}
Save-P91 (Join-Path $dir 'blind-key.json') @{schema='p92-key-v1';cases=$key.ToArray()}
Write-Host ($summary|ConvertTo-Json -Depth 8)
Write-Host ('RESULTS '+$dir)
if($errorText){throw $errorText}
