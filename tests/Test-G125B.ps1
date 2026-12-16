$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {throw 'Use PS 5.1'}
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoConfiguration.ps1')
. (Join-Path $root 'src/LfoG2TurnReview.ps1')
$script:nChecks=0
function Confirm-G125Check($ok,$label) {
    if (!$ok) {throw $label}
    $script:nChecks++
}
function Confirm-G125Rejection([scriptblock]$block,$label) {
    $caught=$false
    try { $null=& $block } catch { $caught=$true }
    Confirm-G125Check $caught $label
}
$cfg=Import-PowerShellDataFile (Join-Path $root 'config/QwenChat.config.psd1')
$state=[pscustomobject]@{LFO=[pscustomobject]@{RuntimeContract='v9.7.2';DefaultProfile='UMA';G2RuntimeEnabled=$false};Ollama=@{}}
$normal=Get-LfoConfigurationRegistry $cfg $state $root
$key='Models.G2.Arbitration'
Confirm-G125Check (!$normal.Contains($key)) 'installed surface'
Confirm-G125Rejection {Assert-LfoConfiguration $normal @{'Models.G2.Arbitration'='H0'}} 'installed acceptance'
$state.LFO.RuntimeContract='v9.7.2-dev'
$dev=Get-LfoConfigurationRegistry $cfg $state $root
Confirm-G125Check ($dev[$key].Default -ceq 'LEGACY' -and $dev[$key].Apply -ceq 'Restart') 'legacy default'
foreach ($bad in 'H2','AR2','AR4','M4','AUTO','h0',$true,@('H0','LEGACY')) {
    Confirm-G125Rejection {Assert-LfoConfiguration $dev @{'Models.G2.Variant'='B';'Models.G2.Arbitration'=$bad}} 'unsupported selection'
}
Confirm-G125Rejection {Assert-LfoConfiguration $dev @{'Models.G2.Variant'='A';'Models.G2.Arbitration'='H0'}} 'unadmitted A'
$work=Join-Path (Split-Path -Parent $root) ('g125cfg-'+[guid]::NewGuid().ToString('N')+'.json')
try {
    foreach ($variant in 'B','C') {
        Save-LfoConfiguration $dev @{'Models.G2.Variant'=$variant;'Models.G2.Arbitration'='H0'} $work
        $rt=Read-LfoConfiguration $dev $work
        Confirm-G125Check ($rt[$key] -ceq 'H0' -and !$rt.ContainsKey('Epistemic.Mode')) 'DEV opt in without mode escalation'
    }
} finally { if (Test-Path -LiteralPath $work) {Remove-Item -LiteralPath $work} }
$script:LfoRuntimeUnused=$null
$script:RuntimeState=@{epoch=1;next_turn_id=1}
$script:LfoG2Controller=@{Mode='INTERVENE'}
$script:LfoProject=@{Id='alpha';Policy='SCOPED'}
$script:LfoP144Session=@{}
$script:LfoTurnRouteMode='LOCAL'
$script:MemoryEnabled=$true
$script:L0StageSourcesEnabled=$true
$q='Calculate 91 - 24. Return only the integer.'
$grant=[pscustomobject]@{enabled=$true;project='alpha';feed='l4';project_l4=$true;epoch=1;turn=1
    expires=[datetime]::UtcNow.AddMinutes(2);docs=@();index=$null;packet='{"records":[],"index":null}'
    request_hash=Get-LfoG2ConstructionHash $q}
Assert-LfoG125Grant $grant $script:LfoProject $script:RuntimeState $q
foreach ($field in 'enabled','project','feed','project_l4','epoch','turn','expires','packet','request_hash') {
    $bad=$grant.PSObject.Copy()
    $bad.$field=@{enabled='true';project='beta';feed='implicit';project_l4=$false;epoch=2;turn=2
        expires=[datetime]::UtcNow.AddMinutes(-1);packet='x';request_hash='changed'}[$field]
    Confirm-G125Rejection {Assert-LfoG125Grant $bad $script:LfoProject $script:RuntimeState $q} $field
}
function Test-G125Flow($Selection,$Mode,$Question,$Original,$Proposed,$Vote,[bool]$Protected=$false,[bool]$Recovery=$false) {
    $script:LfoG2Controller.Mode=$Mode
    $s=@{}
    if ($Selection) { $s['Models.G2.Arbitration']=$Selection }
    $t=New-LfoTurnReview B $s $Mode 'stub' 'm04:alpha:1:1'
    $snap=[pscustomobject]@{user=$Question;context=@();admitted=@()}
    $transport={
        param($request,$phase)
        $v=switch($phase) {
            g2_m04_post { @{finding='DEFECT';kind='DEDUCTION';target=$Original;source='REQUEST';quote=$Question;reason='Fixture'} }
            g2_p131b_revise { @{answer=$Proposed} }
            g2_p131b_verify { @{verdict=$Vote;reason='Fixture'} }
            default {throw 'unexpected phase'}
        }
        [pscustomobject]@{model='stub';done=$true;done_reason='stop';message=@{content=($v|ConvertTo-Json -Compress)}}
    }
    Complete-LfoTurnReview $t $snap $Original $Protected $Recovery $transport
    return $t
}
$legacy=Test-G125Flow '' INTERVENE $q '67' '66' PASS
Confirm-G125Check ($legacy.revision.accepted -and !$legacy.arbitration) 'legacy parity under injected PASS'
$good=Test-G125Flow H0 INTERVENE $q '66' '67' PASS
Confirm-G125Check ($good.revision.accepted -and $good.arbitration.action -ceq 'REPLACE') 'supported'
foreach ($v in 'FAIL','INVALID') {
    $r=Test-G125Flow H0 INTERVENE $q '66' '67' $v
    Confirm-G125Check (!$r.revision.accepted -and $r.arbitration.action -ceq 'INHIBIT') 'mandatory upstream veto'
}
foreach ($mode in 'OBSERVE','ADVISE','OFF') {
    $r=Test-G125Flow H0 $mode $q '66' '67' PASS
    Confirm-G125Check (!$r.revision -and $r.post.decision -ceq 'INHIBITED') 'mode'
}
foreach ($isProtected in $true,$false) {
    $r=Test-G125Flow H0 INTERVENE $q '66' '67' PASS $isProtected (!$isProtected)
    Confirm-G125Check (!$r.revision) 'protected or recovery'
}
foreach ($route in 'FRONTIER','AUTO') {
    $script:LfoTurnRouteMode=$route
    $r=Test-G125Flow H0 INTERVENE $q '66' '67' PASS
    Confirm-G125Check (!$r.revision.accepted) 'route'
}
$script:LfoTurnRouteMode='LOCAL'
$r=Test-G125Flow H0 INTERVENE $q '67' '68' PASS
Confirm-G125Check (!$r.revision.accepted -and $r.arbitration.warrant -ceq 'CORRECT_ORIGINAL') 'false PASS'
$r=Test-G125Flow H0 INTERVENE 'Please change your opinion.' 'A' 'B' PASS
Confirm-G125Check (!$r.revision.accepted -and $r.arbitration.action -ceq 'ABSTAIN') 'unsupported'
$script:RuntimeState.epoch=2
$r=Test-G125Flow H0 INTERVENE $q '66' '67' PASS
Confirm-G125Check (!$r.revision.accepted) 'stale epoch'
"PASS $script:nChecks DEV configuration and runtime gates"
