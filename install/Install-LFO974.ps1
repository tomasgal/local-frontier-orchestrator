[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)][ValidatePattern('^[0-9a-f]{40}$')][string]$SourceCommit='a2539c9cf468992ba28361bc245216031c8c722c',
    [Parameter(Mandatory=$true)][ValidateSet('UMA','CPU','GPU')][string]$Profile,
    [string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'),
    [string]$ImportDirectory,
    [string]$ExportDirectory,
    [switch]$PreflightOnly,
    [switch]$SkipLaunch,
    [switch]$LaunchExisting,
    [string]$PublishedUtc,
    [string]$DistributionCommit
)
if (![Environment]::Is64BitProcess -or $PSVersionTable.PSEdition -ne 'Desktop' -or
    $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {
    throw 'Run this installer under 64-bit Windows PowerShell 5.1.'
}
$nativeSystem=[Environment]::SystemDirectory
$nativePowerShell=Join-Path $nativeSystem 'WindowsPowerShell\v1.0\powershell.exe'
$env:Path="$nativeSystem;$nativeSystem\WindowsPowerShell\v1.0;$env:Path"
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
# The wrapper and its base installer are supported on Windows PowerShell 5.1.
# Give Desktop system modules precedence before migration or child launch.
$desktop=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0'
$desktopModules=Join-Path $desktop 'Modules'
$rest=@($env:PSModulePath -split ';' | Where-Object { $_ -and $_ -ine $desktopModules })
$env:PSModulePath=((@($desktopModules)+$rest) -join ';')
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
# Release wrapper: pinned accepted runtime commit.
$source=$SourceCommit.ToLowerInvariant()
if($source -cne 'a2539c9cf468992ba28361bc245216031c8c722c'){throw 'SourceCommit differs from pinned v9.7.4 installer source.'}
$archive=Join-Path $PSScriptRoot 'LFO-9.7.4.zip'
$digest='348717d8650ca84372c00b627226fc5db07f8ac51ab8c6061848a4d4a1ae7f6b'
$previousSource='3b511f4f85be5611191214716ca1a5ff18363d3d'
$referenceDigest='0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954'
$base='qwen3.5:35b-a3b-q8_0'
$alias='lfo-qwen3.5-35b-uma16k:latest'
$InstallRoot=[IO.Path]::GetFullPath($InstallRoot)
if((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ine $digest){throw 'Runtime archive SHA-256 mismatch.'}
if([bool]$PublishedUtc -ne [bool]$DistributionCommit){throw 'Supply both verified publication fields or neither.'}
if(!$PublishedUtc -and $InstallRoot -ieq (Join-Path $env:LOCALAPPDATA 'LFO') -and !$PreflightOnly -and !$LaunchExisting){
    throw 'The canonical installation requires an approved published release.'
}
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
function Stop-ProductionDatabase([string]$Root) {
    $db=(Join-Path ([IO.Path]::GetFullPath($Root)) 'data/surreal/observations.db').Replace('\','/')
    $pattern='(?:^|[\s"''])(?:rocksdb://)?'+[regex]::Escape($db)+'(?=$|[\s"''])'
    $findOwners={
        Get-CimInstance Win32_Process -Filter "Name='surreal.exe'" -ErrorAction Stop | Where-Object {
            $_.CommandLine -and $_.CommandLine.Replace('\','/') -match $pattern
        }
    }
    foreach($owner in @(& $findOwners)){
        $process=Get-Process -Id $owner.ProcessId -ErrorAction SilentlyContinue
        if(!$process){continue}
        try {
            # Pin the handle before rechecking identity to avoid PID reuse.
            $null=$process.Handle
            $same=@(& $findOwners | Where-Object {
                $_.ProcessId -eq $owner.ProcessId -and $_.CreationDate -eq $owner.CreationDate
            })
            if(!$same.Count -or $process.HasExited){continue}
            $process.Kill()
            if(!$process.WaitForExit(30000)){throw 'Database did not stop.'}
        } catch {
            if(!$process.HasExited){throw}
        } finally { $process.Dispose() }
    }
    if(@(& $findOwners).Count){throw 'Database still owns the installation datastore.'}
}
function Copy-BackupTree([string]$From,[string]$To) {
    if(!(Test-Path -LiteralPath $From -PathType Container)){return}
    if(@(Get-ChildItem -LiteralPath $From -Recurse -Force -Attributes ReparsePoint -ErrorAction Stop).Count){throw ('Linked files require explicit backup: '+$From)}
    & "$nativeSystem\robocopy.exe" $From $To /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /XJ /NFL /NDL /NJH /NJS /NP | Out-Host
    $code=$LASTEXITCODE
    if($code -ge 8){throw ('Backup copy failed: '+$From+' exit='+$code)}
}
function Register-LfoCommand {
    if($InstallRoot -ine (Join-Path $env:LOCALAPPDATA 'LFO')){return}
    $dir=Join-Path $InstallRoot 'launch'
    $shim=Join-Path $dir 'lfo.cmd'
    $lines=@('@echo off','set "LFO_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"','if defined PROCESSOR_ARCHITEW6432 set "LFO_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"','"%LFO_PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0LFO.ps1" -InstallRoot "%~dp0.." %*','exit /b %ERRORLEVEL%')
    [IO.File]::WriteAllLines($shim,[string[]]$lines,[Text.Encoding]::ASCII)
    $userPath=[Environment]::GetEnvironmentVariable('Path','User')
    if(($userPath -split ';') -notcontains $dir){
        [Environment]::SetEnvironmentVariable('Path',($dir+';'+$userPath),'User')
    }
    Write-Host ('Registered LFO command directory: '+$dir)
}
function Save-LfoBootstrapSettings {
    $settingsPath=Join-Path $InstallRoot 'config/user-settings.json'
    $settings=[ordered]@{schemaVersion=1;settings=[ordered]@{'Runtime.Device'=$Profile;'Epistemic.Mode'='OBSERVE'}}
    $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($settings|ConvertTo-Json -Depth 8))
    $file=[IO.File]::Open($settingsPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$file.Write($bytes,0,$bytes.Length)}finally{$file.Dispose()}
}
if($LaunchExisting){
    if($ImportDirectory -or $ExportDirectory){throw '-LaunchExisting does not change installation paths.'}
    $statePath=Join-Path $InstallRoot 'config/install-state.json'
    $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($state.SourceCommit -cne $source -or $state.LFO.RuntimeContract -cne 'v9.7.4' -or $state.InstallRoot -ine $InstallRoot){throw 'Existing install does not match the pinned v9.7.4 source and v9.7.4 runtime contract.'}
    if($state.LFO.DefaultProfile -cne $Profile){throw 'Select the existing installed profile.'}
    $entry=Join-Path $InstallRoot 'launch/LFO.ps1'
    $appEntry=Join-Path $state.AppRoot 'LFO.ps1'
    if((Get-FileHash -LiteralPath $entry).Hash -cne (Get-FileHash -LiteralPath $appEntry).Hash){throw 'Installed launcher differs from application entrypoint.'}
    Write-Host ('BOOTSTRAP_EXISTING_READY '+$Profile+' '+$source)
    if(!$PreflightOnly -and !$SkipLaunch){
        & $nativePowerShell -NoProfile -ExecutionPolicy Bypass -File $entry -Device $Profile -Priority High -InstallRoot $InstallRoot
        if($LASTEXITCODE -ne 0){throw 'Installed launcher failed.'}
    }
    return
}
$previousState=$null
$backupRoot=$null
$mutationStarted=$false
$committed=$false
$statePath=Join-Path $InstallRoot 'config/install-state.json'
if(Test-Path -LiteralPath $InstallRoot){
    if(!(Test-Path -LiteralPath $InstallRoot -PathType Container)){throw 'Install root is not a directory.'}
    if(Test-Path -LiteralPath $statePath -PathType Leaf){
        $previousState=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
        if($previousState.SourceCommit -ceq $source -and $previousState.LFO.RuntimeContract -ceq 'v9.7.4'){
            Write-Host 'v9.7.4 is already installed. Use -LaunchExisting.'
            return
        }
        if($previousState.SourceCommit -cne $previousSource -or $previousState.LFO.RuntimeContract -cne 'v9.7.3'){
            throw 'Upgrade requires the pinned v9.7.3.3 runtime.'
        }
        if($previousState.LFO.DefaultProfile -cne $Profile){throw 'Existing production profile differs; use the installed profile.'}
        if($previousState.InstallRoot -ine $InstallRoot -or $previousState.LFO.MemoryDirectory -ine (Join-Path $InstallRoot 'data\memory') -or $previousState.SurrealDB.DataDirectory -ine (Join-Path $InstallRoot 'data\surreal')){throw 'Nonstandard existing data bindings; refusing automatic migration.'}
        $private=Join-Path $InstallRoot 'config\private'
        if($previousState.SurrealDB.BootstrapCredentialPath -ine (Join-Path $private 'surreal-bootstrap.credential.xml') -or $previousState.SurrealDB.RuntimeCredentialPath -ine (Join-Path $private 'surreal-runtime.credential.xml')){throw 'Nonstandard database credential paths; refusing automatic migration.'}
        foreach($p in @($previousState.LFO.ConfigPath,$previousState.SurrealDB.BootstrapCredentialPath,$previousState.SurrealDB.RuntimeCredentialPath)){
            if(!$p -or !(Test-Path -LiteralPath $p -PathType Leaf)){throw 'Required previous installation file is missing.'}
        }
        foreach($p in @($previousState.LFO.MemoryDirectory,$previousState.SurrealDB.DataDirectory,$previousState.AppRoot)){
            if(!$p -or !(Test-Path -LiteralPath $p -PathType Container)){throw 'Required previous installation directory is missing.'}
        }
        $oldApp=[IO.Path]::GetFullPath([string]$previousState.AppRoot)
        if($oldApp -ine (Join-Path $InstallRoot 'app') -or $previousState.LFO.ConfigPath -ine (Join-Path $InstallRoot 'config/QwenChat.install.local.psd1')){
            throw 'Nonstandard app or configuration path. No migration attempted.'
        }
        if(Test-Path -LiteralPath (Join-Path $oldApp '.git')){
            $managedApp=$oldApp
            $head=& git -C $managedApp rev-parse HEAD
            if($LASTEXITCODE -or $head -cne $previousState.SourceCommit){throw 'Installed checkout differs from state.'}
            $changes=@(& git -C $managedApp status --porcelain)
            if($LASTEXITCODE -or $changes.Count){throw 'Preserve local application changes before upgrading.'}
        }
        $previousConfig=Import-PowerShellDataFile -LiteralPath $previousState.LFO.ConfigPath
        if($previousConfig.Memory.DataDirectory -ine $previousState.LFO.MemoryDirectory){throw 'Configured memory path differs from installed state.'}
        if($previousConfig.RuntimeVersion -cne 'v9.7.3'){throw 'Previous configuration version mismatch.'}
        Write-Host 'Upgrade in place from v9.7.3.3 to v9.7.4'
    }elseif(@(Get-ChildItem -LiteralPath $InstallRoot -Force).Count){throw 'Nonempty root without valid install state; no files modified.'}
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
        $logs=Join-Path $InstallRoot 'runtime/logs/bootstrap'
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
$stage=Join-Path ([IO.Path]::GetTempPath()) ('LFO974-'+[guid]::NewGuid().ToString('N'))
try{
    New-Item -ItemType Directory -Path $stage | Out-Null
    $localZip=Join-Path $stage 'runtime.zip'
    Copy-Item -LiteralPath $archive -Destination $localZip
    if((Get-FileHash -LiteralPath $localZip).Hash -ine $digest){throw 'Staged runtime mismatch.'}
    $payload=Join-Path $stage 'payload'
    Expand-Archive -LiteralPath $localZip -DestinationPath $payload
    . (Join-Path $payload 'src/LfoBuild.ps1')
    if($PublishedUtc -and ((Get-LfoUtcStamp $PublishedUtc) -eq 'unknown' -or $DistributionCommit -cnotmatch '^[a-f0-9]{40}$')){
        throw 'Invalid release metadata.'
    }
    if($previousState){
        $clients=@(Get-CimInstance Win32_Process | Where-Object {
            $_.ProcessId -ne $PID -and $_.CommandLine -and $_.Name -match '^(powershell|pwsh)\.exe$' -and
            $_.CommandLine -match '(?i)(?:QwenChat|Start-LFO(?:-GPU|-CPU|-UMA)?|[/\\]LFO)\.ps1(?:["''\s]|$)'
        })
        if($clients.Count){throw 'Close all running LFO sessions before upgrade.'}
        Stop-ProductionDatabase $InstallRoot
        $backupRoot=Join-Path (Join-Path $env:LOCALAPPDATA 'Archive') ('LFO-rollback-'+(Get-Date -Format yyyyMMdd-HHmmss)+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
        $null=New-Item -ItemType Directory -Path $backupRoot -Force
        # The same-volume move below retains the original app for rollback.
        if ([IO.Path]::GetPathRoot($oldApp) -ine [IO.Path]::GetPathRoot($backupRoot) -or
            (Get-Item -LiteralPath $oldApp -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Application rollback requires an ordinary directory on the archive volume.'
        }
        foreach($name in 'config','launch','data'){
            Copy-BackupTree (Join-Path $InstallRoot $name) (Join-Path $backupRoot $name)
        }
        Write-Host ('Cold rollback snapshot: '+$backupRoot)
        $configPath=$previousState.LFO.ConfigPath
        $text=[IO.File]::ReadAllText($configPath)
        $parseErrors=$null
        $ast=[Management.Automation.Language.Parser]::ParseInput($text,[ref]$null,[ref]$parseErrors)
        $table=$ast.EndBlock.Statements[0].PipelineElements[0].Expression
        $entries=@($table.KeyValuePairs | Where-Object { $_.Item1.Value -ieq 'RuntimeVersion' })
        if($parseErrors.Count -or $entries.Count -ne 1){throw 'Ambiguous RuntimeVersion declaration.'}
        $value=$entries[0].Item2.Extent
        if($value.Text -cnotmatch '^([''"])v9\.7\.3\1$'){throw 'Unsupported RuntimeVersion literal.'}
        $updated=$text.Remove($value.StartOffset+1,6).Insert($value.StartOffset+1,'v9.7.4')
        $held=Join-Path $backupRoot 'original-app'
        Move-Item -LiteralPath $oldApp -Destination $held
        $mutationStarted=$true
        Copy-Item -LiteralPath $payload -Destination $oldApp -Recurse
        foreach($file in 'LFO.ps1','lfo-config.ps1','lfo-config.cmd','shi.ps1'){
            Copy-Item -LiteralPath (Join-Path $oldApp $file) -Destination (Join-Path $InstallRoot 'launch') -Force
        }
        Get-ChildItem (Join-Path $oldApp 'launch/*.ps1') | Copy-Item -Destination (Join-Path $InstallRoot 'launch') -Force
        [IO.File]::WriteAllText($configPath,$updated,[Text.UTF8Encoding]::new($true))
        $parsed=Import-PowerShellDataFile -LiteralPath $configPath
        if($parsed.RuntimeVersion -cne 'v9.7.4' -or $parsed.Memory.DataDirectory -ine $previousState.LFO.MemoryDirectory){throw 'Configuration verification failed.'}
        $state=$previousState
        $state.LFO.RuntimeContract='v9.7.4'
        $state.SourceRef=$state.SourceCommit=$source
        $state.InstalledAt=[datetime]::UtcNow.ToString('o')
        . (Join-Path $oldApp 'src/LfoConfiguration.ps1')
        $registry=Get-LfoConfigurationRegistry $parsed $state $oldApp
        $saved=Read-LfoConfiguration $registry (Join-Path $InstallRoot 'config/user-settings.json')
        Assert-LfoConfiguration $registry $saved
    }else{
        $tmp=Join-Path $payload 'install/Install-LFO.ps1'
    $installerArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$tmp,'-SourceRef',$source,'-Profile',$Profile,'-InstallRoot',$InstallRoot,'-SkipLaunch')
        $installerArgs+=@('-SourceArchive',$localZip,'-SourceArchiveSHA256',$digest)
    if($reuseUmaAlias){$installerArgs+='-SkipModelPull'}
    if($ImportDirectory){$installerArgs+=@('-ImportDirectory',$ImportDirectory)}
    if($ExportDirectory){$installerArgs+=@('-ExportDirectory',$ExportDirectory)}
    # Invoke the console executable synchronously; do not wait on its service tree
    # or depend on a Process object's ExitCode after it has terminated.
    & $nativePowerShell @installerArgs
    $installerExit=$LASTEXITCODE
    if($null -eq $installerExit -or $installerExit -ne 0){throw ('Base installer failed: '+$installerExit)}
    $statePath=Join-Path $InstallRoot 'config/install-state.json'
    $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($state.SourceCommit -cne $source -or $state.LFO.RuntimeContract -cne 'v9.7.4' -or $state.LFO.DefaultProfile -cne $Profile){throw 'Installed state differs from pinned profile contract.'}
        Save-LfoBootstrapSettings
    }
    if($PublishedUtc){
        Set-LfoReleaseIdentity $state 'v9.7.4' $source $PublishedUtc $DistributionCommit
    }else{
        foreach($key in 'ReleaseVersion','ReleaseTag','ReleasePublishedUtc','DistributionCommit','ReleaseRuntimeContract'){
            $state.PSObject.Properties.Remove($key)
        }
        $state | Add-Member -Force -NotePropertyMembers @{CandidateVersion='v9.7.4';ReleaseSource=$source}
    }
    $state | Add-Member -Force NoteProperty RuntimeArchiveSHA256 $digest
    $pending=$statePath+'.'+[guid]::NewGuid().ToString('N')
    [IO.File]::WriteAllText($pending,($state|ConvertTo-Json -Depth 30),[Text.UTF8Encoding]::new($false))
    [IO.File]::Replace($pending,$statePath,($pending+'.previous'))
    $committed=$true
    [IO.File]::Delete($pending+'.previous')
    if(!$previousState){Register-LfoCommand}
    Write-Host ('BOOTSTRAP_PREPARED '+$Profile+' '+$source)
    if(!$SkipLaunch){
        & $nativePowerShell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallRoot 'launch/LFO.ps1') -Device $Profile -InstallRoot $InstallRoot
        if($LASTEXITCODE){throw 'Installed launcher failed.'}
    }
}catch{
    if($mutationStarted -and !$committed){
        $failure=$_
        $failed=Join-Path $backupRoot 'failed-upgrade'
        New-Item -ItemType Directory -Path $failed | Out-Null
        foreach($name in 'app','launch','config'){
            $live=Join-Path $InstallRoot $name
            if(Test-Path -LiteralPath $live){Move-Item -LiteralPath $live -Destination (Join-Path $failed $name)}
            if($name -eq 'app'){Move-Item -LiteralPath $held -Destination $live}
            else{Copy-BackupTree (Join-Path $backupRoot $name) $live}
        }
        Write-Warning 'Previous app, configuration and launchers restored. User data was not replaced.'
        throw $failure
    }
    throw
}finally{
    if(Test-Path -LiteralPath $stage){
        $dir=Get-Item -LiteralPath $stage
        if($dir.Parent.FullName -ine ([IO.Path]::GetTempPath()).TrimEnd('\') -or $dir.Name -notmatch '^LFO974-[a-f0-9]{32}$' -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unexpected staging path'}
        Remove-Item -LiteralPath $dir.FullName -Recurse -Force
    }
}
