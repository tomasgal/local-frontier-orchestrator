$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'src/LfoKnowledgeProvider.ps1')
. (Join-Path $repo 'src/LfoProjectContext.ps1')
function Check([bool]$ok,[string]$name){if(!$ok){throw $name};Write-Host "$name PASS"}
$turn=[pscustomobject]@{Adapter=[pscustomobject]@{Operations=@{
 A=@{PlanArguments=@{limit=@{type='integer';minimum=1;maximum=8};id=@{type='string';enum=@('a','b');description='ID'}}}
 B=@{PlanArguments=@{id=@{type='string';enum=@('a','b')};limit=@{maximum=8;minimum=1;type='integer'}}}
 C=@{PlanArguments=@{limit=@{type='integer';minimum=1;maximum=2};id=@{type='string';enum=@('c')}}}
}}}
$f=Get-LfoArlCompactFormat $turn @('NONE','A','B','C')
Check (@($f.properties.arguments.anyOf).Count -eq 3 -and @($f.properties.capability.enum).Count -eq 4 -and $f.additionalProperties -eq $false) 'P6_DEDUP_SHAPES'
Check (!(ConvertTo-Json -InputObject $f -Depth 20 -Compress).Contains('description')) 'P6_NO_REDUNDANT_DESCRIPTION'
Check (!(Test-LfoArlScalarConstraints 'c' $turn.Adapter.Operations.A.PlanArguments.id) -and !(Test-LfoArlScalarConstraints 8 $turn.Adapter.Operations.C.PlanArguments.limit) -and (Test-LfoArlScalarConstraints 2 $turn.Adapter.Operations.C.PlanArguments.limit)) 'P6_SELECTED_OPERATION_CONSTRAINTS'
$registry=@{}
$script:dispatches=0
$execute={param($req) $script:dispatches++; [pscustomobject]@{Status='OK';Hits=@()}}
Register-LfoKnowledgeProvider $registry 'fixture' @{alpha=@('fixture')} {throw 'Legacy should not execute'} @{
    A=@{PlanDescription='Read a';PlanArguments=$turn.Adapter.Operations.A.PlanArguments;ValidateArguments={param($a) $true};Execute=$execute}
    C=@{PlanDescription='Read c';PlanArguments=$turn.Adapter.Operations.C.PlanArguments;ValidateArguments={param($a) $true};Execute=$execute}
}
$r=Invoke-LfoAdaptiveRetrieval (New-LfoKnowledgeTurn $registry 'alpha' 'fixture' 'fixture') 'Fixture' 'SCOPED' {param($m,$f,$a) [pscustomobject]@{message=[pscustomobject]@{content='{"capability":"C","arguments":{"id":"a","limit":8}}'};done_reason='stop'}}
Check ($r.Status -ceq 'INVALID_PLAN' -and $script:dispatches -eq 0) 'P6_WRONG_SHAPE_NO_DISPATCH'
$turn.Adapter.Operations.C.PlanArguments.id.unsupported='x'
Check ($null -eq (Get-LfoArlCompactFormat $turn @('NONE','A','C'))) 'P6_UNKNOWN_SCHEMA_FALLBACK'
$e=[pscustomobject]@{Status='NO_MATCHES';Items=@();Adaptive=@{retrieval_rounds=2}}
Check (Test-LfoKgSkipSynthesis $e) 'P5_EMPTY_ADAPTIVE'
$e.Status='NOT_REQUESTED';Check (!(Test-LfoKgSkipSynthesis $e)) 'P5_ORDINARY'
$e.Status='OK';$e.Items=@('fixture');Check (!(Test-LfoKgSkipSynthesis $e)) 'P5_NONEMPTY'
$e.Items=@();$e.Adaptive=$null;Check (!(Test-LfoKgSkipSynthesis $e)) 'P5_LEGACY'
# Runtime branch is exercised by live acceptance; parse all modified source files.
foreach($name in @('LfoKnowledgeProvider.ps1','LfoProjectContext.ps1','QwenChat.ps1')){$t=$null;$err=$null;$null=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ('src/'+$name)),[ref]$t,[ref]$err);if($err.Count){throw ($err|Out-String)}}
Write-Host 'P4_P5_P6 focused tests PASS'
