param([string]$InstallRoot,[string]$ProjectConfig,[string]$KnowledgeCorpus,[string]$KnowledgeConfig,[string]$Question,[ValidateSet('On','Off')][string]$L4='Off')
if ([string]::IsNullOrWhiteSpace($InstallRoot)) { $InstallRoot = Split-Path -Parent $PSScriptRoot }
$knowledgeArgs=@{}
if ($KnowledgeCorpus) { $knowledgeArgs.KnowledgeCorpus=$KnowledgeCorpus }
if ($KnowledgeConfig) { $knowledgeArgs.KnowledgeConfig=$KnowledgeConfig }
if ($PSBoundParameters.ContainsKey('Question')) { $knowledgeArgs.Question=$Question }
& (Join-Path $PSScriptRoot 'Start-LFO.ps1') -Profile GPU -InstallRoot $InstallRoot -ProjectConfig $ProjectConfig -L4 $L4 @knowledgeArgs
exit $LASTEXITCODE
