[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][ValidateSet('UMA','CPU','GPU')][string]$Profile,
    [string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'),
    [string]$ImportDirectory,
    [string]$ExportDirectory,
    [switch]$PreflightOnly,
    [switch]$SkipLaunch
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
# Exact runtime accepted by P133 on the reference host. No runtime modifications.
$source='2185d670c724494ee5e122515e52247fd7b81053'
$installerBlob='39cbf8a1cd842625129a4933a18c7b02606781e6'
$referenceDigest='0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954'
$base='qwen3.5:35b-a3b-q8_0'
$alias='lfo-qwen3.5-35b-uma16k:latest'
$InstallRoot=[IO.Path]::GetFullPath($InstallRoot)
if(Test-Path -LiteralPath $InstallRoot){
    if(!(Test-Path -LiteralPath $InstallRoot -PathType Container)){throw 'Install root is not a directory.'}
    if(@(Get-ChildItem -LiteralPath $InstallRoot -Force).Count){throw 'Fresh-install bootstrap requires an empty install root. Existing installations must use a documented upgrade procedure.'}
}
$reuseUmaAlias=$false
if($Profile -ceq 'UMA'){
    $version=Invoke-RestMethod 'http://127.0.0.1:11434/api/version' -TimeoutSec 5
    if([version]$version.version -lt [version]'0.40.16'){throw 'Use the validated AMD-compatible Ollama 0.40.16 or a later compatible version. New versions require a local smoke.'}
    $models=@((Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 5).models)
    if(@($models|Where-Object name -ceq $base).Count -ne 1){throw ('Preinstall '+$base+' in the running Ollama model store. This wrapper does not download UMA weights.')}
    $aliases=@($models|Where-Object name -ceq $alias)
    if($aliases.Count -gt 1){throw 'Ambiguous UMA alias.'}
    if($aliases.Count -eq 1 -and $aliases[0].digest -cne $referenceDigest){throw 'Existing UMA alias differs from the accepted digest. Do not overwrite or calibrate it automatically.'}
    $reuseUmaAlias=($aliases.Count -eq 1)
    if(!(Get-Command flm -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1)){throw 'Install AMD-compatible FastFlowLM and provision d3:nano and nemotron3.5-bolt-dflash:e4b. Ensure flm is on PATH.'}
    Write-Host ('UMA preflight: Ollama '+$version.version+'; reference base present; FLM executable found.')
    Write-Host 'FLM model availability and NPU transport require live smoke.'
}else{
    Write-Host "$Profile preflight: single generator, no G2 semantic adapter, no FLM requirement."
    Write-Host 'The existing installer provisions CPU/GPU aliases of the same 4B model; no separate helper weights.'
}
if($PreflightOnly){return}
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('LFO970-'+[guid]::NewGuid().ToString('N')+'.ps1')
try{
    $url='https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/'+$source+'/install/Install-LFO.ps1'
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $tmp -TimeoutSec 60
    $bytes=[IO.File]::ReadAllBytes($tmp)
    $prefix=[Text.Encoding]::ASCII.GetBytes(('blob '+$bytes.Length+[char]0))
    $sha=[Security.Cryptography.SHA1]::Create()
    try{$actual=([BitConverter]::ToString($sha.ComputeHash([byte[]]($prefix+$bytes)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
    if($actual -cne $installerBlob){throw 'Installer Git blob identity mismatch.'}
    $args=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$tmp+'"'),'-SourceRef',$source,'-Profile',$Profile,'-InstallRoot',('"'+$InstallRoot+'"'),'-SkipLaunch')
    if($reuseUmaAlias){$args+='-SkipModelPull'}
    if($ImportDirectory){$args+=@('-ImportDirectory',('"'+$ImportDirectory+'"'))}
    if($ExportDirectory){$args+=@('-ExportDirectory',('"'+$ExportDirectory+'"'))}
    $proc=Start-Process powershell.exe -ArgumentList $args -NoNewWindow -Wait -PassThru
    if($proc.ExitCode -ne 0){throw ('Base installer failed: '+$proc.ExitCode)}
    $statePath=Join-Path $InstallRoot 'config/install-state.json'
    $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($state.SourceCommit -cne $source -or $state.LFO.RuntimeContract -cne 'v9.7.0' -or $state.LFO.DefaultProfile -cne $Profile){throw 'Installed state differs from pinned profile contract.'}
    # Persist an explicit device instead of relying on legacy Auto fallback.
    # Disable the entire installed semantic adapter on CPU/GPU, not just active revision.
    $state.LFO.G2RuntimeEnabled=($Profile -ceq 'UMA')
    $mode=if($Profile -ceq 'UMA'){'OBSERVE'}else{'OFF'}
    if($Profile -ceq 'UMA'){
        $tags=Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 5
        $row=@($tags.models|Where-Object name -ceq $alias)
        if($row.Count -ne 1 -or $row[0].digest -cne $referenceDigest){
            $state.LFO.G2RuntimeEnabled=$false
            [IO.File]::WriteAllText($statePath,($state|ConvertTo-Json -Depth 20),(New-Object Text.UTF8Encoding($false)))
            throw 'Base LFO installed, but reference G2 digest mismatch. Semantic adapter disabled; investigate before launching.'
        }
    }
    $settingsPath=Join-Path $InstallRoot 'config/user-settings.json'
    $settings=[ordered]@{schemaVersion=1;settings=[ordered]@{'Runtime.Device'=$Profile;'Epistemic.Mode'=$mode}}
    [IO.File]::WriteAllText($settingsPath,($settings|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($false)))
    [IO.File]::WriteAllText($statePath,($state|ConvertTo-Json -Depth 20),(New-Object Text.UTF8Encoding($false)))
    Write-Host ('BOOTSTRAP_PREPARED '+$Profile+' '+$source+' G2='+$state.LFO.G2RuntimeEnabled)
    Write-Host 'Fresh-host live acceptance is separate. CPU/GPU have no auxiliary model or active semantic G2; verify actual device placement.'
    if(!$SkipLaunch){& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallRoot 'launch/LFO.ps1') -Device $Profile -InstallRoot $InstallRoot;if($LASTEXITCODE -ne 0){throw 'Installed launcher failed.'}}
}finally{Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
