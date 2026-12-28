[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)][ValidatePattern('^[0-9a-f]{40}$')][string]$SourceCommit='3b511f4f85be5611191214716ca1a5ff18363d3d',
    [Parameter(Mandatory=$true)][ValidateSet('UMA','CPU','GPU')][string]$Profile,
    [string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'),
    [string]$ImportDirectory,
    [string]$ExportDirectory,
    [switch]$PreflightOnly,
    [switch]$SkipLaunch,
    [switch]$LaunchExisting,
    [switch]$CompleteExisting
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
if($source -cne '3b511f4f85be5611191214716ca1a5ff18363d3d'){throw 'SourceCommit differs from pinned v9.7.3.3 installer source.'}
$installerBlob='1a4c9ccdad5419f80d17dd1126dc79c8c9460302'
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
function Test-SameConfigValue($Left,$Right) {
    return ((ConvertTo-Json -InputObject $Left -Depth 30 -Compress) -ceq (ConvertTo-Json -InputObject $Right -Depth 30 -Compress))
}
function Merge-LegacyConfig([hashtable]$Target,[hashtable]$Old,[hashtable]$Defaults,[string]$Prefix='') {
    foreach($key in $Old.Keys){
        $id=if($Prefix){$Prefix+'.'+$key}else{[string]$key}
        if($id -in @('RuntimeVersion','Model','BaseUri','Memory.DataDirectory','Memory.L0StageSourcesEnabled','L4')){continue}
        $value=$Old[$key]
        if($Defaults -and $Defaults.ContainsKey($key) -and (Test-SameConfigValue $value $Defaults[$key])){continue}
        if($value -is [hashtable] -and $Target[$key] -is [hashtable]){
            $prior=if($Defaults -and $Defaults[$key] -is [hashtable]){$Defaults[$key]}else{@{}}
            Merge-LegacyConfig $Target[$key] $value $prior $id
        }else{
            if(!$Target.ContainsKey($key)){throw ('Unmapped legacy configuration: '+$id)}
            $Target[$key]=$value
        }
    }
}
function ConvertTo-PsdLiteral($Value) {
    if($null -eq $Value){return '$null'}
    if($Value -is [bool]){if($Value){return '$true'}else{return '$false'}}
    if($Value -is [string]){return ("'"+$Value.Replace("'","''")+"'")}
    if($Value -is [System.Collections.IDictionary]){
        $lines=@(foreach($k in ($Value.Keys|Sort-Object)){(ConvertTo-PsdLiteral ([string]$k))+' = '+(ConvertTo-PsdLiteral $Value[$k])})
        return ("@{"+[Environment]::NewLine+($lines -join [Environment]::NewLine)+[Environment]::NewLine+"}")
    }
    if($Value -is [array]){
        $items=@(foreach($item in $Value){ConvertTo-PsdLiteral $item})
        return ('@('+($items -join ', ')+')')
    }
    if($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal] -or $Value -is [single]){
        return ([Convert]::ToString($Value,[Globalization.CultureInfo]::InvariantCulture))
    }
    throw ('Unsupported legacy configuration value type: '+$Value.GetType().FullName)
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
if($LaunchExisting -and $CompleteExisting){throw 'Select either LaunchExisting or CompleteExisting.'}
if($LaunchExisting -or $CompleteExisting){
    if($ImportDirectory -or $ExportDirectory){throw '-LaunchExisting does not change installation paths.'}
    $statePath=Join-Path $InstallRoot 'config/install-state.json'
    $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
    if($state.SourceCommit -cne $source -or $state.LFO.RuntimeContract -cne 'v9.7.3' -or $state.InstallRoot -ine $InstallRoot){throw 'Existing install does not match the pinned v9.7.3.3 source and v9.7.3 runtime contract.'}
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
        & $nativePowerShell -NoProfile -ExecutionPolicy Bypass -File $entry -Device $Profile -Priority High -InstallRoot $InstallRoot
        if($LASTEXITCODE -ne 0){throw 'Installed launcher failed.'}
    }
    return
}
$previousState=$null
$previousConfig=$null
$previousDefaults=$null
$backupRoot=$null
$mutationStarted=$false
$committed=$false
$statePath=Join-Path $InstallRoot 'config/install-state.json'
if(Test-Path -LiteralPath $InstallRoot){
    if(!(Test-Path -LiteralPath $InstallRoot -PathType Container)){throw 'Install root is not a directory.'}
    if(Test-Path -LiteralPath $statePath -PathType Leaf){
        $previousState=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
        if($previousState.LFO.RuntimeContract -notin @('v9.6.3','v9.7.1','v9.7.2','v9.7.3')){throw 'Unsupported existing runtime contract; no files modified.'}
        if($previousState.LFO.RuntimeContract -ceq 'v9.7.3' -and $previousState.SourceCommit -cnotin @('5318886949fdf2bdcc75ae8ba907a51aa8cb4fce','6a3f4f941bbff285bacc503718119a452f45937c','8f68af34ff196af2d24faea9198bfeae6810b9fc',$source)){throw 'Unrecognized v9.7.3 source; no files modified.'}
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
        if((Split-Path -Parent $oldApp) -ine $InstallRoot -or (Split-Path -Leaf $oldApp) -notmatch '^app(?:-|$)'){throw 'Previous application checkout is outside the managed application layout.'}
        $previousConfig=Import-PowerShellDataFile -LiteralPath $previousState.LFO.ConfigPath
        $previousDefaults=Import-PowerShellDataFile -LiteralPath (Join-Path $oldApp 'config/QwenChat.config.psd1')
        if($previousConfig.Memory.DataDirectory -ine $previousState.LFO.MemoryDirectory){throw 'Configured memory path differs from installed state.'}
        if($previousState.LFO.RuntimeContract -ceq 'v9.7.3' -and $previousState.SourceCommit -ceq $source){Write-Host 'INFO: v9.7.3.3 source already installed. No upgrade needed; use lfo or -LaunchExisting.';return}
        if($previousState.LFO.ImportDirectory -and !$ImportDirectory){$ImportDirectory=[string]$previousState.LFO.ImportDirectory}
        if($previousState.LFO.ExportDirectory -and !$ExportDirectory){$ExportDirectory=[string]$previousState.LFO.ExportDirectory}
        Write-Host ('Upgrade in place: '+$previousState.LFO.RuntimeContract+' -> v9.7.3 (maintenance v9.7.3.3)')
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
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('LFO973-'+[guid]::NewGuid().ToString('N')+'.ps1')
try{
    $url='https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/'+$source+'/install/Install-LFO.ps1'
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $tmp -TimeoutSec 60
    $bytes=[IO.File]::ReadAllBytes($tmp)
    $prefix=[Text.Encoding]::ASCII.GetBytes(('blob '+$bytes.Length+[char]0))
    $sha=[Security.Cryptography.SHA1]::Create()
    try{$actual=([BitConverter]::ToString($sha.ComputeHash([byte[]]($prefix+$bytes)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
    if($actual -cne $installerBlob){throw 'Installer Git blob identity mismatch.'}
    if($previousState){
        $clients=@(Get-CimInstance Win32_Process | Where-Object {
            $_.ProcessId -ne $PID -and $_.CommandLine -and $_.Name -match '^(powershell|pwsh)\.exe$' -and
            $_.CommandLine -match '(?i)(?:QwenChat|Start-LFO(?:-GPU|-CPU|-UMA)?|[/\\]LFO)\.ps1(?:["''\s]|$)'
        })
        if($clients.Count){throw 'Close all running LFO sessions before upgrade.'}
        Stop-ProductionDatabase $InstallRoot
        $backupRoot=Join-Path (Join-Path $env:LOCALAPPDATA 'Archive') ('LFO-rollback-'+(Get-Date -Format yyyyMMdd-HHmmss)+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
        $null=New-Item -ItemType Directory -Path $backupRoot -Force
        $managedApp=Join-Path $InstallRoot 'app'
        $maintenance=$previousState.LFO.RuntimeContract -ceq 'v9.7.3' -and $oldApp -ieq $managedApp
        if (!$maintenance -and ([IO.Path]::GetPathRoot($oldApp) -ine [IO.Path]::GetPathRoot($backupRoot) -or
            ((Get-Item -LiteralPath $oldApp -Force).Attributes -band [IO.FileAttributes]::ReparsePoint))) {
            throw 'Application rollback requires an ordinary directory on the archive volume.'
        }
        foreach($name in 'config','launch','data'){
            Copy-BackupTree (Join-Path $InstallRoot $name) (Join-Path $backupRoot $name)
        }
        Write-Host ('Cold rollback snapshot: '+$backupRoot)
        if($maintenance){
            # Only an in-place checkout needs an application copy.
            Copy-BackupTree $managedApp (Join-Path $backupRoot 'app')
            $head=& git -C $managedApp rev-parse HEAD
            if($LASTEXITCODE -or $head -cne $previousState.SourceCommit){throw 'Installed checkout differs from state.'}
            $changes=@(& git -C $managedApp status --porcelain)
            if($LASTEXITCODE -or $changes.Count){throw 'Preserve local application changes before upgrading.'}
            & git -C $managedApp fetch --no-tags https://github.com/tomasgal/local-frontier-orchestrator.git $source
            if($LASTEXITCODE){throw 'Pinned source fetch failed.'}
            $mutationStarted=$true
            & git -C $managedApp checkout --detach $source
            if($LASTEXITCODE){throw 'Pinned checkout failed.'}
            $head=& git -C $managedApp rev-parse HEAD
            if($LASTEXITCODE -or $head -cne $source){throw 'Unexpected application source.'}
            foreach($file in 'Limit-OllamaLogs.ps1','Start-Ollama.ps1','LFO.ps1','lfo-config.ps1'){
                $from=if($file -in 'LFO.ps1','lfo-config.ps1'){Join-Path $managedApp $file}else{Join-Path $managedApp ('launch/'+$file)}
                $to=Join-Path $InstallRoot ('launch/'+$file)
                Copy-Item -LiteralPath $from -Destination $to -Force
                if((Get-FileHash $from).Hash -cne (Get-FileHash $to).Hash){throw 'Launcher copy failed.'}
            }
            $previousState | Add-Member -Force NoteProperty ReleaseVersion 'v9.7.3.3'
            $previousState | Add-Member -Force NoteProperty ReleaseSource $source
            $previousState.SourceRef=$source
            $previousState.SourceCommit=$source
            $previousState.InstalledAt=[datetime]::UtcNow.ToString('o')
            $pending=$statePath+'.'+[guid]::NewGuid().ToString('N')
            [IO.File]::WriteAllText($pending,($previousState|ConvertTo-Json -Depth 30),[Text.UTF8Encoding]::new($false))
            [IO.File]::Replace($pending,$statePath,($pending+'.previous'))
            [IO.File]::Delete($pending+'.previous')
            $committed=$true
            Write-Host ('BOOTSTRAP_PREPARED '+$Profile+' '+$source)
            if(!$SkipLaunch){
                & $nativePowerShell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallRoot 'launch/LFO.ps1') -Device $Profile -InstallRoot $InstallRoot
                if($LASTEXITCODE){throw 'Installed launcher failed.'}
            }
            return
        }
        if(Test-Path -LiteralPath $managedApp){
            if($managedApp -ine $oldApp){throw 'Unexpected second application directory.'}
            Move-Item -LiteralPath $managedApp -Destination (Join-Path $backupRoot 'app')
        }
        $mutationStarted=$true
    }
    $installerArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$tmp,'-SourceRef',$source,'-Profile',$Profile,'-InstallRoot',$InstallRoot,'-SkipLaunch')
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
    if($state.SourceCommit -cne $source -or $state.LFO.RuntimeContract -cne 'v9.7.3' -or $state.LFO.DefaultProfile -cne $Profile){throw 'Installed state differs from pinned profile contract.'}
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
    if($previousState){
        $merged=Import-PowerShellDataFile -LiteralPath $state.LFO.ConfigPath
        Merge-LegacyConfig $merged $previousConfig $previousDefaults
        $text=ConvertTo-PsdLiteral $merged
        $tempConfig=$state.LFO.ConfigPath+'.migration.psd1'
        [IO.File]::WriteAllText($tempConfig,$text,[Text.UTF8Encoding]::new($true))
        $parsed=Import-PowerShellDataFile -LiteralPath $tempConfig
        if($parsed.RuntimeVersion -cne 'v9.7.3' -or $parsed.Memory.DataDirectory -ine $previousState.LFO.MemoryDirectory -or $parsed.L4.CredentialPath -ine $state.SurrealDB.RuntimeCredentialPath){throw 'Migrated configuration bindings are invalid.'}
        Move-Item -LiteralPath $tempConfig -Destination $state.LFO.ConfigPath -Force
        . (Join-Path $state.AppRoot 'src/LfoConfiguration.ps1')
        $registry=Get-LfoConfigurationRegistry $parsed $state $state.AppRoot
        $settingsPath=Join-Path $InstallRoot 'config/user-settings.json'
        $values=Read-LfoConfiguration $registry $settingsPath
        if(!$values.ContainsKey('Runtime.Device')){$values['Runtime.Device']=$Profile}
        if(!$values.ContainsKey('Epistemic.Mode')){$values['Epistemic.Mode']='OBSERVE'}
        Save-LfoConfiguration $registry $values $settingsPath
        if($state.LFO.MemoryDirectory -ine $previousState.LFO.MemoryDirectory -or $state.SurrealDB.DataDirectory -ine $previousState.SurrealDB.DataDirectory){throw 'Persistent data directory changed unexpectedly.'}
    }else{Save-LfoBootstrapSettings}
    $state | Add-Member -Force NoteProperty ReleaseVersion 'v9.7.3.3'
    $state | Add-Member -Force NoteProperty ReleaseSource $source
    [IO.File]::WriteAllText($statePath,($state|ConvertTo-Json -Depth 20),(New-Object Text.UTF8Encoding($false)))
    Register-LfoCommand
    if($previousState -and $oldApp -ine $state.AppRoot){
        $bindingText=($state|ConvertTo-Json -Depth 20)+[IO.File]::ReadAllText($state.LFO.ConfigPath)+[IO.File]::ReadAllText((Join-Path $InstallRoot 'config/user-settings.json'))
        if($bindingText.Replace('\\','\').IndexOf($oldApp,[StringComparison]::OrdinalIgnoreCase) -ge 0){throw 'Migrated configuration still references the previous application path.'}
        Move-Item -LiteralPath $oldApp -Destination (Join-Path $backupRoot (Split-Path -Leaf $oldApp))
    }
    $committed=$true
    Write-Host ('BOOTSTRAP_PREPARED '+$Profile+' '+$source+' G2='+$state.LFO.G2RuntimeEnabled)
    Write-Host 'Fresh-host live acceptance is separate. CPU/GPU have deterministic G2 but no auxiliary model or active semantic G2; verify actual device placement.'
    if(!$SkipLaunch){& $nativePowerShell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallRoot 'launch/LFO.ps1') -Device $Profile -Priority High -InstallRoot $InstallRoot;if($LASTEXITCODE -ne 0){throw 'Installed launcher failed.'}}
}catch{
    if($mutationStarted -and !$committed){
        $failure=$_
        try{
            Stop-ProductionDatabase $InstallRoot
            $failedRoot=Join-Path $backupRoot 'failed-upgrade'
            $null=New-Item -ItemType Directory -Path $failedRoot
            foreach($name in 'config','launch','data','app'){
                $live=Join-Path $InstallRoot $name
                $saved=Join-Path $backupRoot $name
                if(Test-Path -LiteralPath $live){Move-Item -LiteralPath $live -Destination (Join-Path $failedRoot $name)}
                if($name -eq 'app' -and !$maintenance){
                    if($oldApp -ieq $managedApp){Move-Item -LiteralPath $saved -Destination $live}
                }else{Copy-BackupTree $saved $live}
            }
            if($oldApp -ine (Join-Path $InstallRoot 'app') -and !(Test-Path -LiteralPath $oldApp)){
                Move-Item -LiteralPath (Join-Path $backupRoot (Split-Path -Leaf $oldApp)) -Destination $oldApp
            }
            Write-Warning ('Previous application, config and data restored. Snapshot: '+$backupRoot)
        }catch{
            Write-Warning ('Automatic rollback incomplete. Do not start LFO. Snapshot: '+$backupRoot+'; '+$_.Exception.Message)
        }
        throw $failure
    }
    if($backupRoot){Write-Warning ('Backup retained: '+$backupRoot)}
    throw
}finally{Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
