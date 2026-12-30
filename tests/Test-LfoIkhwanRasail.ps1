param([string]$CredentialPath=(Join-Path $env:LOCALAPPDATA 'LFO-G22-Lab/ikhwan-reader.clixml'))
. (Join-Path $PSScriptRoot 'IkhwanLiveFixture.ps1')
$hits=@(Get-Hits READ_PASSAGE @{segment='R22-135-01';language='both';before=0;after=0;offset=0;limit=2} SOURCE_EVIDENCE)
if ($hits.Count -ne 2 -or $hits[0].provenance.locator -cnotmatch ':ar:' -or $hits[1].provenance.locator -cnotmatch ':sk:') { throw 'Bilingual evidence missing' }
$hits=@(Get-Hits FIND_PASSAGES @{query='trakt';language='sk';offset=0;limit=2} SOURCE_EVIDENCE)
$hits=@(Get-Hits READ_EDITORIAL @{segment='R22-135-01';layer='commentary';offset=0;limit=2} MODEL_CLAIM)
$hits=@(Get-Hits FIND_SCHOLARSHIP @{query='R22-138-04';source='gm2009';offset=0;limit=2} SOURCE_EVIDENCE)
if ($hits[0].provenance.locator -cnotmatch '^gm2009:pdf89:printed72:') { throw 'Expected linked variant page missing' }
$hits=@(Get-Hits READ_SCHOLARSHIP @{source='gm2009';page=89;offset=0;limit=2} SOURCE_EVIDENCE)
if ($hits[0].provenance.locator -cnotmatch '^gm2009:pdf89:printed72:') { throw 'Expected page locator missing' }
$hits=@(Get-Hits FIND_SCHOLARSHIP @{query='hierarchy of beings';source='callatay2022';offset=0;limit=2} SOURCE_EVIDENCE)
if ($hits[0].provenance.locator -cnotmatch '^callatay2022:') { throw 'Expected scholarly source missing' }
$q = -join ([char[]]@(0x0622,0x062E,0x0631,0x0020,0x0637,0x0628,0x0642,0x0629,0x0020,0x0645,0x0646,0x0020,0x062C,0x0647,0x0646,0x0645))
$hits=@(Get-Hits FIND_RASAIL @{query=$q;epistle=46;offset=0;limit=2} SOURCE_EVIDENCE)
if ($hits[0].provenance.locator -cnotmatch '^RA-H2018-E46-B0237:') { throw 'Expected epistle 46 parallel missing' }
$hits=@(Get-Hits READ_RASAIL @{epistle=46;block=237;offset=0;limit=2} SOURCE_EVIDENCE)
if ($hits[0].provenance.locator -cnotmatch '^RA-H2018-E46-B0237:') { throw 'Expected exact block missing' }
if ((Invoke-LfoKgCommand $registry $project '/kg off').Status -cne 'OFF' -or (Invoke-LfoKgCommand $registry $project '/kg use shishuo').Status -cne 'NOT_REGISTERED') { throw 'Scope or deactivation failed' }
if ((Invoke-LfoKgCommand $registry $project '/kg use ikhwan').Status -cne 'ACTIVE') { throw 'Reactivation failed' }
Write-Host 'IKHWAN_RASAIL_LIVE_PASS'
