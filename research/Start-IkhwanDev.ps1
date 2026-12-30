# Native knowledge-host startup in the DEV QwenChat runtime; no installed-tree edits.
param([string]$Model='lfo-qwen3.5-35b-uma16k:latest',[string]$Question)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$root=Join-Path $env:LOCALAPPDATA 'LFO-G22-Lab'
$credential=Join-Path $root 'ikhwan-reader.clixml'
if (!(Test-Path -LiteralPath $credential -PathType Leaf)) { throw 'Run Provision-Ikhwan.ps1 first.' }
$python=(& py -3 -c 'import sys; print(sys.executable)' | Select-Object -Last 1)
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $python -PathType Leaf)) { throw 'Python unavailable' }
$projectConfig=Join-Path $root 'project-native.psd1'
$knowledgeConfig=Join-Path $root 'providers-native.psd1'
$quote={param([string]$v) "'"+$v.Replace("'","''")+"'"}
$projectText="@{ProjectId='ikhwan';ContextPolicy='SCOPED'}"
$knowledgeText="@{SchemaVersion=1;Providers=@(@{Adapter='ikhwan';Project='ikhwan';Corpus='ikhwan';Settings=@{Endpoint='http://127.0.0.1:18080';CredentialPath="+(& $quote $credential)+";Fingerprint='8097de7f84e77914e1b01d568f4ae0b917691674274b99c994f26f86ea2c49fc';Python="+(& $quote $python)+"}})}"
foreach ($pair in @(@{Path=$projectConfig;Text=$projectText},@{Path=$knowledgeConfig;Text=$knowledgeText})) {
    if (Test-Path -LiteralPath $pair.Path) { if ([IO.File]::ReadAllText($pair.Path) -cne $pair.Text) { throw ('Existing local configuration differs: '+$pair.Path) } }
    else { [IO.File]::WriteAllText($pair.Path,$pair.Text,[Text.UTF8Encoding]::new($true)) }
}
$config=Join-Path $repo 'config/QwenChat.config.psd1'
$base=Import-PowerShellDataFile -LiteralPath $config
$uri=[uri]$base.BaseUri
if (!$uri.IsAbsoluteUri -or $uri.Scheme -cne 'http' -or $uri.Host -cne '127.0.0.1' -or $uri.UserInfo) { throw 'DEV Ollama config must be loopback.' }
# Use native project storage scoping. Do not impersonate an installed runtime or an experimental arm.
$overrides=@{LFO_INSTALL_ROOT=$null;LFO_RUNTIME_BATCH=$null;LFO_RUNTIME_DEVICE='UMA';LFO_L4_ENABLED='0';LFO_G2_RUNTIME_OBSERVE=$null;LFO_G2_MODELS_CONFIG=$null;LFO_G2_DEV_ROOT=$null;LFO_EPISTEMIC_PROFILE=$null;LFO_G2_COMPUTE_SHADOW=$null;LFO_G2_INTERVENTION=$null;LFO_KNOWLEDGE_QUESTION=$null}
$old=@{};foreach ($name in $overrides.Keys) {$old[$name]=[Environment]::GetEnvironmentVariable($name,'Process');[Environment]::SetEnvironmentVariable($name,$overrides[$name],'Process')}
try {
    $chatArgs=@{Model=$Model;ConfigPath=$config;ContextLengthHint=16384;ProjectConfig=$projectConfig;KnowledgeConfig=$knowledgeConfig;KnowledgeCorpus='ikhwan'}
    if ($PSBoundParameters.ContainsKey('Question')) {
        if ([string]::IsNullOrWhiteSpace($Question) -or $Question.Length -gt 8192) { throw 'Question must be 1..8192 characters.' }
        $env:LFO_KNOWLEDGE_QUESTION=$Question;$chatArgs.KnowledgeQuestionFromEnvironment=$true
    }
    & (Join-Path $repo 'src/QwenChat.ps1') @chatArgs
} finally {foreach ($name in $old.Keys) {[Environment]::SetEnvironmentVariable($name,$old[$name],'Process')}}
