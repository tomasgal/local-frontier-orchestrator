$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoG2InstalledRuntime.ps1')
. (Join-Path $root 'src/LfoG2P128Runtime.ps1')
function Check([bool]$ok,[string]$reason){if(!$ok){throw $reason};Write-Host ('PASS '+$reason)}
$base=Join-Path ([IO.Path]::GetTempPath()) 'p133-fixture'
$app=Join-Path $base 'app';$data=Join-Path $base 'data/memory';$cfg=Join-Path $base 'config/local.psd1'
$state=[pscustomobject]@{InstallRoot=$base;AppRoot=$app;LFO=[pscustomobject]@{RuntimeContract='v9.7.0';G2RuntimeEnabled=$true;MemoryDirectory=$data;ConfigPath=$cfg;DefaultProfile='UMA'}}
Check (Test-LfoG2InstalledAdmission $state $base $app $data $cfg '0') 'bound installed admission'
Check (!(Test-LfoG2InstalledAdmission $state $base $app $data $cfg '1')) 'batch never admitted'
Check (!(Test-LfoG2InstalledAdmission $state $base $app ($data+'2') $cfg '0')) 'foreign memory denied'
Check (!(Test-LfoG2InstalledAdmission $state $base ($app+'2') $data $cfg '0')) 'foreign package denied'
Check (!(Test-LfoG2InstalledAdmission $state $base $app $data ($cfg+'2') '0')) 'foreign config denied'
$state.LFO.G2RuntimeEnabled=$false
Check (!(Test-LfoG2InstalledAdmission $state $base $app $data $cfg '0')) 'disabled denied'
$state.LFO.G2RuntimeEnabled='true'
Check (!(Test-LfoG2InstalledAdmission $state $base $app $data $cfg '0')) 'nonboolean denied'
$state.LFO.G2RuntimeEnabled=$true;$state.LFO.RuntimeContract='v9.6.8'
Check (!(Test-LfoG2InstalledAdmission $state $base $app $data $cfg '0')) 'old state denied'
$roles=Read-LfoG2ModelConfig $root
$model='lfo-qwen3.5-35b-uma16k:latest'
$inv=[pscustomobject]@{Known=$true;Details=@([pscustomobject]@{name=$model;digest='0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954'})}
$digest=$inv.Details[0].digest
Check (Test-LfoG2ReleaseReference $roles $model $model $inv 16384) 'reference identity and digest'
Check (!(Test-LfoG2ReleaseReference $roles $model $model $inv 8192)) 'context drift denied'
$inv.Details[0].digest='changed'
Check (!(Test-LfoG2ReleaseReference $roles $model $model $inv 16384)) 'digest drift denied'
$inv.Details[0].digest=$digest
$state.LFO.RuntimeContract='v9.7.0'
$script:probeCount=0
$script:listenerReady=$true
function Test-LfoG2DetectorListener([string]$Endpoint){
    Check ($Endpoint -ceq 'http://127.0.0.1:52625') 'only the accepted endpoint is probed'
    $script:probeCount++
    return $script:listenerReady
}
foreach($profile in @('CPU','GPU')){
    $state.LFO.DefaultProfile=$profile
    $admitted=Test-LfoG2InstalledAdmission $state $base $app $data $cfg '0'
    $c=Get-LfoG2InstalledCompetencies $state $profile $admitted $null 'fixture:4b' '' $null 8192
    Check ($c.Deterministic -and $c.D2b -ceq 'NOT_EVALUATED' -and $c.Semantic -ceq 'NOT_EVALUATED' -and $c.SemanticReason -ceq 'DETECTOR_FREE_PROFILE') "$profile deterministic only"
    $c=Get-LfoG2InstalledCompetencies $state 'UMA' $admitted $roles $model $model $inv 16384
    Check ($c.Deterministic -and $c.Semantic -ceq 'NOT_EVALUATED') "$profile cannot inherit UMA calibration through device override"
}
$state.LFO.DefaultProfile='UMA'
$c=Get-LfoG2InstalledCompetencies $state 'GPU' $true $roles $model $model $inv 16384
Check ($c.Deterministic -and $c.D2b -ceq 'NOT_EVALUATED' -and $c.Semantic -ceq 'NOT_EVALUATED') 'UMA cannot inherit calibration on a different device'
$c=Get-LfoG2InstalledCompetencies $state 'UMA' $false $roles $model $model $inv 16384
Check (!$c.Deterministic -and $c.D2b -ceq 'NOT_EVALUATED' -and $c.Semantic -ceq 'NOT_EVALUATED') 'unbound install cannot enable competencies'
$c=Get-LfoG2InstalledCompetencies $state 'UMA' $true $roles $model 'fixture:missing-reviewer' $inv 16384
Check ($c.Deterministic -and $c.D2b -ceq 'NOT_EVALUATED' -and $c.SemanticReason -ceq 'REVIEWER_UNAVAILABLE') 'missing reviewer preserves deterministic admission'
$c=Get-LfoG2InstalledCompetencies $state 'UMA' $true $roles 'fixture:alternate' 'fixture:alternate' $null 16384
Check ($c.Deterministic -and $c.D2b -ceq 'NOT_EVALUATED' -and $c.Semantic -ceq 'NOT_EVALUATED') 'unknown inventory or replacement generator cannot authorize semantics'
$c=Get-LfoG2InstalledCompetencies $state 'UMA' $true $roles $model $model $inv 8192
Check ($c.Deterministic -and $c.D2b -ceq 'NOT_EVALUATED' -and $c.Semantic -ceq 'NOT_EVALUATED') 'context drift preserves deterministic admission'
$unboundRoles=Read-LfoG2ModelConfig $root '' @{'Models.G2.Secondary1'='NONE'}
$unboundRoles.Primary=$null
$c=Get-LfoG2InstalledCompetencies $state 'UMA' $true $unboundRoles $model $model $inv 16384
Check ($c.Deterministic -and $c.D2b -ceq 'AVAILABLE' -and $c.SemanticReason -ceq 'REFERENCE_DETECTOR_BINDINGS_REQUIRED' -and $script:probeCount -eq 0) 'record proposal and review independent of detector bindings'

$script:listenerReady=$false
$c=Get-LfoG2InstalledCompetencies $state 'UMA' $true $roles $model $model $inv 16384
Check ($c.Deterministic -and $c.D2b -ceq 'AVAILABLE' -and $c.Semantic -ceq 'NOT_EVALUATED' -and $c.SemanticReason -ceq 'DETECTOR_UNAVAILABLE') 'missing FLM listener preserves admitted competencies'
$script:listenerReady=$true
$c=Get-LfoG2InstalledCompetencies $state 'UMA' $true $roles $model $model $inv 16384
Check ($c.Deterministic -and $c.D2b -ceq 'AVAILABLE' -and $c.Semantic -ceq 'REFERENCE_READY' -and $script:probeCount -eq 2) 'accepted UMA reference admitted'
$policy=Read-LfoG2P128Policy (Join-Path $root 'config')
Check ($policy.active_allowed -eq $true -and $policy.clear_floor -eq 0.75 -and $policy.margin_floor -eq 0.5) 'frozen policy'
Write-Host 'Installed admission and competency separation contracts PASS'
