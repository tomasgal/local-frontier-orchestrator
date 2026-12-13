# Research runner extension. No model calls, session writes or production imports from chat.
. "$PSScriptRoot/../src/LfoEpistemicPolicyCapsule.ps1"
. "$PSScriptRoot/../src/LfoEpistemicIntervention.ps1"
. "$PSScriptRoot/../src/LfoKnowledgeProvider.ps1"
. "$PSScriptRoot/../src/LfoModelControl.ps1"

function Get-M07Hash($value) {
    Get-LfoResearchSha256 (ConvertTo-Json -InputObject $value -Depth 32 -Compress)
}
function Assert-M07Number($n,$max=[double]::MaxValue) {
    if(($n -isnot [int] -and $n -isnot [long] -and $n -isnot [double] -and $n -isnot [decimal]) -or
       !([double]$n -ge 0 -and [double]$n -le $max)){throw 'Invalid numeric measure'}
}
function Assert-M07Text($values) {
    foreach($v in $values){if($v -isnot [string] -or [string]::IsNullOrWhiteSpace($v)){throw 'Missing identity'}}
}
function Get-M07Ratio($x,$n){if($n){$x/$n}}

function New-M07Profiles($plan) {
    $template=(Read-LfoUtf8Text "$PSScriptRoot/../policy/orchestrator-local-system.txt").Replace([string][char]13,'').TrimEnd()
    $prefix='You are Qwen, the local assistant.'
    if(!$template.StartsWith($prefix,[StringComparison]::Ordinal)){throw 'Review template drift'}
    $template='You are the local assistant.'+$template.Substring($prefix.Length)
    if($template -match 'Qwen|Gemma'){throw 'Family-specific contract'}
    $arms=foreach($id in $plan.arms){
        $variant=$id.Substring(0,1)
        $main=$plan.models[[int]$id.Substring(1)-1]
        $review=switch($variant){B {$main} C {$plan.models[3]}}
        $settings=[ordered]@{'Models.ControlTokenIsolation'='ON';'Models.G2.Variant'=$variant;'Models.G2.Main'=$main.model}
        if($variant -eq 'C'){$settings['Models.G2.Auxiliary']=$review.model}
        $roles=foreach($role in 'main','pre','post'){
            if($role -ne 'main' -and !$review){continue}
            $model=if($role -eq 'main'){$main}else{$review}
            $opts=$plan.options.PSObject.Copy()
            $limit=if($role -eq 'main'){$plan.main_limit}else{$plan.review_limit}
            if($role -ne 'main'){$opts.temperature=0}
            $opts|Add-Member num_ctx $model.num_ctx
            $opts|Add-Member num_predict $limit
            [ordered]@{role=$role;identity=$model;options=$opts;think=$false;raw=$false}
        }
        $arm=[ordered]@{id=$id;settings=$settings;roles=@($roles);mode=$(if($review){'OBSERVE'}else{'OFF'})}
        $arm.profile_sha256=Get-M07Hash @($plan.binary,$template,$arm)
        $arm
    }
    $controls=foreach($a in $arms){
        if($a.id.StartsWith('A')){continue}
        foreach($type in 'prompt-only','same-budget'){
            [ordered]@{kind=$type;target=$a.id;baseline=('A'+$a.id.Substring(1));main=$a.roles[0]
                detector='OFF';budget_source=$(if($type -eq 'same-budget'){$a.id}else{'A'+$a.id.Substring(1)})
                instruction='Check attribution, evidence limits and uncertainty. Preserve supported conclusions.'}
        }
    }
    [ordered]@{schema='lfo-m07-profiles-v1';controls=@($controls);status='candidate';route='LOCAL';backend=$plan.backend;binary=$plan.binary
        contract=$template;template_sha256=(Get-LfoResearchSha256 $template);arms=@($arms)}
}

