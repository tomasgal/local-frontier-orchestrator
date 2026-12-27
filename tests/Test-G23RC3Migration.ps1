# Windows PowerShell, synthetic existing install, no initial provisioning.
param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference='Stop'
$root=Join-Path $env:LOCALAPPDATA ('LFO-dev\G23-migration-'+[guid]::NewGuid().ToString('N'))
$old='a2539c9cf468992ba28361bc245216031c8c722c'
$wrapper=Join-Path $Package 'Install-LFO9741.ps1'
function FileMap($Directory){
    $map=@{}
    foreach($f in Get-ChildItem -LiteralPath $Directory -File -Recurse){
        $map[$f.FullName.Substring($Directory.Length)]=(Get-FileHash -LiteralPath $f.FullName).Hash
    }
    $map
}
New-Item -ItemType Directory -Path $root|Out-Null
git -C "$PSScriptRoot/.." archive -o "$root/old.zip" $old src config launch policy LFO.ps1
if ($LASTEXITCODE){throw 'Baseline unavailable'}
foreach($fail in $true,$false){
    $target="$root\$fail"
    $conf="$target\config"
    $priv="$conf\private"
    $mem="$target\data\memory"
    $db="$target\data\surreal"
    $file="$conf\QwenChat.install.local.psd1"
    New-Item -ItemType Directory -Path $priv,$mem,$db,"$target\launch"|Out-Null
    Expand-Archive "$root/old.zip" "$target\app"
    Copy-Item "$target\app\LFO.ps1" "$target\launch"
    $bootstrap="$priv\surreal-bootstrap.credential.xml"
    $runtime="$priv\surreal-runtime.credential.xml"
    foreach($p in $bootstrap,$runtime,"$db\marker.txt","$mem\marker.txt"){Set-Content -LiteralPath $p -Value 'synthetic-only'}
    $text=[IO.File]::ReadAllText("$target\app\config\QwenChat.config.psd1").Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',$mem.Replace("'","''"))
    [IO.File]::WriteAllText($file,$text,[Text.UTF8Encoding]::new($true))
    $state=@{InstallRoot=$target;AppRoot="$target\app";SourceCommit=$old;SourceRef=$old;InstalledAt='2026-01-01'
        LFO=@{RuntimeContract='v9.7.4';DefaultProfile='GPU';ConfigPath=$file;MemoryDirectory=$mem}
        SurrealDB=@{DataDirectory=$db;BootstrapCredentialPath=$bootstrap;RuntimeCredentialPath=$runtime}}
    $state|ConvertTo-Json -Depth 6|Set-Content "$conf\install-state.json" -Encoding UTF8
    $v=@{'Knowledge.Enabled'=$false;'Session.Route'='LOCAL'}
    if ($fail){$v['Invalid.Fixture']=$true}
    @{schemaVersion=1;settings=$v}|ConvertTo-Json|Set-Content "$conf\user-settings.json" -Encoding UTF8
    $before=FileMap $target
    # PS 5.1 wraps stderr as ErrorRecord, including expected rollback diagnostics.
    $ErrorActionPreference='Continue'
    $log=& powershell.exe -NoProfile -File $wrapper -InstallRoot $target -SkipLaunch -Profile GPU 2>&1 | Out-String
    $code=$LASTEXITCODE
    $ErrorActionPreference='Stop'
    if ($log -match 'Close all running LFO sessions'){Write-Output 'HOLD active sessions';exit 2}
    if ($fail -and (!$code -or $log -notmatch 'Previous app, configuration and launchers restored' -or $log -notmatch 'Invalid.Fixture')){throw 'Rollback not demonstrated'}
    if (!$fail -and ($code -or $log -notmatch 'BOOTSTRAP_PREPARED')){throw 'Migration failed'}
    $after=FileMap $target
    $keys=@($before.Keys|Where-Object {$fail -or ($_ -match '^\\(config|data)\\' -and $_ -notlike '*install-state.json')})
    foreach($key in $keys){if($before[$key] -cne $after[$key]){throw 'Protected file changed'}}
    if ($fail -and $before.Count -ne $after.Count){throw 'Unexpected restored files'}
    "PASS injected_failure=$fail hashes=$($keys.Count)"
}
