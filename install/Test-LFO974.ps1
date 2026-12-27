# Run in a new Windows PowerShell process. Use only a running local Ollama.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('CPU','GPU','UMA')][string]$Profile,
      [string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'),[string]$TrustedLegacyEndpoint)
$ErrorActionPreference='Stop'
function Assert-LfoSmokeAttribution([string]$Result) {
    $parts=($Result -replace '\x1b\[[0-9;]*m','') -split '(?m)^\s*\*\*Model synthesis \(interpretation; not source evidence\)\*\*\s*$'
    $first=[regex]::Match($parts[0],'(?m)^\s*\*\*SOURCE_EVIDENCE \| kkm/kkm \| (\d+)\*\*\s+KKM calibre #1 metadata only[^\r\n]*\r?\n([\x60]{3,})\r?\n([^\r\n]+)\r?\n\2\s*$')
    if ($parts.Count -ne 2 -or !$first.Success) { throw 'Missing bibliographic evidence or synthesis.' }
    $answer=$parts[1] -replace '\s+',' '
    $book=$first.Groups[3].Value -replace '\s+',' '
    foreach ($field in ($book -split ' / ')) {
        if (!$field.Trim() -or !$answer.Contains($field.Trim())) { throw 'Check generated title and author.' }
    }
    if ($answer -notmatch ('(?<!\d)'+$first.Groups[1].Value+'(?!\d)') -or $answer -notmatch '\bmetadata[ -]only\b') {
        throw 'Check generated metadata qualification and locator.'
    }
}
$root=[IO.Path]::GetFullPath($InstallRoot)
$state=Get-Content -LiteralPath (Join-Path $root 'config/install-state.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$app=Join-Path $root 'app'
if($state.SourceCommit -cne 'a2539c9cf468992ba28361bc245216031c8c722c' -or $state.AppRoot -ine $app -or
   $state.LFO.RuntimeContract -cne 'v9.7.4' -or $state.LFO.DefaultProfile -cne $Profile -or
   $state.Ollama.BaseUri -notmatch '^http://127\.0\.0\.1:\d+$'){throw 'Unexpected installed build, profile or inference origin.'}
. "$app/src/LfoConfiguration.ps1"
$identity=Get-LfoBuild $state $app
if($identity.InstalledRelease -notin 'v9.7.4 RC','v9.7.4'){throw 'Unresolved installed identity.'}
$model=$state.Ollama.($Profile+'Model')
if(!$model){throw 'Missing model binding.'}
$ctx=@{UMA=16384;GPU=8192;CPU=5120}[$Profile]
$dir=Join-Path ([IO.Path]::GetTempPath()) ('LFO-smoke-'+[guid]::NewGuid().ToString('N'))
$settings=@{'Session.Route'='LOCAL';'Session.Stream'='OFF'}
$question='Reply with the single word Ready.'
if($TrustedLegacyEndpoint){
    $registry=Get-LfoConfigurationRegistry (Import-PowerShellDataFile "$app/config/QwenChat.config.psd1") $state $app
    $endpoint=ConvertTo-LfoConfigurationValue $registry['Knowledge.Endpoint'] $TrustedLegacyEndpoint
    if($Profile -eq 'GPU' -and ([uri]$endpoint).IsLoopback){throw 'Use the authorized MS1 LAN origin for the Core test.'}
    $settings+=@{'Knowledge.Enabled'=$true;'Knowledge.Endpoint'=$endpoint;'Knowledge.Scope'='HOST_LAN_VPN'
        'Knowledge.TrustedLegacyEndpoint'=$endpoint;'Knowledge.Calibre'=$true;'Knowledge.Wikipedia'=$false;'Knowledge.Kiwix'=$false}
    $question='Search Calibre metadata with the single word Aristotle. Report only the first catalog title and author exactly as returned, followed by its numeric locator. Say explicitly that this is metadata only. Do not infer the contents.'
}
[void](New-Item -ItemType Directory -Path "$dir/config")
try{
    $env:LFO_INSTALL_ROOT=$dir
    $env:LFO_RUNTIME_BATCH=$null
    $env:LFO_RUNTIME_DEVICE=$Profile
    $env:LFO_L4_ENABLED='0'
    $config="$dir/config/smoke.psd1"
    $text=[IO.File]::ReadAllText("$app/config/QwenChat.config.psd1")
    $text=$text.Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',"$dir/data".Replace("'","''")).Replace('http://127.0.0.1:11434',$state.Ollama.BaseUri)
    [IO.File]::WriteAllText($config,$text,[Text.UTF8Encoding]::new($true))
    $parsed=Import-PowerShellDataFile -LiteralPath $config
    if($parsed.Memory.DataDirectory -ne "$dir/data" -or $parsed.L4.Enabled){throw 'Unsafe smoke bindings.'}
    $testState=@{AppRoot=$app;InstallRoot=$dir;SourceCommit=$state.SourceCommit
        LFO=@{RuntimeContract='v9.7.4';DefaultProfile=$Profile;G2RuntimeEnabled=$false;MemoryDirectory="$dir/data";ConfigPath=$config}}
    foreach($key in 'CandidateVersion','ReleaseSource','ReleaseVersion','ReleaseTag','ReleaseRuntimeContract','ReleasePublishedUtc','DistributionCommit','InstalledAt'){
        $testState[$key]=$state.$key
    }
    $testState | ConvertTo-Json -Depth 6 | Set-Content "$dir/config/install-state.json" -Encoding UTF8
    @{schemaVersion=1;settings=$settings} | ConvertTo-Json | Set-Content "$dir/config/user-settings.json" -Encoding UTF8
    $result=@('/version','/help',$question,'/exit') | powershell.exe -NoProfile -File "$app/src/QwenChat.ps1" -ConfigPath $config -Model $model -ContextLengthHint $ctx | Out-String -Width 4096
    if($LASTEXITCODE -or !$result.Contains($identity.InstalledRelease) -or $result -notmatch 'route=LOCAL' -or
       $result -notmatch 'local_generation=' -or $result -notmatch 'generated [1-9]\d* tok' -or $result -notmatch 'Web none'){
        throw 'Local generation or identity smoke failed.'
    }
    $loaded=@((Invoke-RestMethod ($state.Ollama.BaseUri+'/api/ps') -TimeoutSec 5).models | Where-Object name -eq $model)
    if($loaded.Count -ne 1 -or ($Profile -eq 'GPU' -and $loaded[0].size_vram -le 0)){throw 'Model placement not confirmed.'}
    if($TrustedLegacyEndpoint){
        if($result -notmatch 'knowledge_planning=' -or $result -notmatch 'KKM calibre #1 metadata only' -or
           $result -notmatch 'Independent verification not established' -or ($Profile -eq 'GPU' -and $result -notmatch 'KKM via LAN/VPN')){
            throw 'Knowledge planning, provenance or scope missing.'
        }
        Assert-LfoSmokeAttribution $result
        Write-Output 'PASS real planning, retrieval, synthesis, metadata and locator.'
    }elseif($result -match 'knowledge_planning=|KKM via LAN|(?:KKM|KG) retrieval:'){throw 'Unexpected lookup.'}
    Write-Output "PASS $Profile $model $($identity.InstalledRelease) LOCAL generation. Ollama VRAM bytes $($loaded[0].size_vram)."
}finally{
    $target=Get-Item -LiteralPath $dir
    if($target.Parent.FullName -ine ([IO.Path]::GetTempPath()).TrimEnd('\') -or $target.Name -notmatch '^LFO-smoke-[a-f0-9]{32}$' -or ($target.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unexpected scratch path'}
    Remove-Item -LiteralPath $target.FullName -Recurse -Force
}
