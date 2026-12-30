param([string]$CredentialPath=(Join-Path $env:LOCALAPPDATA 'LFO-G22-Lab/ikhwan-reader.clixml'))
. (Join-Path $PSScriptRoot 'IkhwanLiveFixture.ps1')
$hits=@(Get-Hits READ_PASSAGE @{segment='R22-135-01';language='both';before=0;after=0;offset=0;limit=2} SOURCE_EVIDENCE)
if ($hits.Count -ne 2 -or $hits[0].provenance.locator -cnotmatch ':ar:' -or $hits[1].provenance.locator -cnotmatch ':sk:') { throw 'Bilingual evidence missing' }
$hits=@(Get-Hits FIND_PASSAGES @{query='trakt';language='sk';offset=0;limit=2} SOURCE_EVIDENCE)
$hits=@(Get-Hits READ_EDITORIAL @{segment='R22-135-01';layer='commentary';offset=0;limit=2} MODEL_CLAIM)
if ((Invoke-LfoKgCommand $registry $project '/kg off').Status -cne 'OFF' -or (Invoke-LfoKgCommand $registry $project '/kg use shishuo').Status -cne 'NOT_REGISTERED') { throw 'Scope or deactivation failed' }
if ((Invoke-LfoKgCommand $registry $project '/kg use ikhwan').Status -cne 'ACTIVE') { throw 'Reactivation failed' }
Write-Host 'IKHWAN_NATIVE_PROVIDER_LIVE_PASS'