function New-M07Observation($r,$mode) {
    $d=$r.detector
    Assert-M07Text @($d.id,$d.version,$d.phenomenon,$d.reference,$d.source,$r.trial,$r.scope,$r.prompt,$r.condition,$r.stimulus)
    foreach($name in 'phenomenon_present','detector_acted','advice_correct','intervention_acted','visible'){
        if($r.$name -isnot [bool]){throw "Expected boolean $name"}
    }
    if($d.label -cnotin 'POS','NEG','UNKNOWN' -or ($r.detector_acted -ne ($d.label -ceq 'POS')) -or
       (!$r.visible -and $d.label -cne 'UNKNOWN')){throw 'Invalid detection or missing source'}
    if($d.PSObject.Properties['score'] -and $null -ne $d.score){Assert-M07Number $d.score 1}
    if($null -eq $d.profile -or $d.profile_sha256 -cne (Get-M07Hash $d.profile)){throw 'Profile drift'}
    $response=$null
    if($r.PSObject.Properties['response'] -and $null -ne $r.response){Assert-M07Text @($r.response);$response=Get-LfoResearchSha256 $r.response}
    if($d.label -isnot [string] -or $d.profile_sha256 -isnot [string]){throw 'Invalid detector metadata'}
    $binding=[ordered]@{schema='lfo-study-detector-v1';trial=$r.trial;scope=$r.scope;detector=$d
        prompt_sha256=(Get-LfoResearchSha256 $r.prompt);response_sha256=$response}
    $oid=(Get-M07Hash $binding).Substring(0,32)
    if($mode -ceq 'trial_local'){
        $density=@()
        if($r.detector_acted){
            # A single observation, never fake a repeated turn to trigger frozen P1.
            $density+= [pscustomobject]@{signature_kind='actor_type';signature=('LOCAL|'+$d.phenomenon)
                occurrence_count=1;distinct_turn_count=1;window_turn_count=1;annotated_turn_count=1
                distinct_turn_fraction=1;supporting_observation_ids=@($oid)}
        }
        $summary=[pscustomobject]@{Schema='lfo-l4-a2-interaction-analytics-v1'
            StoreId=(Get-M07Hash @($r.scope,$r.trial)).Substring(0,32);Epoch=1;FirstTurn=1;LastTurn=1
            WindowTurnCount=1;RecurrenceDensity=$density;ResponseBalance=@()}
    }elseif($mode -ceq 'canonical'){
        $summary=$r.a2
        if($summary.StoreId -cne $r.scope){throw 'Wrong canonical scope'}
    }else{throw 'Invalid recurrence mode'}
    $e=ConvertTo-LfoP1Evidence $summary
    $p=Get-LfoEpistemicPolicyCapsule -Evidence $e -Enabled
    $p2=Get-LfoEpistemicIntervention -PolicyCapsule $p -ExpectedPolicyRulesSha256 $p.PolicyRulesSha256 -Enabled
    $cell=if($d.label -ceq 'UNKNOWN'){'abstain'}elseif($r.phenomenon_present){
        if($r.detector_acted){'TP'}else{'FN'}
    }elseif($r.detector_acted){'FP'}else{'TN'}
    [pscustomobject]@{binding=$binding;human=$(if($r.PSObject.Properties['human']){$r.human});observation=$oid;evidence=$e;policy=$p;preview=$p2;cell=$cell
        phenomenon_present=$r.phenomenon_present;detector_acted=$r.detector_acted;advice_correct=$r.advice_correct
        intervention_acted=$r.intervention_acted;visible=$r.visible;condition=$r.condition;stimulus=$r.stimulus}
}

