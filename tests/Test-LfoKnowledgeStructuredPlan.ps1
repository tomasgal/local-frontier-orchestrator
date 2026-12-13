$ErrorActionPreference='Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'src/LfoKnowledgeProvider.ps1')
$registry=New-LfoKnowledgeRegistry
$script:called=0; $script:metadata=0
$validate={param($a) ($a.Count -eq 2 -and $a.selector -ceq 'visited' -and $a.limit -eq 2)}
$execute={param($r) $script:called++; [pscustomobject]@{Status='OK';Hits=@()}}
Register-LfoKnowledgeProvider $registry 'fixture' @{alpha=@('fixture')} {throw 'Legacy called'} @{
    FIND_RELATIONS=@{ValidateArguments=$validate;Execute=$execute;EvidenceRole='MODEL_CLAIM';PlanDescription='Find relations';PlanArguments=@{selector=@{type='string'};limit=@{type='integer';minimum=1;maximum=8}};PlanVocabulary={ $script:metadata++; '["visited","met"]' }}
    GET_EVIDENCE=@{ValidateArguments={param($a) ($a.Count -eq 2 -and $a.story -ceq '2.70' -and $a.limit -eq 1)};Execute=$execute;PlanDescription='Get evidence';PlanArguments=@{story=@{type='string'};limit=@{type='integer';minimum=1;maximum=8}}}
}
function Check($condition,[string]$label){if(!$condition){throw $label}}
$script:raw='{"capability":"FIND_RELATIONS","arguments":{"selector":"visited","limit":2}}'
$generate={param($messages,$format)
    $branch=@($format.anyOf | Where-Object {$_.properties.capability.enum -contains 'FIND_RELATIONS'})
    if($branch.Count -ne 1 -or $branch[0].properties.arguments.required -notcontains 'limit' -or $branch[0].properties.arguments.properties.limit.type -ne 'integer' -or !$messages[0].content.Contains('visited')){throw 'Missing structured schema/vocabulary'}
    [pscustomobject]@{done_reason='stop';message=@{content=$script:raw}}
}
function Plan($gen,$policy='SCOPED'){Invoke-LfoKnowledgePlanning (New-LfoKnowledgeTurn $registry 'alpha' 'fixture' 'fixture') 'Question' $policy $gen}
$r=Plan $generate
Check ($r.Status -ceq 'NO_MATCHES' -and $r.PlannedCapability -ceq 'FIND_RELATIONS' -and $script:called -eq 1) 'Valid structured plan not dispatched'
foreach($bad in @('{"capability":"FIND_RELATIONS","arguments":{"selector":"visited"}}','{"capability":"FIND_RELATIONS","arguments":{"selector":"visited","limit":"2"}}','{"capability":"FIND_RELATIONS","arguments":{"selector":"navstivil","limit":2}}','{"capability":"FIND_RELATIONS","arguments_json":"{}"}','{"capability":"GET_EVIDENCE","arguments":{"selector":"visited","limit":2}}')){
    $script:raw=$bad; $r=Plan $generate; Check ($r.Status -ceq 'INVALID_PLAN' -and $script:called -eq 1) 'Invalid structured plan dispatched'
}
$before=$script:metadata
$r=Plan {param($messages,$format) if(@($format.anyOf | Where-Object {$_.properties.capability.enum -contains 'FIND_RELATIONS'}).Count -or $messages[0].content.Contains('visited')){throw 'Claim vocabulary leaked'}; [pscustomobject]@{done_reason='stop';message=@{content='{"capability":"GET_EVIDENCE","arguments":{"story":"2.70","limit":1}}'}}} 'EVIDENCE_ONLY'
Check ($r.Status -ceq 'NO_MATCHES' -and $script:metadata -eq $before -and $script:called -eq 2) 'Evidence-only metadata isolation failed'
$registry.fixture.Operations.FIND_RELATIONS.PlanVocabulary={throw 'metadata unavailable'}
$r=Plan {param($messages,$format) if(@($format.anyOf | Where-Object {$_.properties.capability.enum -contains 'FIND_RELATIONS'}).Count){throw 'Unavailable operation advertised'}; [pscustomobject]@{done_reason='stop';message=@{content='{"capability":"NONE","arguments":{}}'}}}
Check ($r.Status -ceq 'PLAN_UNAVAILABLE' -and $r.Omission -ceq 'PLANNER_METADATA_UNAVAILABLE' -and $script:called -eq 2) 'Metadata failure not closed'
Write-Host 'PASS: structured argument schema, vocabulary, strict validation, role isolation and metadata failure'
