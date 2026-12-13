# Produce a private draft only. Run against a quiescent backup and a fresh target.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BackupConfig,
    [Parameter(Mandatory=$true)][string]$TargetRoot,
    [Parameter(Mandatory=$true)][string]$Draft
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoConfiguration.ps1')
$old=Get-Content -LiteralPath (Join-Path $BackupConfig 'install-state.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$new=Get-Content -LiteralPath (Join-Path $TargetRoot 'config/install-state.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if($old.LFO.RuntimeContract -cne 'v9.7.1' -or $new.LFO.RuntimeContract -cne 'v9.7.2'){throw 'Expected v9.7.1 backup and v9.7.2 target.'}
if($old.LFO.DefaultProfile -cne $new.LFO.DefaultProfile){throw 'Profile change requires manual reconciliation.'}
$cfg=Import-PowerShellDataFile (Join-Path $root 'config/QwenChat.config.psd1')
if($cfg.RuntimeVersion -cne 'v9.7.2'){throw 'Wrong source tree.'}
$r=Get-LfoConfigurationRegistry $cfg $new $root
$values=Read-LfoConfiguration $r (Join-Path $TargetRoot 'config/user-settings.json')
$previous=Join-Path $BackupConfig 'user-settings.json'
if(!(Test-Path -LiteralPath $previous -PathType Leaf)){throw 'Missing backup settings. Review fresh defaults manually.'}
$settings=Read-LfoConfiguration $r $previous
foreach($key in $settings.Keys){$values[$key]=$settings[$key]}
Assert-LfoConfiguration $r $values
$body=[ordered]@{schemaVersion=1;settings=$values} | ConvertTo-Json -Depth 12
$bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($body)
$file=[IO.File]::Open($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Draft),'CreateNew','Write','None')
try{$file.Write($bytes,0,$bytes.Length)}finally{$file.Dispose()}
Write-Host 'Draft only. Review device, routes, model availability, paths and permissions before use.'
