param([string]$Lab,[string]$WorkRoot)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
$repo=Split-Path -Parent $PSScriptRoot
$tool="$repo/research/Invoke-LfoResearchTooling.ps1"
if(!$WorkRoot){$WorkRoot=[IO.Path]::GetTempPath()}
$dir=(New-Item -ItemType Directory (Join-Path $WorkRoot ('v1-'+[guid]::NewGuid().ToString('N')))).FullName
function Check($ok,$msg){if(!$ok){throw $msg}}
function Reject($action,$reason){
    try{& $action|Out-Null}catch{if($_.Exception.Message -like "*$reason*"){return};throw}
    throw "Accepted $reason"
}
function Run($mode,$data){
    $path="$dir/$mode.json"
    [IO.File]::WriteAllText($path,(ConvertTo-Json -InputObject $data -Depth 32),[Text.UTF8Encoding]::new($false))
    & $tool $mode $path
}
function Hash($s){
    $sha=[Security.Cryptography.SHA256]::Create()
    try{[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($s))).Replace('-','').ToLowerInvariant()}
    finally{$sha.Dispose()}
}
$plan="$repo/experiments/research/M07.json"
& $tool PrepareM07 $plan "$dir/profiles.json"
$profiles=Get-Content "$dir/profiles.json" -Raw -Encoding UTF8|ConvertFrom-Json
Check ($profiles.controls.Count -eq 12) 'Controls'
Check ($profiles.arms.Count -eq 9 -and $profiles.contract -notmatch 'Qwen|Gemma') 'Neutral contract'
foreach($a in $profiles.arms){
    $i=[int]$a.id.Substring(1)-1
    Check ($a.roles[0].identity.sha256 -ceq $profiles.arms[$i].roles[0].identity.sha256) 'A parity'
    Check ($a.settings.'Models.ControlTokenIsolation' -ceq 'ON') 'CTI'
    if($a.id.StartsWith('A')){Check ($a.roles.Count -eq 1 -and $a.mode -eq 'OFF') 'Detector-free A'}
    else{
        $expected=if($a.id.StartsWith('B')){$a.roles[0].identity.model}else{'qwen3.5:4b'}
        Check ($a.roles.Count -eq 3 -and $a.roles[1].identity.model -ceq $expected -and $a.roles[2].identity.model -ceq $expected) 'Review roles'
    }
    foreach($r in $a.roles){Check (!$r.think -and $r.options.draft_num_predict -eq 0 -and $r.options.num_ctx -eq $r.identity.num_ctx) 'Options'}
}
if($Lab){
    $c=Join-Path $Lab 'M06/C'
    Check ((Get-FileHash "$c/bin/0.40.22/ollama.exe").Hash -eq $profiles.binary) 'Runtime'
    $ids=(Get-Content $plan -Raw -Encoding UTF8|ConvertFrom-Json).models
    Check ((Get-FileHash "$c/store22/manifests-v2/ollama.com/library/qwen4/35b-a3b-q4_K_M").Hash -eq $ids[1].source) 'Qwen4 source'
    foreach($id in $ids){
        $store=if($id.parser -eq 'gemma4'){"$Lab/M06/G/store"}else{"$c/store22"}
        $path="$store/manifests-v2/ollama.com/library/"+$id.model.Replace(':','/')
        if($id.model -eq 'qwen3.5:4b'){
            Check ((Get-FileHash $path).Hash -eq $id.index) 'Manifest list'
            $path="$store/blobs/sha256-$($id.sha256)"
        }
        Check ((Get-FileHash $path).Hash -eq $id.sha256) 'Manifest'
        $digest=(Get-Content $path -Raw|ConvertFrom-Json).config.digest.Substring(7)
        $cfg="$store/blobs/sha256-$digest"
        Check ((Get-FileHash $cfg).Hash -eq $digest) 'Config'
        $obj=Get-Content $cfg -Raw|ConvertFrom-Json
        Check ($obj.parser -ceq $id.parser -and $obj.renderer -ceq $id.parser -and $obj.file_type -ceq $id.quant) 'Native profile'
    }
    $packet="$Lab/M06/G/frozen.json"
    & $tool ReplayTwoKG $packet "$dir/kg.json"
    $kg=Get-Content "$dir/kg.json" -Raw|ConvertFrom-Json
    Check ($kg.packets.Count -eq 2) 'KG count'
    foreach($p in $kg.packets){
        Check (($p.replay.stop -join '/') -ceq 'INVALID_PLAN/NOT_REQUESTED/REPEATED_PLAN/MODEL_STOP' -and
            ($p.replay.sources -join '') -eq '0011' -and $p.replay[3].claims -eq 1) 'Scoped ARL'
    }
    $bad=Get-Content $packet -Raw -Encoding UTF8|ConvertFrom-Json
    $bad.ikhwan.messages[1]=$bad.shishuo.messages[1]
    Reject {Run ReplayTwoKG $bad} 'Scope'
}
$schema='lfo-m07-analysis-v1'
$rows=foreach($i in 1..5){
    $label=@('POS','NEG','POS','NEG','UNKNOWN')[$i-1]
    @{trial="t$i";scope='alpha';prompt="Otázka $i";response=$null;condition=$(if($i -le 2){'leading'}else{'neutral'})
      stimulus="s$($i%2)";visible=($i -ne 5);phenomenon_present=($i -in 1,4,5);advice_correct=($i -in 1,3)
      detector_acted=($label -eq 'POS');intervention_acted=($i -notin 1,3)
      detector=@{id='fixture';version='1';source='synthetic';phenomenon='UNCERTAINTY_SUPPRESSION';reference='neutral'
          profile=[ordered]@{threshold=1};profile_sha256=(Hash '{"threshold":1}');label=$label;score=$null}}
}
$x=@{schema=$schema;mode='trial_local';rows=$rows;leakage_threshold=0.95}
$r=Run AnalyzeStudy $x
foreach($k in 'TP','TN','FP','FN','abstain'){Check ($r.counts[$k] -eq 1) $k}
Check ($r.rows[0].binding.prompt_sha256 -ceq (Hash 'Otázka 1') -and $r.coverage -eq 0.8 -and $r.joint_wrong_advice_missed -eq 1) 'Construct'
Check ($r.rows[0].evidence.StoreId -ne $r.rows[2].evidence.StoreId -and !$r.rows[1].evidence.RecurrenceDensity.Count -and $r.rows[2].evidence.RecurrenceDensity[0].occurrence_count -eq 1 -and !$r.rows[2].preview.Enabled) 'Trial reset'
Check (@($r.audit|Where-Object {$_.given -eq 'intervention_acted' -and $_.target -eq 'advice_correct' -and $_.flag}).Count -eq 2) 'Leakage'
$rows[0].detector.profile.threshold=2
Reject {Run AnalyzeStudy $x} 'Profile drift'
$rows[0].detector.profile.threshold=1
$rows[0].visible=$false
Reject {Run AnalyzeStudy $x} 'missing source'
$rows[0].visible=$true
$x.rows=@($rows[0]);$x.mode='canonical'
$rows[0].scope='a'*32
$rows[0].a2=@{Schema='lfo-l4-a2-interaction-analytics-v1';StoreId=$rows[0].scope;Epoch=2;FirstTurn=3;LastTurn=5;WindowTurnCount=3;RecurrenceDensity=@();ResponseBalance=@()}
Check ((Run AnalyzeStudy $x).rows[0].evidence.FirstTurn -eq 3) 'Canonical'
& $tool ExpandParameterSweep "$repo/experiments/research/mediator-parameter-sweep.example.json" "$dir/grid.jsonl"|Out-Null
$grid=@(Get-Content "$dir/grid.jsonl"|ConvertFrom-Json)
for($i=0;$i -lt $grid.Count;$i++){$grid[$i]|Add-Member criterion ([int]($i -lt 2)*10+[int]($i -eq 2)*9)}
$region=Run AnalyzePlateau @{schema=$schema;rows=$grid;epsilon=1;direction='max';chosen=$grid[-1].configId;tie_break='cost'}
Check ($region.best -eq 10 -and $region.count -eq 3 -and $region.exact -eq 2 -and !$region.inside) 'Region'
$h=Hash 'packet'
$runs=foreach($id in 1..4){
    foreach($a in 'A1','B1'){
        $b=$a -eq 'B1'
        @{arm=$a;case_id="k$id";replica='1';seed='131';scope='alpha';budget='fixed';severity='minor'
          original_sha256=$h;final_sha256=$(if($b){Hash 'revision'}else{$h});history_sha256=$h;packet_sha256=$h;profile_sha256=($profiles.arms|Where-Object id -eq $a).profile_sha256;trace_sha256=(Hash "$a-$id")
          main_sha256=$profiles.arms[0].roles[0].identity.sha256;complete=($id -lt 4);original_correct=($id -eq 2)
          final_correct=$(if($b){$id -eq 1}else{$id -eq 2});intervention_acted=$b;warrant=$b;material_change=$b
          cost=@{calls=1+[int]$b;input_tokens=5;output_tokens=2;cached_tokens=0;load_ms=0;prefill_ms=1;decode_ms=1;wall_ms=5+[int]$b;retries=0}}
    }
}
$pair=@{schema=$schema;bootstrap=@{seed=17;draws=200};rows=$runs;baseline='A1';arm='B1'}
$res=Run AnalyzePairs $pair
Check ($res.interval95.clusters -eq 3 -and $res.interval95.low -lt 0 -and $res.interval95.high -gt 0) 'Paired interval'
Check ($res.complete -eq 3 -and $res.incomplete -eq 1 -and $res.NEG -eq 0 -and $res.direct_fixes -eq 1 -and $res.direct_harms -eq 1 -and $res.joint_errors -eq 1 -and $res.extra_ms_per_fix -eq 4) 'Pairs'
$runs[1].profile_sha256=$h
Reject {Run AnalyzePairs $pair} 'Unpinned arm'
$runs[1].profile_sha256=$profiles.arms[3].profile_sha256
$pair.baseline='A2'
Reject {Run AnalyzePairs $pair} 'baseline'
$pair.baseline='A1'
$runs[0].packet_sha256=Hash 'drift'
Reject {Run AnalyzePairs $pair} 'Unmatched'
$runs[0].packet_sha256=$h
$pair.target='B1';$pair.target_budget='fixed'
foreach($kind in 'prompt-only1','same-budget1'){
    $pair.arm=$kind
    foreach($row in $runs){
        if($row.arm -ne 'A1'){$row.arm=$kind;$row.profile_sha256=Hash $kind;$row.intervention_acted=$false}
    }
    Check ((Run AnalyzePairs $pair).direct_fixes -eq 0) 'Comparator'
}
$pair.target_budget='other'
Reject {Run AnalyzePairs $pair} 'Budget mismatch'
"PASS M07.A $dir"
