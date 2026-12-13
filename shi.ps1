# Shishuo shortcut over the common launcher; original private CLI is unchanged.
[CmdletBinding()]
param([ValidateSet('ask')][string]$Mode='ask',[string]$Question,[string]$InstallRoot,
    [string]$KnowledgeConfig,[string]$ProjectConfig,[ValidateSet('Auto','CPU','GPU','UMA')][string]$Device,
    [string]$Model,[ValidateSet('On','Off')][string]$L4)
$forward=@{}
foreach ($key in $PSBoundParameters.Keys) { if ($key -cne 'Mode') { $forward[$key]=$PSBoundParameters[$key] } }
& (Join-Path $PSScriptRoot 'LFO.ps1') -KnowledgeCorpus shishuo @forward
exit $LASTEXITCODE
