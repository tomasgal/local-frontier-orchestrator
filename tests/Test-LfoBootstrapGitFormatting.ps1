# Offline PS5.1: load only the actual helper AST, not the installer.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'install/Install-LFO.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Installer parser error'}
foreach($name in 'Info','Invoke-LfoSourceGit'){
    $node=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$true))
    if($node.Count -ne 1){throw "Missing helper $name"}
    . ([scriptblock]::Create($node[0].Extent.Text))
}
$cmd=Join-Path $env:SystemRoot 'System32/cmd.exe'
foreach($code in 0,7){
    $argsNative=@('/d','/c',('echo LFO-stdout&echo LFO-stderr>&2&exit /b '+$code))
    $records=@(Invoke-LfoSourceGit $cmd $argsNative 6>&1)
    $ret=@($records | Where-Object {$_ -is [int]})
    if($ret.Count -ne 1 -or $ret[0] -ne $code){throw 'Native exit code lost'}
    $output=@($records | Where-Object {$_ -is [System.Management.Automation.InformationRecord]} | ForEach-Object {$_.ToString()})
    foreach($line in '    LFO-stdout','    LFO-stderr'){
        if($output -cnotcontains $line){throw "Missing indented output: $line; observed: $($output -join '|')"}
    }
}
if($ErrorActionPreference -cne 'Stop'){throw 'Caller error preference changed'}
'PASS: indented native stdout/stderr and preserved exit 0/7; caller preference unchanged'
