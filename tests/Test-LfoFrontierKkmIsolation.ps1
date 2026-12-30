$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$ast=[Management.Automation.Language.Parser]::ParseFile("$repo/src/QwenChat.ps1",[ref]$null,[ref]$null)
foreach($s in $ast.EndBlock.Statements){if($s -is [Management.Automation.Language.FunctionDefinitionAst]){. ([scriptblock]::Create($s.Extent.Text))}}
foreach($name in 'LfoConfiguration','LfoStructuredMemory','LfoTurnTelemetry','QwenMemory','LfoL4Runtime','LfoProjectContext','LfoP143Routing','LfoP143BRouting','LfoP143CRouting','LfoMetacognitiveRouting','LfoContextBudget','LfoRecovery'){. "$repo/src/$name.ps1"}
$Config=Import-PowerShellDataFile "$repo/config/QwenChat.config.psd1"
$Config.Memory.DataDirectory=Join-Path ([IO.Path]::GetTempPath()) ('lfo-kkm-'+[guid]::NewGuid().ToString('N'))
$Config.Memory.StructuredEnabled=$false;$Config.ResearchLogging.Enabled=$false
$BaseUri='http://127.0.0.1:11434'
$LfoUserRegistry=Get-LfoConfigurationRegistry $Config $null $repo
$LfoUserSettings=@{'Knowledge.Enabled'=$true;'Knowledge.Endpoint'='http://127.0.0.1:12345';'Knowledge.Scope'='HOST_ONLY';'Knowledge.Kiwix'=$true;'Knowledge.Semantic'=$true}
$LfoIntegratedRouting=$true;$LfoRouteMode='AUTO';$LfoKkmOffline=$false
Initialize-QwenMemoryConfiguration
$null=New-Item -ItemType Directory -Force -Path $script:LogDir
$RuntimeState=New-DefaultRuntimeState;$Messages=@();$Model='offline';$ThinkEnabled=$false
function Refresh-SystemPrompt {if($script:LfoTurnContext){throw 'stale turn'}}
function Trim-Messages {}
function Get-HardGateContext {return ''}
function Get-LfoRuntimeContextCapacity { @{Verified=$true;ContextTokens=16384} }
function Invoke-QwenLocalApi { [pscustomobject]@{message=@{content='{"route":"LOCAL","answer":"A test answer.","memory_note":"-","memory_ops":[]}'};done_reason='stop'} }
function Invoke-CodexReadOnly { $script:events+='FRONTIER'; 'External fixture.' }
function Invoke-QwenSynthesis { Invoke-QwenLocalApi }
function Invoke-LfoProjectKnowledgePlan($Turn,$Query,$Policy,$MemoryRecords,$MemoryScope){
 $script:events+='KKM'
 $Turn.Adapter.Operations.KKM_SEARCH.Execute={param($req)
   if($script:step -gt 1){throw 'fixture callback failure'}
   [pscustomobject]@{Status='PARTIAL';Omission='KKM_PARTIAL';Hits=@(@{project_id=$req.ProjectId;corpus=$req.Corpus;text='Flight history.';attribution='fixture';source_id='one';locator='one';revision='v1';scope='fixture';polarity='UNSPECIFIED';modality='REPORTED'})}
 }
 $script:step=0
 Invoke-LfoAdaptiveRetrieval $Turn $Query $Policy {
  $script:step++
  $branch=if($script:step -eq 1){'kiwix'}else{'semantic'}
  [pscustomobject]@{message=@{content=('{"capability":"KKM_SEARCH","arguments":{"branch":"'+$branch+'","query":"flight history '+$script:step+'","limit":2}}')};done_reason='stop'}
 } -MaxRounds 2
}
$events=@()
foreach($prompt in 'Find flight history','Search the web for flight history','Look up early flight'){
    Invoke-Qwen $prompt 6>$null
    if($LfoRouteMode -ne 'AUTO' -or $LfoKkmOffline){throw 'Turn changed session policy or health'}
    $e=$LfoTurnContext.ProjectEvidence
    if($events.Count -eq 2){
        if($e){throw 'Stale KKM evidence on FRONTIER'}
    } elseif($e.Status -ne 'PARTIAL' -or $e.Items.Count -ne 1 -or $e.FailureCode -ne 'CALLBACK_ERROR'){
        throw 'Expected admitted evidence followed by a failed operation'
    }
}
if(($events -join ',') -cne 'KKM,FRONTIER,KKM'){throw "Sequence: $events"}
$LfoRouteMode='FRONTIER'
Invoke-Qwen 'Find more history' 6>$null
if($LfoRouteMode -ne 'FRONTIER' -or $events[-1] -ne 'FRONTIER'){throw 'Explicit FRONTIER lost'}
$LfoRouteMode='LOCAL'
Invoke-Qwen 'Find more history' 6>$null
if($LfoRouteMode -ne 'LOCAL' -or $events[-1] -ne 'KKM'){throw 'Explicit LOCAL lost'}
'PASS KKM / FRONTIER / KKM, partial failure and explicit routing'
