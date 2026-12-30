param([string]$CredentialPath=(Join-Path $env:LOCALAPPDATA 'LFO-G22-Lab/ikhwan-reader.clixml'))
. (Join-Path $PSScriptRoot 'IkhwanLiveFixture.ps1')
$adapter=$registry['ikhwan']
if (@($adapter.Operations.Values | Where-Object {!$_.PlanArguments}).Count) { throw 'Structured planner schema missing' }
$a=@{first='segment:R22-138-04:both:all';second='rasail:46:237:all';third='scholar:gm2009:printed:72:2';fourth='scholar:callatay2022:printed:44:0';limit=5}
$raw=ConvertTo-Json -InputObject @{capability='READ_COMPARISON';arguments=$a} -Depth 6 -Compress
$generate={param($messages,$format)
    if (!$format.anyOf) { throw 'Structured schema not advertised' }
    [pscustomobject]@{message=[pscustomobject]@{content=$raw};done_reason='stop'}
}.GetNewClosure()
$turn=New-LfoKnowledgeTurn $registry 'ikhwan' 'ikhwan' 'ikhwan'
$r=Invoke-LfoKnowledgePlanning $turn 'Compare the supplied exact source locators.' 'SCOPED' $generate
if ($r.Status -cne 'OK' -or $r.PlannedCapability -cne 'READ_COMPARISON' -or $r.Items.Count -ne 5) { throw ('Composite planning/dispatch failed: '+$r.Status+' '+$r.FailureCode) }
$expected=@('^R22-138-04:ar:','^RA-H2018-E46-B0237:','^gm2009:pdf89:printed72:cp2041-3065$','^callatay2022:pdf14:printed44:cp0-1024$','^R22-138-04:sk:')
for ($i=0;$i -lt $expected.Count;$i++) { if ($r.Items[$i].role -cne 'SOURCE_EVIDENCE' -or $r.Items[$i].provenance.locator -cnotmatch $expected[$i]) {throw 'Composite locator or role mismatch'}; Write-Host $r.Items[$i].provenance.locator }
if ($r.Items[2].text -notmatch '27 Qur' -or $r.Items[3].text -notmatch 'interpolation') { throw 'Target excerpts missing' }
$hits=@(Get-Hits READ_SCHOLARSHIP_PRINTED @{source='gm2009';printed_page=72;offset=2;limit=1} SOURCE_EVIDENCE)
if ($hits[0].provenance.locator -cnotmatch '^gm2009:pdf89:printed72:cp2041-3065$') { throw 'Printed page mismatch' }
$selection=Select-LfoEvidenceContext -Policy SCOPED -ProjectId ikhwan -Records $r.Items
Write-Host ('Default 6000-char context probe: admitted={0} budget_drops={1} chars={2}' -f $selection.Items.Count,$selection.BudgetDrops,$selection.Chars)
$bad=$a.Clone();$bad.first='rasail:53:1:0'
$b=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'ikhwan' 'ikhwan' 'ikhwan') @{provider='ikhwan';corpus='ikhwan';capability='READ_COMPARISON';arguments=$bad}
if ($b.Status -cne 'INVALID_PLAN') {throw 'Invalid selector not rejected'}
Write-Host 'IKHWAN_COMPARISON_LIVE_PASS'
