# PS5.1; offline, no model inference, no installed configuration mutation.
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) { throw 'Use Windows PowerShell 5.1' }
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoConfiguration.ps1')
. (Join-Path $root 'src/LfoContextBudget.ps1')
. (Join-Path $root 'src/LfoConfigurationTui.ps1')
$script:checks=0
function Check([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message }; $script:checks++ }
function Reject([scriptblock]$Action,[string]$Message) { $failed=$false; try { $null=& $Action } catch { $failed=$true }; Check $failed $Message }
$cfg=Import-PowerShellDataFile -LiteralPath (Join-Path $root 'config/QwenChat.config.psd1')
$state=[pscustomobject]@{LFO=[pscustomobject]@{DefaultPriority='High'};Ollama=[pscustomobject]@{UMAModel='fixture:latest'};SurrealDB=[pscustomobject]@{}}
$reg=Get-LfoConfigurationRegistry $cfg $state $root
foreach ($id in 'Context.Length','Generation.MaxTokens') {
    $entry=$reg[$id]
    Check ($entry.Default -ceq 'AUTO' -and $entry.Kind -ceq 'auto-int' -and $entry.Apply -ceq 'Restart') ('Default '+$id)
    Check ((ConvertTo-LfoConfigurationValue $entry $entry.Minimum) -eq $entry.Minimum) 'Minimum'
    Check ((ConvertTo-LfoConfigurationValue $entry ([string]$entry.Maximum)) -eq $entry.Maximum) 'Maximum'
    Check ((ConvertTo-LfoConfigurationValue $entry '1234') -eq 1234) 'Custom value'
    Check ((Get-LfoConfigurationHint $entry $true 1).Action -match 'presets; Enter') 'TUI help'
    foreach ($bad in @($null,$true,1.5,'1.5','-1','1e3','auto',($entry.Minimum-1),($entry.Maximum+1))) {
        Reject { ConvertTo-LfoConfigurationValue $entry $bad } ('Invalid '+$id+' '+$bad)
    }
}
Reject { Assert-LfoConfiguration $reg @{'Context.Length'=1024;'Generation.MaxTokens'=1024} } 'No input room'
Reject { Assert-LfoConfiguration $reg @{'Context.Length'=1024;'Generation.MaxTokens'=2048} } 'Output exceeds window'
$path=Join-Path ([IO.Path]::GetTempPath()) ('lfo-ctx1-'+[guid]::NewGuid().ToString('N')+'\user-settings.json')
try {
    Save-LfoConfiguration $reg @{'Context.Length'=8193;'Generation.MaxTokens'=1234} $path
    $saved=Read-LfoConfiguration $reg $path
    Check ($saved['Context.Length'] -eq 8193 -and $saved['Generation.MaxTokens'] -eq 1234) 'Persistent settings'
    Save-LfoConfiguration $reg @{'Context.Length'='AUTO';'Generation.MaxTokens'='AUTO'} $path
    $saved=Read-LfoConfiguration $reg $path
    Check ($saved['Context.Length'] -ceq 'AUTO' -and $saved['Generation.MaxTokens'] -ceq 'AUTO') 'Persistent AUTO'
} finally { if (Test-Path -LiteralPath (Split-Path -Parent $path)) { Remove-Item -LiteralPath (Split-Path -Parent $path) -Recurse -Force } }
$info='{"general.architecture":"qwen","qwen.context_length":131072}'|ConvertFrom-Json
Check ((Get-LfoCtx1SupportedContext $info) -eq 131072) 'Architecture metadata'
Check ((Get-LfoCtx1SupportedContext ('{"general.architecture":"qwen","other.context_length":131072}'|ConvertFrom-Json)) -eq 0) 'Do not borrow other model limit'
Reject { New-LfoCtx1Capacity 16384 8192 0 } 'Model context ceiling'
Reject { New-LfoCtx1Capacity 8192 0 0 } 'Unknown metadata cannot authorize explicit request'
$capacity=New-LfoCtx1Capacity 16384 131072 8192
Check ($capacity.Tokens -eq 16384 -and !$capacity.Verified -and $capacity.Observed -eq 8192 -and $capacity.Source -ceq 'REQUESTED_MODEL_LIMIT') 'Requested is not effective'
Check ((New-LfoCtx1Capacity 16384 131072 16384).Verified) 'Matching loaded context'
$sel=[pscustomobject]@{Context=16384;Output=1024;Supported=131072}
function New-TestRequest { '{"options":{"num_predict":4096},"messages":[{"role":"user","content":"test"}],"format":"json"}'|ConvertFrom-Json }
$req=New-TestRequest
$budget=Set-LfoCtx1Request $req $sel $capacity 'local_generation'
Check ($req.options.num_ctx -eq 16384 -and $req.options.num_predict -eq 1024 -and $budget.Fits) 'Main request settings'
$req=New-TestRequest
$req.options.num_predict=512
$budget=Set-LfoCtx1Request $req $sel $capacity 'local_generation'
Check ($req.options.num_predict -eq 512) 'Do not enlarge allocated output'
$req=New-TestRequest
$null=Set-LfoCtx1Request $req $sel $capacity 'knowledge_planning'
Check ($req.options.num_predict -eq 4096 -and $req.options.num_ctx -eq 16384) 'Planning budget independent of answer cap'
$req=New-TestRequest
$null=Set-LfoCtx1Request $req $sel $capacity 'g2_m04_post'
Check (!$req.options.PSObject.Properties['num_ctx'] -and $req.options.num_predict -eq 4096) 'Auxiliary profile unchanged'
$req=New-TestRequest
$null=Set-LfoCtx1Request $req $null $capacity 'local_generation'
Check (!$req.options.PSObject.Properties['num_ctx'] -and $req.options.num_predict -eq 4096) 'AUTO no mutation'
Reject { Set-LfoCtx1Request (New-TestRequest) $sel (New-LfoContextCapacity 8192 8192) 'local_generation' } 'Admission mismatch'
$req=New-TestRequest; $req.messages[0].content='x'*40000
Reject { Set-LfoCtx1Request $req $sel $capacity 'local_generation' } 'Oversized input'
$req=New-TestRequest; $req.options.num_predict=-1
Reject { Set-LfoCtx1Request $req $sel $capacity 'local_generation' } 'Unbounded output rejected'
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'src/QwenChat.ps1'),[ref]$tokens,[ref]$errors)
Check (!$errors.Count) 'QwenChat syntax'
$fn=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Get-LfoGenerationBudget'},$true))
Check ($fn.Count -eq 1) 'Budget function'
. ([scriptblock]::Create($fn[0].Extent.Text))
$gen=@{NumPredictNormal=1024;NumPredictThink=2048;UmaNumPredictNormal=4096;UmaNumPredictThink=8192}
Check ((Get-LfoGenerationBudget $gen $false 'GPU' 8192 @() $null) -eq 1024) 'Legacy GPU budget'
$gen.Ctx1MaxTokens=1234
Check ((Get-LfoGenerationBudget $gen $true 'UMA' 8192 @() $null) -eq 1234) 'Explicit main budget'
Check ((Get-LfoContextOutputReserve $gen $true 'UMA' $capacity) -eq 1234) 'Explicit evidence allocation target'
Write-Host "PASS $script:checks CTX1 configuration and budget checks (offline)"
