$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$root/src/LfoKnowledgeProvider.ps1"
. "$root/src/LfoKkmProvider.ps1"
$reg=@{}
Register-LfoKkmProvider $reg test @{FederatedRead=$true;Python=(Get-Command python.exe).Source;Branches=@('wikipedia','kiwix')}
$reg.kkm.Operations.KKM_EVIDENCE.Execute={
    [pscustomobject]@{Status='PARTIAL';Hits=@();Omission='KKM_CANDIDATE'}
}
$reg.kkm.Operations.KKM_SEARCH.Execute={
    param($request)
    $script:reads++
    $hits=foreach($i in $script:reads,($script:reads+1)){
        @{project_id='test';corpus='kkm';source_id='book';revision='3';locator="page$i";scope='kkm/kiwix'
          text="Relevant record $i";attribution='KKM kiwix';polarity='UNSPECIFIED';modality='REPORTED'}
    }
    [pscustomobject]@{Status='OK';Hits=@($hits | Select-Object -First $request.Limit);Covered=$false}
}
$plan={
    param($messages,$format,$state)
    $search=$format.anyOf.properties.capability.enum -contains 'KKM_SEARCH'
    if ($state.Round -eq 2 -and $search -and ($messages[0].content.Length -gt 400 -or $messages[0].content -notmatch 'kiwix')) {
        throw 'Missing compact fallback instructions'
    }
    $p=if ($state.Round -eq 1){
        if($search){throw 'First branch'}
        @{capability='KKM_EVIDENCE';arguments=@{entity='Place';need='location';limit=1}}
    } elseif ($state.Round -le 4 -and $search){
        @{capability='KKM_SEARCH';arguments=@{branch='kiwix';query="place $($state.Round)";limit=2}}
    } else { @{capability='NONE';arguments=@{}} }
    [pscustomobject]@{message=@{content=($p|ConvertTo-Json -Compress)};done_reason='stop'}
}
foreach($q in 'Where is Place?', 'Prefer Wikipedia first for Place.', 'Search Wikipedia first then Kiwix for Place.', 'Use Wikipedia only for Place.'){
    $script:reads=0
    $r=Invoke-LfoAdaptiveRetrieval (New-LfoKnowledgeTurn $reg test kkm kkm) $q SCOPED $plan
    if($q -like '*only*'){if($script:reads){throw 'Source restriction lost'}}
    elseif ($script:reads -ne 3 -or $r.Items.Count -ne 4 -or $r.Adaptive.stop_reason -ne 'MODEL_STOP'){
        throw "Fallback or duplicate overlap failure $script:reads $($r.Status) $($r.Adaptive.stop_reason)"
    }
}
'PASS authorized fallback, explicit restriction, useful overlapping records'

$reg.kkm.Operations.KKM_EVIDENCE.Execute={
    $hit=@{project_id='test';corpus='kkm';source_id='wiki';revision='1';locator='lead';scope='kkm/wikipedia'
           text='Place is a village.';attribution='KKM wikipedia';polarity='UNSPECIFIED';modality='REPORTED'}
    [pscustomobject]@{Status='OK';Hits=@($hit);Covered=$false}
}
$script:reads=0
$repeat={
    param($messages,$format,$state)
    [pscustomobject]@{message=@{content='{"capability":"KKM_EVIDENCE","arguments":{"entity":"Place","need":"location","limit":1}}'};done_reason='stop'}
}
$r=Invoke-LfoAdaptiveRetrieval (New-LfoKnowledgeTurn $reg test kkm kkm) 'Where is Place?' SCOPED $repeat -MaxRounds 2
if ($script:reads -ne 1 -or $r.Status -ne 'PARTIAL' -or $r.Items.Count -ne 2 -or
    !$r.Items[0].provenance.content_sha256 -or $r.Adaptive.rounds[1].plan.arguments.branch -ne 'kiwix') {
    throw 'Topic-only evidence must survive bounded alternate retrieval'
}
'PASS uncovered topic, repeated plan, bounded alternate branch and provenance'
