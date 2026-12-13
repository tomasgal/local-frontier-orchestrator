# Offline acceptance. No installer provisioning or model calls.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1){throw 'Use Windows PowerShell 5.1'}
$work=Join-Path ([IO.Path]::GetTempPath()) ('lfo972-'+[guid]::NewGuid().ToString('N'))
$backup=Join-Path $work 'backup'
$target=Join-Path $work 'target'
$draft=Join-Path $work 'draft.json'
try{
    $null=New-Item -ItemType Directory -Path $backup,(Join-Path $target 'config') -Force
    function Get-LfoG2ModelInventory {param($BaseUri) @{Known=$true;Models=@();Details=@()}}
    $prepare=Join-Path $root 'install/Prepare-LFO972Settings.ps1'
    $old=Join-Path $backup 'user-settings.json'
    $fresh=Join-Path $target 'config/user-settings.json'
    '{"LFO":{"RuntimeContract":"v9.7.1","DefaultProfile":"GPU"}}' | Set-Content (Join-Path $backup 'install-state.json') -Encoding UTF8
    '{"LFO":{"RuntimeContract":"v9.7.2","DefaultProfile":"GPU","DefaultPriority":"High"},"Ollama":{},"SurrealDB":{}}' | Set-Content (Join-Path $target 'config/install-state.json') -Encoding UTF8
    '{"schemaVersion":1,"settings":{"Runtime.Device":"GPU","Epistemic.Mode":"OBSERVE"}}' | Set-Content $fresh -Encoding UTF8
    '{"schemaVersion":1,"settings":{"Session.Route":"LOCAL","Models.G2.Secondary1":"NONE","Models.G2.Secondary2":"nemotron3.5-bolt-dflash:e4b","Models.G2.Secondary3":"NONE"}}' | Set-Content $old -Encoding UTF8
    $before=@((Get-FileHash $old,$fresh).Hash) -join ''
    & $prepare $backup $target $draft
    $s=(Get-Content -Raw $draft | ConvertFrom-Json).settings
    if($s.'Models.ControlTokenIsolation' -cne 'ON' -or $s.'Session.Route' -cne 'LOCAL' -or $s.'Runtime.Device' -cne 'GPU' -or $s.'Epistemic.Mode' -cne 'OBSERVE'){throw 'Migration mismatch'}
    . (Join-Path $root 'src/LfoConfiguration.ps1')
    $cfg=Import-PowerShellDataFile (Join-Path $root 'config/QwenChat.config.psd1')
    foreach($version in 'v9.7.1','v9.7.2'){
        $state=@{LFO=@{RuntimeContract=$version;DefaultProfile='GPU'};Ollama=@{};SurrealDB=@{}}
        $r=Get-LfoConfigurationRegistry $cfg $state $root
        $primary=$r['Models.G2.Primary']
        if($primary.Default -cne 'd3:nano' -or $primary.Editable -or $primary.DisplayLabel -notmatch 'inactive'){throw 'Primary NPU binding'}
        $settings=Read-LfoConfiguration $r $(if($version -eq 'v9.7.1'){$old}else{$draft})
        Assert-LfoConfiguration $r $settings
        if($settings['Models.G2.Secondary1'] -cne 'NONE' -or $settings['Models.G2.Secondary2'] -cne 'nemotron3.5-bolt-dflash:e4b' -or $settings['Models.G2.Secondary3'] -cne 'NONE'){throw 'NPU slot migration'}
        $roles=Read-LfoG2ModelConfig $root -Settings $settings
        if($roles.Secondaries.Count -ne 1 -or $roles.Secondaries[0].ModelId -cne $settings['Models.G2.Secondary2']){throw 'Secondary resolution'}
    }
    $refused=$false
    try{& $prepare $backup $target $draft}catch [IO.IOException]{$refused=$true}
    if(!$refused -or $before -cne (@((Get-FileHash $old,$fresh).Hash) -join '')){throw 'Overwrite guard'}
    $wrapper=Join-Path $root 'install/Install-LFO972.ps1'
    $rejected=$false; try{& $wrapper -SourceCommit ('a'*40) -InstallRoot (Join-Path $work 'empty') -Profile CPU -PreflightOnly}catch{$rejected=$_.Exception.Message -like 'SourceCommit differs from pinned v9.7.2 runtime.*'}; if(-not $rejected){throw 'Wrong source commit was not rejected'}
    foreach($profile in 'CPU','GPU'){
        & powershell.exe -NoProfile -File $wrapper -InstallRoot (Join-Path $work 'empty') -Profile $profile -PreflightOnly
        if($LASTEXITCODE){throw 'Preflight failed'}
    }
    foreach($name in 'Configuration','G2ModelConfig','ModelControl','G2InstalledRuntime','UmaBootstrapContract','CodexInstallerGuard'){
        $extra=@()
        if($name -eq 'CodexInstallerGuard'){$extra=@('-BootstrapPath',(Join-Path $root 'install/Install-LFO.ps1'))}
        & powershell.exe -NoProfile -File (Join-Path $root ('tests/Test-Lfo'+$name+'.ps1')) @extra
        if($LASTEXITCODE){throw ('Failed '+$name)}
    }
    Write-Host 'PASS 9.7.2 offline candidate'
}finally{
    if((Split-Path $work -Leaf) -cmatch '^lfo972-[a-f0-9]{32}$' -and (Test-Path -LiteralPath $work)){Remove-Item -LiteralPath $work -Recurse -Force}
}
