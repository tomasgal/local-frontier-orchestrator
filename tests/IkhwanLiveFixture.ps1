$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
 . (Join-Path $repo 'src/LfoKnowledgeHost.ps1')
$python=(& py -3 -c 'import sys; print(sys.executable)' | Select-Object -Last 1)
if ($LASTEXITCODE -ne 0) { throw 'Python unavailable' }
$cfg=Join-Path ([IO.Path]::GetTempPath()) ('lfo-ikhwan-'+[guid]::NewGuid().ToString('N')+'.psd1')
$quote={param([string]$v) "'"+$v.Replace("'","''")+"'"}
$text="@{SchemaVersion=1;Providers=@(@{Adapter='ikhwan';Project='ikhwan';Corpus='ikhwan';Settings=@{Endpoint='http://127.0.0.1:18080';CredentialPath="+(& $quote $CredentialPath)+";Fingerprint='8097de7f84e77914e1b01d568f4ae0b917691674274b99c994f26f86ea2c49fc';Python="+(& $quote $python)+"}})}"
[IO.File]::WriteAllText($cfg,$text,[Text.UTF8Encoding]::new($true))
$project=[pscustomobject]@{Id='ikhwan';Policy='SCOPED';Provider=$null;Corpus=$null}
try {
    $hostConfig=Get-LfoKnowledgeHost $project $cfg
    $foreign=[pscustomobject]@{Id='foreign';Policy='SCOPED';Provider=$null;Corpus=$null}
    if ((Get-LfoKnowledgeHost $foreign $cfg).Registry.Count -ne 0) { throw 'Foreign project leaked' }
    Set-LfoInitialKnowledgeSelection $hostConfig $project 'ikhwan'
} finally { Remove-Item -LiteralPath $cfg -Force -ErrorAction SilentlyContinue }
$registry=$hostConfig.Registry
if ((Invoke-LfoKgCommand $registry $project '/kg status').Status -cne 'ACTIVE' -or $hostConfig.Services.ikhwan.Kind -cne 'INSTALLED_SURREAL') { throw 'Native host activation failed' }
function Get-Hits([string]$Operation,[hashtable]$Arguments,[string]$Role) {
    $r=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'ikhwan' 'ikhwan' 'ikhwan') @{provider='ikhwan';corpus='ikhwan';capability=$Operation;arguments=$Arguments}
    Write-Host ('{0}: status={1} hits={2} failure={3}' -f $Operation,$r.Status,$r.Items.Count,$r.FailureCode)
    if ($r.Status -cnotin @('OK','PARTIAL') -or !$r.Items.Count -or @($r.Items|Where-Object {$_.role -cne $Role -or $_.provenance.corpus -cne 'ikhwan'}).Count) { throw 'Retrieval failed' }
    return $r.Items
}
