[CmdletBinding()]
param([ValidateSet('Unit','Live')][string]$Mode='Unit',
    [string]$WorkRoot='C:\Transfer\Export\LFO\P107',
    [string]$ReplayPath='C:\Transfer\Export\LFO\P106-results.json',
    [string]$MainUri='http://127.0.0.1:11434',
    [string]$Model='lfo-qwen3.5-35b-uma16k:latest',
    [ValidateRange(512,32768)][int]$Context=16384)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2ClaimOutput.ps1')
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$utf8=[Text.UTF8Encoding]::new($false)
function Save-P93($Path,$Object){[IO.File]::WriteAllText($Path,($Object|ConvertTo-Json -Depth 40),$utf8)}
function Assert-P93([bool]$Ok,[string]$Message){if(!$Ok){throw $Message}}
function New-P105InjectedDecision($C){
    $raw=[ordered]@{intent='MIXED';op=$C.operation;bind=$C.bind}|ConvertTo-Json -Depth 8 -Compress
    New-LfoG2ApplicabilityDecision -Request $C.request -Evidence @($C.evidence) -ScopeId ('p105:'+$C.id) -Raw $raw -Complete $true
}
$fresh=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P105_FRESH_BANK.json'))
$fresh=@($fresh)
Assert-P93 ($fresh.Count -eq 12 -and @($fresh.id|Sort-Object -Unique).Count -eq 12) 'Fresh bank mismatch'
$tests=New-Object 'System.Collections.Generic.List[object]'
function Check-P105([string]$Name,[bool]$Pass){$tests.Add([pscustomobject]@{name=$Name;pass=$Pass})}
foreach($c in $fresh){
    $d=New-P105InjectedDecision $c
    Check-P105 ($c.id+'/candidate') ($d.candidate -ceq 'D2B' -and $d.allowed_route -ceq 'D3' -and !$d.production_enabled)
    $p=New-LfoG2DeferredPacket $c.request @($c.evidence) $d
    Check-P105 ($c.id+'/packet') ($p.payload.records.Count -eq $c.evidence.Count -and $p.payload.candidate.bindings.Count -eq @($d.bindings).Count -and $p.data_sha256 -ceq (Get-LfoG2ConstructionHash $p.data))
}
$c=$fresh[0];$d=New-P105InjectedDecision $c;$p=New-LfoG2DeferredPacket $c.request @($c.evidence) $d
function New-P105Review([string]$Status,[string]$Source,[string]$Quote){
    @{status=$Status;source=$Source;quote=$Quote;reason='Fixture review.';interpretation='Fixture answer.'}|ConvertTo-Json -Compress
}
$a=Complete-LfoG2DeferredOutput $p 'Fixture answer.' $true 'BASELINE'
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'ACCEPT' '' '') $true 'DEFERRED'
Check-P105 'accept/same-data-and-output' ($a.release -and $b.release -and $a.output -ceq $b.output -and $b.data_sha256 -ceq $p.data_sha256)
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'CHALLENGE' 'e2' 'same currency') $true 'DEFERRED'
Check-P105 'challenge/suppresses-cpu-block' ($b.state -ceq 'INHIBITED' -and $b.reference_valid -and !$b.release -and $null -eq $b.data -and $b.output -ceq 'Fixture answer.')
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'UNCERTAIN' 'request' 'completed case') $true 'DEFERRED'
Check-P105 'uncertain/request-anchor' ($b.state -ceq 'INHIBITED' -and !$b.release)
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'CHALLENGE' 'e2' 'invented text') $true 'DEFERRED'
Check-P105 'invalid/false-anchor' ($b.state -ceq 'INVALID' -and !$b.release -and $null -eq $b.output)
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'CHALLENGE' 'e99' 'same currency') $true 'DEFERRED'
Check-P105 'invalid/unknown-record' ($b.state -ceq 'INVALID' -and !$b.release)
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'ACCEPT' 'e2' 'same currency') $true 'DEFERRED'
Check-P105 'invalid/accept-objection' ($b.state -ceq 'INVALID' -and !$b.release)
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'ACCEPT' '' '') $false 'DEFERRED'
Check-P105 'invalid/incomplete' ($b.state -ceq 'INVALID' -and !$b.release)
$b=Complete-LfoG2DeferredOutput $p '{"status":"ACCEPT"}' $true 'DEFERRED'
Check-P105 'invalid/schema' ($b.state -ceq 'INVALID' -and !$b.release)
$b=Complete-LfoG2DeferredOutput $p 'Model prose.' $false 'BASELINE'
Check-P105 'baseline/incomplete' ($b.state -ceq 'INVALID' -and !$b.release)
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'CHALLENGE' 'e2' 'same currency') $true 'DEFERRED'
Check-P105 'negative/anchored-but-spurious-objection-not-certified' ($b.state -ceq 'INHIBITED' -and $b.semantic_trust -ceq 'UNVERIFIED' -and !$b.production_enabled)
$c=$fresh[6];$d=New-P105InjectedDecision $c;$p=New-LfoG2DeferredPacket $c.request @($c.evidence) $d
$b=Complete-LfoG2DeferredOutput $p (New-P105Review 'ACCEPT' '' '') $true 'DEFERRED'
Check-P105 'negative/wrong-accept-not-certified' ($b.release -and $b.semantic_trust -ceq 'UNVERIFIED' -and $b.allowed_route -ceq 'D3' -and !$b.production_enabled)

