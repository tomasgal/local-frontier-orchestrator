# Windows PowerShell, synthetic authorized provider and no live calls.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$root/src/LfoKnowledgeProvider.ps1"
. "$root/src/LfoKkmProvider.ps1"
. "$root/src/LfoProjectContext.ps1"
$reg=@{}
Register-LfoKkmProvider $reg test @{FederatedRead=$true;Python=(Get-Command python.exe).Source;Branches=@('wikipedia')}
$script:plans=0
$script:reads=0
$reg.kkm.Operations.KKM_EVIDENCE.Execute={
    param($r)
    $script:reads++
    if($r.Arguments.entity -ceq 'Ambiguous'){
        return [pscustomobject]@{Status='PARTIAL';Hits=@();Omission='KKM_CANDIDATE'}
    }
    $hit=@{project_id='test';corpus='kkm';source_id='private-edition';revision='3';locator='Planet#p1:0'
        text='The orbit is elliptical.';attribution='KKM wikipedia / Orbit';scope='kkm/wikipedia'
        polarity='UNSPECIFIED';modality='REPORTED'}
    [pscustomobject]@{Status='OK';Hits=@($hit);Details=@(@{origin='outside-context';links=@('Orbit')});Covered=$script:covered}
}
$plan={
    param($messages,$format,$state)
    $script:plans++
    if($format.anyOf.properties.capability.enum -contains 'KKM_SEARCH'){throw 'Title search exposed'}
    if($messages[0].content -cne $script:prefix -and $script:prefix){throw 'Changed prefix'}
    $script:prefix=$messages[0].content
    if(($messages|ConvertTo-Json -Depth 10) -match 'private-edition|outside-context'){throw 'Metadata in planner'}
    $entity=if($script:miss -and $state.Round -eq 1){'Ambiguous'}else{'Planet'}
    $argsPlan=@{capability='KKM_EVIDENCE';arguments=@{entity=$entity;need='orbit';limit=$state.Round}}
    [pscustomobject]@{message=@{content=($argsPlan|ConvertTo-Json -Compress)};done_reason='stop'}
}
function Invoke-StageATest {
    $script:plans=$script:reads=0
    Invoke-LfoAdaptiveRetrieval (New-LfoKnowledgeTurn $reg test kkm kkm) 'Describe its orbit.' SCOPED $plan
}
$script:covered=$true
$r=Invoke-StageATest
if($r.Status -ne 'OK' -or $script:plans -ne 1 -or $script:reads -ne 1 -or $r.Adaptive.stop_reason -ne 'NEED_MATCHED'){throw 'Early stop failed'}
$view=Add-LfoProjectEvidenceMessages @(@{role='system';content='test'},@{role='user';content='test'}) $r $null
if($view[1].content -match 'private-edition|outside-context|content_sha256' -or $view[1].content -notmatch 'elliptical' -or
   $r.Adaptive.rounds[0].fragments[0].origin -cne 'outside-context' -or !$r.Items[0].provenance.content_sha256){throw 'Provenance separation'}
$script:covered=$false
$r=Invoke-StageATest
if($r.Status -ne 'PARTIAL' -or $r.Adaptive.stop_reason -ne 'REPEATED_PLAN' -or $script:reads -ne 1 -or !$r.Items.Count){throw 'Duplicate read or dropped evidence'}
$delivery=New-LfoKgDelivery $r @{Provider='kkm'} '' -SynthesisFailed
if ($delivery.Answer -notmatch 'Synthesis failed' -or $delivery.Answer -notmatch 'elliptical' -or $delivery.Answer -match 'Model synthesis \(') { throw 'Misleading failed synthesis' }
$delivery=New-LfoKgDelivery $r @{Provider='kkm'} 'Around 123 km/h.'
if ($delivery.Answer -notmatch 'does not appear verbatim') { throw 'Unattributed measurement' }
$script:miss=$script:covered=$true
$r=Invoke-StageATest
if($script:reads -ne 2 -or $r.Items.Count -ne 1 -or $r.Status -ne 'PARTIAL'){throw 'Candidate reformulation failed'}
$turn=New-LfoKnowledgeTurn $reg test kkm kkm
$turn|Add-Member NoteProperty DeadlineTicks 1L
$r=Invoke-LfoAdaptiveRetrieval $turn 'Describe its orbit.' SCOPED $plan
if($r.Adaptive.stop_reason -ne 'ARL_DEADLINE' -or $r.Adaptive.planner_steps){throw 'Late dispatch'}
$ast=[Management.Automation.Language.Parser]::ParseFile("$root/src/QwenChat.ps1",[ref]$null,[ref]$null)
$fn=$ast.EndBlock.Statements | Where-Object Name -eq 'Get-LfoPhaseSeconds'
. ([scriptblock]::Create($fn.Extent.Text))
$lfoTurnDeadline=[Diagnostics.Stopwatch]::GetTimestamp()+10L*[Diagnostics.Stopwatch]::Frequency
if((Get-LfoPhaseSeconds 300) -gt 10 -or (Get-LfoPhaseSeconds 2) -ne 2){throw 'Ceiling widened'}
$lfoTurnDeadline=1L
try{Get-LfoPhaseSeconds 600;throw 'Deadline ignored'}catch [TimeoutException]{}
Write-Output 'PASS Stage A deficit planning, reformulation, deduplication, provenance, early stop and shared deadlines'
