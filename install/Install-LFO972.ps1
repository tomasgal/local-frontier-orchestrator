[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)][ValidatePattern('^[0-9a-f]{40}$')][string]$SourceCommit='384a356a3cfb5f5f2342bb90840269037c4d96fe',
    [Parameter(Mandatory=$true)][ValidateSet('UMA','CPU','GPU')][string]$Profile,
    [string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'),
    [string]$ImportDirectory,
    [string]$ExportDirectory,
    [switch]$PreflightOnly,
    [switch]$SkipLaunch,
    [switch]$LaunchExisting
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
# Release wrapper: pinned accepted runtime commit.
$source=$SourceCommit.ToLowerInvariant()
if($source -cne '384a356a3cfb5f5f2342bb90840269037c4d96fe'){throw 'SourceCommit differs from pinned v9.7.2 runtime.'}
$installerBlob='2e1f86db5132dc037b922ab4a885220edcce56e1'
$referenceDigest='0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954'
$base='qwen3.5:35b-a3b-q8_0'
$alias='lfo-qwen3.5-35b-uma16k:latest'
$InstallRoot=[IO.Path]::GetFullPath($InstallRoot)
(Get-Process -Id $PID).PriorityClass='High'
if($LaunchExisting){
    if($ImportDirectory -or $ExportDirectory){throw '-LaunchExisting does not change installation paths.'}
    $statePath=Join-Path $InstallRoot 'config/install-state.json'
    $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($state.SourceCommit -cne $source -or $state.LFO.RuntimeContract -cne 'v9.7.2' -or $state.InstallRoot -ine $InstallRoot){throw 'Existing install does not match the pinned v9.7.2 contract.'}
    if($state.LFO.DefaultProfile -cne $Profile){throw 'Select the existing installed profile.'}
    $entry=Join-Path $InstallRoot 'launch/LFO.ps1'
    $appEntry=Join-Path $state.AppRoot 'LFO.ps1'
    if((Get-FileHash -LiteralPath $entry).Hash -cne (Get-FileHash -LiteralPath $appEntry).Hash){throw 'Installed launcher differs from application entrypoint.'}
    if(Test-Path -LiteralPath (Join-Path $state.AppRoot '.git')){
        $head=& git -C $state.AppRoot rev-parse HEAD
        if($LASTEXITCODE -ne 0 -or $head -cne $source){throw 'Installed checkout identity mismatch.'}
        $dirty=@(& git -C $state.AppRoot status --porcelain --untracked-files=no)
        if($LASTEXITCODE -ne 0 -or $dirty.Count){throw 'Installed tracked source is modified.'}
    }
    Write-Host ('BOOTSTRAP_EXISTING_READY '+$Profile+' '+$source)
    if(!$PreflightOnly -and !$SkipLaunch){
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $entry -Device $Profile -Priority High -InstallRoot $InstallRoot
        if($LASTEXITCODE -ne 0){throw 'Installed launcher failed.'}
    }
    return
}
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
    Write-Host ('UMA preflight: Ollama '+$version.version+'; reference base present.')
    if(!(Get-Command flm -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1)){Write-Warning 'FastFlowLM unavailable; reference semantic detection will be NOT_EVALUATED. Deterministic and eligible hybrid competencies remain available.'}
    else{Write-Host 'FLM found; model availability and NPU transport require live smoke.'}
}else{
    Write-Host "$Profile preflight: single generator, deterministic G2, no semantic detector or FLM requirement."
    Write-Host 'The existing installer provisions CPU/GPU aliases of the same 4B model; no separate helper weights.'
}
if($PreflightOnly){return}
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('LFO972-'+[guid]::NewGuid().ToString('N')+'.ps1')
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
    if($state.SourceCommit -cne $source -or $state.LFO.RuntimeContract -cne 'v9.7.2' -or $state.LFO.DefaultProfile -cne $Profile){throw 'Installed state differs from pinned profile contract.'}
    # Persist an explicit device instead of relying on legacy Auto fallback.
    # Enable installed G2 on all profiles; runtime admission separates competencies.
    $state.LFO.G2RuntimeEnabled=$true
    $mode='OBSERVE'
    if($Profile -ceq 'UMA'){
        $tags=Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 5
        $row=@($tags.models|Where-Object name -ceq $alias)
        if($row.Count -ne 1 -or $row[0].digest -cne $referenceDigest){
            throw 'Base LFO installed, but reference G2 digest mismatch. Runtime semantic admission remains gated; investigate before launching.'
        }
    }
    $settingsPath=Join-Path $InstallRoot 'config/user-settings.json'
    $settings=[ordered]@{schemaVersion=1;settings=[ordered]@{'Runtime.Device'=$Profile;'Epistemic.Mode'=$mode}}
    [IO.File]::WriteAllText($settingsPath,($settings|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($false)))
    [IO.File]::WriteAllText($statePath,($state|ConvertTo-Json -Depth 20),(New-Object Text.UTF8Encoding($false)))
    Write-Host ('BOOTSTRAP_PREPARED '+$Profile+' '+$source+' G2='+$state.LFO.G2RuntimeEnabled)
    Write-Host 'Fresh-host live acceptance is separate. CPU/GPU have deterministic G2 but no auxiliary model or active semantic G2; verify actual device placement.'
    if(!$SkipLaunch){& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallRoot 'launch/LFO.ps1') -Device $Profile -Priority High -InstallRoot $InstallRoot;if($LASTEXITCODE -ne 0){throw 'Installed launcher failed.'}}
}finally{Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