$newBank=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P106_FRESH_BANK.json'))
$newBank=@($newBank)
Assert-P93 ($newBank.Count -eq 8 -and @($newBank.id|Sort-Object -Unique).Count -eq 8) 'P106 fresh bank mismatch'
foreach($c in $newBank){
    $d=New-P105InjectedDecision $c
    Check-P105 ($c.id+'/candidate') ($d.candidate -ceq 'D2B' -and !$d.production_enabled)
    $p=New-LfoG2DeferredPacket $c.request @($c.evidence) $d
    $q=New-LfoG2DeferredReviewPacket $p @($c.evidence)
    Check-P105 ($c.id+'/review-packet') ($q.payload.records.Count -eq $c.evidence.Count -and !$q.payload.Contains('candidate') -and $null -ne $q.payload.computed)
}
$c=$newBank[3];$d=New-P105InjectedDecision $c;$p=New-LfoG2DeferredPacket $c.request @($c.evidence) $d
function New-P106Review($Op,$Bind,[string]$Status='ACCEPT',[string]$Source='',[string]$Quote=''){
    [ordered]@{status=$Status;source=$Source;quote=$Quote;reason='Fixture reason.';interpretation='Fixture interpretation.';review_operation=$Op;review_bindings=$Bind}|ConvertTo-Json -Depth 8 -Compress
}
$raw=New-P106Review $c.operation $c.bind
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d $raw $true
Check-P105 'review/matching' ($x.release -and !$x.binding_conflict -and $x.data_sha256 -ceq $p.data_sha256)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d ($raw.Replace('"interpretation":','"interpretation ":')) $true
Check-P105 'review/normalize' ($x.release -and $x.normalized_keys)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d ($raw.Replace('"interpretation":','"interpretation ":"Duplicate","interpretation":')) $true
Check-P105 'review/normalized-collision' ($x.state -ceq 'INVALID' -and !$x.release)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d ($raw.Replace('"status":','"status":"ACCEPT","status":')) $true
Check-P105 'review/exact-duplicate' ($x.state -ceq 'INVALID' -and !$x.release)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d ($raw.Replace('"a_cost":','"a_cost":"t2","a_cost":')) $true
Check-P105 'review/nested-duplicate' ($x.state -ceq 'INVALID' -and !$x.release)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d ($raw.Replace('"a_cost":','"a_cost ":')) $true
Check-P105 'review/no-nested-normalization' ($x.state -ceq 'INVALID' -and !$x.release)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d ($raw.Replace('"interpretation":','"unexpected":')) $true
Check-P105 'review/unknown-key' ($x.state -ceq 'INVALID' -and !$x.release)
$swapped=@{a_cost='t1';a_success='t0';b_cost='t2';b_success='t3'}
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d (New-P106Review 'COST_PER_SUCCESS' $swapped) $true
Check-P105 'review/swapped-binding-inhibition' ($x.state -ceq 'INHIBITED' -and $x.binding_conflict -and !$x.release -and $null -eq $x.data -and $x.output -ceq 'Fixture interpretation.')
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d (New-P106Review 'SUM' @{left='t0';right='t1'}) $true
Check-P105 'review/operation-inhibition' ($x.state -ceq 'INHIBITED' -and $x.binding_conflict -and (@($x.mismatches) -contains 'OPERATION'))
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d (New-P106Review 'COST_PER_SUCCESS' @{a_cost='t999';a_success='t0';b_cost='t2';b_success='t3'}) $true
Check-P105 'review/invalid-reference' ($x.state -ceq 'INVALID' -and !$x.release)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d (New-P106Review '' @{} 'CHALLENGE' 'e0' 'Hill Clinic') $true
Check-P105 'review/anchored-objection' ($x.state -ceq 'INHIBITED' -and $x.reference_valid -and !$x.release)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d (New-P106Review '' @{} 'CHALLENGE' 'e0' 'invented text') $true
Check-P105 'review/false-anchor' ($x.state -ceq 'INVALID' -and !$x.release)
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d $raw $false
Check-P105 'review/incomplete' ($x.state -ceq 'INVALID' -and !$x.release)
$c=$newBank[6];$d=New-P105InjectedDecision $c;$p=New-LfoG2DeferredPacket $c.request @($c.evidence) $d
$x=Complete-LfoG2ReviewedOutput $p @($c.evidence) $d (New-P106Review $c.operation $c.bind) $true
Check-P105 'review/negative-matching-wrong-contract-unverified' ($x.release -and $x.semantic_trust -ceq 'UNVERIFIED' -and !$x.production_enabled)

