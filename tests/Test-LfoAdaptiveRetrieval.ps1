$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'src/LfoKnowledgeProvider.ps1')
$script:checks=0
function Check-Arl([bool]$Condition,[string]$Message){if(!$Condition){throw $Message};$script:checks++}
$registry=@{}
Register-LfoKnowledgeProvider $registry 'fixture' @{alpha=@('fixture')} {throw 'Legacy should not execute'} @{
    READ=@{PlanDescription='Read exact id. Arguments: id (string), limit (integer).';PlanArguments=@{id=@{type='string'};limit=@{type='integer'}};EvidenceRole='SOURCE_EVIDENCE';ValidateArguments={param($a) ($a.Count -eq 2 -and $a.id -is [string] -and $a.limit -eq 1)};Execute={param($r)
        $script:dispatches++
        if ($r.Arguments.id -ceq 'fail') {return [pscustomobject]@{Status='UNAVAILABLE';Hits=@()}}
        if ($r.Arguments.id -cin @('empty','empty2')) {return [pscustomobject]@{Status='OK';Hits=@()}}
        $id=if($r.Arguments.id -cin @('alias','conflict')){'a'}else{$r.Arguments.id}
        $project=if($id -ceq 'foreign'){'other'}else{$r.ProjectId}
        $text=if($id.StartsWith('big')){'x'*1024}else{'data '+$id}; $polarity=if($r.Arguments.id -ceq 'conflict'){'DENIES'}else{'UNSPECIFIED'}
        $hit=@{project_id=$project;corpus=$r.Corpus;text=$text;attribution='fixture';source_id=$id;locator=$id;revision='v1';scope='fixture';polarity=$polarity;modality='UNSPECIFIED'}
        if ($id -cin @('north','south')) {
            $hit.source_id='pond'; $hit.locator='survey:1'; $hit.scope=$id; $hit.text='The surface is frozen.'
        }
        [pscustomobject]@{Status='OK';Hits=@($hit)}
    }}
}
function Run-Arl([string[]]$Ids,[int]$Max=10,[string]$Policy='SCOPED',[object[]]$MemoryRecords=@()){
    $script:dispatches=0;$script:plans=0;$script:ids=$Ids;$script:lastMessages=@();$script:lastFormat=$null
    Invoke-LfoAdaptiveRetrieval (New-LfoKnowledgeTurn $registry 'alpha' 'fixture' 'fixture') 'Research question' $Policy {
        param($messages,$format,$adaptive)
        $id=$script:ids[$script:plans];$script:plans++;$script:lastMessages=@($messages);$script:lastFormat=$format
        if($id -ceq 'budget'){throw 'ARL_CONTEXT_BUDGET'}
        if($id -ceq 'NONE'){$raw='{"capability":"NONE","arguments":{}}'}else{$raw=ConvertTo-Json -InputObject @{capability='READ';arguments=@{id=$id;limit=1}} -Compress}
        [pscustomobject]@{message=[pscustomobject]@{content=$raw};done_reason='stop'}
    } -MaxRounds $Max -MemoryRecords $MemoryRecords -MemoryScope 'conversation:7'
}
$script:LfoFunctionalMemory=$true
$r=Run-Arl @('a','b')
Check-Arl ($script:dispatches -eq 1 -and $r.Adaptive.stop_reason -eq 'NO_PROGRESS' -and $r.Adaptive.rounds[0].coverage_gain -eq 0) 'Unverified documents do not prove coverage'
$r=Run-Arl @('empty','b')
Check-Arl ($script:dispatches -eq 1 -and $r.Adaptive.stop_reason -eq 'NO_MATCHES') 'No speculative retry'
$script:LfoFunctionalMemory=$false
Check-Arl ((Get-LfoAdaptiveMaxRounds $null) -eq 10) 'Default rounds'
$fixture=@{Role='SOURCE_EVIDENCE';ProjectId='alpha';Text='The surface is frozen.';SourceId='pond'
    Locator='survey:1';Revision='v1';Attribution='fixture';Provider='fixture';Corpus='fixture'}
