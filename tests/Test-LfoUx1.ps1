# PS5.1 offline display identity tests. No model or network calls.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$tokens=$null; $errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'src/QwenChat.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw ($errors|Out-String)}
foreach($name in 'Get-LfoLocalModelLabel','Get-CleanQwenContent'){
    $fn=@($ast.EndBlock.Statements|Where-Object {$_ -is [Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -ceq $name})
    if($fn.Count -ne 1){throw "Missing function: $name"}
    . ([scriptblock]::Create($fn[0].Extent.Text))
}
$script:checks=0
function Assert-Ux([bool]$Ok,[string]$Label){if(!$Ok){throw $Label};$script:checks++}
$cases=@(
    @{Id='qwen3.5-4b-core-cpu5k:latest';Label='Qwen'},
    @{Id='qwen4:35b';Label='Qwen'},
    @{Id='gemma4:e4b';Label='Gemma'},
    @{Id='MISTRAL-small:latest';Label='Mistral'},
    @{Id='llama3.3:70b';Label='Llama'},
    @{Id='deepseek-r1:8b';Label='DeepSeek'},
    @{Id='hf.co/owner/Qwen3-4B-GGUF:Q4_K_M';Label='Qwen'},
    @{Id='custom/experimental:latest';Label='custom/experimental:latest'},
    @{Id='qwenlike:latest';Label='qwenlike:latest'},
    @{Id='m06-q4-q4:latest';Label='m06-q4-q4:latest'},
    @{Id='';Label='Local model'}
)
foreach($c in $cases){Assert-Ux ((Get-LfoLocalModelLabel $c.Id) -ceq $c.Label) ('Label: '+$c.Id)}
# Exercise actual reasoning display branches with successive active model identities.
$script:ThinkEnabled=$false
$script:Model='gemma4:e4b'
$rows=@(Get-CleanQwenContent @{message=@{content='<think>hidden</think> visible'}} 6>&1)
Assert-Ux ($rows.Count -eq 2 -and [string]$rows[0].MessageData.Message -match '\[Gemma reasoning leaked' -and [string]$rows[1] -ceq 'visible') 'Gemma reasoning display and unchanged answer'
$script:Model='llama3.3:latest'
$rows=@(Get-CleanQwenContent @{message=@{content='hidden</think> visible'}} 6>&1)
Assert-Ux ($rows.Count -eq 2 -and [string]$rows[0].MessageData.Message -match '\[Llama reasoning leaked' -and [string]$rows[1] -ceq 'visible') 'Llama reasoning display and unchanged answer'
# Verify all six user-facing sites resolve the active runtime model, not menu settings.
$source=$ast.Extent.Text
$sites=@('local inference; awaiting Ollama response','reasoning leaked into content; the wrapper hid it.]','reasoning leaked into content; the wrapper hid it after </think>.]','[FRONTIER {0} -> {1}; {2} characters]','answer invalid; using deterministic declarative acknowledgement.','answer invalid; trying one LOCAL answer-only recovery.')
foreach($site in $sites){
    $matching=@($source -split '\r?\n'|Where-Object {$_.Contains($site) -and $_.Contains('Write-Host')})
    Assert-Ux ($matching.Count -eq 1 -and $matching[0].Contains('Get-LfoLocalModelLabel $Model')) ('Active model display: '+$site)
}
Write-Host "PASS $script:checks UX1 local model identity checks (offline)"