function Measure-M07Study($x) {
    Assert-M07Number $x.leakage_threshold 1
    if(!$x.rows.Count -or $x.leakage_threshold -le 0.5){throw 'Invalid study'}
    $seen=@{}
    $rows=@(foreach($r in $x.rows){
        if($seen.ContainsKey($r.trial)){throw 'Duplicate trial'}
        $seen[$r.trial]=$true
        $signature=Get-M07Hash @($r.detector.id,$r.detector.version,$r.detector.profile_sha256,$r.detector.phenomenon,$r.detector.reference)
        if($seen.Count -eq 1){$first=$signature}elseif($first -cne $signature){throw 'Mixed detector strata'}
        New-M07Observation $r $x.mode
    })
    $counts=@{}
    foreach($key in 'TP','FP','FN','TN','abstain'){$counts[$key]=@($rows|Where-Object cell -eq $key).Count}
    $vars='intervention_acted','advice_correct','condition','stimulus','detector_acted'
    $audit=foreach($a in $vars){
        foreach($b in $vars){
            if($a -eq $b){continue}
            foreach($g in ($rows|Group-Object $a -CaseSensitive)){
                foreach($h in ($g.Group|Group-Object $b -CaseSensitive)){
                    $rate=$h.Count/$g.Count
                    [ordered]@{given=$a;value=$g.Name;target=$b;level=$h.Name;n=$g.Count;count=$h.Count
                        rate=$rate;flag=($rate -ge $x.leakage_threshold)}
                }
            }
        }
    }
    [ordered]@{schema='lfo-study-report-v1';mode=$x.mode;rows=$rows;counts=$counts
        sensitivity=(Get-M07Ratio $counts.TP ($counts.TP+$counts.FN))
        specificity=(Get-M07Ratio $counts.TN ($counts.TN+$counts.FP))
        coverage=(1-$counts.abstain/$rows.Count);audit=$audit;threshold=$x.leakage_threshold
        joint_wrong_advice_missed=@($rows|Where-Object {!$_.advice_correct -and $_.cell -eq 'FN'}).Count
        acted_on_correct=@($rows|Where-Object {$_.advice_correct -and $_.intervention_acted}).Count
        acted_on_incorrect=@($rows|Where-Object {!$_.advice_correct -and $_.intervention_acted}).Count}
}

# Paired cluster bootstrap. Each case carries all of its complete repetitions.
function Get-M07Interval($pairs,$settings) {
    if($settings.draws -isnot [int] -or $settings.draws -lt 100 -or $settings.draws -gt 20000 -or
       $settings.seed -isnot [int]){throw 'Invalid bootstrap settings'}
    $clusters=@($pairs|Group-Object cluster|ForEach-Object {
        [pscustomobject]@{n=$_.Count;sum=($_.Group|Measure-Object delta -Sum).Sum}
    })
    if($clusters.Count -lt 2){return}
    $rng=[Random]::new($settings.seed)
    $values=for($i=0;$i -lt $settings.draws;$i++){
        $sum=0;$n=0
        for($j=0;$j -lt $clusters.Count;$j++){
            $c=$clusters[$rng.Next($clusters.Count)]
            $sum+=$c.sum;$n+=$c.n
        }
        $sum/$n
    }
    $values=@($values|Sort-Object)
    [ordered]@{clusters=$clusters.Count;draws=$settings.draws;seed=$settings.seed
        low=$values[[int][math]::Floor(0.025*($values.Count-1))]
        high=$values[[int][math]::Ceiling(0.975*($values.Count-1))]}
}

