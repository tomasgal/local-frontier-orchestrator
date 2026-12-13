[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)][ValidatePattern('^[0-9a-f]{40}$')][string]$SourceCommit='384a356a3cfb5f5f2342bb90840269037c4d96fe',
    [Parameter(Mandatory=$true)][ValidateSet('UMA','CPU','GPU')][string]$Profile,
    [string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'),
    [string]$ImportDirectory,
    [string]$ExportDirectory,
    [switch]$PreflightOnly,
    [switch]$SkipLaunch,
    [switch]$LaunchExisting,
    [switch]$CompleteExisting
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
# Local discovery only: no host-specific paths or previous installation required.
function Get-LocalOllamaHint {
    $p=Join-Path $env:LOCALAPPDATA 'LFO\config\install-state.json'
    if(Test-Path -LiteralPath $p -PathType Leaf){
        try{return (Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json).Ollama}catch{}
    }
}
function Test-UmaBaseStore([string]$Path) {
    if([string]::IsNullOrWhiteSpace($Path)){return $false}
    foreach($rel in @('manifests-v2\ollama.com\library\qwen3.5\35b-a3b-q8_0','manifests\registry.ollama.ai\library\qwen3.5\35b-a3b-q8_0')){
        if(Test-Path -LiteralPath (Join-Path $Path $rel) -PathType Leaf){return $true}
    }
    return $false
}
function Resolve-UmaOllama {
    $hint=Get-LocalOllamaHint
    $exeCandidates=@()
    foreach($scope in 'Process','User','Machine'){
        $exeCandidates+=[Environment]::GetEnvironmentVariable('LFO_OLLAMA_EXE',$scope)
    }
    if($hint){$exeCandidates+=[string]$hint.Executable}
    $exeCandidates+=@(Get-Command ollama.exe -CommandType Application -All -ErrorAction SilentlyContinue|ForEach-Object Source)
    $exeCandidates+=@((Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe'),(Join-Path $env:LOCALAPPDATA 'Ollama\ollama.exe'),(Join-Path $env:ProgramFiles 'Ollama\ollama.exe'))
    $exe=@($exeCandidates|Where-Object {$_ -and (Test-Path -LiteralPath $_ -PathType Leaf)}|Select-Object -Unique -First 1)
    if(!$exe.Count){
        foreach($pattern in @('*\ollama.exe','*\*\ollama.exe','*\*\*\ollama.exe')){
            $exeCandidates+=@(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA $pattern) -File -ErrorAction SilentlyContinue|ForEach-Object FullName)
        }
        $exe=@($exeCandidates|Where-Object {$_ -and (Test-Path -LiteralPath $_ -PathType Leaf)}|Select-Object -Unique)
        if($exe.Count -gt 1){throw 'Multiple portable Ollama executables found. Set LFO_OLLAMA_EXE to the intended AMD-compatible runtime.'}
    }
    if($exe.Count -ne 1){throw 'Existing AMD-compatible Ollama not found. Install it or set LFO_OLLAMA_EXE for a portable installation.'}
    $exe=[IO.Path]::GetFullPath([string]$exe[0])
    $preferred=@()
    foreach($name in 'LFO_OLLAMA_MODELS','OLLAMA_MODELS'){
        foreach($scope in 'Process','User','Machine'){
            $preferred+=[Environment]::GetEnvironmentVariable($name,$scope)
        }
    }
    if($hint){$preferred+=[string]$hint.ModelsDirectory}
    $store=@($preferred|Where-Object {Test-UmaBaseStore $_}|Select-Object -Unique -First 1)
    if(!$store.Count){
        $candidates=@((Join-Path $env:USERPROFILE '.ollama\models'))
        $parent=Split-Path -Parent $exe
        for($i=0;$i -lt 4 -and $parent;$i++){
            $candidates+=(Join-Path $parent 'models')
            $parent=Split-Path -Parent $parent
        }
        foreach($pattern in @('*\models\manifests','*\*\models\manifests','*\*\*\models\manifests','*\models\manifests-v2','*\*\models\manifests-v2','*\*\*\models\manifests-v2')){
            $candidates+=@(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA $pattern) -Directory -ErrorAction SilentlyContinue|ForEach-Object {Split-Path -Parent $_.FullName})
        }
        $store=@($candidates|Where-Object {Test-UmaBaseStore $_}|ForEach-Object {[IO.Path]::GetFullPath($_)}|Select-Object -Unique)
    }
    if($store.Count -ne 1){throw 'Cannot uniquely resolve the local UMA base-model store. Set LFO_OLLAMA_MODELS to its existing directory. No model download attempted.'}
    return [pscustomobject]@{Executable=$exe;ModelsDirectory=[IO.Path]::GetFullPath([string]$store[0])}
}
function Save-LfoBootstrapSettings {
    $settingsPath=Join-Path $InstallRoot 'config/user-settings.json'
    $settings=[ordered]@{schemaVersion=1;settings=[ordered]@{'Runtime.Device'=$Profile;'Epistemic.Mode'='OBSERVE'}}
    $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($settings|ConvertTo-Json -Depth 8))
    $file=[IO.File]::Open($settingsPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$file.Write($bytes,0,$bytes.Length)}finally{$file.Dispose()}
}
if($LaunchExisting -and $CompleteExisting){throw 'Select either LaunchExisting or CompleteExisting.'}
if($LaunchExisting -or $CompleteExisting){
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
    if($CompleteExisting){
        if($PreflightOnly){throw 'CompleteExisting is a write operation, not a preflight.'}
        if($state.SQLite.SelfTest -cne 'PASS' -or $state.LFO.L4Acceptance -cne 'PASS' -or $state.LFO.G2RuntimeEnabled -ne $true -or !(Test-Path -LiteralPath $state.LFO.ConfigPath -PathType Leaf)){throw 'Base installer acceptance is incomplete; refusing recovery.'}
        if($Profile -ceq 'UMA'){
            $tags=Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 5
            $row=@($tags.models|Where-Object name -ceq $alias)
            if($row.Count -ne 1 -or $row[0].digest -cne $referenceDigest){throw 'UMA reference alias not verified.'}
        }
        Save-LfoBootstrapSettings
        Write-Host ('BOOTSTRAP_PREPARED '+$Profile+' '+$source+' G2='+$state.LFO.G2RuntimeEnabled)
        return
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
    $version=$null
    try{$version=Invoke-RestMethod 'http://127.0.0.1:11434/api/version' -TimeoutSec 3}catch{}
    if(!$version){
        if(@(Get-NetTCPConnection -LocalPort 11434 -State Listen -ErrorAction SilentlyContinue).Count){throw 'Port 11434 is occupied without a usable Ollama API; existing listener left untouched.'}
        $local=Resolve-UmaOllama
        if($PreflightOnly){Write-Host 'UMA offline discovery: existing executable and base model located; live compatibility not yet verified.';return}
        # Pass local discovery to the pinned base installer through process environment.
        $env:LFO_OLLAMA_EXE=$local.Executable
        $env:LFO_OLLAMA_MODELS=$local.ModelsDirectory
        $env:OLLAMA_HOST='127.0.0.1:11434'
        $env:OLLAMA_MODELS=$local.ModelsDirectory
        $env:OLLAMA_CONTEXT_LENGTH='16384'
        $env:OLLAMA_NUM_PARALLEL='1'
        $env:OLLAMA_MAX_LOADED_MODELS='1'
        $env:OLLAMA_NO_CLOUD='1'
        $env:OLLAMA_DEBUG='0'
        $logs=Join-Path $env:LOCALAPPDATA 'LFO-bootstrap-logs'
        $null=New-Item -ItemType Directory -Path $logs -Force
        $stamp=[guid]::NewGuid().ToString('N')
        $stdout=Join-Path $logs ('ollama-'+$stamp+'.stdout.log')
        $stderr=Join-Path $logs ('ollama-'+$stamp+'.stderr.log')
        $started=Start-Process -FilePath $local.Executable -ArgumentList 'serve' -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        try{
            $deadline=(Get-Date).AddSeconds(60)
            do{
                if($started.HasExited){throw ('Discovered Ollama exited. See '+$stderr)}
                try{$version=Invoke-RestMethod 'http://127.0.0.1:11434/api/version' -TimeoutSec 2}catch{}
                if(!$version){Start-Sleep -Milliseconds 250}
            }while(!$version -and (Get-Date) -lt $deadline)
            if(!$version){throw ('Ollama startup timed out. See '+$stderr)}
            if([version]$version.version -lt [version]'0.40.16'){throw 'Discovered Ollama version is below the UMA minimum.'}
            $localTags=@((Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 5).models)
            if(@($localTags|Where-Object name -ceq $base).Count -ne 1){throw 'Discovered Ollama does not expose the required local UMA base model.'}
            $localAlias=@($localTags|Where-Object name -ceq $alias)
            if($localAlias.Count -gt 1 -or ($localAlias.Count -eq 1 -and $localAlias[0].digest -cne $referenceDigest)){throw 'Discovered UMA alias identity mismatch.'}
        }catch{
            if(!$started.HasExited){Stop-Process -InputObject $started -Force -ErrorAction SilentlyContinue}
            throw
        }
        Write-Host ('Started discovered local Ollama; PID '+$started.Id)
    }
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
    $installerArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$tmp,'-SourceRef',$source,'-Profile',$Profile,'-InstallRoot',$InstallRoot,'-SkipLaunch')
    if($reuseUmaAlias){$installerArgs+='-SkipModelPull'}
    if($ImportDirectory){$installerArgs+=@('-ImportDirectory',$ImportDirectory)}
    if($ExportDirectory){$installerArgs+=@('-ExportDirectory',$ExportDirectory)}
    # Invoke the console executable synchronously; do not wait on its service tree
    # or depend on a Process object's ExitCode after it has terminated.
    & powershell.exe @installerArgs
    $installerExit=$LASTEXITCODE
    if($null -eq $installerExit -or $installerExit -ne 0){throw ('Base installer failed: '+$installerExit)}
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
    Save-LfoBootstrapSettings
    [IO.File]::WriteAllText($statePath,($state|ConvertTo-Json -Depth 20),(New-Object Text.UTF8Encoding($false)))
    Write-Host ('BOOTSTRAP_PREPARED '+$Profile+' '+$source+' G2='+$state.LFO.G2RuntimeEnabled)
    Write-Host 'Fresh-host live acceptance is separate. CPU/GPU have deterministic G2 but no auxiliary model or active semantic G2; verify actual device placement.'
    if(!$SkipLaunch){& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallRoot 'launch/LFO.ps1') -Device $Profile -Priority High -InstallRoot $InstallRoot;if($LASTEXITCODE -ne 0){throw 'Installed launcher failed.'}}
}finally{Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
