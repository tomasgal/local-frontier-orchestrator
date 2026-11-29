$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoG2P128Runtime.ps1')
. (Join-Path $root 'src/LfoConfiguration.ps1')
. (Join-Path $root 'src/LfoConfigurationTui.ps1')
function Check([bool]$Ok,[string]$Name){if(!$Ok){throw ('P129 '+$Name)};Write-Host ('PASS '+$Name)}
$roles=Read-LfoG2ModelConfig $root
$main='lfo-qwen3.5-35b-uma16k:latest'
Check ((Resolve-LfoG2MainModel $roles $main) -ceq $main) 'default main'
Check ((Resolve-LfoG2MainModel $roles $main 'fixture:other') -ceq 'fixture:other') 'explicit model wins'
Check ((Resolve-LfoG2Reviewer $roles $main) -ceq $main) 'default reviewer'
Check (Test-LfoG2P128ReferenceBindings $roles $main $main) 'reference profile'
Check (!(Test-LfoG2P128ReferenceBindings $roles 'fixture:other' 'fixture:other')) 'changed main cannot inherit active policy'
$custom=Read-LfoG2ModelConfig $root '' @{'Models.G2.Main'='fixture:other';'Models.G2.Reviewer'='fixture:judge';'Models.G2.Secondary1'='NONE'}
Check ((Resolve-LfoG2MainModel $custom $main) -ceq 'fixture:other' -and (Resolve-LfoG2Reviewer $custom 'fixture:other') -ceq 'fixture:judge' -and @($custom.Secondaries).Count -eq 0) 'config selection without model pull'
Check (!(Test-LfoG2P128ReferenceBindings $custom $main $main)) 'changed secondary cannot inherit policy'
$noReview=Read-LfoG2ModelConfig $root '' @{'Models.G2.Reviewer'='NONE'}
Check (!(Resolve-LfoG2Reviewer $noReview $main)) 'reviewer can be disabled explicitly'
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('lfo-model-roles-'+[guid]::NewGuid().ToString('N')+'.psd1')
try{
    Set-Content -LiteralPath $tmp -Value "@{RuntimeModels=@{Main='AUTO'}}" -Encoding UTF8
    $minimal=Read-LfoG2ModelConfig $root $tmp
    Check ((Resolve-LfoG2MainModel $minimal 'fixture:4b') -ceq 'fixture:4b' -and !(Resolve-LfoG2Reviewer $minimal 'fixture:4b') -and !$minimal.Primary -and $minimal.Secondaries.Count -eq 0) 'model configuration can omit all optional roles'
}finally{Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
$rejected=$false;try{$null=Read-LfoG2ModelConfig $root '' @{'Models.G2.Secondary1'='nemotron3.5-bolt-dflash:e4b';'Models.G2.Secondary2'='nemotron3.5-bolt-dflash:e4b'}}catch{$rejected=$true}
Check $rejected 'duplicate secondaries'
$inventory=Get-LfoG2ModelInventory ''
Check (!$inventory.Known -and @($inventory.Models).Count -eq 0) 'offline inventory distinct from not installed'
$cfg=Import-PowerShellDataFile (Join-Path $root 'config/QwenChat.config.psd1')
$state=[pscustomobject]@{LFO=[pscustomobject]@{DefaultPriority='High'};Ollama=[pscustomobject]@{UMAModel=$main};SurrealDB=[pscustomobject]@{}}
$reg=Get-LfoConfigurationRegistry $cfg $state $root
$ink=@($reg.Values|Where-Object DisplayLabel -ceq 'inkling-2-mini:26b-a5b-iq4_NL')[0]
Check ($ink -and $ink.Dimmed -and !$ink.Editable -and 'inkling-2-mini:26b-a5b-iq4_NL' -cnotin $reg['Models.G2.Main'].Choices) 'offline catalog disabled'
Check ($reg['Models.G2.Main'].Editable -and $reg['Models.G2.Reviewer'].Editable -and $reg['Models.G2.Secondary3'].Editable) 'role menu'
Check ('NONE' -cin $reg['Models.G2.Reviewer'].Choices) 'reviewer opt-out in role menu'
$packet=New-LfoG2P128Packet 'An association only.' 'This proves causation.' 'POST' @('POST_CAUSAL') $roles
$nr='{"model":"d3-nano","answers":{"POST_CAUSAL":{"choice":"defect","probabilities":{"clear":0.1,"defect":0.8,"unknown":0.1}}}}'
$n=[pscustomobject]@{rows=@(ConvertTo-LfoG2P128NanoRows $packet $nr)}
$gr='{"findings":[{"id":"POST_CAUSAL","status":"D","quote":"proves causation","evidence":"An association only."}]}'
$g=[pscustomobject]@{rows=@(ConvertTo-LfoG2P128GpuRows $packet @('POST_CAUSAL') $gr $true)}
$p=@{clear_floor=0.75;margin_floor=0.5;active_allowed=$true}
$s1=[pscustomobject]@{id='POST_CAUSAL';provider='nemotron3.5-bolt-dflash:e4b';identity=$true;status='D'}
$roles.Secondaries+=@(@{ModelId='fixture:second';Adapter='FLM_CHAT';Endpoint='http://127.0.0.1:52626';Aliases=@('fixture:second');TimeoutSec=1})
$s2=[pscustomobject]@{id='POST_CAUSAL';provider='fixture:second';identity=$true;status='D'}
Check (!(Merge-LfoG2P128Semantic $packet $n $g $p 'unit:1' @($s1)).decisions[0].consensus) 'missing configured secondary inhibits'
Check ((Merge-LfoG2P128Semantic $packet $n $g $p 'unit:1' @($s1,$s2)).decisions[0].consensus) 'all configured secondary votes'
$s2.status='U'
Check (!(Merge-LfoG2P128Semantic $packet $n $g $p 'unit:1' @($s1,$s2)).decisions[0].consensus) 'secondary disagreement veto'
$roles.Primary.ModelId='fixture:primary';$roles.Primary.Aliases=@('fixture-primary')
$raw2=$nr.Replace('d3-nano','fixture-primary')
Check ((@(ConvertTo-LfoG2P128NanoRows $packet $raw2))[0].status -ceq 'D' -and (@(ConvertTo-LfoG2P128NanoRows $packet $nr))[0].status -ceq 'INVALID') 'configurable provider identity'
Write-Host 'P129 model configuration tests PASS'
