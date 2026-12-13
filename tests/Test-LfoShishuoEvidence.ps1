param([Parameter(Mandatory)][string]$CredentialPath,[Parameter(Mandatory)][string]$Endpoint,[Parameter(Mandatory)][string]$Fingerprint)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoKnowledgeProvider.ps1')
. (Join-Path $root 'src/LfoShishuoProvider.ps1')
$registry=New-LfoKnowledgeRegistry
$credential=Import-Clixml -LiteralPath $CredentialPath
$python=(Get-Command python -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
Register-LfoShishuoProvider $registry 'shishuo' 'shishuo' $Endpoint $credential $Fingerprint $python
$turn=New-LfoKnowledgeTurn $registry 'shishuo' 'shishuo' 'shishuo'
# Reference CLI v6.2b reported story 2.70 r001 -> P1 (narrative).
$plan=@{provider='shishuo';corpus='shishuo';capability='GET_EVIDENCE';arguments=@{story='2.70';paragraphs='P1';limit=1}}
$watch=[Diagnostics.Stopwatch]::StartNew()
$r=Invoke-LfoKnowledgeRetrieval $turn $plan
$watch.Stop()
Write-Host ('LIVE_STATUS={0} COUNT={1} ELAPSED_MS={2} FAILURE_CODE={3} TIMEOUT_ORIGIN={4}' -f $r.Status,$r.Items.Count,$watch.ElapsedMilliseconds,$r.FailureCode,$r.TimeoutOrigin)
if($r.Status -cne 'OK' -or $r.Items.Count -ne 1){throw 'Exact source passage retrieval failed.'}
$i=$r.Items[0]
if($i.role -cne 'SOURCE_EVIDENCE' -or $i.provenance.locator -cne '2.70:P1' -or $i.scope -cne '2.70' -or $i.provenance.revision -cne $Fingerprint -or $i.attribution -cne 'Shishuo corpus passage; basis=narrative' -or $i.provenance.provider -cne 'shishuo' -or [string]::IsNullOrWhiteSpace($i.text)){throw 'Invalid source evidence provenance.'}
if((Select-LfoEvidenceContext -Policy EVIDENCE_ONLY -ProjectId 'shishuo' -Records $r.Items).Items.Count -ne 1){throw 'Source role excluded by policy.'}
$plan.arguments.paragraphs='P1*'
if((Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'shishuo' 'shishuo' 'shishuo') $plan).Status -cne 'INVALID_PLAN'){throw 'Invalid locator accepted.'}
Write-Host 'PASS: exact source locator, corpus revision, narrative basis and EVIDENCE_ONLY admission'