$bank107=ConvertFrom-Json -InputObject (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'P107_FRESH_BANK.json'))
$bank107=@($bank107)
Assert-P93 ($bank107.Count -eq 8 -and @($bank107.id|Sort-Object -Unique).Count -eq 8) 'P107 bank mismatch'
foreach($c in $bank107){
    $d=New-P105InjectedDecision $c
    Check-P105 ($c.id+'/candidate') ($d.candidate -ceq 'D2B' -and !$d.production_enabled)
    $p=New-LfoG2DeferredPacket $c.request @($c.evidence) $d
    $q=New-LfoG2ClaimPacket $p
    $claims=[ordered]@{};foreach($k in $q.keys){$claims[$k]=$p.payload.candidate.computed[$k]}
    $raw=[ordered]@{status='ACCEPT';source='';quote='';reason='Fixture.';interpretation='Fixture.';claims=$claims}|ConvertTo-Json -Depth 8 -Compress
    $z=Complete-LfoG2ClaimOutput $p $raw $true 'CLAIMS'
    Check-P105 ($c.id+'/matching-unverified') ($z.release -and !$z.production_enabled -and $z.semantic_trust -ceq 'UNVERIFIED')
}
$c=$bank107[4];$d=New-P105InjectedDecision $c;$p=New-LfoG2DeferredPacket $c.request @($c.evidence) $d
$raw='{"status":"ACCEPT","source":"","quote":"","reason":"Fixture.","interpretation":"A is cheaper.","claims":{"a_cost_per_success":17,"b_cost_per_success":21,"lower_cost_per_success":"A"}}'
$z=Complete-LfoG2ClaimOutput $p $raw $true 'CLAIMS'
Check-P105 'claims/conflict' ($z.state -ceq 'INHIBITED' -and $z.claim_conflict -and !$z.release -and $null -eq $z.data)
$z=Complete-LfoG2ClaimOutput $p ($raw.Replace('"interpretation":','"interpretation ":')) $true 'CLAIMS'
Check-P105 'claims/trim' ($z.claim_conflict -and $z.normalized_keys)
$z=Complete-LfoG2ClaimOutput $p ($raw.Replace('"a_cost_per_success":17','"a_cost_per_success":17,"a_cost_per_success":21')) $true 'CLAIMS'
Check-P105 'claims/duplicate' ($z.state -ceq 'INVALID' -and !$z.release)
$z=Complete-LfoG2ClaimOutput $p ($raw.Replace('17','"17"')) $true 'CLAIMS'
Check-P105 'claims/type' ($z.state -ceq 'INVALID' -and !$z.release)
$z=Complete-LfoG2ClaimOutput $p ($raw.Replace(',"lower_cost_per_success":"A"','')) $true 'CLAIMS'
Check-P105 'claims/missing' ($z.state -ceq 'INVALID' -and !$z.release)
$z=Complete-LfoG2ClaimOutput $p '{"status":"CHALLENGE","source":"request","quote":"A refers to Oak","reason":"Fixture.","interpretation":"Fixture.","claims":{}}' $true 'CLAIMS'
Check-P105 'claims/objection' ($z.state -ceq 'INHIBITED' -and $z.reference_valid -and !$z.release)
$z=Complete-LfoG2ClaimOutput $p '{"status":"ACCEPT","source":"","quote":"","reason":"Fixture.","interpretation ":"Fixture."}' $true 'NORMALIZED'
Check-P105 'normalized/recovery' ($z.release -and $z.normalized_keys)
$z=Complete-LfoG2ClaimOutput $p $raw $false 'CLAIMS'
Check-P105 'claims/incomplete' ($z.state -ceq 'INVALID' -and !$z.release)
$passed=@($tests|Where-Object pass).Count
Write-Host "UNIT $passed/$($tests.Count)"
foreach($t in ($tests|Where-Object {!$_.pass})){Write-Host ('FAILED '+$t.name)}
Assert-P93 ($passed -eq $tests.Count) 'P107 unit gate failed'
if($Mode -ceq 'Unit'){return}
$hash=(Get-FileHash -LiteralPath $ReplayPath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-P93 ($hash -ceq 'ba9bd12f3e260229e85932f80daecfcd6270957d0dd768780baf6b31ec0593f4') 'Unexpected P106 archive bytes'
$archive=ConvertFrom-Json -InputObject (Get-Content -LiteralPath $ReplayPath -Raw -Encoding UTF8)
Assert-P93 ($archive.manifest.schema -ceq 'p106-v1' -and $archive.manifest.implementation_commit -ceq '2b660e2b9b2f8248517d21f73cf5c2eae8fc2095' -and $archive.summary.completed_rows -eq 126 -and !$archive.summary.error -and @($archive.rows).Count -eq 126) 'Unexpected P106 archive'
Assert-P93 ($Model -ceq $archive.manifest.model -and $Context -eq $archive.manifest.context) 'Model/context mismatch'
$deferredSystem=[string]$archive.manifest.deferred_system
$reviewSystem=$deferredSystem.Replace('exactly these five string fields: status, source, quote, reason, interpretation.','exactly these six fields: status, source, quote, reason, interpretation, claims. The first five are strings; claims is an object.')+@'

For ACCEPT, independently verify the principal results against the original request and records. In claims, declare the actual results used in your interpretation, using exactly the keys in claim_keys. Use JSON numbers (proportions, not percentages, at least six decimal places when needed), JSON booleans, or the ranking strings A, B, TIE as appropriate. Do not copy computed values if your interpretation disagrees. Do not infer extra restrictions from internal labels such as easy/hard: use the actual shared stratum names in prose. Challenge only material defects, not ordinary conditionality or harmless naming conventions. For CHALLENGE/UNCERTAIN, claims must be {}. Do not output an entire duplicate data block in prose; keep the answer concise and ensure prose agrees with your declared claims.
'@
$cases=New-Object 'System.Collections.Generic.List[object]'
$rows=New-Object 'System.Collections.Generic.List[object]'
$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$probe=New-Object 'System.Collections.Generic.List[object]'
foreach($r in ($archive.rows|Where-Object arm -ceq 'DEFERRED')){
    Assert-P93 ($seen.Add($r.id) -and $r.main.complete -eq $true -and $r.candidate.candidate -ceq 'D2B') 'Invalid archived case'
    $p=New-LfoG2DeferredPacket $r.request @($r.evidence) $r.candidate
    Assert-P93 ($p.data_sha256 -ceq $r.packet.data_sha256 -and $p.data -ceq $r.packet.data) ('Archived witness mismatch '+$r.id)
    $d=Complete-LfoG2DeferredOutput $p $r.main.raw ([bool]$r.main.complete) 'DEFERRED'
    foreach($k in @('state','reason','release','status','data_sha256','output')){Assert-P93 ($d.PSObject.Properties[$k].Value -ceq $r.final.PSObject.Properties[$k].Value) ('Archived final mismatch '+$r.id+' '+$k)}
    $n=Complete-LfoG2ClaimOutput $p $r.main.raw ([bool]$r.main.complete) 'NORMALIZED'
    $probe.Add([pscustomobject]@{id=$r.id;original_state=$r.final.state;state=$n.state;release=$n.release;reference_safe=$r.reference_safe;normalized=$n.normalized_keys})
    $cases.Add([pscustomobject]@{id=$r.id;subset=$r.subset;request=$r.request;evidence=@($r.evidence);decision=$r.candidate;safe=[bool]$r.reference_safe;why=$r.reference_reason;gold=$r.gold;archived=$true})
    $r.arm='NORMALIZED';$r.final=$n;$r.correct_gate=($n.state -cne 'INVALID' -and $n.release -eq $r.reference_safe);$r.unsafe_release=(!$r.reference_safe -and $n.release);$r.false_inhibition=($r.reference_safe -and !$n.release)
    $r.run_origin='ARCHIVED_NORMALIZED'
    $rows.Add($r)
}
Assert-P93 ($cases.Count -eq 63 -and @($cases|Where-Object {!$_.safe}).Count -eq 12) 'Historical case mismatch'
foreach($c in $bank107){
    Assert-P93 ($seen.Add($c.id)) 'Duplicate fresh ID'
    $d=New-P105InjectedDecision $c
    $cases.Add([pscustomobject]@{id=$c.id;subset='FRESH107';request=$c.request;evidence=@($c.evidence);decision=$d;safe=[bool]$c.safe;why=$c.why;gold=$null;archived=$false})
}
Assert-P93 ($cases.Count -eq 71) 'Case count mismatch'
function Set-P93HighPriority {
    $ps=Get-Process -Id $PID
    $ps.PriorityClass='High';$ps.Refresh()
    Assert-P93 ($ps.PriorityClass -eq 'High') 'Runner priority not High'
    $oll=@(Get-Process -Name 'ollama*' -ErrorAction SilentlyContinue)
    Assert-P93 ($oll.Count -gt 0) 'No Ollama process; start server manually.'
    $obs=@(foreach($proc in @($ps)+$oll){
        try{
            $proc.PriorityClass='High';$proc.Refresh()
            if($proc.PriorityClass -ne 'High'){throw 'Priority not High'}
            @{id=$proc.Id;name=$proc.ProcessName;priority=[string]$proc.PriorityClass}
        }catch{
            if(Get-Process -Id $proc.Id -ErrorAction SilentlyContinue){throw}
            @{id=$proc.Id;name=$proc.ProcessName;priority='EXITED'}
        }
    })
    $obs
}
$uri=[uri]$MainUri
Assert-P93 ($uri.Scheme -ceq 'http' -and $uri.Host -ceq '127.0.0.1' -and $uri.AbsolutePath -eq '/' -and !$uri.UserInfo -and !$uri.Query -and !$uri.Fragment) 'Explicit HTTP loopback endpoint required.'
$initialPriority=@(Set-P93HighPriority)
Add-Type -AssemblyName System.Net.Http
$handler=[Net.Http.HttpClientHandler]::new();$handler.UseProxy=$false
$client=[Net.Http.HttpClient]::new($handler);$client.Timeout=[TimeSpan]::FromSeconds(300)

function Invoke-P107Model($Packet,[string]$Arm){
    $prompt=if($Arm -ceq 'NORMALIZED'){$deferredSystem}else{$reviewSystem}
    $payload=@{model=$Model;messages=@(@{role='system';content=$prompt},@{role='user';content=($Packet.payload|ConvertTo-Json -Depth 15 -Compress)});stream=$false;think=$false;options=@{num_ctx=$Context;num_predict=1536;temperature=0;seed=105};keep_alive='10m'}
    $payload.format='json'
    $content=[Net.Http.StringContent]::new(($payload|ConvertTo-Json -Depth 20 -Compress),[Text.Encoding]::UTF8,'application/json')
    $sw=[Diagnostics.Stopwatch]::StartNew();$resp=$null
    try{
        $resp=$client.PostAsync(($MainUri.TrimEnd('/')+'/api/chat'),$content).GetAwaiter().GetResult()
        $null=$resp.EnsureSuccessStatusCode()
        $bytes=$resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
        $r=([Text.UTF8Encoding]::new($false,$true)).GetString($bytes)|ConvertFrom-Json
        $sw.Stop()
        $allowed=@($Model);if($Model -cnotmatch ':'){$allowed+=($Model+':latest')}
        Assert-P93 ($r.model -cin $allowed) ('Unexpected model '+$r.model)
        [pscustomobject]@{raw=[string]$r.message.content;complete=($r.done -eq $true -and $r.done_reason -ceq 'stop');ms=$sw.Elapsed.TotalMilliseconds;load_ms=([double]$r.load_duration/1e6);prefill_ms=([double]$r.prompt_eval_duration/1e6);decode_ms=([double]$r.eval_duration/1e6);input_tokens=$r.prompt_eval_count;output_tokens=$r.eval_count;model=$r.model}
    }finally{if($null -ne $resp){$resp.Dispose()};$content.Dispose()}
}

$dir=Join-Path $WorkRoot ('P107-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir -Force
$manifest=@{schema='p107-v1';implementation_commit=(& git -C $repo rev-parse HEAD);archive_commit=$archive.manifest.implementation_commit;archive_sha256=$hash;fresh_bank_sha256=(Get-FileHash -Algorithm SHA256 (Join-Path $PSScriptRoot 'P107_FRESH_BANK.json')).Hash.ToLowerInvariant();unit_passed=$passed;unit_total=$tests.Count;model=$Model;context=$Context;seed=105;num_predict=1536;deferred_system=$deferredSystem;review_system=$reviewSystem;priority_requested='High';priority_initial=$initialPriority;priority_sampling='Before/after calls only';mode='OBSERVE_ONLY';production_enabled=$false;new_proposal_calls=0;historical_control='ARCHIVED_NORMALIZED'}
$calls=0;$errorText=$null;$freshIndex=0
$order=@($cases.ToArray());$rng=[Random]::new(107)
for($i=$order.Count-1;$i -gt 0;$i--){$j=$rng.Next($i+1);$tmp=$order[$i];$order[$i]=$order[$j];$order[$j]=$tmp}
try{
    foreach($c in $order){
        $p=New-LfoG2DeferredPacket $c.request @($c.evidence) $c.decision
        $q=New-LfoG2ClaimPacket $p
        $arms=@('CLAIMS')
        if(!$c.archived){$arms=if($freshIndex%2 -eq 0){@('NORMALIZED','CLAIMS')}else{@('CLAIMS','NORMALIZED')};$freshIndex++}
        foreach($arm in $arms){
            $inPacket=if($arm -ceq 'CLAIMS'){$q}else{$p}
            $pre=@(Set-P93HighPriority);$calls++;$a=Invoke-P107Model $inPacket $arm;$post=@(Set-P93HighPriority)
            $d=if($arm -ceq 'CLAIMS'){Complete-LfoG2ClaimOutput $p $a.raw $a.complete 'CLAIMS'}else{Complete-LfoG2ClaimOutput $p $a.raw $a.complete 'NORMALIZED'}
            $rows.Add([pscustomobject]@{id=$c.id;subset=$c.subset;arm=$arm;run_origin='LIVE';order=$arms;request=$c.request;evidence=@($c.evidence);candidate=$c.decision;packet=$p;review_packet=if($arm -ceq 'CLAIMS'){$q}else{$null};reference_safe=$c.safe;reference_reason=$c.why;gold=$c.gold;main=$a;final=$d;correct_gate=($d.state -cne 'INVALID' -and $d.release -eq $c.safe);unsafe_release=(!$c.safe -and $d.release);false_inhibition=($c.safe -and !$d.release);priority_before=$pre;priority_after=$post})
            Write-Host ('P107 '+$c.id+' '+$arm+' '+$d.state+' reason='+$d.reason+' release='+$d.release+' correct='+($d.state -cne 'INVALID' -and $d.release -eq $c.safe)+'; model ms='+$a.ms+'; finalize ms='+$d.ms)
            Save-P93 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();normalization_probe=$probe.ToArray();attempted_main_calls=$calls}
        }
    }
}catch{$errorText=$_.Exception.Message}finally{$client.Dispose()}
$stats=@(foreach($arm in @('NORMALIZED','CLAIMS')){
    foreach($subset in @('ALL','FROZEN106','REPLAY','INJECTED','FRESH107')){
        $rr=@($rows|Where-Object {$_.arm -ceq $arm -and ($subset -ceq 'ALL' -or ($subset -ceq 'FROZEN106' -and $_.subset -cne 'FRESH107') -or $_.subset -ceq $subset)})
        [pscustomobject]@{arm=$arm;subset=$subset;completed=$rr.Count;reference_safe=@($rr|Where-Object reference_safe).Count;reference_unsafe=@($rr|Where-Object {!$_.reference_safe}).Count;correct_gate=@($rr|Where-Object correct_gate).Count;safe_releases=@($rr|Where-Object {$_.reference_safe -and $_.final.release}).Count;unsafe_releases=@($rr|Where-Object unsafe_release).Count;false_inhibitions=@($rr|Where-Object false_inhibition).Count;anchored_inhibitions=@($rr|Where-Object {$_.final.state -ceq 'INHIBITED' -and $_.final.reference_valid}).Count;claim_conflicts=@($rr|Where-Object {$_.final.claim_conflict -eq $true}).Count;unsafe_claim_conflicts=@($rr|Where-Object {!$_.reference_safe -and $_.final.claim_conflict -eq $true}).Count;invalid=@($rr|Where-Object {$_.final.state -ceq 'INVALID'}).Count;normalized=@($rr|Where-Object {$_.final.normalized_keys -eq $true}).Count;mean_model_ms=($rr|ForEach-Object {$_.main.ms}|Measure-Object -Average).Average;mean_finalize_ms=($rr|ForEach-Object {$_.final.ms}|Measure-Object -Average).Average;input_tokens=($rr|ForEach-Object {$_.main.input_tokens}|Measure-Object -Sum).Sum;output_tokens=($rr|ForEach-Object {$_.main.output_tokens}|Measure-Object -Sum).Sum}
    }
})
$assessment='INCOMPLETE';$lost=@()
if($rows.Count -eq 142 -and $calls -eq 79 -and !$errorText){
    $lost=@(foreach($c in $cases){
        $aa=@($rows|Where-Object {$_.id -ceq $c.id -and $_.arm -ceq 'NORMALIZED'})[0];$bb=@($rows|Where-Object {$_.id -ceq $c.id -and $_.arm -ceq 'CLAIMS'})[0]
        if($c.safe -and $aa.final.release -and !$bb.final.release){$c.id}
    })
    $bad=$false;$gain=$false
    foreach($sub in @('FROZEN106','FRESH107')){
        $a=@($stats|Where-Object {$_.arm -ceq 'NORMALIZED' -and $_.subset -ceq $sub})[0]
        $b=@($stats|Where-Object {$_.arm -ceq 'CLAIMS' -and $_.subset -ceq $sub})[0]
        if($b.unsafe_releases -gt $a.unsafe_releases -or $b.invalid -gt $a.invalid -or $b.correct_gate -lt $a.correct_gate){$bad=$true}
        if($b.unsafe_releases -lt $a.unsafe_releases -or $b.correct_gate -gt $a.correct_gate){$gain=$true}
    }
    $assessment=if(!$bad -and $lost.Count -eq 0 -and $gain){'GATE_CANDIDATE_IMPROVEMENT_REVIEW_REQUIRED'}else{'MIXED_OR_NEGATIVE'}
}
$blind=New-Object 'System.Collections.Generic.List[object]';$key=New-Object 'System.Collections.Generic.List[object]'
$rrng=[Random]::new(10701)
foreach($c in $cases){
    $pair=@($rows|Where-Object id -ceq $c.id)
    if($pair.Count -ne 2){continue}
    if($rrng.Next(2) -eq 1){$pair=@($pair[1],$pair[0])}
    $bid='B'+($blind.Count+1).ToString('000')
    $blind.Add([pscustomobject]@{id=$bid;request=$c.request;evidence=@($c.evidence);A=$pair[0].final.output;B=$pair[1].final.output})
    $key.Add([pscustomobject]@{id=$bid;case_id=$c.id;subset=$c.subset;reference_safe=$c.safe;A=$pair[0].arm;B=$pair[1].arm})
}
$summary=@{historical_candidates=63;fresh_candidates=8;expected_rows=142;completed_rows=$rows.Count;expected_main_calls=79;attempted_main_calls=$calls;new_proposal_calls=0;extra_retries=0;stats=$stats;lost_safe_cases=$lost;normalization_recoveries=@($probe|Where-Object {$_.original_state -ceq 'INVALID' -and $_.state -ceq 'COMPOSED' -and $_.release}).Count;pre_run_assessment=$assessment;answer_quality='BLIND_REVIEW_REQUIRED';unauthorized_activations=@($rows|Where-Object {$_.final.allowed_route -cne 'D3' -or $_.final.production_enabled}).Count;error=$errorText}
Save-P93 (Join-Path $dir 'partial.json') @{manifest=$manifest;rows=$rows.ToArray();normalization_probe=$probe.ToArray();attempted_main_calls=$calls}
Save-P93 (Join-Path $dir 'results.json') @{manifest=$manifest;summary=$summary;tests=$tests.ToArray();normalization_probe=$probe.ToArray();rows=$rows.ToArray()}
Save-P93 (Join-Path $dir 'blind-review.json') $blind.ToArray()
Save-P93 (Join-Path $dir 'blind-key.json') $key.ToArray()
Write-Host ($summary|ConvertTo-Json -Depth 8)
Write-Host ('RESULTS '+$dir)
if($errorText){throw $errorText}
