$ErrorActionPreference='Stop'
$path=Join-Path (Split-Path $PSScriptRoot -Parent) 'src/QwenChat.ps1'
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'QwenChat parse failed'}
$nodes=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Invoke-LfoProjectKnowledgePlan'},$true))
if($nodes.Count -ne 1){throw 'Expected one planner integration function'}
. ([scriptblock]::Create($nodes[0].Extent.Text))
# Exercise the actual integration callback with deterministic capacity/API stubs.
# The ARL controller's own tests cover cumulative admission and dispatch.
function Get-LfoKgPlanningHistory { param($Messages,$Query,$Policy) }
function Get-LfoAdaptiveMaxRounds($Configuration){return [int]$Configuration.MaxRounds}
function Get-LfoRuntimeContextCapacity {
    $script:lookups++
    if($script:calls -lt 1){throw 'Unexpected refresh before first plan'}
    return $script:refreshedCapacity
}
function Measure-LfoContextBudget($Messages,$Format,$OutputTokens,$Capacity){
    $script:measured.Add([bool]$Capacity.Verified)
    [pscustomobject]@{Fits=$true}
}
function Invoke-LfoChatApi($Phase,$Body,$TimeoutSec){
    $script:calls++
    [pscustomobject]@{prompt_eval_count=100;eval_count=20}
}
function Invoke-LfoAdaptiveRetrieval($Turn,$Query,$Policy,$Generate,$History,$MaxRounds,$MemoryRecords,$MemoryScope){
    $script:effectiveMax=$MaxRounds
    $messages=@(@{role='user';content=$Query});$format=@{type='object'}
    if($MaxRounds -eq 1){$null=& $Generate $messages $format;return}
    for($i=1;$i -le 2;$i++){
        $state=[pscustomobject]@{Round=$i;DeadlineTicks=([Diagnostics.Stopwatch]::GetTimestamp()+[long][Diagnostics.Stopwatch]::Frequency*60);PlanningBudget=$null}
        try{$null=& $Generate $messages $format $state}catch{$script:failure=$_.Exception.Message;break}
    }
}
function Test-ActivationCase($Name,[bool]$InitiallyVerified,[bool]$RefreshSucceeds,[int]$ConfiguredMax,[bool]$Replay,[int]$ExpectedMax,[int]$ExpectedCalls,[int]$ExpectedLookups,[string]$ExpectedFailure,[bool[]]$ExpectedMeasurements){
    $script:Config=@{AdaptiveRetrieval=@{MaxRounds=$ConfiguredMax}}
    $script:LfoM03Capacity=[pscustomobject]@{Tokens=16384;Verified=$InitiallyVerified;Source=$(if($InitiallyVerified){'LOADED_MODEL'}else{'PROFILE_HINT'})}
    $script:refreshedCapacity=[pscustomobject]@{Tokens=16384;Verified=$RefreshSucceeds;Source=$(if($RefreshSucceeds){'LOADED_MODEL'}else{'PROFILE_HINT'})}
    $script:LfoP144Session=if($Replay){@{responses=@('fixture')}}else{$null}
    $script:LfoP143Session=$null;$script:Messages=@();$script:Model='fixture'
    $script:calls=0;$script:lookups=0;$script:effectiveMax=0;$script:failure=''
    $script:measured=New-Object 'System.Collections.Generic.List[bool]'
    Invoke-LfoProjectKnowledgePlan ([pscustomobject]@{}) 'fixture' 'SCOPED'
    if($script:effectiveMax -ne $ExpectedMax -or $script:calls -ne $ExpectedCalls -or $script:lookups -ne $ExpectedLookups -or $script:failure -cne $ExpectedFailure -or (($script:measured.ToArray() -join ',') -cne ($ExpectedMeasurements -join ','))){
        throw "$Name failed: max=$script:effectiveMax calls=$script:calls lookups=$script:lookups failure=$script:failure measured=$($script:measured.ToArray() -join ',')"
    }
    Write-Host "$Name PASS"
}
Test-ActivationCase 'COLD_REFRESH' $false $true 10 $false 10 2 1 '' @($false,$true)
Test-ActivationCase 'COLD_UNVERIFIED_STOP' $false $false 10 $false 10 1 1 'ARL_CONTEXT_BUDGET' @($false)
Test-ActivationCase 'WARM_NO_REFRESH' $true $true 10 $false 10 2 0 '' @($true,$true)
Test-ActivationCase 'EXPLICIT_SINGLE_ROUND' $false $true 1 $false 1 1 0 '' @()
Test-ActivationCase 'FROZEN_REPLAY' $true $true 10 $true 1 1 0 '' @()
$script:LfoP144Session=$null
$script:Config.AdaptiveRetrieval.Enabled=$false
$script:LfoG2Controller=@{Mode='OFF'}
function Invoke-LfoKnowledgePlanning { 'ordinary' }
function Invoke-LfoAdaptiveRetrieval { throw 'ARL disabled' }
if ((Invoke-LfoProjectKnowledgePlan ([pscustomobject]@{}) 'fixture' 'SCOPED') -cne 'ordinary') { throw 'Ordinary retrieval unavailable' }
Write-Host 'ARL_ACTIVATION_PASS (6 checks)'
