$ErrorActionPreference='Stop'
foreach($name in 'LfoProjectContext','LfoMemoryStore','LfoStructuredRetrieval','LfoL3Runtime','QwenMemory'){
    . "$PSScriptRoot/../src/$name.ps1"
}
$script:L0StageSourcesEnabled=$true
$stages=New-Object 'System.Collections.Generic.List[object]'
foreach($producer in 'USER','LOCAL','KKM','FRONTIER','WRAPPER'){
    Add-LfoL0StageSource $stages $producer INPUT fixture $producer 'fixture'
}
if (($stages.origin -join ',') -cne '0,1,2,3,' -or $null -ne $stages[4].origin){throw 'Stage mapping'}
$record=New-LfoEvidenceRecord SOURCE_EVIDENCE 'Exact passage' book id loc -Origin 2 -Provider kkm -Corpus kkm -Scope kkm/wiki -Polarity DENIES -Modality POSSIBLE
$view=Get-LfoArlEvidenceManifest @($record)
if ($view.origin -ne 2 -or $view.text -cne $record.text -or $view.polarity -cne 'DENIES' -or $view.modality -cne 'POSSIBLE'){throw 'Projection'}
$legacy=New-LfoEvidenceRecord SOURCE_EVIDENCE 'Exact passage' book id loc
if ($null -ne $legacy.origin){throw 'Invented legacy origin'}
try { $null=New-LfoEvidenceRecord MODEL_CLAIM text x y z -Origin 4; throw 'Invalid origin accepted' }
catch { if ($_.Exception.Message -cne 'INVALID_ORIGIN'){ throw } }
$row=@{stage_sources=$stages; routing=@{project_context=@{selected=@($record)}}}
$links=@(Get-LfoTurnLineage ($row|ConvertTo-Json -Depth 10|ConvertFrom-Json))
if ($links.Count -ne 6 -or $links[-1].ref -cne $record.id -or $links[-1].origin -ne 2){throw 'Mixed turn lost references'}
$path=Join-Path $env:TEMP ([guid]::NewGuid().ToString()+'.sqlite')
try {
    $db=Open-LfoMemoryStore $path
    foreach($n in 0..3){
        $op=@{Valid=@(@{Op='SET_INTEGER';Subject='Orion';SubjectType='computer';Predicate='ram';TypedValue=(32+$n)});Rejected=@()}
        $null=Apply-LfoStructuredMemoryOps $db $op ($n+1) 'conversation:1' -Origin $n
        $f=Get-LfoMemoryCurrentAttribute $db Orion ram 'conversation:1'
        if ($null -eq $f.Origin -or $f.Origin -ne $n -or $f.SourceTurn -ne ($n+1)){throw "L2 origin $n"}
    }
    $null=Apply-LfoStructuredMemoryOps $db $op 5 'conversation:1' -Origin 0
    $ids=@(Invoke-LfoSqliteQuery $db 'SELECT id FROM facts ORDER BY id')
    $refs=@($ids | ForEach-Object { @{SourceLayer='L2';SourceRef="fact:$($_.id)"} })
    $facts=@(Get-LfoL3RuntimeL2Evidence $refs $path 'conversation:1')
    if ($facts.Count -ne 1 -or $facts[0].Origin -ne 3 -or $facts[0].Text -notmatch '35 '){throw 'L3 current or duplicate'}
    if (@(Get-LfoL3RuntimeL2Evidence $refs $path 'conversation:2').Count){throw 'Scope'}
    Invoke-LfoSqliteExec $db 'DROP TABLE fact_origins'
    $old=Get-LfoL3RuntimeL2Evidence $refs $path 'conversation:1'
    if (!$old -or $null -ne $old.Origin){throw 'Legacy read-only fallback'}
} finally {
    if ($db) { Close-LfoSqliteDatabase $db }
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
}
. "$PSScriptRoot/../src/LfoStructuredMemory.ps1"
. "$PSScriptRoot/../src/LfoContextBudget.ps1"
$ast=[Management.Automation.Language.Parser]::ParseFile((Resolve-Path "$PSScriptRoot/../src/QwenChat.ps1"),[ref]$null,[ref]$null)
foreach ($s in $ast.EndBlock.Statements) {
    if ($s -is [Management.Automation.Language.FunctionDefinitionAst] -and $s.Name -in 'Invoke-QwenSynthesis','Get-QwenSynthesisOutputFormat','Get-LfoGenerationBudget') {
        . ([scriptblock]::Create($s.Extent.Text))
    }
}
function Get-LfoTurnMemoryBlock { 'history' * 1500 }
function Get-RecentConversationText([switch]$ExcludeLastUser) { 'previous' }
function Expand-RuntimePolicy($Text) { $Text }
function Invoke-LfoChatApi($Phase,$Body) { if ($Phase -cne 'frontier_synthesis'){throw 'unexpected phase'}; ConvertFrom-Json $Body }
$script:LfoIntegratedRouting=$true
$script:ThinkEnabled=$false
$script:LfoCtx1=@{Context=4096}
$script:LfoM03Capacity=New-LfoContextCapacity 4096 4096
$script:Config=Import-PowerShellDataFile "$PSScriptRoot/../config/QwenChat.config.psd1"
$script:MemoryNoteMaxChars=40
$script:ContextLengthHint=4096
$request=Invoke-QwenSynthesis 'original request' 'qualified claim [ref]'
$budget=Measure-LfoContextBudget $request.messages $request.format $request.options.num_predict $script:LfoM03Capacity
if (!$budget.Fits -or !$request.messages[-1].content.Contains('qualified claim [ref]') -or
    !$request.messages[-1].content.Contains('original request') -or !$request.format.properties.memory_ops){throw 'FRONTIER projection'}
'PASS origin, mixed lineage, projection, corrections, duplicates, scope, legacy, bounded FRONTIER synthesis'