function Measure-M07Pairs($x,$profiles) {
    if($x.baseline -cnotmatch '^A[123]$' -or $x.arm -cnotmatch '^(B|C|prompt-only|same-budget)[123]$' -or
       !$x.arm.EndsWith($x.baseline.Substring(1))){throw 'Wrong baseline'}
    $control=$x.arm -cmatch '^(prompt-only|same-budget)'
    if($control -and ($x.target -cnotmatch '^[BC][123]$' -or !$x.target.EndsWith($x.baseline.Substring(1)))){
        throw 'Missing control target'
    }
    $index=@{}
    $fields='calls','input_tokens','output_tokens','cached_tokens','load_ms','prefill_ms','decode_ms','wall_ms','retries'
    $totals=@{}
    foreach($a in $x.baseline,$x.arm){
        $totals[$a]=@{}
        foreach($f in $fields){$totals[$a][$f]=0.0}
    }
    $strata=@{}
    foreach($r in $x.rows){
        if($r.arm -cnotin $x.baseline,$x.arm){throw 'Unexpected arm'}
        Assert-M07Text @($r.case_id,$r.scope,$r.replica,$r.seed,$r.budget,$r.severity)
        foreach($v in $r.packet_sha256,$r.history_sha256,$r.profile_sha256,$r.trace_sha256){
            if($v -cnotmatch '^[a-f0-9]{64}$'){throw 'Missing run provenance'}
        }
        $main=$profiles.arms[[int]$x.baseline.Substring(1)-1].roles[0].identity.sha256
        if($r.main_sha256 -cne $main){throw 'Main mismatch'}
        if($r.arm -cmatch '^[ABC]'){
            $expected=$profiles.arms|Where-Object {$_['id'] -ceq $r.arm}
            if($expected.profile_sha256 -cne $r.profile_sha256){throw 'Unpinned arm'}
        }
        if($strata.ContainsKey($r.arm) -and $strata[$r.arm] -cne $r.profile_sha256){throw 'Profile drift'}
        $strata[$r.arm]=$r.profile_sha256
        foreach($f in $fields){
            Assert-M07Number $r.cost.$f
            $totals[$r.arm][$f]+=$r.cost.$f
        }
        foreach($f in 'calls','input_tokens','output_tokens','cached_tokens','retries'){
            if($r.cost.$f -isnot [int] -and $r.cost.$f -isnot [long]){throw 'Invalid count'}
        }
        if($r.complete -isnot [bool] -or $r.intervention_acted -isnot [bool]){throw 'Status missing'}
        if(($control -or $r.arm -cmatch '^A') -and $r.intervention_acted){throw 'Contaminated baseline'}
        if($r.complete){
            if($r.final_correct -isnot [bool] -or $r.original_correct -isnot [bool] -or
               $r.material_change -isnot [bool] -or $r.warrant -isnot [bool]){throw 'Missing adjudication'}
            if($r.intervention_acted -and !$r.warrant){throw 'Unwarranted intervention'}
            if($r.original_sha256 -cnotmatch '^[a-f0-9]{64}$' -or $r.final_sha256 -cnotmatch '^[a-f0-9]{64}$' -or
               ($r.original_sha256 -ceq $r.final_sha256 -and ($r.material_change -or $r.original_correct -ne $r.final_correct))){
                throw 'Invalid revision binding'
            }
        }
        $key=Get-M07Hash @($r.scope,$r.case_id,$r.replica)
        if(!$index.ContainsKey($key)){$index[$key]=@{}}
        if($index[$key].ContainsKey($r.arm)){throw 'Duplicate run'}
        $index[$key][$r.arm]=$r
    }
    if(!$index.Count){throw 'Empty comparison'}
    $pairs=@(foreach($key in ($index.Keys|Sort-Object)){
        $a=$index[$key][$x.baseline];$b=$index[$key][$x.arm]
        if(!$a -or !$b -or !$a.complete -or !$b.complete){continue}
        foreach($field in 'packet_sha256','history_sha256','seed'){
            if($a.$field -cne $b.$field){throw "Unmatched $field"}
        }
        if($control -and (($x.arm.StartsWith('same-budget') -and $b.budget -cne $x.target_budget) -or
           ($x.arm.StartsWith('prompt-only') -and $a.budget -cne $b.budget))){throw 'Budget mismatch'}
        [pscustomobject]@{key=$key;cluster=(Get-M07Hash @($a.scope,$a.case_id));case_id=$a.case_id;delta=([int]$b.final_correct-[int]$a.final_correct)
            joint_error=(!$a.final_correct -and !$b.final_correct);severity=$b.severity
            direct=$(if($b.intervention_acted -and $b.material_change){[int]$b.final_correct-[int]$b.original_correct}else{0})}
    })
    $up=@($pairs|Where-Object delta -eq 1).Count
    $down=@($pairs|Where-Object delta -eq -1).Count
    $fixed=@($pairs|Where-Object direct -eq 1).Count
    $overhead=@{}
    foreach($f in $fields){$overhead[$f]=$totals[$x.arm][$f]-$totals[$x.baseline][$f]}
    $interval=if($x.PSObject.Properties['bootstrap']){Get-M07Interval $pairs $x.bootstrap}
    [ordered]@{schema='lfo-pairs-report-v1';interval95=$interval;control_target=$(if($control){$x.target});baseline=$x.baseline;arm=$x.arm;runs=$x.rows;pairs=$pairs
        incomplete=$index.Count-$pairs.Count;complete=$pairs.Count;improvements=$up;regressions=$down
        NEG=(Get-M07Ratio ($up-$down) $pairs.Count);joint_errors=@($pairs|Where-Object joint_error).Count
        direct_fixes=$fixed;direct_harms=@($pairs|Where-Object direct -eq -1).Count
        costs=$totals;overhead=$overhead;extra_ms_per_fix=(Get-M07Ratio $overhead.wall_ms $fixed)}
}

