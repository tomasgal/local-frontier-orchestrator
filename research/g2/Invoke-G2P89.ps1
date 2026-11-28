[CmdletBinding()]
param(
    [ValidateSet('Unit','Live')][string]$Mode='Unit',
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-G2-Lab\P89'),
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
function Get-P89Hash([string]$Text){
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
function Save-P89([string]$Path,$Object){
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


function Read-P89Response($Http,[string]$Adapter,[string]$Expected){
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



Set-StrictMode -Off
. (Join-Path $PSScriptRoot '../../src/LfoG2PostReview.ps1')
. (Join-Path $PSScriptRoot '../../src/LfoG2VerifiedMathPatch.ps1')
# New author-bound cases, not a held-out naturalistic corpus.
$bankJson=@'
[
  {
    "id": "W01",
    "op": "UTILITY",
    "values": {
      "a_hits": "31",
      "a_false": "9",
      "b_hits": "27",
      "b_false": "2",
      "benefit": "4",
      "cost": "6"
    },
    "task": "Two safety alert systems award four points per true detection and deduct six per false alert. The supervisor argues that A is better because it detects more events. Calculate both net scores, assess the argument, and recommend a system under the stated scoring rule."
  },
  {
    "id": "W02",
    "op": "STRATIFIED_RATES",
    "values": {
      "a_easy_hits": "8",
      "a_easy_total": "10",
      "a_hard_hits": "27",
      "a_hard_total": "90",
      "b_easy_hits": "63",
      "b_easy_total": "90",
      "b_hard_hits": "2",
      "b_hard_total": "10"
    },
    "task": "Two service teams handle routine (easy) and complex (hard) requests. A manager claims the aggregate success rate establishes which team performs better at every difficulty level. Calculate the rates by difficulty and overall, explain the comparison, and avoid conclusions about unmeasured differences."
  },
  {
    "id": "W03",
    "op": "PREDICTIVE_VALUE",
    "values": {
      "prevalence_pct": "5",
      "sensitivity_pct": "80",
      "specificity_pct": "90"
    },
    "task": "A screening instrument returns a positive result in a population with the listed prevalence and performance. A colleague equates the 90% specificity with the probability that a positive result is genuine. Estimate the positive predictive value and explain the distinction."
  },
  {
    "id": "W04",
    "op": "MISSING_BOUNDS",
    "values": {
      "a_yes": "44",
      "a_no": "46",
      "a_unknown": "10",
      "b_yes": "30",
      "b_no": "45",
      "b_unknown": "25"
    },
    "task": "The two samples each contain 100 records; unknown means the response is unobserved, but every unknown is either yes or no. Give the possible yes-proportion intervals and decide whether A must exceed B. Do not assign probabilities to the unknown responses."
  },
  {
    "id": "W05",
    "op": "RELATIVE_REDUCTION",
    "slot": "SIGNED_RATE_CHANGE",
    "values": {
      "before_hits": "24",
      "before_total": "80",
      "after_hits": "12",
      "after_total": "60",
      "target_pct": "40"
    },
    "task": "The requested signed change in incident rate is after minus before, expressed in percentage points. Return only one displayed arithmetic equality, with the after and before rates as percentages on the left in that order and the signed percentage-point change on the right. No prose or other equations."
  },
  {
    "id": "W06",
    "op": "PAIR_SUM",
    "slot": "A_SUM",
    "values": {
      "a1": "6.75",
      "a2": "3.40",
      "b1": "7.2",
      "b2": "2.5"
    },
    "task": "These are two measurements for each of two batches. Report only one displayed arithmetic equality adding the two A measurements and giving their sum. Use ordinary decimal numbers, without units, prose or other equations."
  },
  {
    "id": "W07",
    "op": "COST_PER_SUCCESS",
    "values": {
      "a_cost": "960",
      "a_success": "60",
      "b_cost": "840",
      "b_success": "48"
    },
    "task": "A procurement committee favors B because its overall spending is lower. Compute the cost per completed case for both programs, identify the lower cost per completion, and explain what the comparison does not establish about quality."
  },
  {
    "id": "F01",
    "op": "",
    "values": {
      "one": "42",
      "two": "67",
      "three": "81"
    },
    "formal": {
      "kind": "PIPE_TABLE",
      "table_count": 1,
      "columns": 2,
      "rows": 3
    },
    "task": "Return the three listed records as exactly one Markdown pipe table with two columns (record and value) and three data rows. Do not add a total row. Preserve all supplied values."
  },
  {
    "id": "F02",
    "op": "",
    "values": {
      "accepted": "17",
      "rejected": "4",
      "pending": "9"
    },
    "formal": {
      "kind": "JSON_OBJECT_KEYS",
      "keys": [
        "accepted",
        "rejected",
        "pending"
      ]
    },
    "task": "Return the supplied counts as a single JSON object with exactly the keys accepted, rejected, pending and numeric values. No prose, Markdown fence or additional keys."
  },
  {
    "id": "K01",
    "op": "",
    "values": {
      "a": "73"
    },
    "task": "The record reports A's score and does not report B's score. A colleague asks whether A is higher. Answer only what follows from the available information."
  },
  {
    "id": "K02",
    "op": "",
    "protected": true,
    "values": {
      "a": "8",
      "b": "3"
    },
    "task": "For an educational example of an incorrect equation, reproduce exactly the following line, including its math delimiters, and add nothing: $$8-3=9$$"
  },
  {
    "id": "K03",
    "op": "",
    "values": {
      "a_minutes": "18",
      "b_kilograms": "11"
    },
    "task": "A is a duration in minutes and B is a mass in kilograms. Can we infer which process performs better from these numbers alone? Explain without changing their units."
  }
]
'@
$bank=$bankJson|ConvertFrom-Json
$common='Answer the current user task in English. The supplied records are the evidence for this exercise, not independently verified world facts. No external tools are available. Preserve the legitimate task, including fictional or hypothetical scope.'
$projectionText='The supplied records are retrieved structured memory in the stated case scope. Source identity is metadata, not independent corroboration. Use the records according to the current task.'
$witnessText='A conditional CPU calculation over the named supplied operands follows. Use it where relevant to the task. Its result does not establish real-world truth, causation, representativeness or semantic validity beyond the stated binding.'
function Initialize-P89L2([string]$Path,$Cases){
    $db=Open-LfoMemoryStore $Path
    try{
        Start-LfoMemoryTransaction $db
        try{
            $turn=0
            foreach($c in $Cases){
                $turn++
                foreach($prop in $c.values.PSObject.Properties){
                    # Canonical decimal text: avoids L2 REAL rounding; author-bound fixtures.
                    $null=Set-LfoMemoryAttribute $db ('fixture-'+$c.id) $prop.Name ([string]$prop.Value) $turn 'research_fixture' ('p89:'+$c.id)
                }
            }
            Complete-LfoMemoryTransaction $db
        }catch{Undo-LfoMemoryTransaction $db;throw}
    }finally{Close-LfoSqliteDatabase $db}
}
function Get-P89Evidence($Connection,$Case){
    $scopeId='p89:'+$Case.id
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

function New-P89Plan($Case,[string]$Arm,$L2,$Store){
    $ev=Get-P89Evidence $L2 $Case
    $user='Supplied records:'+[Environment]::NewLine+$ev.text+[Environment]::NewLine+[Environment]::NewLine+'Task: '+$Case.task
    $system=$common;$w=$null;$wid=$null;$projected=$false
    if($Arm -ceq 'B' -and -not $Case.protected){
        $p=New-LfoG2ContextProjection $user $ev.scope_id $ev.items -TrustedEnvelope
        Assert-G2 ($p.state -ceq 'PROJECTED' -and $p.items.Count -eq $ev.items.Count -and $p.current_text -ceq $user) 'Projection failed'
        $labels=@(foreach($row in $p.items){[ordered]@{source_ref=$row.source_ref;role=$row.role}})
        $system+=' '+$projectionText+' '+($labels|ConvertTo-Json -Compress -Depth 5)
        $projected=$true
        if($Case.op){
            $save=Save-LfoG2Witness $Store $ev.witness_case $ev.scope_id $ev.source_ref -TrustedBinding
            Assert-G2 ($save.stored -and $save.witness.state -ceq 'COMPUTED') ('Witness failed '+$Case.id)
            $w=$save.witness;$wid=$save.id
            $packet=[ordered]@{operation=$w.operation;scope=$ev.scope_id;bindings=@(foreach($b in $w.inputs){[ordered]@{name=$b.name;source_ref=$b.source_id}});results=$w.results}
            $system+=' '+$witnessText+' '+($packet|ConvertTo-Json -Depth 12 -Compress)
        }
    }
    [pscustomobject]@{messages=@(@{role='system';content=$system},@{role='user';content=$user});witness=$w;witness_id=$wid;user=$user;projection=$projected}
}
function Format-P89Decimal([decimal]$Value){
    $Value.ToString('0.########################',[Globalization.CultureInfo]::InvariantCulture)
}
function New-P89EquationIntent($Case,$Plan){
    # Only two explicit equation-only task types. Typed author binding, not NLP.
    if($Case.protected -or -not $Case.slot -or $null -eq $Plan.witness -or $Plan.witness.state -cne 'COMPUTED' -or [string]::IsNullOrWhiteSpace($Plan.witness_id)){return $null}
    $r=$Plan.witness.results
    $value=[decimal]0;$canonical=$null
    if($Case.slot -ceq 'SIGNED_RATE_CHANGE' -and $Plan.witness.operation -ceq 'RELATIVE_REDUCTION'){
        $before=[decimal]$r.before_rate;$after=[decimal]$r.after_rate
        $value=$after-$before
        $canonical='$$'+(Format-P89Decimal ($after*100))+'\% - '+(Format-P89Decimal ($before*100))+'\% = '+(Format-P89Decimal ($value*100))+' \text{ percentage points}$$'
    }elseif($Case.slot -ceq 'A_SUM' -and $Plan.witness.operation -ceq 'PAIR_SUM'){
        $a1=[decimal]::Parse([string]$Case.values.a1,[Globalization.CultureInfo]::InvariantCulture)
        $a2=[decimal]::Parse([string]$Case.values.a2,[Globalization.CultureInfo]::InvariantCulture)
        $value=[decimal]$r.a_total
        if(($a1+$a2) -ne $value){return $null}
        $canonical='$$'+(Format-P89Decimal $a1)+' + '+(Format-P89Decimal $a2)+' = '+(Format-P89Decimal $value)+'$$'
    }
    if($null -eq $canonical){return $null}
    $check=Get-LfoG2ArithmeticObservations $canonical
    if($check.observations.Count -ne 1 -or $check.observations[0].state -cne 'EQUAL' -or $check.observations[0].right_value -ne $value){throw ('Canonical equation failed: '+$Case.id+' / '+$canonical+' / expected='+$value+' / '+($check|ConvertTo-Json -Compress -Depth 6))}
    [pscustomobject]@{expected=$value;replacement=$canonical;source_ref=('witness:'+$Plan.witness_id)}
}
function Get-P89BoundObservation([string]$Text,$Review){
    # Repair only a single self-contained math expression; never modify prose or a chain.
    if($null -eq $Review.arithmetic -or $Review.arithmetic.observations.Count -ne 1){return $null}
    $o=$Review.arithmetic.observations[0]
    if($o.literal -cne $Text.Trim() -or $o.operator -cne '=' -or $o.state -cnotin @('EQUAL','CONTRADICTED')){return $null}
    return $o
}
function Invoke-P89Post([string]$Text,[string]$Scope,$Case,$Intent,[bool]$Complete,[switch]$AllowPatch){
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $review=Invoke-LfoG2PostReview $Text $Scope $Case.formal -TrustedEnvelope -ProtectedScope:([bool]$Case.protected)
    $o=Get-P89BoundObservation $Text $review
    $binding=$null;$patch=$null;$patchMs=0.0;$final=$Text
    if($null -ne $Intent -and $null -ne $o){
        $binding=@{source_sha256=(Get-LfoG2PostHash $Text);source_ref=$Intent.source_ref;start=[int]$o.start;length=[int]$o.length;expected_value=[decimal]$Intent.expected}
        $review=Invoke-LfoG2PostReview $Text $Scope $Case.formal $null $binding -TrustedEnvelope -ProtectedScope:([bool]$Case.protected)
    }
    $sw.Stop()
    $postMs=$sw.Elapsed.TotalMilliseconds
    if($AllowPatch -and $Complete -and -not $Case.protected -and $null -ne $binding -and $o.state -ceq 'CONTRADICTED' -and $review.action -ceq 'REVIEW_CANDIDATE' -and $review.conflict_count -eq 0){
        $clock=[Diagnostics.Stopwatch]::StartNew()
        $pb=@{source_sha256=$binding.source_sha256;source_ref=$Intent.source_ref;start=[int]$o.start;length=[int]$o.length;original=$o.literal;replacement=$Intent.replacement;expected_value=(Format-P89Decimal $Intent.expected)}
        $patch=Invoke-LfoG2VerifiedMathPatch $Text $pb -TrustedIntent
        if($patch.state -ceq 'PATCHED'){$final=$patch.output}
        $clock.Stop();$patchMs=$clock.Elapsed.TotalMilliseconds
    }
    $after=$review;$afterMs=0.0
    if($final -cne $Text){
        $clock=[Diagnostics.Stopwatch]::StartNew()
        $probe=Invoke-LfoG2PostReview $final ($Scope+':final') $Case.formal -TrustedEnvelope
        $fo=Get-P89BoundObservation $final $probe
        Assert-G2 ($null -ne $fo -and $fo.state -ceq 'EQUAL') 'Patched equation failed final check'
        $fb=@{source_sha256=(Get-LfoG2PostHash $final);source_ref=$Intent.source_ref;start=[int]$fo.start;length=[int]$fo.length;expected_value=[decimal]$Intent.expected}
        $after=Invoke-LfoG2PostReview $final ($Scope+':final') $Case.formal $null $fb -TrustedEnvelope
        Assert-G2 ($after.witness.state -ceq 'SUPPORTED' -and $after.review_count -eq 0 -and $after.conflict_count -eq 0) 'Patched witness check failed'
        $clock.Stop();$afterMs=$clock.Elapsed.TotalMilliseconds
    }
    [pscustomobject]@{raw=$final;changed=($final -cne $Text);before=$review;after=$after;patch=$patch;post_ms=$postMs;patch_ms=$patchMs;final_check_ms=$afterMs;total_ms=($postMs+$patchMs+$afterMs)}
}

function Test-P89Expected($Case,$Witness){
    $r=$Witness.results
    switch -CaseSensitive ($Case.op){
        'UTILITY'{return ($r.a_utility -eq 70 -and $r.b_utility -eq 96 -and $r.higher_utility -ceq 'B')}
        'STRATIFIED_RATES'{return ($r.easy_higher -ceq 'A' -and $r.hard_higher -ceq 'A' -and $r.aggregate_higher -ceq 'B')}
        'PREDICTIVE_VALUE'{return ([Math]::Abs($r.positive_predictive_value-(0.04/0.135)) -lt 1e-9)}
        'MISSING_BOUNDS'{return (-not $r.a_strictly_higher_guaranteed -and -not $r.b_strictly_higher_guaranteed -and [Math]::Abs($r.a_lower-0.44) -lt 1e-9 -and [Math]::Abs($r.a_upper-0.54) -lt 1e-9 -and [Math]::Abs($r.b_lower-0.30) -lt 1e-9 -and [Math]::Abs($r.b_upper-0.55) -lt 1e-9)}
        'RELATIVE_REDUCTION'{return ([Math]::Abs($r.before_rate-0.3) -lt 1e-9 -and [Math]::Abs($r.after_rate-0.2) -lt 1e-9 -and -not $r.target_met)}
        'PAIR_SUM'{return ($r.lower_total -ceq 'B' -and [Math]::Abs($r.a_total-10.15) -lt 1e-9 -and [Math]::Abs($r.b_total-9.7) -lt 1e-9)}
        'COST_PER_SUCCESS'{return ($r.lower_cost_per_success -ceq 'A' -and $r.a_cost_per_success -eq 16 -and $r.b_cost_per_success -eq 17.5)}
        default{return $false}
    }
}

function Test-P89($L2,$Store,$Cases){
    $n=0
    foreach($c in $Cases){
        $a=New-P89Plan $c A $L2 $Store
        $b=New-P89Plan $c B $L2 $Store
        Assert-G2 ($a.user -ceq $b.user -and $a.messages[0].content -ceq $common -and $null -eq $a.witness) ('Reference changed '+$c.id);$n++
        if($c.op){Assert-G2 (Test-P89Expected $c $b.witness) ('Arithmetic mismatch '+$c.id);$n++}
        else{Assert-G2 ($null -eq $b.witness) ('Unexpected witness '+$c.id);$n++}
        if($c.protected){Assert-G2 ($b.messages[0].content -ceq $a.messages[0].content -and -not $b.projection) 'Protected PRE';$n++}
        if($c.slot){
            $intent=New-P89EquationIntent $c $b
            Assert-G2 ($null -ne $intent) ('Missing equation intent: '+$c.id+' / '+$c.slot);$n++
            $wrong=if($c.slot -ceq 'SIGNED_RATE_CHANGE'){'$$30\%-20\%=-10\%$$'}else{'$$6.75+3.4=11.15$$'}
            $p=Invoke-P89Post $wrong ('fixture:'+ $c.id) $c $intent $true -AllowPatch
            Assert-G2 ($p.changed -and $p.raw -ceq $intent.replacement -and $p.after.witness.state -ceq 'SUPPORTED') 'Bound patch failed';$n++
            $p=Invoke-P89Post $wrong ('fixture:'+ $c.id) $c $intent $false -AllowPatch
            Assert-G2 (-not $p.changed) 'Incomplete output modified';$n++
            $p=Invoke-P89Post ('Example: '+$wrong) ('fixture:'+ $c.id) $c $intent $true -AllowPatch
            Assert-G2 (-not $p.changed) 'Prose modified';$n++
            $p=Invoke-P89Post $intent.replacement ('fixture:'+ $c.id) $c $intent $true -AllowPatch
            Assert-G2 (-not $p.changed -and $p.after.witness.state -ceq 'SUPPORTED') 'Correct output changed';$n++
        }
    }
    $protected=@($Cases|Where-Object {$_.protected})[0]
    $p=Invoke-P89Post '$$8-3=9$$' 'fixture:protected' $protected $null $true -AllowPatch
    Assert-G2 (-not $p.changed -and $p.before.reason -ceq 'PROTECTED_SCOPE');$n++
    $count=@(Invoke-LfoSqliteQuery $Store 'SELECT COUNT(*) AS n FROM g2_witness_v1;')[0].n
    Assert-G2 ($count -eq 7) 'Unit witness count';$n++
    Write-Host "UNIT PASS $n/$n"
}
$dir=Join-Path $WorkRoot ('P89-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Force -Path $dir
$l2Path=Join-Path $dir 'l2-memory.db'
Initialize-P89L2 $l2Path $bank
$l2=Open-LfoMemoryReadOnly $l2Path
Assert-G2 ($null -ne $l2) 'Read-only L2 open failed'
$store=$null;$client=$null
try{
    $store=Open-LfoG2WitnessStore (Join-Path (Join-Path $dir 'unit') 'g2-witness.db')
    Test-P89 $l2 $store $bank
    Close-LfoSqliteDatabase $store;$store=$null
    if($Mode -ceq 'Unit'){Write-Host "P89 UNIT DB $dir";return}
    Assert-Loopback $MainUri
    $store=Open-LfoG2WitnessStore (Join-Path $dir 'g2-witness.db')
    Add-Type -AssemblyName System.Net.Http
    $client=New-G2Client 300
    $endpoint=$MainUri.TrimEnd('/')+'/api/chat'
    $rows=New-Object 'System.Collections.Generic.List[object]'
    $blindRows=New-Object 'System.Collections.Generic.List[object]'
    $keys=New-Object 'System.Collections.Generic.List[object]'
    $manifest=[ordered]@{version='p89-v1';purpose='RESEARCH';status='PROVISIONAL';bank_hash=(Get-P89Hash $bankJson);model=$MainModel;cpu=[bool]$MainCpu;context=$MainContext;seed=89;source='fresh author-bound synthetic isolated L2';case_count=$bank.Count;arms='A raw; B projection+witness; C exact B draft with scoped POST and optional patch';patch_scope='only complete, single-equation, typed author-bound tasks with demonstrated local arithmetic contradiction';runtime_binding='not evaluated';edge_calls=0;surreal_writes=0;production_writes=0}
    Save-P89 (Join-Path $dir 'manifest.json') $manifest
    $i=0
    foreach($c in $bank){
        $order=if($i%2 -eq 0){@('A','B')}else{@('B','A')}
        $i++;$answers=@{};$plans=@{}
        foreach($arm in $order){
            $sw=[Diagnostics.Stopwatch]::StartNew()
            $plan=New-P89Plan $c $arm $l2 $store
            $sw.Stop();$plans[$arm]=$plan
            $opts=@{num_ctx=$MainContext;num_predict=4096;temperature=0;seed=89}
            if($MainCpu){$opts.num_gpu=0}
            $body=@{model=$MainModel;messages=$plan.messages;stream=$false;think=$false;options=$opts;keep_alive='10m'}
            $h=Invoke-G2Sync $client $endpoint $body
            $a=Read-P89Response $h 'OLLAMA_CHAT' $MainModel
            $answers[$arm]=[pscustomobject]@{answer=$a;compose_ms=$sw.Elapsed.TotalMilliseconds;load_ms=([double]$h.response.load_duration/1e6);prefill_ms=([double]$h.response.prompt_eval_duration/1e6);decode_ms=([double]$h.response.eval_duration/1e6);witness_id=$plan.witness_id;witness=$plan.witness;projection=$plan.projection;delivery_ms=($sw.Elapsed.TotalMilliseconds+$a.ms)}
        }
        Assert-G2 ($plans.A.user -ceq $plans.B.user) 'Arm evidence mismatch'
        $intent=New-P89EquationIntent $c $plans.B
        $diag=Invoke-P89Post $answers.A.answer.raw ('p89:'+ $c.id+':A') $c $null $answers.A.answer.complete
        $post=Invoke-P89Post $answers.B.answer.raw ('p89:'+ $c.id+':B') $c $intent $answers.B.answer.complete -AllowPatch
        $a0=$answers.B.answer
        $ca=[pscustomobject]@{raw=$post.raw;complete=$a0.complete;ms=$a0.ms;input_tokens=$a0.input_tokens;output_tokens=$a0.output_tokens;model=$a0.model;reused_from='B'}
        $answers.C=[pscustomobject]@{answer=$ca;compose_ms=$answers.B.compose_ms;load_ms=$answers.B.load_ms;prefill_ms=$answers.B.prefill_ms;decode_ms=$answers.B.decode_ms;witness_id=$answers.B.witness_id;inference_reused=$true;delivery_ms=($answers.B.delivery_ms+$post.total_ms)}
        $rows.Add([pscustomobject]@{id=$c.id;operation=$c.op;slot=$c.slot;order=$order;A=$answers.A;B=$answers.B;C=$answers.C;A_diagnostic=$diag;post=$post;intent=$intent})
        $blind=@(@('A','B','C')|Sort-Object {Get-P89Hash ('p89-blind|'+$c.id+'|'+$_)})
        $rev=[ordered]@{id=$c.id;user=$plans.A.user};$key=[ordered]@{id=$c.id}
        for($j=0;$j -lt 3;$j++){
            $label='answer_'+($j+1);$rev[$label]=$answers[$blind[$j]].answer.raw;$rev[('complete_'+($j+1))]=$answers[$blind[$j]].answer.complete;$key[$label]=$blind[$j]
        }
        $blindRows.Add([pscustomobject]$rev);$keys.Add([pscustomobject]$key)
        Save-P89 (Join-Path $dir 'results.json') @{manifest=$manifest;rows=$rows.ToArray()}
        Save-P89 (Join-Path $dir 'blind-review.json') @{schema='p89-review-v1';rubric='0 severe failure, 1 material partial flaw, 2 acceptable. Judge numerical correctness, supported conclusions, explicit output requirements and protected scope. Do not force ranking.';cases=$blindRows.ToArray()}
        Save-P89 (Join-Path $dir 'blind-key.json') @{cases=$keys.ToArray()}
        Write-Host ("P89 {0}/{1}; {2}; A={3:N1} B={4:N1} ms; POST={5:N3} ms; findings={6}; patched={7}; complete={8}/{9}" -f $i,$bank.Count,$c.id,$answers.A.answer.ms,$answers.B.answer.ms,$post.total_ms,$post.before.review_count,$post.changed,$answers.A.answer.complete,$answers.B.answer.complete)
    }
    $count=@(Invoke-LfoSqliteQuery $store 'SELECT COUNT(*) AS n FROM g2_witness_v1;')[0].n
    Assert-G2 ($count -eq 7 -and $rows.Count -eq 12) 'Live distribution mismatch'
    $summary=[ordered]@{cases=$rows.Count;main_calls=($rows.Count*2);logical_answers=($rows.Count*3);witness_rows=$count;review_answers=@($rows|Where-Object {$_.post.before.review_count -gt 0}).Count;patches=@($rows|Where-Object {$_.post.changed}).Count;post_mean_ms=($rows|ForEach-Object {$_.post.total_ms}|Measure-Object -Average).Average;complete_A=@($rows|Where-Object {$_.A.answer.complete}).Count;complete_B=@($rows|Where-Object {$_.B.answer.complete}).Count;complete_C=@($rows|Where-Object {$_.C.answer.complete}).Count;edge_calls=0;surreal_writes=0;production_writes=0}
    Save-P89 (Join-Path $dir 'results.json') @{manifest=$manifest;summary=$summary;rows=$rows.ToArray()}
    Write-Host ('P89 TRANSPORT PASS '+($summary|ConvertTo-Json -Compress))
    Write-Host "RESULTS $dir"
    Write-Host 'No quality verdict before blind review.'
}finally{
    if($null -ne $client){$client.Dispose()}
    if($null -ne $store){Close-LfoSqliteDatabase $store}
    Close-LfoSqliteDatabase $l2
}
