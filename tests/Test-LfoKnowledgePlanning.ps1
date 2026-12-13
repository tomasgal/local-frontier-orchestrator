# M02.3c2: real runtime, deterministic replay; no live Ollama or SurrealDB.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'src/LfoProjectContext.ps1')
$checks=0
function Check-Plan([bool]$Condition,[string]$Label) {
    if (!$Condition) { throw $Label }
    $script:checks++
}
$registry=New-LfoKnowledgeRegistry
$script:plannerDispatches=0
$script:legacyDispatches=0
$legacy = {param($r) $script:legacyDispatches++; [pscustomobject]@{Status='OK';Hits=@()}}
$validate={param($a) ($a.Count -eq 2 -and $a.person -is [string] -and $a.person -ceq 'Fixture Person' -and $a.limit -eq 2)}
$execute={param($r)
    $script:plannerDispatches++
    $hit=@{project_id=$r.ProjectId;corpus=$r.Corpus;text='PRIVATE-PLANNING-FIXTURE';attribution='fixture model';source_id='claim-1';locator='claim:1.1:r001';revision='v1';scope='1.1';polarity='DENIES';modality='REPORTED'}
    [pscustomobject]@{Status='OK';Hits=@($hit)}
}
Register-LfoKnowledgeProvider $registry 'fixture' @{alpha=@('fixture')} $legacy @{
    FIND_RELATIONS=@{ValidateArguments=$validate;Execute=$execute;EvidenceRole='MODEL_CLAIM';PlanDescription='Arguments: person (string); limit (integer).'}
    HIDDEN=@{ValidateArguments={param($a) $true};Execute={throw 'Hidden operation must not execute.'}}
}
Register-LfoKnowledgeProvider $registry 'legacy' @{alpha=@('fixture')} $legacy
Register-LfoKnowledgeProvider $registry 'second' @{alpha=@('other-corpus')} $legacy @{
    FIND_RELATIONS=@{ValidateArguments=$validate;Execute=$execute;EvidenceRole='MODEL_CLAIM';PlanDescription='Arguments: person (string); limit (integer).'}
}
$validJson='{"capability":"FIND_RELATIONS","arguments_json":"{\"person\":\"Fixture Person\",\"limit\":2}"}'
$script:plannerCalls=0
$script:plannerJson=$validJson
$generate={param($messages,$format)
    $script:plannerCalls++
    if (($format.properties.capability.enum -join ',') -cne 'NONE,FIND_RELATIONS' -or $messages.Count -ne 2 -or $messages[-1].content -cne 'Who is related?') { throw 'Unexpected planner request.' }
    [pscustomobject]@{done=$true;done_reason='stop';message=@{content=$script:plannerJson}}
}
$turn=New-LfoKnowledgeTurn $registry 'alpha' 'fixture' 'fixture'
$r=Invoke-LfoKnowledgePlanning $turn 'Who is related?' 'SCOPED' $generate
Check-Plan ($r.Status -ceq 'OK' -and $r.PlannedCapability -ceq 'FIND_RELATIONS' -and $r.Items.Count -eq 1 -and $r.Items[0].role -ceq 'MODEL_CLAIM' -and $script:plannerDispatches -eq 1) 'Valid typed plan did not dispatch.'
Check-Plan ((Invoke-LfoKnowledgePlanning $turn 'Who is related?' 'SCOPED' $generate).Status -ceq 'INVALID_PLAN' -and $script:plannerCalls -eq 1) 'Second planning call after dispatch.'
$script:plannerJson='{"capability":"NONE","arguments_json":"{}"}'
$r=Invoke-LfoKnowledgePlanning (New-LfoKnowledgeTurn $registry 'alpha' 'fixture' 'fixture') 'Who is related?' 'SCOPED' $generate
Check-Plan ($r.Status -ceq 'NOT_REQUESTED' -and $script:plannerDispatches -eq 1) 'NONE dispatched.'
foreach ($bad in @(
    '{"capability":"HIDDEN","arguments_json":"{}"}',
    '{"capability":"FIND_RELATIONS","arguments_json":"{\"person\":\"Fixture Person\",\"limit\":\"2\"}"}',
    '{"capability":"FIND_RELATIONS","arguments_json":"{\"person\":\"Fixture Person\",\"limit\":2}","provider":"foreign"}',
    '{"capability":"FIND_RELATIONS","arguments_json":"[]"}',
    '{"capability":"NONE","arguments_json":"{\"limit\":2}"}'
)) {
    $script:plannerJson=$bad
    $r=Invoke-LfoKnowledgePlanning (New-LfoKnowledgeTurn $registry 'alpha' 'fixture' 'fixture') 'Who is related?' 'SCOPED' $generate
    Check-Plan ($r.Status -ceq 'INVALID_PLAN' -and $script:plannerDispatches -eq 1) 'Malformed or unauthorized plan dispatched.'
}
$before=$script:plannerCalls
$r=Invoke-LfoKnowledgePlanning (New-LfoKnowledgeTurn $registry 'alpha' 'fixture' 'fixture') 'Who is related?' 'EVIDENCE_ONLY' $generate
Check-Plan ($r.Status -ceq 'NO_ELIGIBLE_OPERATION' -and $script:plannerCalls -eq $before) 'Claim-only operation admitted by evidence-only policy.'
$r=Invoke-LfoKnowledgePlanning (New-LfoKnowledgeTurn $registry 'alpha' 'fixture' 'fixture') 'Who is related?' 'SCOPED' {throw 'fixture unavailable'}
Check-Plan ($r.Status -ceq 'PLAN_UNAVAILABLE' -and $script:plannerDispatches -eq 1) 'Planner failure dispatched.'
Check-Plan ((Get-LfoKnowledgePlanningOperations (New-LfoKnowledgeTurn $registry 'alpha' 'legacy' 'fixture')).Count -eq 0) 'Legacy provider advertised model planning.'
$previous=@(@{role='user';content='Earlier question'},@{role='assistant';content="[KG turn: provider=fixture; corpus=fixture]`nEarlier answer"},@{role='user';content='Follow-up'})
$history=@(Get-LfoKgPlanningHistory $previous 'Follow-up' 'SCOPED')
Check-Plan ($history.Count -eq 2 -and $history[-1].content.Contains('corpus=fixture') -and @(Get-LfoKgPlanningHistory $previous 'Follow-up' 'EVIDENCE_ONLY').Count -eq 0) 'History isolation or current question exclusion failed.'
$historyGenerate={param($messages,$format)
    if ($messages.Count -ne 3 -or !$messages[0].content.Contains('corpus=other-corpus') -or !$messages[1].content.Contains('corpus=fixture') -or $messages[-1].content -cne 'Follow-up') {throw 'History/scope mismatch.'}
    [pscustomobject]@{done=$true;done_reason='stop';message=@{content=$validJson}}
}
$r=Invoke-LfoKnowledgePlanning (New-LfoKnowledgeTurn $registry 'alpha' 'second' 'other-corpus') 'Follow-up' 'SCOPED' $historyGenerate -History $history
Check-Plan ($r.Status -ceq 'OK' -and $r.Items[0].provenance.corpus -ceq 'other-corpus') 'Prior context selected the wrong corpus.'
# Direct delivery tests cover roles, incomplete/empty retrieval and literal data.
$deliveryProject=[pscustomobject]@{Provider='fixture';Corpus='fixture'}
$script:deliveryText='Literal **source**' + "`n" + ('`'*3) + "`n" + [char]0x010D
$sourceRecord=New-LfoEvidenceRecord -Role SOURCE_EVIDENCE -Text $script:deliveryText -Attribution 'fixture corpus' -SourceId 'p1' -Locator '1.1:P1' -Revision 'v1' -ProjectId 'alpha' -Scope '1.1' -Provider 'fixture' -Corpus 'fixture'
$claimRecord=New-LfoEvidenceRecord -Role MODEL_CLAIM -Text 'fixture claim data' -Attribution 'fixture extraction' -SourceId 'c1' -Locator 'claim:1.1:r001' -Revision 'v1' -ProjectId 'alpha' -Scope '1.1' -Provider 'fixture' -Corpus 'fixture'
$d=[pscustomobject]@{Status='PARTIAL';Items=@($sourceRecord,$claimRecord);Omission='PROVIDER_LIMIT';ScopeDrops=0;RoleDrops=0;BudgetDrops=2;DuplicateDrops=0}
$delivery=New-LfoKgDelivery $d $deliveryProject 'Fixture synthesis.'
Check-Plan ($delivery.Applied -and !$delivery.SuppressModel -and $delivery.Answer.Contains($script:deliveryText) -and $delivery.Answer.Contains(('`'*4)+"`n"+$script:deliveryText+"`n"+('`'*4)) -and $delivery.Answer.Contains('SOURCE_EVIDENCE | fixture/fixture | 1.1:P1') -and $delivery.Answer.Contains('MODEL_CLAIM | fixture/fixture | claim:1.1:r001') -and !$delivery.Answer.Contains('fixture claim data') -and $delivery.Answer.Contains('budget=2') -and $delivery.Answer.Contains('Fixture synthesis.')) 'Literal source delivery or bounded role/status display failed.'
foreach ($status in @('UNAVAILABLE','INVALID_PLAN','PLAN_UNAVAILABLE','NO_MATCHES','NO_PREDICATES','NO_ELIGIBLE_OPERATION','PARTIAL')) {
    $d.Status=$status; $d.Items=@()
    $delivery=New-LfoKgDelivery $d $deliveryProject 'Unsupported model assertion.'
    Check-Plan ($delivery.SuppressModel -and $delivery.Answer.Contains($status) -and !$delivery.Answer.Contains('Unsupported model assertion.') -and $delivery.Answer.Contains('No conclusion about corpus contents follows.')) ('Empty delivery failed: '+$status)
}
foreach ($status in @('DISABLED','NOT_REQUESTED')) {
    $d.Status=$status
    $delivery=New-LfoKgDelivery $d $deliveryProject 'Ordinary response.'
    Check-Plan (!$delivery.Applied -and $delivery.Answer -ceq 'Ordinary response.') ('Ordinary delivery changed: '+$status)
}
Register-LfoKnowledgeProvider $registry 'sourcefixture' @{alpha=@('sourcefixture')} $legacy @{
    GET_EVIDENCE=@{ValidateArguments={param($a) ($a.Count -eq 1 -and $a.limit -eq 1)};EvidenceRole='SOURCE_EVIDENCE';PlanDescription='Arguments: limit (integer).';Execute={param($r)
        if ($script:deliveryFail) { return [pscustomobject]@{Status='UNAVAILABLE';Hits=@()} }
        $hit=@{project_id=$r.ProjectId;corpus=$r.Corpus;text=$script:deliveryText;attribution='fixture corpus';source_id='p1';locator='1.1:P1';revision='v1';scope='1.1';polarity='UNSPECIFIED';modality='UNSPECIFIED'}
        [pscustomobject]@{Status='OK';Hits=@($hit)}
    }}
}
Write-Host 'PASS: bounded planning contract, NONE, scope and failure cases'

