# Registry and launcher contract without live service, inference or production changes.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'src/LfoKnowledgeHost.ps1')
$root=Join-Path ([IO.Path]::GetTempPath()) ('lfo-kg-startup-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($root)
function Assert-Startup([bool]$Condition,[string]$Label) { if (!$Condition) { throw $Label } }
try {
    $project=Read-LfoProjectContext (Join-Path $repo 'config/knowledge-workspace.psd1')
    Assert-Startup ($project.Id -ceq 'knowledge' -and $project.Policy -ceq 'SCOPED' -and !$project.Provider) 'Workspace contract'
    $empty=Get-LfoKnowledgeHost $project ''
    Assert-Startup ($empty.Registry.Count -eq 0 -and $empty.Services.Count -eq 0) 'Implicit registration'
    $credPath=Join-Path $root 'reader.xml'
    $cred=New-Object System.Management.Automation.PSCredential('lfo_shishuo_ro',(ConvertTo-SecureString 'fixture-not-a-real-password' -AsPlainText -Force))
    $cred | Export-Clixml -LiteralPath $credPath
    # No provider callback or network is invoked; any existing exe is enough for registration.
    $python=(Get-Process -Id $PID).Path
    $cfg=Join-Path $root 'providers.psd1'
    $escape={param($s) "'"+$s.Replace("'","''")+"'"}
    $content="@{SchemaVersion=1;Providers=@(@{Adapter='shishuo';Project='knowledge';Corpus='shishuo';Settings=@{Endpoint='http://127.0.0.1:1';CredentialPath="+(& $escape $credPath)+";Fingerprint='"+('a'*64)+"';Python="+(& $escape $python)+"}})}"
    [IO.File]::WriteAllText($cfg,$content,[Text.UTF8Encoding]::new($false))
    $hostConfig=Get-LfoKnowledgeHost $project $cfg
    Set-LfoInitialKnowledgeSelection $hostConfig $project 'shishuo'
    Assert-Startup ($project.Provider -ceq 'shishuo' -and $project.Corpus -ceq 'shishuo' -and $hostConfig.Services.shishuo.Kind -ceq 'INSTALLED_SURREAL') 'Startup binding'
    Assert-Startup ((New-LfoKnowledgeTurn $hostConfig.Registry 'knowledge' 'shishuo' 'shishuo').Adapter.Capabilities -ccontains 'GET_EVIDENCE') 'Real provider not registered'
    $foreign=[pscustomobject]@{Id='foreign';Policy='SCOPED';Provider=$null;Corpus=$null}
    Assert-Startup ((Get-LfoKnowledgeHost $foreign $cfg).Registry.Count -eq 0) 'Foreign project leaked'
    $rejected=$false
    try { Set-LfoInitialKnowledgeSelection $hostConfig $project 'unregistered' } catch { $rejected=$true }
    Assert-Startup ($rejected -and $project.Corpus -ceq 'shishuo') 'Unknown selection accepted'
    foreach ($file in @('LFO.ps1','src/QwenChat.ps1','launch/Start-LFO.ps1','launch/Start-LFO-CPU.ps1','launch/Start-LFO-GPU.ps1','launch/Start-LFO-UMA.ps1','shi.ps1','src/LfoKnowledgeHost.ps1')) {
        $tokens=$null;$errors=$null
        $ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo $file),[ref]$tokens,[ref]$errors)
        Assert-Startup ($errors.Count -eq 0) ('Parse error: '+$file)
        if ($file -notin @('shi.ps1','src/LfoKnowledgeHost.ps1')) {
            Assert-Startup (@($ast.ParamBlock.Parameters | Where-Object {$_.Name.VariablePath.UserPath -ceq 'KnowledgeCorpus'}).Count -eq 1) ('Missing parameter: '+$file)
        }
    }
    Write-Host 'PASS: actual provider registration, startup selection, workspace isolation and launcher parse'
} finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
