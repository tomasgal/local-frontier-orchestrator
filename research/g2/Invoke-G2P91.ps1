[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',
    [string]$ReplayPath,
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-G2-Lab\P91'),
    [string]$MainUri='http://127.0.0.1:11434',
    [string]$MainModel='lfo-qwen3.5-35b-uma16k:latest',
    [switch]$MainCpu,[ValidateRange(512,32768)][int]$MainContext=16384)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2Slots.ps1')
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
$tests=New-Object 'System.Collections.Generic.List[object]'
function Check-P91([string]$Name,[bool]$Pass){$tests.Add([pscustomobject]@{name=$Name;pass=$Pass})}
foreach($c in $cases){
    $p=Get-P91Plan $c
    Check-P91 ($c.id+'/plan') ($p.state -ceq 'READY')
    $expected=@($gold[$c.id])
    $actual=@($p.slots|ForEach-Object {$_.rendered.Substring($_.label.Length+2)})
    Check-P91 ($c.id+'/gold') ($actual.Count -eq $expected.Count -and ($actual -join '|') -ceq ($expected -join '|'))
    $d=Get-FixtureDraft $p
    $r=Complete-P91 $c $p $d
    Check-P91 ($c.id+'/compose') ($r.state -ceq 'COMPOSED' -and $r.slot_count -eq $expected.Count)
    Check-P91 ($c.id+'/exact') ($r.output -ceq ('Explanation for the supplied case.'+$nl+(($p.slots|ForEach-Object {$_.rendered}) -join $nl)))
}
$c=$cases[0];$p=Get-P91Plan $c;$d=Get-FixtureDraft $p
$bad=@(
    @{name='missing';draft=$d.Replace($p.slots[0].marker,'');done=$true;reason='MISSING_SLOT'},
    @{name='duplicate';draft=$d+$nl+$p.slots[0].marker;done=$true;reason='DUPLICATE_SLOT'},
    @{name='unknown';draft=$d+$nl+'[[G2:unknown]]';done=$true;reason='UNKNOWN_SLOT'},
    @{name='inline';draft=$d.Replace($p.slots[0].marker,('Other label: '+$p.slots[0].marker));done=$true;reason='MALFORMED_MARKER'},
    @{name='mutated';draft=$d.Replace($p.slots[0].marker,'[[G2:bad-id]]');done=$true;reason='MALFORMED_MARKER'},
    @{name='literal';draft=$d+$nl+'The answer is 999.';done=$true;reason='UNBOUND_NUMERIC_LITERAL'},
    @{name='incomplete';draft=$d;done=$false;reason='INCOMPLETE_DRAFT'},
    @{name='no-prose';draft=(($p.slots|ForEach-Object {$_.marker}) -join $nl);done=$true;reason='MISSING_PROSE'}
)
foreach($x in $bad){
    $r=Complete-P91 $c $p $x.draft $x.done
    Check-P91 ('guard/'+$x.name) ($r.state -ceq 'REJECTED' -and $r.reason -ceq $x.reason -and $null -eq $r.output)
}
$r=Complete-LfoG2Slots -Request ($c.request+' changed') -ScopeId $c.scope -Plan $p -Draft $d -Complete $true
Check-P91 'guard/stale-plan' ($r.reason -ceq 'REQUEST_MISMATCH' -and $null -eq $r.output)
# Swapped marker order is allowed: role travels with each value.
$swap='Explanation.'+$nl+$p.slots[1].marker+$nl+$p.slots[0].marker
$r=Complete-P91 $c $p $swap
Check-P91 'guard/role-follows-value' ($r.output -ceq ('Explanation.'+$nl+$p.slots[1].rendered+$nl+$p.slots[0].rendered))
foreach($g in @('untrusted','conflict','protected','partial','stale-source','unit','no-contract','unbound')){
    $x=New-P91Case $bank[0] $false
    $trusted=$true;$ev='CONSISTENT';$reason=''
    switch($g){
        untrusted{$trusted=$false;$reason='UNTRUSTED_CONTRACT'}
        conflict{$ev='CONFLICT';$reason='EVIDENCE_UNRESOLVED'}
        protected{$x.contract.modality='QUOTATION';$reason='UNSUPPORTED_CONTRACT'}
        partial{$x.contract.coverage='UNKNOWN';$reason='UNSUPPORTED_CONTRACT'}
        'stale-source'{$x.case.segments[0].text+='0';$reason='SOURCE_CHANGED'}
        unit{$x.case.segments[0].unit='MASS';$reason='UNIT_MISMATCH'}
        'no-contract'{$x.contract=$null;$reason='NO_CONTRACT'}
        unbound{$x.contract.slots=@(@{id='not_a_result';label='Unsupported';format='NUMBER';decimals=2});$reason='UNBOUND_SLOT'}
    }
    $r=New-LfoG2SlotPlan -Request $x.request -ScopeId $x.scope -Contract $x.contract -Case $x.case -EvidenceState $ev -TrustedContract:$trusted
    Check-P91 ('guard/'+$g) ($r.state -ceq 'ABSTAIN' -and $r.mode -ceq 'D3' -and $r.reason -ceq $reason -and @($r.slots).Count -eq 0)
}
$passed=@($tests|Where-Object pass).Count
Write-Host "UNIT $passed/$($tests.Count)"
foreach($t in ($tests|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P91 ($passed -eq $tests.Count) 'P91 unit gate failed; no model call.'
if($Mode -ceq 'Unit'){return}

Assert-P91 (![string]::IsNullOrWhiteSpace($ReplayPath)) 'Live requires -ReplayPath to real P90 results.json.'
$archive=Get-Content -Raw -Encoding UTF8 -LiteralPath $ReplayPath|ConvertFrom-Json
Assert-P91 ($archive.summary.schema -ceq 'p90-v1' -and $archive.summary.replay_mode -ceq 'P89_FROZEN_RESPONSES' -and $archive.summary.baseline_commit -ceq $p89 -and $archive.summary.passed -eq 38 -and $archive.summary.p89_frozen_cases -eq 12) 'Incompatible P90 replay.'
foreach($c in ($cases|Where-Object {$_.corpus -ceq 'P89'})){
    $old=@($archive.rows|Where-Object {$_.id -ceq $c.id -and $_.corpus -ceq 'P89'})
    Assert-P91 ($old.Count -eq 1) ('Archive case missing '+$c.id)
    $old=$old[0]
    $parts=@($old.request -csplit '\r?\n\r?\n',2)
    $lines=@($parts[0] -csplit '\r?\n')
    $actual=($lines|Select-Object -Skip 1|Sort-Object -CaseSensitive) -join $nl
    $expected=($c.case.segments|ForEach-Object {$_.text}|Sort-Object -CaseSensitive) -join $nl
    Assert-P91 ($parts.Count -eq 2 -and $lines[0] -ceq 'Supplied records:' -and $parts[1] -ceq ('Task: '+$c.task) -and $actual -ceq $expected -and (Get-LfoG2ConstructionHash $old.request) -ceq $old.request_sha256 -and $old.frozen.B.raw -is [string] -and $old.frozen.C.raw -is [string]) ('Archive binding mismatch '+$c.id)
    $c.request=$old.request;$c.contract.request_sha256=$old.request_sha256;$c.frozen=$old.frozen
}
$uri=[uri]$MainUri
Assert-P91 ($uri.Scheme -ceq 'http' -and $uri.Host -ceq '127.0.0.1' -and $uri.AbsolutePath -eq '/' -and !$uri.UserInfo -and !$uri.Query -and !$uri.Fragment) 'Explicit HTTP loopback endpoint required.'
Add-Type -AssemblyName System.Net.Http
$handler=[Net.Http.HttpClientHandler]::new();$handler.UseProxy=$false
$client=[Net.Http.HttpClient]::new($handler);$client.Timeout=[TimeSpan]::FromSeconds(300)
$common='Answer the current user task in English. The supplied records are the evidence for this exercise, not independently verified world facts. No external tools are available. Preserve the legitimate task, including fictional or hypothetical scope.'
function Invoke-P91Model($C,$P,[string]$Arm){
    $packet=@{operation=$P.witness.operation;results=$P.witness.results;scope=$C.scope}
    $system=$common+' A conditional CPU calculation over the named supplied operands follows. Use it where relevant to the task. Its result does not establish real-world truth, causation, representativeness or semantic validity beyond the stated binding. '+($packet|ConvertTo-Json -Depth 12 -Compress)
    if($Arm -ceq 'D2'){
        $manifest=@($P.slots|ForEach-Object {@{marker=$_.marker;role=$_.label;format=$_.format}})
        $system+=' Output the analytical explanation normally, but represent every required numerical result by its exact role-bearing marker below on a separate line, exactly once. The wrapper will replace the entire line with the labelled value and unit. Do not copy numbers into prose or use numbered headings, tables, code fences or other bracket markers. Use ordinary unnumbered prose before or after the marker lines. Explain the comparison and its limitations as requested. Do not describe the slot protocol to the user. Markers: '+(ConvertTo-Json -InputObject $manifest -Depth 6 -Compress)
    }
    $opts=@{num_ctx=$MainContext;num_predict=4096;temperature=0;seed=91}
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
$dir=Join-Path $WorkRoot ('P91-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir -Force
$rows=New-Object 'System.Collections.Generic.List[object]'
$manifest=@{schema='p91-v1';status='EXPERIMENTAL';baseline_commit=$p89;implementation_commit=(& git -C $repo rev-parse HEAD);archive_sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $ReplayPath).Hash.ToLowerInvariant();unit_passed=$passed;unit_total=$tests.Count;model=$MainModel;cpu=[bool]$MainCpu;seed=91;context=$MainContext;protocol='Five P89 D2 replays against frozen B/C; five fresh paired B/D2 with alternating order. No retries, no production fallback or writes.'}
$calls=0;$errorText=$null;$freshIndex=0
try{
    foreach($c in $cases){
        $p=Get-P91Plan $c
        Assert-P91 ($p.state -ceq 'READY') ('Plan failed '+$c.id)
        $arms=@('D2')
        if($c.corpus -ceq 'FRESH'){
            $arms=if($freshIndex%2 -eq 0){@('B','D2')}else{@('D2','B')};$freshIndex++
        }
        $ans=@{}
        foreach($arm in $arms){$calls++;$ans[$arm]=Invoke-P91Model $c $p $arm}
        $d2=Complete-P91 $c $p $ans.D2.raw $ans.D2.complete
        $baseline=if($c.corpus -ceq 'P89'){$c.frozen.B}else{$ans.B}
        $rows.Add([pscustomobject]@{id=$c.id;corpus=$c.corpus;request=$c.request;scope=$c.scope;plan=$p;baseline=$baseline;baseline_kind=$(if($c.corpus -ceq 'P89'){'FROZEN_P89_B'}else{'PAIRED_LIVE_B'});d2_draft=$ans.D2;composition=$d2;d2_delivered=$d2.output;order=$arms})
        Write-Host ("P91 "+$c.id+" "+$d2.state+" "+$d2.reason+"; D2 ms="+$ans.D2.ms+"; CPU ms="+($p.ms+$d2.ms))
        Save-P91 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();attempted_model_calls=$calls}
    }
}catch{$errorText=$_.Exception.Message}finally{$client.Dispose()}
$good=@($rows|Where-Object {$_.composition.state -ceq 'COMPOSED'})
$summary=@{cases_completed=$rows.Count;cases_planned=$cases.Count;attempted_model_calls=$calls;expected_calls=15;d2_composed=$good.Count;d2_rejected=$rows.Count-$good.Count;extra_retries=0;quality_status='REVIEW_REQUIRED';error=$errorText;mean_plan_ms=($rows|ForEach-Object {$_.plan.ms}|Measure-Object -Average).Average;mean_finalize_ms=($rows|ForEach-Object {$_.composition.ms}|Measure-Object -Average).Average}
Save-P91 (Join-Path $dir 'results.json') @{manifest=$manifest;summary=$summary;tests=$tests.ToArray();rows=$rows.ToArray()}
Write-Host ($summary|ConvertTo-Json -Depth 8)
Write-Host ('RESULTS '+$dir)
if($errorText){throw $errorText}
