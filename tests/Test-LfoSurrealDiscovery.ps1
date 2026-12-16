# Windows PowerShell 5.1 regression of the real installer discovery block.
[CmdletBinding()]
param([string]$BootstrapPath=(Join-Path $PSScriptRoot '..\install\Install-LFO.ps1'))
$ErrorActionPreference='Stop'
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($BootstrapPath,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Bootstrap parse error'}
$fn=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Get-SurrealExeVersion'},$false))
if($fn.Count -ne 1){throw 'Version probe AST not unique'}
. ([scriptblock]::Create($fn[0].Extent.Text))
$text=[IO.File]::ReadAllText($BootstrapPath)
$start=$text.IndexOf('$surrealCandidates=New-Object Collections.Generic.List[string]',[StringComparison]::Ordinal)
$end=$text.IndexOf('if(-not $surrealExe){',$start,[StringComparison]::Ordinal)
if($start -lt 0 -or $end -le $start){throw 'Discovery anchor missing'}
$select=[scriptblock]::Create($text.Substring($start,$end-$start))
$lab=Join-Path ([IO.Path]::GetTempPath()) ('lfo-surreal-discovery-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $lab
$utf8=New-Object Text.UTF8Encoding($false)
$script:denied=Join-Path $lab 'inaccessible.exe'
$script:probes=New-Object Collections.Generic.List[string]
$script:pathCandidate=$null
$script:processQueries=0
function Test-Path {
    [CmdletBinding()]param([string]$LiteralPath,[string]$PathType)
    $script:probes.Add($LiteralPath)
    if($LiteralPath -eq $script:denied){throw [UnauthorizedAccessException]::new('Synthetic access denied')}
    Microsoft.PowerShell.Management\Test-Path -LiteralPath $LiteralPath -PathType $PathType
}
function Resolve-CommandPath([string]$Name){return $script:pathCandidate}
function Get-Process { $script:processQueries++;throw 'Cross-account process enumeration is not allowed in binary discovery' }
function Assert-True([bool]$Condition,[string]$Message){if(!$Condition){throw $Message}}
$saved=$env:LFO_SURREAL_EXE
try{
    $bound=Join-Path $lab 'bound.cmd';$alternate=Join-Path $lab 'alternate.cmd';$wrong=Join-Path $lab 'wrong.cmd';$badExit=Join-Path $lab 'failed.cmd'
    foreach($p in $bound,$alternate){[IO.File]::WriteAllText($p,"@echo off`r`necho surreal 3.3.0`r`nexit /b 0`r`n",$utf8)}
    [IO.File]::WriteAllText($wrong,"@echo off`r`necho surreal 3.2.0`r`nexit /b 0`r`n",$utf8)
    [IO.File]::WriteAllText($badExit,"@echo off`r`necho surreal 3.3.0`r`nexit /b 7`r`n",$utf8)
    $RuntimeRoot=Join-Path $lab 'runtime';$SurrealVersion='3.3.0'
    Assert-True ($null -eq (Get-SurrealExeVersion $script:denied)) 'Access denied must be a nonfatal candidate rejection'
    Assert-True ($null -eq (Get-SurrealExeVersion (Join-Path $lab 'missing.exe'))) 'Missing path must be rejected'
    Assert-True ($null -eq (Get-SurrealExeVersion $wrong)) 'Wrong version must be rejected'
    Assert-True ($null -eq (Get-SurrealExeVersion $badExit)) 'Nonzero exit must be rejected'
    Assert-True ((Get-SurrealExeVersion $bound) -eq [version]'3.3.0') 'Valid version not detected'
    Assert-True ($ErrorActionPreference -ceq 'Stop') 'ErrorActionPreference changed'
    $script:probes.Clear();$oldState=@{SurrealDB=@{Executable=$bound}};$env:LFO_SURREAL_EXE=$script:denied;$script:pathCandidate=$alternate
    . $select
    Assert-True ($surrealExe -ceq $bound -and $script:probes.Count -eq 1 -and $script:probes[0] -ceq $bound) 'Persisted binary not preferred'
    $script:probes.Clear();$oldState=@{SurrealDB=@{Executable=$script:denied}};$env:LFO_SURREAL_EXE=$alternate
    . $select
    Assert-True ($surrealExe -ceq $alternate -and $script:probes[0] -ceq $script:denied) 'Denied persisted path must fall through to valid explicit path'
    $script:probes.Clear();$oldState=$null;$env:LFO_SURREAL_EXE=$script:denied;$script:pathCandidate=$alternate
    . $select
    Assert-True ($surrealExe -ceq $alternate) 'Denied explicit path must fall through to normal discovery'
    $oldState=$null;$env:LFO_SURREAL_EXE=$null;$script:pathCandidate=$null
    . $select
    Assert-True ($null -eq $surrealExe) 'No candidate should defer to existing provisioning path'
    Assert-True ($script:processQueries -eq 0) 'Discovery enumerated foreign processes'
    'PASS: SurrealDB discovery (real version probe and selection block; synthetic access denial, missing/wrong/failed candidate, persisted preference, fallback, no process enumeration)'
}finally{
    $env:LFO_SURREAL_EXE=$saved
    Microsoft.PowerShell.Management\Remove-Item -LiteralPath $lab -Recurse -Force -ErrorAction SilentlyContinue
}