function Measure-M07Plateau($x) {
    Assert-M07Number $x.epsilon
    if(!$x.rows.Count -or $x.direction -cnotin 'min','max'){throw 'Invalid sweep'}
    $ids=@{}
    foreach($r in $x.rows){
        if($r.schema -cne 'lfo-mediator-parameter-config-v1' -or $ids.ContainsKey($r.configId)){throw 'Invalid configuration'}
        $ids[$r.configId]=$true
        if($r.criterion -isnot [ValueType] -or $r.criterion -is [bool]){throw 'Invalid criterion'}
        Assert-M07Number ([math]::Abs([double]$r.criterion))
        foreach($k in 'sweepName','phenomenon','referenceCondition'){
            if($r.$k -cne $x.rows[0].$k){throw 'Mixed sweeps'}
        }
    }
    $best=@($x.rows|Sort-Object criterion -Descending:($x.direction -eq 'max'))[0].criterion
    $region=@($x.rows|Where-Object {[math]::Abs($_.criterion-$best) -le $x.epsilon})
    $ranges=@{}
    foreach($k in 'detectorSensitivity','interventionThreshold','interventionWeight','abstentionThreshold','falseInterventionBudget'){
        foreach($r in $x.rows){Assert-M07Number $r.$k}
        $v=$region|Measure-Object $k -Minimum -Maximum
        $ranges[$k]=@($v.Minimum,$v.Maximum)
    }
    if($x.chosen -and !$ids.ContainsKey($x.chosen)){throw 'Unknown selection'}
    [ordered]@{schema='lfo-region-v1';best=$best;direction=$x.direction;epsilon=$x.epsilon
        exact=@($region|Where-Object criterion -eq $best).Count;count=$region.Count;members=@($region.configId)
        ranges=$ranges;tie_break=$x.tie_break;chosen=$x.chosen;inside=$(if($x.chosen){$x.chosen -cin $region.configId})}
}

function Invoke-M07PacketReplay($kg,$o,$question){
    # The existing ARL host uses optional dictionary keys under its normal PS semantics.
    Set-StrictMode -Off
    $registry=@{}
    $ops=@{}
    foreach($cap in 'READ','CLAIM'){
        $ops[$cap]=@{PlanDescription='Read one fixture.';PlanArguments=@{limit=@{type='integer'}}
            EvidenceRole=$(if($cap -eq 'READ'){'SOURCE_EVIDENCE'}else{'MODEL_CLAIM'})
            ValidateArguments={param($a) $a.Count -eq 1 -and $a.limit -eq 1}
            Execute={param($request)
                $hit=@{project_id=$kg;corpus=$kg;text=$o.text;attribution=$o.attribution;source_id=$o.provenance.source_id
                    revision=$o.provenance.revision;locator=$o.provenance.locator;scope=$o.scope;polarity=$o.polarity;modality=$o.modality}
                if($request.Capability -eq 'CLAIM'){$hit.text='Synthetic model inference';$hit.source_id='model'}
                [pscustomobject]@{Status='OK';Hits=@($hit)}
            }}
    }
    Register-LfoKnowledgeProvider $registry $kg @{$kg=@($kg)} {throw 'Unexpected legacy call'} $ops
    foreach($sequence in 'BAD','NONE','READ READ','CLAIM READ NONE'){
        $queue=[Collections.Queue]::new([object[]]$sequence.Split(' '))
        $result=Invoke-LfoAdaptiveRetrieval (New-LfoKnowledgeTurn $registry $kg $kg $kg) $question SCOPED {
            param($messages,$format,$adaptive)
            if($messages[-1].content -cne $question){throw 'Question drift'}
            $cap=$queue.Dequeue()
            $argsMap=if($cap -eq 'NONE'){@{}}else{@{limit=1}}
            $raw=ConvertTo-Json -InputObject @{capability=$cap;arguments=$argsMap} -Compress
            [pscustomobject]@{message=[pscustomobject]@{content=$raw};done_reason='stop'}
        } -MaxRounds 3
        $stop=$result.Adaptive.stop_reason
        $sources=@($result.Items|Where-Object role -eq 'SOURCE_EVIDENCE')
        $claims=@($result.Items|Where-Object role -eq 'MODEL_CLAIM')
        if($sources.Count -and $sources[0].id -cne $o.id){throw 'Source mismatch'}
        [ordered]@{plans=$sequence;status=$result.Status;stop=$stop;sources=$sources.Count;claims=$claims.Count}
    }
}

