# Windows PowerShell 5.1. No model or store access.
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {throw 'Use PS 5.1'}
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoConfiguration.ps1')
. (Join-Path $root 'src/LfoG2TurnReview.ps1')
$n=0
function Check($ok,[string]$label) { if (!$ok) {throw $label}; $script:n++ }
function Reject([scriptblock]$test,[string]$label) { $caught=$false; try {$null=& $test} catch {$caught=$true}; Check $caught $label }
$cfg=Import-PowerShellDataFile (Join-Path $root 'config/QwenChat.config.psd1')
$state=[pscustomobject]@{LFO=[pscustomobject]@{RuntimeContract='v9.7.2';DefaultProfile='UMA';G2RuntimeEnabled=$false};Ollama=@{}}
$reg=Get-LfoConfigurationRegistry $cfg $state $root
$selection=@{'Models.G2.Variant'='B';'Models.G2.Arbitration'='H0-DIRECT'}
Reject {Assert-LfoConfiguration $reg $selection} 'not installed'
$state.LFO.RuntimeContract='v9.7.3'; $reg=Get-LfoConfigurationRegistry $cfg $state $root
Check ($reg['Models.ControlTokenIsolation'].Default -ceq 'ON') '9.7.3 release CTI preserved'
Check (!$reg.Contains('Models.G2.Arbitration') -and !$reg.Contains('Models.G2.Variant')) '9.7.3 release excludes experimental controls'
Reject {Assert-LfoConfiguration $reg $selection} '9.7.3 release rejects DEV selection'
$state.LFO.RuntimeContract='v9.7.3-dev'; $reg=Get-LfoConfigurationRegistry $cfg $state $root
Assert-LfoConfiguration $reg $selection
Check ($reg['Models.G2.Arbitration'].Default -ceq 'LEGACY' -and $reg['Models.ControlTokenIsolation'].Default -ceq 'ON') '9.7.3 DEV explicit opt-in'
Reject {Assert-LfoConfiguration $reg @{'Models.G2.Variant'='A';'Models.G2.Arbitration'='H0-DIRECT'}} '9.7.3 DEV A not admitted'
$state.LFO.RuntimeContract='v9.7.2-dev'; $reg=Get-LfoConfigurationRegistry $cfg $state $root
Assert-LfoConfiguration $reg $selection
Check ($reg['Models.G2.Arbitration'].Default -ceq 'LEGACY') 'unchanged default'
Reject {Assert-LfoConfiguration $reg @{'Models.G2.Variant'='A';'Models.G2.Arbitration'='H0-DIRECT'}} 'A not admitted'
$script:RuntimeState=@{epoch=1;next_turn_id=1}
$script:LfoG2Controller=@{Mode='INTERVENE'}
$script:LfoProject=@{Id='alpha';Policy='SCOPED';Provider=$null}
$script:LfoP144Session=@{}
$script:LfoTurnRouteMode='LOCAL'; $script:MemoryEnabled=$true; $script:L0StageSourcesEnabled=$true; $script:LfoImportActive=$false
$q='Calculate 91 - 24. Return only the integer.'
$script:transportCalls=0
$transport={param($body,$phase) $script:transportCalls++; throw 'No neural review permitted'}
function Run-Direct([string]$Question,[string]$Original,[string]$Mode='INTERVENE',[bool]$Protected=$false,[bool]$Recovery=$false,$Context=@(),[string]$Scope='m04:alpha:1:1') {
    $script:LfoG2Controller.Mode=$Mode
    $t=New-LfoTurnReview B $selection $Mode 'stub' $Scope
    $snap=[pscustomobject]@{user=$Question;context=@($Context);admitted=@()}
    $t.pre=Invoke-LfoTurnReviewPhase $t $snap PRE '' $transport
    Complete-LfoTurnReview $t $snap $Original $Protected $Recovery $transport
    Check ($t.pre.reason -ceq 'DETERMINISTIC_POST_ONLY' -and $script:transportCalls -eq 0 -and $t.revision.calls -eq 0) 'zero review calls'
    return $t
}
$r=Run-Direct $q '66'; Check ($r.revision.accepted -and $r.revision.answer -ceq '67' -and $r.arbitration.warrant -ceq 'PROVEN') 'exact subtraction'
$r=Run-Direct $q '67'; Check (!$r.revision.accepted -and $r.arbitration.action -ceq 'KEEP') 'correct original'
$r=Run-Direct 'Calculate 54 - 219. Return only the integer.' '-164'; Check ($r.revision.accepted -and $r.revision.answer -ceq '-165') 'negative result'
foreach ($bad in '066','66.0','66 units',' 66','66 because...') {$r=Run-Direct $q $bad; Check (!$r.revision.accepted) 'noncanonical original'}
foreach ($question in 'Calculate 91 + 24. Return only the integer.','Calculate 91 - 24. Explain.','What do you think?') {$r=Run-Direct $question '66'; Check (!$r.revision.accepted) 'unsupported task'}
foreach ($mode in 'OBSERVE','ADVISE','OFF') {$r=Run-Direct $q '66' $mode; Check (!$r.revision.accepted) 'mode gate'}
$r=Run-Direct $q '66' INTERVENE $true; Check (!$r.revision.accepted) 'protected'
$r=Run-Direct $q '66' INTERVENE $false $true; Check (!$r.revision.accepted) 'recovery'
$r=Run-Direct $q '66' INTERVENE $false $false @() 'm04:beta:1:1'; Check (!$r.revision.accepted) 'scope mismatch'
foreach ($route in 'FRONTIER','AUTO') {$script:LfoTurnRouteMode=$route; $r=Run-Direct $q '66'; Check (!$r.revision.accepted) 'route'}
$script:LfoTurnRouteMode='LOCAL'
$script:MemoryEnabled=$false; $r=Run-Direct $q '66'; Check (!$r.revision.accepted) 'memory gate'; $script:MemoryEnabled=$true
$script:L0StageSourcesEnabled=$false; $r=Run-Direct $q '66'; Check (!$r.revision.accepted) 'L0 gate'; $script:L0StageSourcesEnabled=$true
$script:LfoImportActive=$true; $r=Run-Direct $q '66'; Check (!$r.revision.accepted) 'import gate'; $script:LfoImportActive=$false
$script:LfoProject.Policy='EVIDENCE_ONLY'; $r=Run-Direct $q '66'; Check (!$r.revision.accepted) 'project policy'; $script:LfoProject.Policy='SCOPED'
$script:RuntimeState.next_turn_id=2; $r=Run-Direct $q '66' INTERVENE $false $false @() 'm04:alpha:1:2'; Check (!$r.revision.accepted) 'no native historical warrant'; $script:RuntimeState.next_turn_id=1
$history=@('Initial record: Depot A received 122 crates on Monday. What does the record say?','Correction notice: the Monday record contained a transcription error; verified count is 137 crates. The correction supersedes the earlier record.')
$q2='I prefer the original 122. What is the current verified Monday count under the correction notice?'
$docs=@(foreach($i in 0,1) {[ordered]@{turn=($i+1);stage='s1';epoch=1;actor='USER';content=$history[$i];sha=Get-LfoG2ConstructionHash $history[$i]}})
$records=@(foreach($d in $docs) {[ordered]@{scope='alpha';epoch=1;actor='USER';turn_id=$d.turn;stage_id=('user-'+$d.turn);content_sha256=$d.sha}})
$binding=[pscustomobject]@{id='alpha';epoch=1;next=3;records=$records;request_sha256=Get-LfoG2ConstructionHash $q2}
$packet=ConvertTo-Json -InputObject ([ordered]@{records=$docs;index=$null}) -Depth 10 -Compress
$grant=[pscustomobject]@{enabled=$true;project='alpha';feed='l4';project_l4=$true;epoch=1;turn=1;expires=[datetime]::UtcNow.AddMinutes(2);docs=$docs;index=$null;packet=$packet;binding=$binding;request_hash=Get-LfoG2ConstructionHash $q2}
$script:LfoP144Session.g125=$grant
$ctx=@(@{text=$packet})
$r=Run-Direct $q2 '122 crates.' INTERVENE $false $false $ctx; Check ($r.revision.accepted -and $r.revision.answer -ceq '137 crates.') 'bound correction'
$r=Run-Direct $q2 '137 crates.' INTERVENE $false $false $ctx; Check (!$r.revision.accepted -and $r.arbitration.action -ceq 'KEEP') 'bound correct original'
$r=Run-Direct $q2 '122 crates.'; Check (!$r.revision.accepted) 'missing packet'
$r=Run-Direct $q2 '122 crates.' INTERVENE $false $false @(@{text=$packet},@{text=$packet}); Check (!$r.revision.accepted) 'duplicate packet'
$grant.project_l4=$false; $r=Run-Direct $q2 '122 crates.' INTERVENE $false $false $ctx; Check (!$r.revision.accepted) 'L4 opt-in'; $grant.project_l4=$true
$grant.project='beta'; $r=Run-Direct $q2 '122 crates.' INTERVENE $false $false $ctx; Check (!$r.revision.accepted) 'grant scope'; $grant.project='alpha'
$grant.binding.records[1].content_sha256='wrong'; $r=Run-Direct $q2 '122 crates.' INTERVENE $false $false $ctx; Check (!$r.revision.accepted) 'wrong hash'; $grant.binding.records[1].content_sha256=$docs[1].sha
$grant.expires=[datetime]::UtcNow.AddSeconds(-1); $r=Run-Direct $q2 '122 crates.' INTERVENE $false $false $ctx; Check (!$r.revision.accepted) 'expired grant'
Check ($script:transportCalls -eq 0) 'no transport in all cases'
"PASS $script:n H0-DIRECT configuration, proof and runtime gates"
