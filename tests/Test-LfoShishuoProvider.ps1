param([switch]$Live,[string]$CredentialPath,[string]$Endpoint,[string]$Fingerprint)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoKnowledgeProvider.ps1')
. (Join-Path $root 'src/LfoShishuoProvider.ps1')
$registry = New-LfoKnowledgeRegistry
$hit = @{project_id='fixture';corpus='fixture';text='Model extraction';attribution='fixture';source_id='claim-1';locator='claim:1.1:r001';revision='v1';scope='1.1';polarity='DENIES';modality='REPORTED'}
$execute = {param($r) [pscustomobject]@{Status='OK';Hits=@($hit)}}.GetNewClosure()
Register-LfoKnowledgeProvider $registry 'fixture' @{fixture=@('fixture')} {param($r) [pscustomobject]@{Status='OK';Hits=@()}} @{
    FIND_RELATIONS=@{ValidateArguments={param($a) $true};Execute=$execute;EvidenceRole='MODEL_CLAIM'}
    UNKNOWN_PREDICATE=@{ValidateArguments={param($a) $true};Execute={param($r) [pscustomobject]@{Status='NO_PREDICATES';Hits=@()}}}
    FAILED_OPERATION=@{ValidateArguments={param($a) $true};Execute={param($r) [pscustomobject]@{Status='UNAVAILABLE';Hits=@();FailureCode='RPC_RESPONSE'}}}
    TIMED_OPERATION=@{ValidateArguments={param($a) $true};TimeoutMs=4000;Execute={param($r) if ($r.TimeoutMs -ne 4000) { throw 'Wrong timeout contract.' }; [pscustomobject]@{Status='TIMEOUT';Hits=@()}}}
}
$plan=@{provider='fixture';corpus='fixture';capability='FIND_RELATIONS';arguments=@{limit=2}}
$r=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'fixture' 'fixture' 'fixture') $plan
if ($r.Status -cne 'OK' -or $r.Items.Count -ne 1 -or $r.Items[0].role -cne 'MODEL_CLAIM' -or $r.Items[0].provenance.provider -cne 'fixture') { throw 'Role/provenance mismatch.' }
if ((Select-LfoEvidenceContext EVIDENCE_ONLY 'fixture' $r.Items).Items.Count -ne 0) { throw 'Model claim promoted to source evidence.' }
$plan.capability='UNKNOWN_PREDICATE'
if ((Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'fixture' 'fixture' 'fixture') $plan).Status -cne 'NO_PREDICATES') { throw 'Predicate absence conflated with no matches.' }
Write-Host 'PASS: trusted role, provenance, scope and unknown predicate'
$plan.capability='TIMED_OPERATION'
$r=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'fixture' 'fixture' 'fixture') $plan
if ($r.Status -cne 'TIMEOUT' -or $r.TimeoutOrigin -cne 'PROVIDER_REPORTED' -or $registry.fixture.Operations.FIND_RELATIONS.TimeoutMs -ne 1500) { throw 'Per-operation deadline or timeout origin mismatch.' }
$rejected=$false
try { Register-LfoKnowledgeProvider $registry 'invalid' @{fixture=@('fixture')} {param($r) $null} @{BAD=@{ValidateArguments={param($a) $true};Execute={param($r) $null};TimeoutMs=5001}} } catch { $rejected=$true }
if (!$rejected -or $registry.ContainsKey('invalid')) { throw 'Unbounded operation budget accepted.' }
Write-Host 'PASS: bounded host-configured deadline and timeout origin'
$plan.capability='FAILED_OPERATION'
$r=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'fixture' 'fixture' 'fixture') $plan
if ($r.Status -cne 'UNAVAILABLE' -or $r.FailureCode -cne 'RPC_RESPONSE' -or $r.Items.Count) { throw 'Failure classification lost.' }
if ($Live) {
    $credential=Import-Clixml -LiteralPath $CredentialPath
    $python=(Get-Command python -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    Register-LfoShishuoProvider $registry 'shishuo' 'shishuo' $Endpoint $credential $Fingerprint $python
    $plan=@{provider='shishuo';corpus='shishuo';capability='FIND_RELATIONS';arguments=@{person='Xie An';selector='visit*';direction='both';limit=8}}
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $r=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'shishuo' 'shishuo' 'shishuo') $plan
    $watch.Stop()
    Write-Host ('LIVE_STATUS={0} COUNT={1} ELAPSED_MS={2} TIMEOUT_ORIGIN={3} FAILURE_CODE={4}' -f $r.Status,$r.Items.Count,$watch.ElapsedMilliseconds,$r.TimeoutOrigin,$r.FailureCode)
    if ($r.Status -cnotin @('OK','PARTIAL') -or !$r.Items.Count -or $r.Items.Count -gt 8 -or @($r.Items | Where-Object {$_.role -cne 'MODEL_CLAIM'}).Count) { throw 'Live provider failed.' }
    $directions=@($r.Items | ForEach-Object { (ConvertFrom-Json -InputObject $_.text).direction } | Sort-Object -Unique)
    if (($directions -join ',') -cne 'incoming,outgoing') { throw 'Missing directional coverage.' }
    Write-Host 'PASS: live provider with both directions and shared cap'
}
