param([string]$CredentialPath=(Join-Path $env:LOCALAPPDATA 'LFO-G22-Lab/ikhwan-reader.clixml'),[switch]$GraphOnly)
. (Join-Path $PSScriptRoot 'IkhwanLiveFixture.ps1')
$results=New-Object 'System.Collections.Generic.List[object]'
function Check-Operation([string]$Name,[scriptblock]$Action) {
    try { & $Action; $results.Add([pscustomobject]@{Check=$Name;Status='PASS';Reason=''}) }
    catch { $results.Add([pscustomobject]@{Check=$Name;Status='FAIL';Reason=$_.Exception.Message}); Write-Host ('FAIL '+$Name+': '+$_.Exception.Message) }
}
Check-Operation 'Legacy graph' {
    $hits=@(Get-Hits READ_GRAPH @{topic='variant_hell';offset=0;limit=8} MODEL_CLAIM)
    if (!($hits|Where-Object {$_.text -match 'gm2009:pdf89:printed72'})) {throw 'Expected legacy source locator missing'}
}
Check-Operation 'Exact hypothesis' {
    $hits=@(Get-Hits READ_GRAPH_NODE @{node='h_sacrifice_purpose';offset=0;limit=1} MODEL_CLAIM)
    if ($hits.Count -ne 1 -or $hits[0].provenance.source_id -cne 'h_sacrifice_purpose' -or $hits[0].text -cnotmatch 'PROPOSED') {throw 'Exact graph identity failed'}
}
Check-Operation 'Typed relations' {
    $planArgs=@{node='q_sacrifice_ethics';direction='in';predicate='ELABORATES';depth=1;offset=0;limit=8}
    $hits=@(Get-Hits READ_GRAPH_RELATIONS $planArgs MODEL_CLAIM)
    foreach ($id in @('h_sacrifice_purpose','h_sacrifice_tension','h_sacrifice_context')) {if (!($hits|Where-Object {$_.text -match $id})) {throw ('Missing hypothesis '+$id)}}
    $again=@(Get-Hits READ_GRAPH_RELATIONS $planArgs MODEL_CLAIM)
    if (($hits.id -join ',') -cne ($again.id -join ',')) {throw 'Unstable relation ordering'}
}
Check-Operation 'Source anchors' {
    $hits=@(Get-Hits READ_GRAPH_SOURCES @{node='q_sacrifice_ethics';depth=2;offset=0;limit=8} SOURCE_EVIDENCE)
    if (!($hits|Where-Object {$_.provenance.source_id -ceq 'RA-H2018-E05-B0115'}) -or !($hits|Where-Object {$_.provenance.source_id -ceq 'R22-136-01'})) {throw 'Expected primary source anchor missing'}
    foreach ($h in $hits) {Write-Host $h.provenance.locator}
}
Check-Operation 'Invalid plan' {
    $bad=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'ikhwan' 'ikhwan' 'ikhwan') @{provider='ikhwan';corpus='ikhwan';capability='READ_GRAPH_SOURCES';arguments=@{node='x; SELECT *';depth=1;offset=0;limit=8}}
    if ($bad.Status -cne 'INVALID_PLAN') {throw 'Invalid node not rejected'}
}
if (!$GraphOnly) {
Check-Operation 'Lexical scholarly retrieval' {
    $hits=@(Get-Hits SEARCH_SOURCES @{query='animals';scope='scholarship';mode='lexical';offset=0;limit=4} SOURCE_EVIDENCE)
    if (@($hits|Where-Object {$_.provenance.locator -notmatch ':pdf[0-9]+:printed'}).Count) {throw 'Unexpected source scope'}
}
Check-Operation 'Hybrid Arabic retrieval' {
    $hits=@(Get-Hits SEARCH_SOURCES @{query='animal suffering and mercy';scope='ar';mode='hybrid';offset=0;limit=4} SOURCE_EVIDENCE)
    if (@($hits|Where-Object {$_.provenance.locator -notmatch ':ar:cp'}).Count) {throw 'Unexpected source language'}
}
Check-Operation 'Hybrid graph retrieval' {
    $hits=@(Get-Hits SEARCH_GRAPH @{query='animal sacrifice and suffering';mode='hybrid';enrich=$true;offset=0;limit=3} MODEL_CLAIM)
    foreach ($h in $hits) {Write-Host $h.provenance.source_id}
}
} else { Write-Host 'INDEX_CHECKS_SKIPPED' }
$results|Format-Table -AutoSize
if (@($results|Where-Object {$_.Status -eq 'FAIL'}).Count) {throw 'IKHWAN_M074_LIVE_PARTIAL_OR_FAIL; inspect failures above'}
if ($GraphOnly) {Write-Host 'IKHWAN_M074_GRAPH_LIVE_PASS; index not accepted'} else {Write-Host 'IKHWAN_M074_LIVE_PASS'}
