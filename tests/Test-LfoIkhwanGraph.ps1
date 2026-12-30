param([string]$CredentialPath=(Join-Path $env:LOCALAPPDATA 'LFO-G22-Lab/ikhwan-reader.clixml'))
. (Join-Path $PSScriptRoot 'IkhwanLiveFixture.ps1')
$hits=@(Get-Hits READ_GRAPH @{topic='variant_hell';offset=0;limit=8} MODEL_CLAIM)
$expected=@('c_e22_hell','c_gm_variants','c_callatay_interpolation','c_parallel','q_witness')
if ($hits.Count -ne 5 -or @($hits|Where-Object {$_.provenance.source_id -cnotin $expected -or $_.text -cnotmatch 'PROPOSED'}).Count -or @($hits|ForEach-Object {$_.provenance.source_id}|Sort-Object -Unique).Count -ne 5) {throw 'Graph claim inventory mismatch'}
foreach ($h in $hits) { Write-Host $h.provenance.locator }
if (!($hits|Where-Object {$_.text -match 'gm2009:pdf89:printed72'})) {throw 'Graph source locators missing'}
$bad=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'ikhwan' 'ikhwan' 'ikhwan') @{provider='ikhwan';corpus='ikhwan';capability='READ_GRAPH';arguments=@{topic='x; SELECT *';offset=0;limit=8}}
if ($bad.Status -cne 'INVALID_PLAN') {throw 'Invalid graph selector not rejected'}
Write-Host 'IKHWAN_GRAPH_LIVE_PASS'
