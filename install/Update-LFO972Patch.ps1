[CmdletBinding()]
param([string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'))
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$target='0c949c6194c959da4ebaa3531e6f72d6e5ac3f9b'
$previous='384a356a3cfb5f5f2342bb90840269037c4d96fe'
$InstallRoot=[IO.Path]::GetFullPath($InstallRoot)
if($PSVersionTable.PSEdition -eq 'Desktop'){
    $moduleDir=Join-Path $PSHOME 'Modules'
    if(($env:PSModulePath -split ';') -notcontains $moduleDir){$env:PSModulePath=$moduleDir+';'+$env:PSModulePath}
}
$statePath=Join-Path $InstallRoot 'config/install-state.json'
$entry=Join-Path $InstallRoot 'launch/LFO.ps1'
$state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
$app=[string]$state.AppRoot
if($state.LFO.RuntimeContract -cne 'v9.7.2' -or $state.SourceCommit -cnotin @($previous,$target) -or $state.InstallRoot -ine $InstallRoot){throw 'Use this maintenance updater only for the supported installed v9.7.2.'}
if((Split-Path -Parent $app) -ine $InstallRoot -or !(Test-Path -LiteralPath (Join-Path $app '.git'))){throw 'Production checkout not found in the managed layout.'}
function Invoke-LfoGit {
    & git.exe -C $app @args
    if($LASTEXITCODE -ne 0){throw ('Git failed: '+($args -join ' '))}
}
$head=[string](Invoke-LfoGit rev-parse HEAD)
if($head -cne $state.SourceCommit){throw 'Checkout and installation state disagree.'}
if($head -ceq $target){
    if((Get-FileHash -LiteralPath $entry).Hash -cne (Get-FileHash -LiteralPath (Join-Path $app 'LFO.ps1')).Hash){throw 'Installed launcher mismatch.'}
    Write-Host ('LFO_PATCH_READY '+$target+' (already installed)')
    return
}
if(@(Invoke-LfoGit status --porcelain --untracked-files=no).Count){throw 'Production tracked files modified; refusing to overwrite local changes.'}
$clients=@(Get-CimInstance Win32_Process | Where-Object {
    $_.ProcessId -ne $PID -and $_.CommandLine -and $_.Name -match '^(powershell|pwsh)\.exe$' -and
    $_.CommandLine -match '(?i)(?:QwenChat(?:\.lfo963\.[a-f0-9]+)?|[/\\]LFO)\.ps1(?:["''\s]|$)' -and
    $_.CommandLine.Replace('/','\').IndexOf($InstallRoot+'\',[StringComparison]::OrdinalIgnoreCase) -ge 0
})
if($clients.Count){throw 'Close the production LFO session before updating.'}
Invoke-LfoGit fetch --no-tags 'https://github.com/tomasgal/local-frontier-orchestrator.git' $target | Out-Host
if([string](Invoke-LfoGit rev-parse FETCH_HEAD) -cne $target){throw 'Fetched commit mismatch.'}
# Stage and test outside both persistent installations.
$stage=Join-Path ([IO.Path]::GetTempPath()) ('lfo-patch-'+[guid]::NewGuid().ToString('N'))
$added=$false
try {
    Invoke-LfoGit worktree add --detach $stage $target | Out-Host
    $added=$true
    foreach($name in 'Test-LfoRestartCommand.ps1','Test-LfoUmaBootstrapContract.ps1'){
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $stage ('tests/'+$name))
        if($LASTEXITCODE -ne 0){throw ('Offline acceptance failed: '+$name)}
    }
}finally{
    if($added){Invoke-LfoGit worktree remove $stage | Out-Host}
}
$backup=Join-Path (Join-Path $env:LOCALAPPDATA 'Archive') ('LFO-patch-rollback-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $backup -Force
Copy-Item -LiteralPath $entry -Destination (Join-Path $backup 'LFO.ps1')
Copy-Item -LiteralPath $statePath -Destination (Join-Path $backup 'install-state.json')
$tmp=$statePath+'.patch-'+[guid]::NewGuid().ToString('N')+'.tmp'
try {
    Invoke-LfoGit checkout --detach $target | Out-Host
    if([string](Invoke-LfoGit rev-parse HEAD) -cne $target){throw 'Promotion checkout mismatch.'}
    Copy-Item -LiteralPath (Join-Path $app 'LFO.ps1') -Destination $entry -Force
    $state.SourceCommit=$target
    $state.SourceRef=$target
    [IO.File]::WriteAllText($tmp,($state|ConvertTo-Json -Depth 30),[Text.UTF8Encoding]::new($false))
    [IO.File]::Replace($tmp,$statePath,(Join-Path $backup 'install-state.atomic.bak'))
    if((Get-FileHash -LiteralPath $entry).Hash -cne (Get-FileHash -LiteralPath (Join-Path $app 'LFO.ps1')).Hash){throw 'Promoted launcher mismatch.'}
    Write-Host ('LFO_PATCH_READY '+$target)
    Write-Host ('Rollback metadata: '+$backup)
}catch{
    $failure=$_
    try {
        Invoke-LfoGit checkout --detach $head | Out-Host
        Copy-Item -LiteralPath (Join-Path $backup 'LFO.ps1') -Destination $entry -Force
        Copy-Item -LiteralPath (Join-Path $backup 'install-state.json') -Destination $statePath -Force
        Write-Warning 'Previous source and launch metadata restored.'
    }catch{Write-Warning ('Rollback incomplete: '+$backup+'; '+$_.Exception.Message)}
    throw $failure
}finally{Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