$north=New-LfoEvidenceRecord @fixture -Scope north
$south=New-LfoEvidenceRecord @fixture -Scope south
$copy=New-LfoEvidenceRecord @fixture -Scope north
$legacy=New-LfoEvidenceRecord @fixture
$identity=ConvertTo-Json -InputObject @('SOURCE_EVIDENCE','alpha','fixture','fixture','pond','v1','survey:1',$legacy.provenance.content_sha256) -Compress
$sha=[Security.Cryptography.SHA256]::Create()
try { $legacyId=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($identity))).Replace('-','').ToLowerInvariant() }
finally { $sha.Dispose() }
Check-Arl ($legacy.id -ceq $legacyId) 'Unscoped evidence ID compatibility'
$pair=Select-LfoEvidenceContext SCOPED alpha @($north,$south,$copy)
Check-Arl ($pair.Items.Count -eq 2 -and $pair.DuplicateDrops -eq 1 -and $north.id -cne $south.id -and
    $north.id -ceq $copy.id -and $north.provenance.content_sha256 -ceq $south.provenance.content_sha256) 'Spatial scope collision'
$r=Run-Arl @('north','south','NONE')
Check-Arl ($r.Items.Count -eq 2 -and ($r.Items.scope -join ',') -ceq 'north,south' -and
    $r.Adaptive.stop_reason -cne 'EVIDENCE_ID_CONFLICT') 'Separate spatial scopes across rounds'