# Reuse the already accepted M01 P144 isolated runtime pattern.
$root=Join-Path ([IO.Path]::GetTempPath()) ('lfo-g11-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($root)
$environmentOverrides=@{ LFO_INSTALL_ROOT=$null; LFO_RUNTIME_BATCH=$null; LFO_RUNTIME_DEVICE='CPU'; LFO_L4_ENABLED='1';
    LFO_L4_ENDPOINT='http://127.0.0.1:1'; LFO_L4_RUNTIME_CREDENTIAL='unexpected.xml'; LFO_EPISTEMIC_PROFILE=$null;
    LFO_G2_RUNTIME_OBSERVE=$null; LFO_G2_MODELS_CONFIG=$null; LFO_G2_COMPUTE_SHADOW=$null }
$oldEnvironment=@{}
foreach ($name in $environmentOverrides.Keys) {
    $oldEnvironment[$name]=[Environment]::GetEnvironmentVariable($name,'Process')
    [Environment]::SetEnvironmentVariable($name,$environmentOverrides[$name],'Process')
}
try {
    $base=Join-Path $root 'memory'
    [void][IO.Directory]::CreateDirectory($base)
    [IO.File]::WriteAllText((Join-Path $base 'p144-isolated.marker'),'')
    $fixtureConfigPath=Join-Path $root 'qwen.psd1'
    $template=[IO.File]::ReadAllText((Join-Path $repo 'config/QwenChat.config.psd1'))
    $template=$template.Replace('http://127.0.0.1:11434','http://127.0.0.1:1').Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',$base.Replace("'","''"))
    $template=$template.Replace('L0StageSourcesEnabled = $false','L0StageSourcesEnabled = $true').Replace('StructuredReadEnabled = $false','StructuredReadEnabled = $true')
    [IO.File]::WriteAllText($fixtureConfigPath,$template,[Text.UTF8Encoding]::new($true))
    $projectFile=Join-Path $root 'project.psd1'
    $session=[ordered]@{ root=$base; settings=@{num_ctx=8192;num_gpu=0;seed=1}; g2_mode='OBSERVE'
        local_calls=[Collections.Generic.List[object]]::new(); knowledge_registry=$registry; responses=@{}; provider=$null; last_turn=$null
        install_state=[pscustomobject]@{InstallRoot=$base;AppRoot=$repo;LFO=[pscustomobject]@{RuntimeContract='v9.7.2-dev';
            G2RuntimeEnabled=$true;DefaultProfile='CPU';MemoryDirectory=$base;ConfigPath=$fixtureConfigPath}} }
    $session.responses.local_generation=[pscustomobject]@{model='qwen3.5:4b';done=$true;done_reason='stop';message=@{content='{"route":"LOCAL","answer":"Fixture answer.","memory_note":"PRIVATE-PLANNING","memory_ops":[]}'}}
    $session.responses.knowledge_planning=[pscustomobject]@{model='qwen3.5:4b';done=$true;done_reason='stop';message=@{content=$validJson}}
    . (Join-Path $repo 'src/QwenChat.ps1') -Model 'qwen3.5:4b' -ConfigPath $fixtureConfigPath -ContextLengthHint 8192 -P144Session $session
    Invoke-Qwen 'Explain how water freezes.'
    Check-Plan ($session.local_calls.Count -eq 1 -and $session.local_calls[0].phase -ceq 'local_generation') 'Ordinary turn incurred planner call.'
    foreach ($policy in @('SCOPED','EVIDENCE_ONLY')) {
        [IO.File]::WriteAllText($projectFile,"@{ ProjectId='alpha'; ContextPolicy='$policy'; Provider='fixture'; Corpus='fixture' }")
        . (Join-Path $repo 'src/QwenChat.ps1') -Model 'qwen3.5:4b' -ConfigPath $fixtureConfigPath -ContextLengthHint 8192 -P144Session $session -ProjectConfig $projectFile
        $session.local_calls.Clear()
        $script:LfoRouteMode='FRONTIER'
        $prompt='Who is related to Fixture Person?'
        Invoke-Qwen $prompt
        $last=$session.local_calls[$session.local_calls.Count-1]
        $messages=(ConvertFrom-Json $last.request_json).messages
        Check-Plan ($last.phase -ceq 'local_generation' -and $messages[-1].content -ceq $prompt -and $session.last_turn.route -ceq 'LOCAL' -and $script:LfoL4Recording.Status -ceq 'DISABLED') 'Project route or answer request contract changed.'
        if ($policy -ceq 'SCOPED') {
            Check-Plan ($session.local_calls.Count -eq 2 -and $session.local_calls[0].phase -ceq 'knowledge_planning' -and $messages[-2].content.Contains('PRIVATE-PLANNING-FIXTURE') -and $session.last_turn.routing.project_context.planned_capability -ceq 'FIND_RELATIONS' -and $session.last_turn.routing.project_context.selected[0].role -ceq 'MODEL_CLAIM' -and !$session.last_turn.receipt.l1_note_appended) 'Typed runtime plan, role or memory guard failed.'
        } else {
            Check-Plan ($session.local_calls.Count -eq 1 -and !$messages[-2].content.Contains('PRIVATE-PLANNING-FIXTURE') -and $session.last_turn.routing.project_context.status -ceq 'NO_ELIGIBLE_OPERATION') 'Evidence-only incurred ineligible retrieval.'
        }
    }
    $session.local_calls.Clear()
    $null=Invoke-LfoKgCommand $script:LfoKnowledgeRegistry $script:LfoProject '/kg off'
    $script:LfoRouteMode='FRONTIER'
    Invoke-Qwen 'Continue without corpus retrieval.'
    Check-Plan ($session.local_calls.Count -eq 1 -and $session.last_turn.route -ceq 'LOCAL' -and $session.last_turn.routing.project_context.project_id -ceq 'alpha' -and $session.last_turn.routing.project_context.status -ceq 'DISABLED' -and !$script:LfoProject.Provider) 'KG off escaped LOCAL or invoked planner.'
    # New comparative workspace session, then switch without reinitializing any memory.
    [IO.File]::WriteAllText($projectFile,"@{ ProjectId='alpha'; ContextPolicy='SCOPED'; Provider='fixture'; Corpus='fixture' }")
    . (Join-Path $repo 'src/QwenChat.ps1') -Model 'qwen3.5:4b' -ConfigPath $fixtureConfigPath -ContextLengthHint 8192 -P144Session $session -ProjectConfig $projectFile
    $threadRoot=$script:DataRoot
    $session.local_calls.Clear()
    Invoke-Qwen 'Who is related to Fixture Person in the first corpus?'
    $before=@($script:Messages)
    Check-Plan (@($before | Where-Object {$_.role -ceq 'assistant' -and $_.content.Contains('corpus=fixture')}).Count -gt 0) 'First KG turn missing history attribution.'
    $switch=Invoke-LfoKgCommand $script:LfoKnowledgeRegistry $script:LfoProject '/kg use other-corpus'
    Check-Plan ($switch.Status -ceq 'ACTIVE' -and $script:DataRoot -ceq $threadRoot -and $script:Messages.Count -eq $before.Count -and $script:Messages[-1].content -ceq $before[-1].content) 'KG switch changed conversation or memory root.'
    $session.local_calls.Clear()
    Invoke-Qwen 'And in the other corpus?'
    $planMessages=(ConvertFrom-Json $session.local_calls[0].request_json).messages
    $answerMessages=(ConvertFrom-Json $session.local_calls[-1].request_json).messages
    Check-Plan ($session.local_calls.Count -eq 2 -and $session.local_calls[0].phase -ceq 'knowledge_planning' -and @($planMessages | Where-Object {$_.content.Contains('corpus=fixture')}).Count -gt 0 -and $answerMessages[-2].content.Contains('corpus=other-corpus') -and $session.last_turn.routing.project_context.corpus -ceq 'other-corpus' -and $session.last_turn.routing.project_context.selected[0].provenance.corpus -ceq 'other-corpus') 'Cross-KG continuity or retrieval scope failed.'
    $null=Invoke-LfoKgCommand $script:LfoKnowledgeRegistry $script:LfoProject '/kg off'
    $session.local_calls.Clear()
    Invoke-Qwen 'Compare our discussion without further retrieval.'
    Check-Plan ($session.local_calls.Count -eq 1 -and $session.last_turn.route -ceq 'LOCAL' -and $session.last_turn.routing.project_context.status -ceq 'DISABLED' -and $script:DataRoot -ceq $threadRoot) 'Off reset memory or escaped LOCAL.'
    $switch=Invoke-LfoKgCommand $script:LfoKnowledgeRegistry $script:LfoProject '/kg use other-corpus'
    Check-Plan ($switch.Status -ceq 'ACTIVE' -and $script:DataRoot -ceq $threadRoot) 'Reactivation failed.'
    # Real Slovak prompts from M02.7. Base64 keeps this PS5.1 test source ASCII.
    # The fixture validates dispatch, not linguistic or argument-selection competence.
    foreach ($encoded in @(
        'S29obyBuYXbFoXRldm92YWwgWGllIEFuIGEga3RvIG5hdsWhdGV2b3ZhbCBqZWhvPyBSb3psacWhdWogbW9kZWxvdsOpIHR2cmRlbmlhIG9kIGhpc3Rvcmlja8O9Y2ggZmFrdG92Lg==',
        'Wm9icmF6IGEgaW50ZXJwcmV0dWogemRyb2pvdsO6IHBhc8Ohxb4gMi43MDpQMS4='
    )) {
        $prompt=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded))
        $session.local_calls.Clear()
        Invoke-Qwen $prompt
        $record=$session.last_turn.routing.project_context
        Check-Plan ($session.local_calls.Count -eq 2 -and $session.local_calls[0].phase -ceq 'knowledge_planning' -and $record.planned_capability -ceq 'FIND_RELATIONS' -and $record.status -ceq 'OK') 'Typed KG planner incorrectly bypassed for natural-language request.'
    }
    $session.responses.knowledge_planning=[pscustomobject]@{model='qwen3.5:4b';done=$true;done_reason='stop';message=@{content='{"capability":"NONE","arguments_json":"{}"}'}}
    $session.local_calls.Clear()
    $beforeDispatch=$script:plannerDispatches
    Invoke-Qwen 'My preferred answer language is English.'
    Check-Plan ($session.local_calls.Count -eq 2 -and $session.local_calls[0].phase -ceq 'knowledge_planning' -and $session.last_turn.routing.project_context.status -ceq 'NOT_REQUESTED' -and $script:plannerDispatches -eq $beforeDispatch) 'NONE did not preserve no-retrieval path for declarative input.'
    $session.local_calls.Clear()
    Invoke-Qwen 'Remember this: my preferred language is English.'
    Check-Plan (@($session.local_calls | Where-Object {$_.phase -ceq 'knowledge_planning'}).Count -eq 0 -and $session.last_turn.routing.project_context.retrieval_omission -ceq 'EXPLICIT_MEMORY_OR_CORRECTION') 'Explicit memory command was sent to KG planner.'
    # Actual runtime and persistence receipt must carry the literal selected
    # record, not just a correctly formatted helper result.
    $null=Invoke-LfoKgCommand $script:LfoKnowledgeRegistry $script:LfoProject '/kg use sourcefixture'
    $session.responses.knowledge_planning=[pscustomobject]@{model='qwen3.5:4b';done=$true;done_reason='stop';message=@{content='{"capability":"GET_EVIDENCE","arguments_json":"{\"limit\":1}"}'}}
    $script:deliveryFail=$false
    $session.local_calls.Clear()
    Invoke-Qwen 'Display the fixture source.'
    Check-Plan ($session.last_turn.routing.project_context.status -ceq 'OK' -and $session.last_turn.answer.Contains($script:deliveryText) -and $session.last_turn.answer.Contains('SOURCE_EVIDENCE | sourcefixture/sourcefixture | 1.1:P1') -and $session.last_turn.answer.Contains('Fixture answer.') -and $script:LfoLastExportAnswer -ceq $session.last_turn.answer -and !$script:LfoStreamPreviewEligible) 'Runtime did not deliver exact source with separate synthesis.'
    $script:deliveryFail=$true
    $session.local_calls.Clear()
    Invoke-Qwen 'Display the unavailable fixture source.'
    Check-Plan ($session.last_turn.routing.project_context.status -ceq 'UNAVAILABLE' -and $session.last_turn.answer.Contains('Model synthesis withheld.') -and !$session.last_turn.answer.Contains('Fixture answer.') -and !$session.last_turn.receipt.l1_note_appended -and !$script:LfoStreamPreviewEligible) 'Failed retrieval leaked ungrounded model synthesis or memory write.'
    Write-Host 'PASS: ordinary, scoped, evidence-only, cross-KG and natural-language routing replay'
} finally {
    foreach ($name in $oldEnvironment.Keys) { [Environment]::SetEnvironmentVariable($name,$oldEnvironment[$name],'Process') }
    $resolved=(Resolve-Path -LiteralPath $root).ProviderPath
    if ($resolved -ceq $root -and [IO.Path]::GetFileName($resolved) -cmatch '^lfo-g11-[a-f0-9]{32}$') { Remove-Item -LiteralPath $resolved -Recurse -Force }
}
Write-Host "G11 M02.3c2 PASS ($checks checks)"