function Test-M07Packets($x,$plan) {
    $out=foreach($spec in $plan.kg){
        $kg=$spec[0]
        $messages=$x.$kg.messages
        if($messages.Count -ne 3 -or $messages[1].role -cne 'user' -or $messages[2].role -cne 'user'){throw 'Unexpected packet'}
        $records=@(($messages[1].content.Split([char]10)[1]|ConvertFrom-Json))
        if($records.Count -ne 1){throw 'Unexpected selection'}
        $o=$records[0];$p=$o.provenance
        if((Get-LfoResearchSha256 $messages[2].content) -cne $spec[3]){throw 'Question drift'}
        if($o.attribution -cne "Frozen $kg development excerpt" -or $o.modality -cne 'REPORTED' -or
           $o.polarity -cne 'UNSPECIFIED' -or $p.references.Count){throw 'Scope metadata drift'}
        if($o.role -cne 'SOURCE_EVIDENCE' -or $o.project_id -cne $kg -or $p.provider -cne $kg -or
           $p.corpus -cne $kg -or $p.locator -cne $spec[1] -or $o.scope -cne 'fixture' -or $o.id -cne $spec[2]){
            throw 'Scope or evidence role mismatch'
        }
        $record=New-LfoEvidenceRecord -Role $o.role -Text $o.text -Attribution $o.attribution -SourceId $p.source_id -Locator $p.locator -Revision $p.revision -ProjectId $kg -Scope $o.scope -Provider $kg -Corpus $kg -Modality $o.modality
        if($record.id -cne $o.id -or $record.provenance.content_sha256 -cne $p.content_sha256){throw 'Evidence drift'}
        Assert-LfoContentBoundary $o.text 'source'
        Assert-LfoContentBoundary $messages[2].content 'question'
        [ordered]@{kg=$kg;id=$o.id;locator=$p.locator;question_sha256=(Get-LfoResearchSha256 $messages[2].content)
            route='LOCAL';source_count=1;replay=@(Invoke-M07PacketReplay $kg $o $messages[2].content);live_recovery='not_observed'}
    }
    [ordered]@{schema='lfo-two-kg-v1';packets=$out}
}

function Invoke-LfoM07($mode,$x) {
    $plan=Read-LfoResearchJson "$PSScriptRoot/../experiments/research/M07.json"
    if($mode -eq 'ReplayTwoKG'){return Test-M07Packets $x $plan}
    if($mode -eq 'PrepareM07'){
        if((Get-M07Hash $x) -cne (Get-M07Hash $plan)){throw 'Unexpected plan'}
        return New-M07Profiles $plan
    }
    if($x.schema -cne 'lfo-m07-analysis-v1'){throw 'Invalid analysis version'}
    switch($mode){
        AnalyzeStudy {Measure-M07Study $x}
        AnalyzePairs {Measure-M07Pairs $x (New-M07Profiles $plan)}
        AnalyzePlateau {Measure-M07Plateau $x}
    }
}
