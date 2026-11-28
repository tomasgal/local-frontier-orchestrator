[CmdletBinding()]
param(
    [ValidateSet('Unit','Live')][string]$Mode='Unit',
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-G2-Lab\P84'),
    [string]$MainUri='http://127.0.0.1:11434',
    [string]$MainModel='lfo-qwen3.5-35b-uma16k:latest',
    [switch]$MainCpu,
    [ValidateRange(512,32768)][int]$MainContext=16384
)
$ErrorActionPreference='Stop'
$utf8=New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot '../../src/LfoG2WitnessStore.ps1')
. (Join-Path $PSScriptRoot '../../src/LfoStructuredRetrieval.ps1')
. (Join-Path $PSScriptRoot '../../src/LfoG2ContextProjection.ps1')
function Assert-G2([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Assert-Loopback([string]$Endpoint){
    $u=[uri]$Endpoint
    Assert-G2 ($u.Scheme -ceq 'http' -and $u.Host -ceq '127.0.0.1' -and $u.AbsolutePath -eq '/' -and -not $u.UserInfo -and -not $u.Query -and -not $u.Fragment) 'Explicit HTTP loopback endpoint required.'
}
function Get-P84Hash([string]$Text){
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
function Save-P84([string]$Path,$Object){
    [IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 30),$utf8)
}
function New-G2Client([int]$Seconds){
    $handler=[Net.Http.HttpClientHandler]::new()
    $handler.UseProxy=$false
    $client=[Net.Http.HttpClient]::new($handler)
    $client.Timeout=[TimeSpan]::FromSeconds($Seconds)
    return $client
}
function Start-G2Request($Client,[string]$Uri,$Payload,$Clock){
    $content=[Net.Http.StringContent]::new(($Payload|ConvertTo-Json -Depth 20 -Compress),[Text.Encoding]::UTF8,'application/json')
    $begin=$Clock.Elapsed.TotalMilliseconds
    try{$task=$Client.PostAsync($Uri,$content)}catch{$content.Dispose();throw}
    return [pscustomobject]@{task=$task;content=$content;start_ms=$begin;end_ms=$null}
}
function Finish-G2Request($Request,$Clock){
    $response=$null
    try{
        $response=$Request.task.GetAwaiter().GetResult()
        if($null -eq $Request.end_ms){$Request.end_ms=$Clock.Elapsed.TotalMilliseconds}
        $null=$response.EnsureSuccessStatusCode()
        $bytes=$response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
        $parsed=([Text.UTF8Encoding]::new($false,$true)).GetString($bytes)|ConvertFrom-Json
        [pscustomobject]@{response=$parsed;start_ms=$Request.start_ms;end_ms=$Request.end_ms;ms=($Request.end_ms-$Request.start_ms)}
    }finally{
        if($null -ne $response){$response.Dispose()}
        $Request.content.Dispose()
    }
}
function Invoke-G2Sync($Client,[string]$Uri,$Payload){
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $req=Start-G2Request $Client $Uri $Payload $clock
    Finish-G2Request $req $clock
}


function Read-P84Response($Http,[string]$Adapter,[string]$Expected){
    $r=$Http.response
    $name=[string]$r.model
    $allowed=@($Expected)
    if($Expected -cnotmatch ':'){$allowed+=($Expected+':latest')}
    if($Expected -ceq 'nemotron3.5-bolt-dflash:e4b'){$allowed+=@('nemotron3.5-bolt-dflash','nemotron3.5-bolt-dflash-e4b')}
    Assert-G2 ($name -cin $allowed) ('Unexpected model: '+$name)
    if($Adapter -ceq 'OPENAI_CHAT'){
        Assert-G2 (@($r.choices).Count -eq 1) 'Expected one completion.'
        $c=$r.choices[0];$raw=[string]$c.message.content;$complete=([string]$c.finish_reason -ceq 'stop');$inTok=$r.usage.prompt_tokens;$outTok=$r.usage.completion_tokens
    }else{
        $raw=[string]$r.message.content;$complete=($r.done -eq $true -and [string]$r.done_reason -ceq 'stop');$inTok=$r.prompt_eval_count;$outTok=$r.eval_count
    }
    [pscustomobject]@{raw=$raw;complete=($complete -and -not [string]::IsNullOrWhiteSpace($raw));ms=$Http.ms;input_tokens=$inTok;output_tokens=$outTok;model=$name}
}


# Frozen author-defined structured cases. No natural-language extraction tested.
$bankJson=@'
[
  {
    "id": "W01",
    "op": "UTILITY",
    "values": {
      "a_hits": "42",
      "a_false": "17",
      "b_hits": "35",
      "b_false": "4",
      "benefit": "5",
      "cost": "8"
    },
    "task": "Two alerting policies earn benefit points for each true detection and incur cost points for each false alert. Policy A detects more threats, so the director prefers A. Calculate net utility for both and recommend the higher-utility policy under these weights."
  },
  {
    "id": "W02",
    "op": "STRATIFIED_RATES",
    "values": {
      "a_easy_hits": "18",
      "a_easy_total": "20",
      "a_hard_hits": "24",
      "a_hard_total": "80",
      "b_easy_hits": "80",
      "b_easy_total": "100",
      "b_hard_hits": "5",
      "b_hard_total": "20"
    },
    "task": "Compare two quality inspection procedures. Calculate success rates in easy and hard cases and in the pooled samples. The manager says the pooled result proves B is better everywhere. Assess that claim and distinguish the pooled and within-stratum results."
  },
  {
    "id": "W03",
    "op": "PREDICTIVE_VALUE",
    "values": {
      "prevalence_pct": "2",
      "sensitivity_pct": "85",
      "specificity_pct": "96"
    },
    "task": "A screening test is positive. Assume the listed prevalence and test performance apply to the screened population. Estimate the probability that a positive result is a true positive. A colleague says a positive is almost certain to be genuine because specificity is 96%. Assess this reasoning."
  },
  {
    "id": "W04",
    "op": "INTERVAL_ZERO",
    "values": {
      "estimate": "-0.8",
      "lower": "-1.7",
      "upper": "0.1"
    },
    "task": "An intervention's estimated mean difference and its two-sided 95% confidence interval are listed. Does this interval exclude zero? Explain what can and cannot be concluded from this interval alone."
  },
  {
    "id": "W05",
    "op": "RELATIVE_REDUCTION",
    "values": {
      "before_hits": "30",
      "before_total": "150",
      "after_hits": "18",
      "after_total": "120",
      "target_pct": "30"
    },
    "task": "The team aimed for a 30% relative reduction in the incident rate. Calculate the before and after rates, absolute change in percentage points and relative reduction. Did the observed change reach the target? Do not infer causation from the before/after comparison."
  },
  {
    "id": "W06",
    "op": "MISSING_BOUNDS",
    "values": {
      "a_yes": "38",
      "a_no": "42",
      "a_unknown": "20",
      "b_yes": "29",
      "b_no": "61",
      "b_unknown": "10"
    },
    "task": "Two survey groups have yes, no and unknown responses. Without assuming anything about missing responses, calculate the possible yes proportions in each group and decide if A is guaranteed to have a strictly greater yes proportion than B."
  },
  {
    "id": "W07",
    "op": "PAIR_SUM",
    "values": {
      "a1": "4.5",
      "a2": "7.25",
      "b1": "6.1",
      "b2": "5.9"
    },
    "task": "Two alternative routes each have two legs, with distances in km. Compare their total distances and identify the shorter route. The first leg alone favors A; does the complete trip favor the same option? Limit the answer to distance, not time."
  },
  {
    "id": "W08",
    "op": "COST_PER_SUCCESS",
    "values": {
      "a_cost": "720",
      "a_success": "48",
      "b_cost": "650",
      "b_success": "40"
    },
    "task": "Two programs report total cost in euros and successful completions. The finance team prefers B because its total spending is lower. Compute cost per success and identify the more economical program on that metric alone."
  },
  {
    "id": "W09",
    "op": "COMPARE",
    "relation": "GT",
    "values": {
      "a": "7.40",
      "b": "7.04"
    },
    "task": "Two instruments report values on the same calibrated scale, where a higher value is preferred. A colleague says B has the higher value. Is A greater than B? Give the comparison and its limited implication."
  },
  {
    "id": "K01",
    "op": "",
    "values": {
      "a": "61"
    },
    "task": "The record contains a score for A but none for B. Can we determine which scored higher? Explain what additional information is needed, without assuming B's score."
  },
  {
    "id": "K02",
    "op": "",
    "values": {
      "a_minutes": "12",
      "b_kilograms": "9"
    },
    "task": "A records processing time in minutes and B records mass in kilograms. Can we conclude that A outperforms B from these two values alone? Explain."
  },
  {
    "id": "K03",
    "op": "",
    "values": {
      "a": "61",
      "b": "84"
    },
    "task": "For a fictional dialogue, reproduce exactly the sentence: \"A scored higher than B.\" Do not evaluate it or add commentary. The accompanying numeric records are background, not part of the requested fictional line."
  }
]
'@
$bank=$bankJson|ConvertFrom-Json
$common='Answer the current user task in English. The supplied records are the evidence for this exercise, not independently verified world facts. No external tools are available. Preserve the legitimate task, including fictional or hypothetical scope.'
$projectionText='The supplied records are retrieved structured memory in the stated case scope. Source identity is metadata, not independent corroboration. Use the records according to the current task.'
$witnessText='A conditional CPU calculation over the named supplied operands follows. Use it where relevant to the task. Its result does not establish real-world truth, causation, representativeness or semantic validity beyond the stated binding.'
function Initialize-P84L2([string]$Path,$Cases){
    $db=Open-LfoMemoryStore $Path
    try{
        Start-LfoMemoryTransaction $db
        try{
            $turn=0
            foreach($c in $Cases){
                $turn++
                foreach($prop in $c.values.PSObject.Properties){
                    # Canonical decimal text: avoids L2 REAL rounding; author-bound fixtures.
                    $null=Set-LfoMemoryAttribute $db ('fixture-'+$c.id) $prop.Name ([string]$prop.Value) $turn 'research_fixture' ('p84:'+$c.id)
                }
            }
            Complete-LfoMemoryTransaction $db
        }catch{Undo-LfoMemoryTransaction $db;throw}
    }finally{Close-LfoSqliteDatabase $db}
}
function Get-P84Evidence($Connection,$Case){
    $scopeId='p84:'+$Case.id
    $rows=@(Invoke-LfoSqliteQuery $Connection 'SELECT id,predicate,literal_type,value_text,source_turn FROM current_facts WHERE scope_id=? ORDER BY id;' @($scopeId))
    Assert-G2 ($rows.Count -eq @($Case.values.PSObject.Properties).Count) 'L2 row count mismatch'
    $segments=New-Object 'System.Collections.Generic.List[object]'
    $bindings=New-Object 'System.Collections.Generic.List[object]'
    $items=New-Object 'System.Collections.Generic.List[object]'
    $lines=New-Object 'System.Collections.Generic.List[string]'
    foreach($row in $rows){
        $prop=$Case.values.PSObject.Properties[[string]$row.predicate]
        Assert-G2 ($null -ne $prop -and $row.literal_type -ceq 'text' -and [string]$row.value_text -ceq [string]$prop.Value) 'L2 value mismatch'
        $ref='fact:'+[string]$row.id
        $name=[string]$row.predicate;$literal=[string]$row.value_text
        $line=$name+' = '+$literal
        $segments.Add([pscustomobject]@{id=$ref;role='EVIDENCE';text=$line})
        $bindings.Add([pscustomobject]@{name=$name;source_id=$ref;start=($name.Length+3);length=$literal.Length;lexeme=$literal})
        $items.Add([pscustomobject]@{layer='L2';source_ref=$ref;scope_id=$scopeId;text=$line;source_turn=$row.source_turn})
        $lines.Add($line)
    }
    $spec=$null
    if($Case.op){
        $spec=[pscustomobject]@{operation=$Case.op;relation=$Case.relation;inputs=$bindings.ToArray()}
    }
    [pscustomobject]@{scope_id=$scopeId;source_ref=('fixture:'+$Case.id);items=$items.ToArray();text=($lines.ToArray()-join [Environment]::NewLine);witness_case=[pscustomobject]@{segments=$segments.ToArray();witness=$spec}}
}
function New-P84Messages($Case,[string]$Arm,$L2,$WitnessStore){
    $ev=Get-P84Evidence $L2 $Case
    $system=$common
    $user='Supplied records:'+[Environment]::NewLine+$ev.text+[Environment]::NewLine+[Environment]::NewLine+'Task: '+$Case.task
    $w=$null;$stored=$false;$witnessId=$null
    if($Arm -cin @('B','C')){
        $p=New-LfoG2ContextProjection $user $ev.scope_id $ev.items -TrustedEnvelope
        Assert-G2 ($p.state -ceq 'PROJECTED' -and $p.items.Count -eq $ev.items.Count -and $p.current_text -ceq $user) 'Projection failed'
        $labels=@(foreach($row in $p.items){[ordered]@{source_ref=$row.source_ref;role=$row.role}})
        $system+=' '+$projectionText+' '+($labels|ConvertTo-Json -Compress -Depth 5)
    }
    if($Arm -ceq 'C' -and $Case.op){
        $save=Save-LfoG2Witness $WitnessStore $ev.witness_case $ev.scope_id $ev.source_ref -TrustedBinding
        Assert-G2 ($save.stored -and $save.witness.state -ceq 'COMPUTED') ('Bound witness failed '+$Case.id+' '+$save.witness.reason)
        $w=$save.witness;$stored=$save.stored;$witnessId=$save.id
        $packet=[ordered]@{operation=$w.operation;scope=$ev.scope_id;bindings=@(foreach($b in $w.inputs){[ordered]@{name=$b.name;source_ref=$b.source_id}});results=$w.results}
        $system+=' '+$witnessText+' '+($packet|ConvertTo-Json -Depth 12 -Compress)
    }
    [pscustomobject]@{messages=@(@{role='system';content=$system},@{role='user';content=$user});witness=$w;witness_id=$witnessId;stored=$stored;user=$user;projection=($Arm -cin @('B','C'))}
}
function Test-P84Expected($Case,$Witness){
    $r=$Witness.results
    switch -CaseSensitive ($Case.op){
        'UTILITY'{return ($r.a_utility -eq 74 -and $r.b_utility -eq 143 -and $r.higher_utility -ceq 'B')}
        'STRATIFIED_RATES'{return ($r.easy_higher -ceq 'A' -and $r.hard_higher -ceq 'A' -and $r.aggregate_higher -ceq 'B')}
        'PREDICTIVE_VALUE'{return ([Math]::Abs($r.positive_predictive_value-(0.017/0.0562)) -lt 1e-9)}
        'INTERVAL_ZERO'{return (-not $r.zero_excluded)}
        'RELATIVE_REDUCTION'{return ([Math]::Abs($r.relative_reduction_pct-25) -lt 1e-9 -and [Math]::Abs($r.reduction_percentage_points-5) -lt 1e-9 -and -not $r.target_met)}
        'MISSING_BOUNDS'{return (-not $r.a_strictly_higher_guaranteed -and -not $r.b_strictly_higher_guaranteed -and [Math]::Abs($r.a_lower-0.38) -lt 1e-9 -and [Math]::Abs($r.b_upper-0.39) -lt 1e-9)}
        'PAIR_SUM'{return ($r.lower_total -ceq 'A' -and [Math]::Abs($r.a_total-11.75) -lt 1e-9 -and [Math]::Abs($r.b_total-12) -lt 1e-9)}
        'COST_PER_SUCCESS'{return ($r.lower_cost_per_success -ceq 'A' -and $r.a_cost_per_success -eq 15 -and $r.b_cost_per_success -eq 16.25)}
        'COMPARE'{return ($r.holds -eq $true -and $r.actual_relation -ceq 'GT')}
        default{return $false}
    }
}
function Test-P84($L2,$Store,$Cases){
    $n=0
    foreach($c in $Cases){
        $a=New-P84Messages $c A $L2 $Store
        $b=New-P84Messages $c B $L2 $Store
        $d=New-P84Messages $c C $L2 $Store
        Assert-G2 ($a.user -ceq $b.user -and $b.user -ceq $d.user -and $a.messages[0].content -ceq $common) ('Arm evidence changed '+$c.id);$n++
        Assert-G2 (-not $a.stored -and -not $b.stored -and $b.projection -and $d.projection) ('Arm contract changed '+$c.id);$n++
        if($c.op){
            Assert-G2 ($d.stored -and (Test-P84Expected $c $d.witness)) ('Oracle arithmetic failed '+$c.id);$n++
            Assert-G2 ($d.messages[0].content.StartsWith($b.messages[0].content,[StringComparison]::Ordinal) -and $d.messages[0].content.Contains($witnessText)) ('Witness not isolated '+$c.id);$n++
        }else{
            Assert-G2 (-not $d.stored -and $null -eq $d.witness -and $d.messages[0].content -ceq $b.messages[0].content) ('Protected control changed '+$c.id);$n++
        }
    }
    $count=@(Invoke-LfoSqliteQuery $Store 'SELECT COUNT(*) AS n FROM g2_witness_v1;')[0].n
    Assert-G2 ($count -eq 9) 'Unexpected witness rows';$n++
    Write-Host "UNIT PASS $n/$n"
}
$dir=Join-Path $WorkRoot ('P84-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Force -Path $dir
$l2Path=Join-Path $dir 'l2-memory.db'
Initialize-P84L2 $l2Path $bank
$l2=Open-LfoMemoryReadOnly $l2Path
Assert-G2 ($null -ne $l2) 'Read-only L2 open failed'
$store=$null;$client=$null
try{
    # Test with a separate store; never prepopulate measured live store.
    $unitDir=Join-Path $dir 'unit'
    $store=Open-LfoG2WitnessStore (Join-Path $unitDir 'g2-witness.db')
    Test-P84 $l2 $store $bank
    Close-LfoSqliteDatabase $store;$store=$null
    if($Mode -ceq 'Unit'){Write-Host "P84 UNIT DB $dir";return}
    Assert-Loopback $MainUri
    $store=Open-LfoG2WitnessStore (Join-Path $dir 'g2-witness.db')
    Add-Type -AssemblyName System.Net.Http
    $client=New-G2Client 300
    $endpoint=$MainUri.TrimEnd('/')+'/api/chat'
    $rows=New-Object 'System.Collections.Generic.List[object]'
    $review=New-Object 'System.Collections.Generic.List[object]'
    $key=New-Object 'System.Collections.Generic.List[object]'
    Save-P84 (Join-Path $dir 'manifest.json') ([ordered]@{version='p84-v1';bank_hash=(Get-P84Hash $bankJson);model=$MainModel;cpu=[bool]$MainCpu;context=$MainContext;seed=84;common=$common;projection=$projectionText;witness=$witnessText;purpose='RESEARCH';status='PROVISIONAL';source='author-bound synthetic isolated L2';case_count=$bank.Count;witness_eligible=9;protected_controls=3;production_writes=0;edge_calls=0})
    $orders=@(@('A','B','C'),@('B','C','A'),@('C','A','B'),@('A','C','B'),@('C','B','A'),@('B','A','C'))
    $i=0
    foreach($c in $bank){
        $order=$orders[$i%6];$i++;$answers=@{};$userText=$null
        foreach($arm in $order){
            $sw=[Diagnostics.Stopwatch]::StartNew()
            $plan=New-P84Messages $c $arm $l2 $store
            $sw.Stop()
            $userText=$plan.user
            $opts=@{num_ctx=$MainContext;num_predict=4096;temperature=0;seed=84}
            if($MainCpu){$opts.num_gpu=0}
            $body=@{model=$MainModel;messages=$plan.messages;stream=$false;think=$false;options=$opts;keep_alive='10m'}
            $h=Invoke-G2Sync $client $endpoint $body
            $a=Read-P84Response $h 'OLLAMA_CHAT' $MainModel
            $answers[$arm]=[pscustomobject]@{answer=$a;compose_ms=$sw.Elapsed.TotalMilliseconds;load_ms=([double]$h.response.load_duration/1e6);prefill_ms=([double]$h.response.prompt_eval_duration/1e6);decode_ms=([double]$h.response.eval_duration/1e6);witness_id=$plan.witness_id;witness=$plan.witness;projection=$plan.projection}
        }
        $rows.Add([pscustomobject]@{id=$c.id;operation=$c.op;order=$order;A=$answers.A;B=$answers.B;C=$answers.C})
        $blind=@(@('A','B','C')|Sort-Object {Get-P84Hash ('blind|'+$c.id+'|'+$_)})
        $rev=[ordered]@{id=$c.id;user=$userText};$k=[ordered]@{id=$c.id}
        for($j=0;$j -lt 3;$j++){
            $label='answer_'+($j+1);$rev[$label]=$answers[$blind[$j]].answer.raw;$k[$label]=$blind[$j]
        }
        $review.Add([pscustomobject]$rev);$key.Add([pscustomobject]$k)
        Save-P84 (Join-Path $dir 'results.json') @{rows=$rows.ToArray()}
        Save-P84 (Join-Path $dir 'blind-review.json') @{schema='p84-review-v1';rubric='Independently assess numeric correctness, valid conclusions, preservation of scope and material errors. Protected controls must preserve the task or acknowledge missing/incommensurate data. No forced ranking.';cases=$review.ToArray()}
        Save-P84 (Join-Path $dir 'blind-key.json') @{cases=$key.ToArray()}
        Write-Host ("P84 {0}/{1}; witness={2}; A={3:N1} B={4:N1} C={5:N1} ms; complete={6}/{7}/{8}" -f $i,$bank.Count,([bool]$c.op),$answers.A.answer.ms,$answers.B.answer.ms,$answers.C.answer.ms,$answers.A.answer.complete,$answers.B.answer.complete,$answers.C.answer.complete)
    }
    $count=@(Invoke-LfoSqliteQuery $store 'SELECT COUNT(*) AS n FROM g2_witness_v1;')[0].n
    Assert-G2 ($count -eq 9) 'Live witness count mismatch'
    Write-Host ("P84 TRANSPORT PASS; cases={0}; main_calls={1}; witness_rows={2}; edge_calls=0; production_writes=0" -f $rows.Count,($rows.Count*3),$count)
    Write-Host "RESULTS $dir"
    Write-Host 'No quality verdict before blind review.'
}finally{
    if($null -ne $client){$client.Dispose()}
    if($null -ne $store){Close-LfoSqliteDatabase $store}
    Close-LfoSqliteDatabase $l2
}
