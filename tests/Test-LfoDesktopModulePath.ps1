# Exercise the exact launcher path builder and a fresh Windows PowerShell child.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'LFO.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Launcher parser error'}
$nodes=@($ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Get-LfoDesktopModulePath'},$true))
if($nodes.Count -ne 1){throw 'Missing module path helper'}
. ([scriptblock]::Create($nodes[0].Extent.Text))
$desktop=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0'
$modules=Join-Path $desktop 'Modules'
$foreign=Join-Path $env:ProgramFiles 'PowerShell\7\Modules'
$envPath=Get-LfoDesktopModulePath ($foreign+';'+$modules+';'+$modules)
if($envPath -cne ($modules+';'+$foreign) -or (Get-LfoDesktopModulePath '') -cne $modules){throw 'Module path precedence or duplicate handling regression'}
if(!$ast.Extent.Text.Contains('$psi.EnvironmentVariables[''PSModulePath''] = Get-LfoDesktopModulePath $env:PSModulePath')){throw 'Child environment not bound'}
$cfg=(Join-Path $root 'config/QwenChat.config.psd1').Replace("'","''")
$command='$ErrorActionPreference="Stop"; $cfg=Import-PowerShellDataFile -LiteralPath '''+$cfg+'''; if($cfg.RuntimeVersion -cne "v9.7.3"){exit 2}; exit 0'
$encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
$psi=New-Object Diagnostics.ProcessStartInfo
$psi.FileName=Join-Path $desktop 'powershell.exe'
$psi.Arguments='-NoLogo -NoProfile -NonInteractive -EncodedCommand '+$encoded
$psi.UseShellExecute=$false
$psi.EnvironmentVariables['PSModulePath']=$envPath
$p=[Diagnostics.Process]::Start($psi)
try{if(!$p.WaitForExit(20000)){$p.Kill();throw 'Windows PowerShell child timed out'};if($p.ExitCode -ne 0){throw "Child data-file import failed: $($p.ExitCode)"}}finally{$p.Dispose()}
'PASS: Desktop module precedence and actual PS5.1 child data-file import with foreign inherited module path'
