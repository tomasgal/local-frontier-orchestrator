$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoG2InstalledRuntime.ps1')
. (Join-Path $root 'src/LfoG2P128Runtime.ps1')
function Check([bool]$ok,[string]$reason){if(!$ok){throw $reason};Write-Host ('PASS '+$reason)}
$base=Join-Path ([IO.Path]::GetTempPath()) 'p133-fixture'
$app=Join-Path $base 'app';$data=Join-Path $base 'data/memory';$cfg=Join-Path $base 'config/local.psd1'
$state=[pscustomobject]@{InstallRoot=$base;AppRoot=$app;LFO=[pscustomobject]@{RuntimeContract='v9.7.0';G2RuntimeEnabled=$true;MemoryDirectory=$data;ConfigPath=$cfg}}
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
Check (Test-LfoG2ReleaseReference $roles $model $model $inv 16384) 'reference identity and digest'
Check (!(Test-LfoG2ReleaseReference $roles $model $model $inv 8192)) 'context drift denied'
$inv.Details[0].digest='changed'
Check (!(Test-LfoG2ReleaseReference $roles $model $model $inv 16384)) 'digest drift denied'
$policy=Read-LfoG2P128Policy (Join-Path $root 'config')
Check ($policy.active_allowed -eq $true -and $policy.clear_floor -eq 0.75 -and $policy.margin_floor -eq 0.5) 'frozen policy'
Write-Host 'P133 installed admission contracts PASS'