Check-Arl ((Get-LfoAdaptiveMaxRounds @{MaxRounds=1}) -eq 1) 'Explicit single round'
$bad=$false;try{$null=Get-LfoAdaptiveMaxRounds @{MaxRounds=0}}catch{$bad=$true};Check-Arl $bad 'Zero rejected'
$r=Run-Arl @('NONE');Check-Arl ($r.Status -ceq 'NOT_REQUESTED' -and $script:dispatches -eq 0 -and $script:plans -eq 1) 'NONE ordinary'
$r=Run-Arl @('a') 1;Check-Arl ($r.Status -ceq 'OK' -and $script:dispatches -eq 1 -and $script:plans -eq 1) 'Legacy single'
$r=Run-Arl @('a','NONE');Check-Arl ($r.Status -ceq 'OK' -and $r.Adaptive.retrieval_rounds -eq 1 -and $r.Adaptive.stop_reason -ceq 'MODEL_STOP') 'One then stop'
$r=Run-Arl @('a','b','NONE');Check-Arl ($r.Status -ceq 'OK' -and $r.Items.Count -eq 2 -and $script:dispatches -eq 2 -and $script:plans -eq 3) 'Two rounds cumulative'
Check-Arl (($script:lastMessages | ConvertTo-Json -Depth 10 -Compress).Contains('data a')) 'Planner sees evidence'
Check-Arl ($script:lastMessages[-1].content -ceq 'Research question') 'Real question last'
$read=@($script:lastFormat.properties.arguments.anyOf | Where-Object {$_.required -ccontains 'id'})[0]; Check-Arl ($script:lastMessages[0].content.Contains('ARGS: all listed fields required; no extras') -and !$script:lastMessages[0].content.Contains('"anyOf"') -and $script:lastMessages[0].content -match '(?m)^OP: READ\(id:T\d+,limit:T\d+\)' -and @($script:lastFormat.properties.capability.enum).Count -eq 2 -and $script:lastFormat.properties.capability.enum -ccontains 'READ' -and @($script:lastFormat.properties.arguments.anyOf).Count -eq 2 -and @($read.required).Count -eq 2 -and $read.required -ccontains 'id' -and $read.required -ccontains 'limit' -and $read.additionalProperties -eq $false -and $script:lastFormat.additionalProperties -eq $false) 'Compact catalogue preserves API branches and required argument names'
$r=Run-Arl @('a') 1;Check-Arl ($script:lastMessages[0].content.Contains('"anyOf"')) 'Single-operation prompt remains unchanged'
$r=Run-Arl @('a','b','NONE')
Check-Arl ($r.Adaptive.rounds[1].selected.Count -eq 2 -and $r.Adaptive.rounds[1].plan.arguments.id -ceq 'b') 'Per-round provenance'
$r=Run-Arl @('a','b','c') 3;Check-Arl ($r.Status -ceq 'PARTIAL' -and $r.Adaptive.stop_reason -ceq 'ROUND_LIMIT' -and $script:plans -eq 3 -and $script:dispatches -eq 3) 'Hard cap without extra model call'
$r=Run-Arl @('a','a');Check-Arl ($r.Adaptive.stop_reason -ceq 'REPEATED_PLAN' -and $script:dispatches -eq 1 -and $r.Items.Count -eq 1) 'Duplicate plan blocked'
$r=Run-Arl @('a','alias');Check-Arl ($r.Adaptive.stop_reason -ceq 'NO_PROGRESS' -and $r.Selection.DuplicateDrops -eq 1 -and $r.Items.Count -eq 1) 'Duplicate evidence stops'
$r=Run-Arl @('a','fail');Check-Arl ($r.Status -ceq 'PARTIAL' -and $r.Adaptive.stop_reason -ceq 'UNAVAILABLE' -and $r.Items.Count -eq 1) 'Later failure keeps evidence'
$r=Run-Arl @('a','budget');Check-Arl ($r.Status -ceq 'PARTIAL' -and $r.Adaptive.stop_reason -ceq 'CONTEXT_BUDGET' -and $script:dispatches -eq 1 -and $r.Items.Count -eq 1) 'Context stops before dispatch'
$r=Run-Arl @('empty','NONE');Check-Arl ($r.Status -ceq 'NO_MATCHES' -and $r.Items.Count -eq 0 -and $script:plans -eq 2 -and $script:dispatches -eq 1) 'No evidence after model stop'
$r=Run-Arl @('empty','a','NONE');Check-Arl ($r.Status -ceq 'PARTIAL' -and $r.Items.Count -eq 1 -and $script:dispatches -eq 2 -and $r.Adaptive.stop_reason -ceq 'MODEL_STOP') 'Recover with alternative retrieval'
$r=Run-Arl @('empty','empty');Check-Arl ($r.Adaptive.stop_reason -ceq 'REPEATED_PLAN' -and $script:dispatches -eq 1) 'Repeated empty plan blocked'
$r=Run-Arl @('a','empty','NONE');Check-Arl ($r.Status -ceq 'PARTIAL' -and $r.Items.Count -eq 1 -and $script:plans -eq 3) 'Miss after evidence preserves evidence'
$r=Run-Arl @('empty','empty2');Check-Arl ($r.Status -ceq 'NO_MATCHES' -and $r.Adaptive.stop_reason -ceq 'NO_MATCHES' -and $script:plans -eq 2 -and $script:dispatches -eq 2) 'Consecutive miss cap'
$r=Run-Arl @('empty','NONE');Check-Arl ($script:lastMessages[-2].content.Contains('"last_result"') -and $script:lastMessages[-2].content.Contains('"status":"NO_MATCHES"')) 'Planner sees previous outcome'
$r=Run-Arl @('a','foreign');Check-Arl ($r.Status -ceq 'PARTIAL' -and $r.Adaptive.stop_reason -ceq 'INVALID_RESULT' -and $r.Items.Count -eq 1) 'Scope isolation'
$r=Run-Arl @('a','b','NONE') 10 'EVIDENCE_ONLY';Check-Arl ($r.Status -ceq 'OK' -and $r.Items.Count -eq 2 -and @($r.Items|Where-Object {$_.role -cne 'SOURCE_EVIDENCE'}).Count -eq 0) 'Source-only role'
$r=Run-Arl @('a','conflict');Check-Arl ($r.Status -ceq 'PARTIAL' -and $r.Adaptive.stop_reason -ceq 'EVIDENCE_ID_CONFLICT' -and $r.Items[0].polarity -ceq 'UNSPECIFIED') 'Identity metadata conflict explicit'
$r=Run-Arl @(1..10|ForEach-Object{'big'+$_});Check-Arl ($r.Status -ceq 'PARTIAL' -and $r.Adaptive.stop_reason -ceq 'EVIDENCE_BUDGET' -and $r.Selection.Chars -le 12000 -and $r.Selection.BudgetDrops -gt 0) 'Cumulative evidence ceiling'
$r=Run-Arl @('a','b','NONE')
$record=$r.Items[0]
$before=ConvertTo-Json -InputObject $record -Depth 12 -Compress
$manifest=@(Get-LfoArlEvidenceManifest $r.Items)
Check-Arl ($manifest.Count -eq 2 -and $manifest[0].id -ceq $record.id -and $manifest[0].text -ceq $record.text -and $manifest[0].role -ceq $record.role -and $manifest[0].locator -ceq $record.provenance.locator -and $manifest[0].source_id -ceq $record.provenance.source_id -and $manifest[0].revision -ceq $record.provenance.revision -and $manifest[0].polarity -ceq $record.polarity -and $manifest[0].modality -ceq $record.modality -and $manifest[0].attribution -ceq $record.attribution) 'Planning projection preserves identity, content and epistemic metadata'
Check-Arl (((ConvertTo-Json -InputObject @($manifest) -Depth 12 -Compress).Length -lt (ConvertTo-Json -InputObject @($r.Items) -Depth 12 -Compress).Length) -and (ConvertTo-Json -InputObject $record -Depth 12 -Compress) -ceq $before) 'Projection smaller, original unchanged'
$memory=@([pscustomobject]@{SourceLayer='L0';SourceRef='turn:11';SourceTurn=11;Text='bounded historical excerpt'},[pscustomobject]@{SourceLayer='L2';SourceRef='fact:12';SourceTurn=12;Text='recorded state'})
$r=Run-Arl @('a','NONE') 10 'SCOPED' $memory
$packetText=@($script:lastMessages | Where-Object {$_.content.StartsWith('Adaptive retrieval state (quoted JSON data):')})[0].content
$packet=$packetText.Substring($packetText.IndexOf("`n")+1) | ConvertFrom-Json
Check-Arl ($packet.memory.Count -eq 2 -and $packet.memory[0].kind -ceq 'L0_HISTORY_EXCERPT' -and $packet.memory[1].kind -ceq 'L2_RECORDED_STATE' -and $packet.memory[0].scope -ceq 'conversation:7' -and $packet.memory[0].locator -ceq 'turn:11' -and $packet.memory[1].text -ceq 'recorded state' -and $packet.evidence[0].text -ceq 'data a' -and $r.Items.Count -eq 1) 'Scoped planner sees L3 and KG without merging evidence roles'
Check-Arl ($r.Adaptive.memory_selected.Count -eq 2 -and $r.Adaptive.memory_selected[0].locator -ceq 'turn:11' -and !$r.Adaptive.memory_selected[0].Contains('text')) 'L0 records L3 manifest locators without duplicating text'
$r=Run-Arl @('a','NONE') 10 'EVIDENCE_ONLY' $memory
Check-Arl ($r.Adaptive.memory_selected.Count -eq 0 -and !(($script:lastMessages|ConvertTo-Json -Depth 12 -Compress).Contains('bounded historical excerpt'))) 'EVIDENCE_ONLY excludes memory'
$r=Run-Arl @('a') 1 'SCOPED' $memory
Check-Arl (!(($script:lastMessages|ConvertTo-Json -Depth 12 -Compress).Contains('bounded historical excerpt'))) 'Single-operation planning unchanged'
Write-Host "G11 M02.8 ARL PASS ($script:checks checks)"
