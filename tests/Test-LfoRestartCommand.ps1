# Offline syntax and command-dispatch regression. No model or service calls.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$asts=@{}
foreach($name in 'LFO.ps1','src/QwenChat.ps1','install/Install-LFO972.ps1'){
    $tokens=$null;$errors=$null
    $asts[$name]=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root $name),[ref]$tokens,[ref]$errors)
    if($errors.Count){throw ("Parser failed: "+$name+" "+($errors -join '; '))}
}
foreach($name in 'Get-LfoSlashCommands','Get-LfoSlashCommandState'){
    $nodes=@($asts['src/QwenChat.ps1'].FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true))
    if($nodes.Count -ne 1){throw ('Missing command parser function: '+$name)}
    . ([scriptblock]::Create($nodes[0].Extent.Text))
}
if((Get-LfoSlashCommandState '/restart') -cne 'VALID' -or (Get-LfoSlashCommandState '/RESTART') -cne 'VALID' -or (Get-LfoSlashCommandState '/restart now') -cne 'USAGE' -or (Get-LfoSlashCommandState '/exit') -cne 'VALID'){throw 'Restart command admission mismatch'}
$commands=Get-LfoSlashCommands
if($commands['/restart'].Usage -cne '/restart'){throw 'Restart help missing'}
$chat=[IO.File]::ReadAllText((Join-Path $root 'src/QwenChat.ps1'))
if(!$chat.Contains('Read-Host "LFO>"') -or $chat.Contains('Read-Host "Qwen>"')){throw 'Console prompt mismatch'}
Write-Host 'PASS restart syntax, slash admission and help (live lifecycle not exercised)'
