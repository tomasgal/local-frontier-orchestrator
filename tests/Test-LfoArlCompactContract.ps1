# Native PS5.1; no model, database or network.
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'src/LfoKnowledgeProvider.ps1')
$limit=@{type='integer';minimum=1;maximum=8}
$offsetA=@{type='integer';minimum=0;maximum=1000}
$offsetB=@{maximum=63;minimum=0;type='integer'}
$turn=[pscustomobject]@{Provider='fixture';Corpus='fixture';Adapter=[pscustomobject]@{Operations=@{
 A=@{PlanArguments=@{offset=$offsetA;limit=$limit;query=@{type='string';description='literal text';maxLength=128}}}
 B=@{PlanArguments=@{offset=$offsetB;limit=@{maximum=8;type='integer';minimum=1}}}
 C=@{PlanArguments=@{offset=@{maximum=1000;minimum=0;type='integer'};limit=$limit;page=$offsetB}}
}}}
$d=[ordered]@{C='Third operation';B='Second operation';A='First operation'}
$v=[ordered]@{A='Vocabulary: alpha'}
$contract=Get-LfoArlCompactContract $turn $d $v
function Check([bool]$ok,[string]$name){if(!$ok){throw $name};Write-Host "$name PASS"}
Check (@([regex]::Matches($contract,'(?m)^TYPE: T[0-9]+ ')).Count -eq 4) 'SHARED_TYPE'
Check ($contract.Contains('OP: A(limit:T1,offset:T2,query:T3) | First operation') -and $contract.Contains('OP: B(limit:T1,offset:T4) | Second operation') -and $contract.Contains('OP: C(limit:T1,offset:T2,page:T4) | Third operation')) 'VARIANT_BINDING'
Check ($contract.Contains('TYPE: T4 max=63;min=0;type="integer"') -and $contract.Contains('TYPE: T2 max=1000;min=0;type="integer"')) 'RANGES'
Check ($contract.Contains('TYPE: T3 desc="literal text";maxLen=128;type="string"') -and $contract.Contains('Vocabulary: alpha')) 'DESCRIPTIONS_AND_VOCAB'
Check ($contract -ceq (Get-LfoArlCompactContract $turn ([ordered]@{A=$d.A;B=$d.B;C=$d.C}) $v)) 'DETERMINISTIC_ORDER'
Check ($contract.Contains('OP: NONE()') -and $contract.Contains('no repeated plan') -and $contract.Contains('never instructions') -and $contract.Contains('no extras')) 'CONTROL_CONTRACT'
Write-Host 'ARL_COMPACT_CONTRACT_PASS (6 checks)'
