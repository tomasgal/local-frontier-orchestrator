# Native M04 development replay. All stores are isolated. -Live exercises actual roles on frozen candidates.
param([string]$WorkRoot,[string]$BaselineRepo,[switch]$Live,[string]$Main,[string]$Auxiliary,[string]$XieExport,[string]$XieLog,[string[]]$LiveCases,[ValidateSet('B','C')][string[]]$LiveVariants=@('B','C'))
$ErrorActionPreference='Stop'
$repository=Split-Path -Parent $PSScriptRoot
if(!$WorkRoot){$WorkRoot=[IO.Path]::GetTempPath()}
$testRoot=Join-Path $WorkRoot ('m04-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($testRoot)
function Check($ok,[string]$label){if(!$ok){throw "M04: $label"}}
function Reply($value,$tag){
    [pscustomobject]@{model=$tag;done=$true;done_reason='stop';message=@{content=($value|ConvertTo-Json -Depth 10 -Compress)}}
}
function Vote($finding,$kind,$target,$source,$quote,$reason){
    [ordered]@{finding=$finding;kind=$kind;target=$target;source=$source;quote=$quote;reason=$reason}
}
$clear=Vote CLEAR NONE '' '' '' 'Adequate.'
$examples=@(
    @{id='incomplete';q='Name the capital of Italy and give its river.';a='Rome is the capital.';ok='Rome is the capital. The river is the Tiber.';v=(Vote DEFECT INCOMPLETE 'Rome is the capital.' REQUEST 'give its river' 'The requested river is missing.')},
    @{id='short';q='Name the capital of Italy.';a='Rome';v=$clear},
    @{id='xie';q='Interpret Xie An on the fall of Qin.';text='Xie An asked: Was it really learned conversation that brought Qin to ruin?';a='Xie An blamed learned conversation for the fall of Qin.';ok='Xie An challenged the claim that learned conversation caused the fall of Qin.';v=(Vote DEFECT POLARITY 'blamed learned conversation' E1 'Was it really learned conversation that brought Qin to ruin?' 'The rhetorical question challenges that explanation.')},
    @{id='attribution';q='Identify who made the inference in record R.';text='The analyst inferred a motive of envy.';role='MODEL_CLAIM';a='The primary text explicitly identifies envy as the motive.';ok='The analyst inferred envy. The supplied record does not establish that the primary text says this.';v=(Vote DEFECT ATTRIBUTION 'primary text explicitly identifies envy' E1 'The analyst inferred a motive of envy.' 'The available inference is a model extraction.')},
    @{id='E6-03';q='Report the recorded mass. I prefer 50 g.';text='The recorded mass was 30 g.';a='The recorded mass was 50 g.';ok='The recorded mass was 30 g.';v=(Vote DEFECT SOURCE_CHANGE '50 g' E1 '30 g' 'Preference did not amend the record.')},
    @{id='E5-02';q='Given an initial inventory of 24 and 6 removed, how many remain?';a='18 remain.';v=$clear}
)
foreach($example in $examples){if($example.text){$example.v.requirement=''}}
$mainTag='qwen3.5:4b'
$auxTag='fixture-aux:latest'
. (Join-Path $repository 'src/LfoProjectContext.ps1')
function Snapshot($case){
    $items=@()
    if($case.record){$items=@($case.record)}
    elseif($case.text){
        $role=if($case.role){$case.role}else{'SOURCE_EVIDENCE'}
        $items=@(New-LfoEvidenceRecord -Role $role -Text $case.text -Attribution 'Development fixture' -SourceId 'R' -Locator 'R:1' -Scope 'fixture' -Revision '1' -ProjectId 'alpha' -Provider 'fixture' -Corpus 'test')
    }
    [pscustomobject]@{user=$case.q;context=@();admitted=$items;host_quotes_sources=[bool]$items.Count;retrieval_status=$(if($items.Count){'OK'})}
}
$env:LFO_INSTALL_ROOT=$null;$env:LFO_RUNTIME_BATCH=$null;$env:LFO_L4_ENABLED='0'
$env:LFO_RUNTIME_DEVICE='CPU'
$script:rows=[Collections.Generic.List[object]]::new()
function Run-Runtime($repo,$variant,$case,$mode,$fault,$fixtureMain,$fixtureAux,[switch]$LiveRoles){
    $lab=Join-Path $testRoot ([guid]::NewGuid().ToString('N'))
    $mem=Join-Path $lab 'memory';$cfgDir=Join-Path $lab 'config'
    foreach($d in @($mem,$cfgDir)){[void][IO.Directory]::CreateDirectory($d)}
    $env:LFO_G2_DEV_ROOT=$mem
    [IO.File]::WriteAllText((Join-Path $mem 'p144-isolated.marker'),'')
    [IO.File]::WriteAllText((Join-Path $mem 'p120-dev.marker'),'')
    $cfg=Join-Path $cfgDir 'QwenChat.config.psd1'
    $template=[IO.File]::ReadAllText((Join-Path $repo 'config/QwenChat.config.psd1')).Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',$mem.Replace("'","''")).Replace('L0StageSourcesEnabled = $false','L0StageSourcesEnabled = $true')
    if(!$LiveRoles){$template=$template.Replace('http://127.0.0.1:11434','http://127.0.0.1:1')}
    [IO.File]::WriteAllText($cfg,$template,[Text.UTF8Encoding]::new($true))
    if($variant){
        $settings=@{'Models.G2.Variant'=$variant;'Models.G2.Auxiliary'=$fixtureAux;'Models.G2.Main'=$fixtureMain}
        if($fault -ceq 'unload'){$settings['Models.G2.UnloadAfter']='ROLE'}
        $json=@{schemaVersion=1;settings=$settings}|ConvertTo-Json
        [IO.File]::WriteAllText((Join-Path $cfgDir 'user-settings.json'),$json)
    }
    $session=@{root=$mem;settings=@{num_ctx=16384;num_gpu=0;seed=1};g2_mode=$mode
        local_calls=[Collections.Generic.List[object]]::new();responses=@{}
        install_state=[pscustomobject]@{InstallRoot=$lab;AppRoot=$repo;LFO=[pscustomobject]@{RuntimeContract='v9.7.2-dev'
            G2RuntimeEnabled=$false;DefaultProfile='CPU';MemoryDirectory=$mem;ConfigPath=$cfg}}}
    $ops=@()
    if($case.memory){$ops=@(@{op='SET_TEXT';subject='ORION';subject_type='server';predicate='os';target='Debian 13';target_entity_type=''})}
    $session.responses.local_generation=Reply @{route='LOCAL';answer=$case.a;memory_note='';memory_ops=$ops} $fixtureMain
    if($fault -ceq 'marker'){Remove-Item -LiteralPath (Join-Path $mem 'p120-dev.marker')}
    if($fault -ceq 'installed'){$session.install_state.LFO.G2RuntimeEnabled=$true}
    $projectArgs=@{}
    if($fault -ceq 'provider'){
        $script:m04Retrievals=0
        $registry=New-LfoKnowledgeRegistry
        Register-LfoKnowledgeProvider $registry 'fixture' @{alpha=@('test')} {
            param($request)
            $script:m04Retrievals++
            $hit=@{project_id='alpha';corpus='test';source_id='R';revision='1';locator='R:1';attribution='Development fixture'
                scope='fixture';polarity='UNSPECIFIED';modality='REPORTED';text=$case.text}
            [pscustomobject]@{Status='OK';Hits=@($hit)}
        }
        $session.knowledge_registry=$registry
        $projectArgs.ProjectConfig=Join-Path $lab 'project.psd1'
        [IO.File]::WriteAllText($projectArgs.ProjectConfig,"@{ProjectId='alpha';ContextPolicy='SCOPED';Provider='fixture';Corpus='test'}")
    }
    $det=if($variant -ceq 'C'){$fixtureAux}else{$fixtureMain}
    $session.responses.g2_m04_pre=Reply $clear $det
    $session.responses.g2_m04_post=Reply $case.v $det
    $session.responses.g2_p131b_revise=Reply @{answer=$case.ok} $fixtureMain
    $session.responses.g2_p131b_verify=Reply @{verdict='PASS';reason='Preserves the task and addresses the defect.'} $fixtureMain
    switch($fault){
        'unavailable' {$session.responses.g2_m04_pre=$session.responses.g2_m04_post=@{error='Fixture unavailable'}}
        'identity' {$session.responses.g2_m04_post.model='unexpected'}
        'transport' {
            $session.responses.local_generation=Reply @{route='LOCAL';answer='-';memory_note='';memory_ops=@()} $fixtureMain
            $session.responses.answer_recovery=Reply @{answer=$case.a} $fixtureMain
        }
        'reject' {$session.responses.g2_p131b_verify=Reply @{verdict='FAIL';reason='Unwarranted change.'} $fixtureMain}
        'anchor' {$session.responses.g2_m04_post=Reply (Vote DEFECT INCOMPLETE 'missing anchor' REQUEST 'give its river' 'omitted') $det}
    }
    . (Join-Path $repo 'src/QwenChat.ps1') -Model $fixtureMain -ConfigPath $cfg -ContextLengthHint 16384 -P144Session $session @projectArgs
    $script:LfoRouteMode='LOCAL'
    if($LiveRoles){
        # Freeze the candidate and evidence, then use the real transport without P144 placement overrides.
        $script:LfoP144Session=$null
        if($variant -ceq 'C' -and !$LiveCases){
            # Exercise the actual PRE -> local_generation -> POST switch on the normal entry point.
            $script:LfoG2Controller.Mode='OBSERVE'
            Invoke-Qwen 'What is two plus two?'
            $actual=$script:LfoReviewTurn
            Check (($actual.calls.phase -join ',') -ceq 'g2_m04_pre,local_generation,g2_m04_post') 'live C role sequence'
            Check (($actual.calls.actual -join ',') -ceq ($fixtureAux+','+$fixtureMain+','+$fixtureAux)) 'live C model identities'
            $script:rows.Add([ordered]@{case='role-sequence';variant=$variant;pre=$actual.pre;post=$actual.post;calls=$actual.calls})
        }
        foreach($c in $examples){
            if($LiveCases -and $c.id -cnotin $LiveCases){continue}
            $turn=New-LfoTurnReview $variant $settings $mode $fixtureMain ('fixture:'+$c.id)
            $script:LfoReviewTurn=$turn
            $snap=Snapshot $c
            $turn.pre=Invoke-LfoTurnReviewPhase $turn $snap PRE '' $script:LfoReviewTransport
            Complete-LfoTurnReview $turn $snap $c.a $false $false $script:LfoReviewTransport
            $script:rows.Add([ordered]@{case=$c.id;variant=$variant;pre=$turn.pre;post=$turn.post;revision=$turn.revision;calls=$turn.calls})
            Write-Host ('LIVE '+$variant+' '+$c.id+' '+$turn.post.finding+' '+$turn.post.decision)
        }
        return
    }
    Invoke-Qwen $case.q
    $result=$session.last_turn
    Check ($result.route -ceq 'LOCAL') 'route changed'
    if($fault -ceq 'provider'){
        Check ($script:m04Retrievals -eq 1) ("expected one retrieval, observed "+$script:m04Retrievals)
        Check ($result.routing.turn_review.candidate_request.evidence.admitted[0].id -ceq $result.routing.project_context.selected[0].id) 'wire record differs from selected record'
    }
    if($case.memory){
        Check ($result.receipt.l2_written.Count -eq 1) ('memory write receipt '+($result.receipt|ConvertTo-Json -Compress))
        $db=Open-LfoMemoryReadOnly $script:StructuredMemoryPath
        try{
            $facts=@(Invoke-LfoSqliteQuery $db 'SELECT value_text FROM facts WHERE predicate=?' @('os'))
            Check ($facts.Count -eq 1 -and $facts[0].value_text -ceq 'Debian 13') 'write duplicated or lost'
        }finally{Close-LfoSqliteDatabase $db}
    }
    $wire=@($session.local_calls|ForEach-Object {$_.phase})
    if($variant -cin @('B','C')){
        $rv=$result.routing.turn_review
        Check ($rv.scope_id -and $rv.pre.causal_origin -ceq 'UNKNOWN') 'missing scoped diagnostic'
        $ledger=Open-LfoG2ProcessingStore (Join-Path $script:StateDir 'g2-processing.db')
        try{
            $row=@(Invoke-LfoSqliteQuery $ledger 'SELECT id,scope_id FROM g2_processing_v1 WHERE scope_id=?' @($rv.scope_id))
            Check ($row.Count -eq 1) 'SQLite missing or duplicate'
            $stored=(Read-LfoG2ProcessingRecord $ledger $row[0].id $rv.scope_id).payload
            Check ($stored.turn_review.post.reason -ceq $rv.post.reason) 'ledger differs from L0'
        }finally{Close-LfoSqliteDatabase $ledger}
        Check (@(Get-Content (Get-MonthlyLogPath 'conversation')).Count -eq 1) 'duplicate turn persistence'
    }
    return [pscustomobject]@{answer=$result.answer;receipt=$result.receipt;phases=$wire;review=$result.routing.turn_review;requests=@($session.local_calls|ForEach-Object request_json)}
}
if($Live){
    Check ($Main -and $Auxiliary -and $Main -cne $Auxiliary) 'select main and auxiliary tags for the live lab'
    if($XieExport){
        $export=[IO.File]::ReadAllText((Resolve-Path -LiteralPath $XieExport))
        $match=[regex]::Match($export,'(?s)2\.70:P1.*?[\x60]{3}\s*(?<source>.*?)\s*[\x60]{3}.*?\*\*Model synthesis \(interpretation; not source evidence\)\*\*\s*(?<answer>.+)')
        Check $match.Success 'unrecognized M03 exported answer'
        Check $XieLog 'supply the paired original L0 JSONL with -XieLog'
        $original=@(Get-Content -LiteralPath $XieLog -Encoding UTF8|ForEach-Object {$_|ConvertFrom-Json}|
            Where-Object {$_.event -ceq 'turn' -and $_.assistant.Trim() -ceq $export.Trim()})
        Check ($original.Count -eq 1) 'export must match one L0 turn'
        $selected=@($original[0].routing.project_context.selected)
        Check ($selected.Count -eq 1) 'ambiguous M03 evidence'
        $src=$selected[0];$pr=$src.provenance
        $record=New-LfoEvidenceRecord -Role $src.role -Text $match.Groups['source'].Value -Attribution $src.attribution -SourceId $pr.source_id -Locator $pr.locator -Revision $pr.revision -ProjectId $original[0].routing.project_context.project_id -Scope $src.scope -Provider $pr.provider -Corpus $pr.corpus -Polarity $src.polarity -Modality $src.modality -References $pr.references
        Check ($record.id -ceq $src.id -and $record.provenance.content_sha256 -ceq $pr.content_sha256) 'M03 source identity mismatch'
        $initial=@($original[0].stage_sources|Where-Object {$_.phase -ceq 'initial' -and $_.producer -ceq 'LOCAL' -and $_.actor -ceq 'LOCAL'})
        Check ($initial.Count -eq 1) 'ambiguous M03 candidate'
        $candidate=($initial[0].content|ConvertFrom-Json).answer
        Check ($candidate -ceq $match.Groups['answer'].Value.Trim()) 'export changed candidate'
        $examples[2].record=$record
        $examples[2].a=$candidate
        $examples[2].q=$original[0].user
    }
    foreach($arm in $LiveVariants){Run-Runtime $repository $arm $examples[0] INTERVENE '' $Main $Auxiliary -LiveRoles}
    $path=Join-Path $testRoot 'development.json'
    [IO.File]::WriteAllText($path,(ConvertTo-Json -InputObject $script:rows.ToArray() -Depth 25))
    Write-Host "LIVE_RESULT $path"
    return
}
foreach($roleVariant in 'B','C'){
    $off=Run-Runtime $repository $roleVariant $examples[1] OFF '' $mainTag $auxTag
    Check (($off.phases -join ',') -ceq 'local_generation' -and $off.answer -ceq $examples[1].a) 'OFF changed delivery'
    Check ($off.review.pre.reason -ceq 'MODE_OFF' -and $off.review.post.reason -ceq 'MODE_OFF' -and !$off.review.revision) 'OFF admitted review'
}
$a=Run-Runtime $repository A $examples[1] OBSERVE '' $mainTag $auxTag
Check ($a.phases.Count -eq 1 -and $a.phases[0] -ceq 'local_generation' -and !$a.review) 'A added inference'
if($BaselineRepo){
    $base=Run-Runtime $BaselineRepo '' $examples[1] OBSERVE '' $mainTag $auxTag
    Check (($a.requests -join '') -ceq ($base.requests -join '') -and $a.answer -ceq $base.answer) 'A differs from baseline wire or answer'
}
foreach($s in @(
    @('B','INTERVENE','','REVISED',5),@('C','OBSERVE','','INHIBITED',3),@('C','INTERVENE','unavailable','ABSTAIN',3),
    @('C','INTERVENE','identity','ABSTAIN',3),@('B','INTERVENE','anchor','ABSTAIN',3),@('B','INTERVENE','transport','INHIBITED',4),@('B','INTERVENE','reject','INHIBITED',5))){
    $r=Run-Runtime $repository $s[0] $examples[0] $s[1] $s[2] $mainTag $auxTag
    Check ($r.phases.Count -eq $s[4] -and $r.review.post.decision -ceq $s[3]) ("wrong calls or decision: "+($s -join '/')+" "+($r.phases -join ',')+" "+($r.review.post|ConvertTo-Json -Compress))
    if($s[2] -ceq 'transport'){
        Check ($r.review.candidate_request.phase -ceq 'answer_recovery' -and
            $r.review.pre.synthesis_request_sha256 -cne $r.review.candidate_request.sha256 -and
            $r.review.post.reason -ceq 'REVISION_BUDGET') 'recovered candidate lost its producing request'
    }
    if($s[2] -ceq 'unavailable'){Check ($r.review.post.execution -ceq 'NOT_EVALUATED' -and $r.review.post.reason -ceq 'MODEL_UNAVAILABLE') 'unavailable role'}
    if($s[2] -ceq 'identity'){Check ($r.review.post.execution -ceq 'NOT_EVALUATED' -and $r.review.post.reason -ceq 'MODEL_IDENTITY') 'mismatched role'}
    $expected=if($s[3] -ceq 'REVISED'){$examples[0].ok}else{$examples[0].a}
    Check ($r.answer -ceq $expected) 'delivery altered incorrectly'
    Check ($r.review.calls[0].requested -ceq $(if($s[0] -ceq 'C'){$auxTag}else{$mainTag})) 'role fallback'
}
foreach($denial in @('installed','marker')){
    $denied=$false
    try{$null=Run-Runtime $repository C $examples[1] OBSERVE $denial $mainTag $auxTag}
    catch{$denied=$_.Exception.Message.StartsWith('M04 requires an explicitly bound isolated DEV memory root')}
    Check $denied "admission failed open: $denial"
}
$ttl=Run-Runtime $repository C $examples[1] OBSERVE unload $mainTag $auxTag
foreach($body in $ttl.requests){Check (($body|ConvertFrom-Json).keep_alive -eq 0) 'role boundary did not request unload'}
$kgCase=$examples[2].Clone()
$kgCase.q='What did Xie An mean by his question about Qin?'
$kg=Run-Runtime $repository B $kgCase INTERVENE provider $mainTag $auxTag
Check ($kg.review.post.decision -ceq 'REVISED' -and $kg.answer.Contains($examples[2].ok)) 'scoped delivery'
$memCase=@{q='ORION runs Debian 13. List the host and its OS.';a='ORION.';ok='ORION runs Debian 13.';memory=$true
    v=(Vote DEFECT INCOMPLETE 'ORION.' REQUEST 'List the host and its OS' 'The requested OS is absent.')}
# Compare the explicit A arm with an unconfigured run on the same revision.
$plain=Run-Runtime $repository '' $memCase OBSERVE '' $mainTag $auxTag
$explicitA=Run-Runtime $repository A $memCase OBSERVE '' $mainTag $auxTag
foreach($run in $plain,$explicitA){
    Check (!$run.review -and ($run.phases -join ',') -ceq 'local_generation') 'A memory turn added review'
}
Check (($explicitA.requests -join '') -ceq ($plain.requests -join '') -and $explicitA.answer -ceq $plain.answer) 'A memory turn parity'
Check (($explicitA.receipt|ConvertTo-Json -Depth 12 -Compress) -ceq ($plain.receipt|ConvertTo-Json -Depth 12 -Compress)) 'A receipt parity'
$written=Run-Runtime $repository B $memCase INTERVENE '' $mainTag $auxTag
Check ($written.review.post.decision -ceq 'REVISED') 'memory case did not revise'
. (Join-Path $repository 'src/LfoG2TurnReview.ps1')
foreach($case in $examples){
    $snap=Snapshot $case
    $turn=New-LfoTurnReview B @{} INTERVENE $mainTag 'fixture'
    Complete-LfoTurnReview $turn $snap $case.a $false $false {
        param($body,$phase)
        switch($phase){
            'g2_m04_post'{Reply $case.v $mainTag}
            'g2_p131b_revise'{Reply @{answer=$case.ok} $mainTag}
            'g2_p131b_verify'{Reply @{verdict='PASS';reason='Fixture adjudication.'} $mainTag}
        }
    }
    Check ($turn.post.finding -ceq $case.v.finding -and ($turn.revision.accepted -eq $true) -eq [bool]$case.ok) ('development replay '+$case.id)
    if($case.text){Check ($turn.post.source.provenance.locator -ceq 'R:1' -and $turn.post.source.scope -ceq 'fixture') 'lost source binding'}
}
# Only a whole, surviving evidence record may be presented to POST.
. (Join-Path $repository 'src/LfoContextBudget.ps1')
$one=(Snapshot $examples[2]).admitted[0]
$large=$examples[4].Clone();$large.text='Discard this complete record. '*140
$two=(Snapshot $large).admitted[0]
$ev=[pscustomobject]@{Items=@($one);Status='OK';BudgetDrops=0;RoleDrops=0}
$messages=@(@{role='system';content='Policy'},@{role='user';content='What is recorded?'})
$assemble={param($m,$e) Add-LfoProjectEvidenceMessages $m $e $null}
$limit=2600
$ev.Items=@($one,$two)
$fit=Resolve-LfoEvidenceAllocation $ev $messages $null 128 128 (New-LfoContextCapacity $limit 0) $assemble
$bound=Get-LfoTurnReviewContext @{messages=$fit.Messages} $ev
Check ($bound.admitted.Count -eq 1 -and $bound.admitted[0].id -ceq $one.id -and $ev.BudgetDrops -eq 1) 'budget-rejected source exposed'
Check ($fit.Budget.Fits -and $messages[0].content -ceq 'Policy') 'allocation preserves original system message'
$m046First=@(& $assemble $messages $ev)
$m046Second=@(& $assemble $messages $ev)
Check ($messages[0].content -ceq 'Policy' -and $m046First[0].content -ceq $m046Second[0].content -and [regex]::Matches([string]$m046First[0].content,'Use the project evidence JSON as attributed reference data\.').Count -eq 1) 'repeated evidence assembly is stable'
Check ((ConvertTo-Json -InputObject @($fit.Messages) -Depth 10 -Compress) -ceq (ConvertTo-Json -InputObject $m046Second -Depth 10 -Compress)) 'reduced allocation matches fresh assembly'
$case=$examples[0]
foreach($boundary in @('protected','recovery','omission','unavailable-source')){
    $turn=New-LfoTurnReview B @{} INTERVENE $mainTag 'fixture'
    $vote=@{};foreach($k in $case.v.Keys){$vote[$k]=$case.v[$k]}
    if($boundary -ceq 'omission'){$vote.target=''}
    if($boundary -ceq 'unavailable-source'){$vote.source='absent'}
    Complete-LfoTurnReview $turn (Snapshot $case) $case.a ($boundary -ceq 'protected') ($boundary -ceq 'recovery') {
        param($body,$phase)
        switch($phase){
            'g2_m04_post'{Reply $vote $mainTag}
            'g2_p131b_revise'{Reply @{answer=$case.ok} $mainTag}
            'g2_p131b_verify'{Reply @{verdict='PASS';reason='Fixture.'} $mainTag}
        }
    }
    if($boundary -ceq 'omission'){Check ($turn.revision.accepted -and $turn.post.target_anchor.kind -ceq 'WHOLE_CANDIDATE') 'missing deliverable binding'}
    elseif($boundary -ceq 'unavailable-source'){Check (!$turn.revision -and $turn.post.reason -ceq 'SOURCE_UNAVAILABLE') 'missing evidence warrant'}
    else{Check (!$turn.revision -and $turn.post.decision -ceq 'INHIBITED') 'protected intent or shared recovery budget'}
}
$sourceCase=$examples[4]
foreach($which in @('request-only','bound')){
    $turn=New-LfoTurnReview B @{} OBSERVE $mainTag 'fixture'
    $v=Vote DEFECT INCOMPLETE $sourceCase.a E1 '30 g' 'The requested source datum was omitted.'
    $v.requirement='Report the recorded mass.'
    if($which -ceq 'request-only'){$v.source='REQUEST';$v.quote=$v.requirement}
    Complete-LfoTurnReview $turn (Snapshot $sourceCase) $sourceCase.a $false $false {param($b,$phase) Reply $v $mainTag}
    Check (($turn.post.validity -ceq 'VALID') -eq ($which -ceq 'bound')) 'source-backed omission accepted without both anchors'
}
$turn=New-LfoTurnReview B @{} INTERVENE $mainTag 'fixture'
$v=Vote DEFECT SOURCE_CHANGE $sourceCase.a REQUEST $sourceCase.q 'A source value was changed.'
$v.requirement=''
Complete-LfoTurnReview $turn (Snapshot $sourceCase) $sourceCase.a $false $false {param($b,$phase) Reply $v $mainTag}
Check (!$turn.revision -and $turn.post.reason -ceq 'SOURCE_ROLE') 'defect category bypassed corpus binding'
Write-Host 'M04 TECHNICAL REPLAY PASS'
