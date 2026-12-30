# Windows PowerShell 5.1. No installation or network.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'src/LfoModelControl.ps1')
foreach ($file in 'install/Install-LFO.ps1','install/Test-LFO974.ps1','src/QwenChat.ps1','src/LfoEvidenceProvenance.ps1') {
    $errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseFile("$root/$file",[ref]$null,[ref]$errors)
    if ($errors) { throw $errors[0] }
    foreach ($fn in $ast.EndBlock.Statements) {
        if ($fn -is [Management.Automation.Language.FunctionDefinitionAst] -and $fn.Name -in
            'Assert-LfoSmokeAttribution','Set-LfoInstallConfigText','Get-LfoTurnSeconds','Test-LfoSelfContainedTurn','Get-LfoTurnEvidenceStatus') {
            . ([scriptblock]::Create($fn.Extent.Text))
        }
    }
}
if ((Get-LfoTurnSeconds 'Where is Paris?' $false) -ne 90 -or (Get-LfoTurnSeconds 'Compare two books' $false) -ne 180 -or
    (Get-LfoTurnSeconds 'Question' $true) -ne 180) { throw 'Turn budgets' }
$script:LfoStandardSeconds=112
if ((Get-LfoTurnSeconds 'Where is Paris?' $false) -ne 112 -or (Get-LfoTurnSeconds 'Compare two books' $false) -ne 180) { throw 'Configured turn budget' }
if (!(Test-LfoSelfContainedTurn 'Ahoj!') -or !(Test-LfoSelfContainedTurn '3+7') -or (Test-LfoSelfContainedTurn 'Concorde?')) { throw 'Planner bypass' }
foreach ($status in 'INVALID_PLAN','NO_MATCHES') {
    $ctx=@{ProjectEvidence=@{Status=$status;Items=@()}}
    $expected=if ($status -eq 'INVALID_PLAN') {'FAILED'} else {'PARTIAL'}
    if ((Get-LfoTurnEvidenceStatus $ctx LOCAL @() NONE OK).Status -ne $expected) { throw $status }
}
$template='@{Model="a";Memory=@{ DataDirectory="";L0StageSourcesEnabled=$false };BaseUri="";L4=@{Enabled=$false;Endpoint="";CredentialPath=""}}'
$path='A$&B$1''s['+[char]0x17D+']'
$bindings=@{Model='b';BaseUri='uri';'Memory.DataDirectory'=$path;'Memory.L0StageSourcesEnabled'=$true;'L4.Endpoint'='local';'L4.CredentialPath'=$path}
$old='@{RuntimeVersion="previous";Other=@{RuntimeVersion="keep"}} # RuntimeVersion="keep"'
$updated=Set-LfoInstallConfigText $old @{RuntimeVersion='next'}
if ($updated -cne $old.Replace('"previous"',"'next'")) { throw 'Upgrade changed unrelated settings' }
$accepted=$false
try { Set-LfoInstallConfigText $old @{Missing='value'} | Out-Null; $accepted=$true } catch {}
if ($accepted) { throw 'Missing template binding accepted' }
$tmp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.psd1')
try {
    foreach ($text in $template,([IO.File]::ReadAllText("$root/config/QwenChat.config.psd1"))) {
        [IO.File]::WriteAllText($tmp,(Set-LfoInstallConfigText $text $bindings),[Text.UTF8Encoding]::new($true))
        $c=Import-PowerShellDataFile -LiteralPath $tmp
        if ($c.Model -cne 'b' -or $c.Memory.DataDirectory -cne $path -or !$c.Memory.L0StageSourcesEnabled -or
            $c.L4.Enabled -or $c.L4.CredentialPath -cne $path -or $c.L4.Endpoint -cne 'local') { throw 'PSD1 binding' }
    }
} finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp } }
$sample=@'
**SOURCE_EVIDENCE | kkm/kkm | 172**
KKM calibre #1 metadata only | source calibre
~~~
Book / Author
~~~
**Model synthesis (interpretation; not source evidence)**
Book by Author (172). Metadata-only.
'@ -replace '~',[char]96
Assert-LfoSmokeAttribution $sample
foreach ($bad in $sample.Replace('(172)','(1172)'),$sample.Replace('by Author','by Other'),$sample.Replace('Metadata-only','Full text'),$sample.Replace('**Model','**Unknown')) {
    $accepted=$false
    try { Assert-LfoSmokeAttribution $bad; $accepted=$true } catch {}
    if ($accepted) { throw 'Incorrect smoke attribution passed' }
}
'PASS Stage B budgets, planner bypass, status, PSD1 and smoke attribution'
