$ErrorActionPreference='Stop'
. "$PSScriptRoot/../src/LfoProjectContext.ps1"
. "$PSScriptRoot/../src/LfoContextBudget.ps1"
. "$PSScriptRoot/../src/LfoConfiguration.ps1"
function ReferenceField($name,$text,$index=1){
    New-LfoEvidenceRecord SOURCE_EVIDENCE $text book "id$index" "$name#p${index}:0" 3 -Origin 2 -Provider kkm -Corpus kkm -Scope kkm/wikipedia -Modality REPORTED
}
$a=ReferenceField Alpha 'Height: 2 km'
$b=ReferenceField Alpha 'Height: 100 m' 2
$q='What is the height of Alpha?'
if ((Get-LfoEvidenceOperation @($a,$b) $q) -notlike 'Conflicting*'){throw 'Conflict'}
if (Get-LfoEvidenceOperation @($a) $q){throw 'Fact'}
if ((Get-LfoEvidenceOperation @($a) 'What is the mass of Alpha?') -notlike '*missing*'){throw 'Missing'}
if (Get-LfoEvidenceOperation @($a,$b) 'What is the height of Alphabet?'){throw 'Subject collision'}
if (Get-LfoEvidenceOperation @($a,$b) 'Translate "What is the height of Alpha?"'){throw 'Quoted'}
foreach ($change in 'scope','expired','modality','polarity','origin','role','revision','provider'){
    $bad=ReferenceField Alpha 'Height: 100 m' 2
    if ($change -eq 'expired'){$bad|Add-Member NoteProperty expired $true}
    elseif ($change -in 'revision','provider'){$bad.provenance[$change]='other'}
    else {$bad.$change='other'}
    if(Get-LfoEvidenceOperation @($a,$bad) $q){throw "Unsafe $change"}
}
$c=ReferenceField Beta 'Height: 10 cm' 2
if ((Get-LfoEvidenceOperation @($a,$c) 'Absolute difference in height of Alpha and Beta?') -notmatch '1999.9(0*) m$'){throw 'Arithmetic'}
$x=ReferenceField Alpha 'Launch: 2020-03-01'
$y=ReferenceField Beta 'Launch: 2020-02-28' 2
if ((Get-LfoEvidenceOperation @($x,$y) 'Which launch was earlier Alpha or Beta?') -notlike '*second earlier, 2 days*'){throw 'Calendar'}
$registry=Get-LfoConfigurationRegistry (Import-PowerShellDataFile "$PSScriptRoot/../config/QwenChat.config.psd1") $null (Resolve-Path "$PSScriptRoot/..").Path
if ((Get-LfoConfigurationValue $registry @{} 'Generation.ThinkingMultiplier') -cne '1x' -or
    (Get-LfoConfigurationValue $registry @{} 'Research.TurnBudget') -cne 'STANDARD'){throw 'Defaults'}
foreach ($n in 1,1.5,2,4,8){
    $v=$n.ToString([cultureinfo]::InvariantCulture)+'x'
    $g=@{ThinkingMultiplier=(ConvertTo-LfoConfigurationValue $registry['Generation.ThinkingMultiplier'] $v);NumPredictNormal=1024;UmaNumPredictNormal=4096}
    if ((Get-LfoRequestedOutput $g $true GPU) -ne 1024*$n -or (Get-LfoRequestedOutput $g $false CPU) -ne 1024 -or (Get-LfoRequestedOutput $g $true UMA) -ne 4096*$n){throw 'Multiplier'}
    $cap=New-LfoContextCapacity 16384 4096
    $budget=Resolve-LfoContextOutput @(@{role='user';content='test'}) $null (Get-LfoRequestedOutput $g $true UMA) 128 $cap
    if (!$budget.Fits -or $budget.OutputTokens+$budget.InputTokens -gt 4096){throw 'Capacity'}
}
'PASS M09 typed operations, negatives, migration defaults and generation bounds'
