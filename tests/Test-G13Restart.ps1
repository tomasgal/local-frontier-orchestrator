param([string]$Fixture,[string]$Command)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if($Fixture){
    $env:LFO_STARTUP_BUILD_SHOWN=if($Command -eq '/exit'){'1'}else{$null}
    $env:LFO_INSTALL_ROOT=$Fixture
    $env:LFO_INTERACTIVE_RESTART='1'
    $env:LFO_RUNTIME_BATCH='0'
    function Invoke-RestMethod {return @{version='fixture'}}
    function Read-Host {if($script:answered){throw 'Unexpected read'};$script:answered=$true;return $Command}
    function Write-Host($Object,$ForegroundColor,[switch]$NoNewline){[Console]::WriteLine("$ForegroundColor|$Object")}
    $adapter=Join-Path $root ('src/QwenChat.lfo963.'+[guid]::NewGuid().ToString('N')+'.ps1')
    $ast=[Management.Automation.Language.Parser]::ParseFile("$root/LFO.ps1",[ref]$null,[ref]$null)
    $fn=$ast.EndBlock.Statements | Where-Object {$_.Name -eq 'New-LfoQwen963Adapter'}
    . ([scriptblock]::Create($fn.Extent.Text))
    try {
        $null=New-LfoQwen963Adapter "$root/src/QwenChat.ps1" $adapter
        & $adapter -ConfigPath (Join-Path $Fixture 'fixture.psd1')
        exit $LASTEXITCODE
    } finally {Remove-Item -LiteralPath $adapter -ErrorAction SilentlyContinue}
}
$dir=Join-Path (Split-Path -Parent $root) ('g13-test-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$dir/config"
try {
    $file=Join-Path $dir 'fixture.psd1'
    $cfg=[IO.File]::ReadAllText("$root/config/QwenChat.config.psd1").Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',"$dir\data")
    if(!$cfg.Contains("$dir\data")){throw 'Missing isolated root'}
    Set-Content -LiteralPath $file -Value $cfg -Encoding UTF8
    @{AppRoot=$root;InstallRoot=$dir;LFO=@{RuntimeContract='v9.7.3-dev';ConfigPath=$file;G2RuntimeEnabled=$false}} | ConvertTo-Json | Set-Content "$dir/config/install-state.json" -Encoding UTF8
    $sha=git -C $root rev-parse HEAD
    $tree=if(git -C $root status --porcelain --untracked-files=normal){'dirty'}else{'clean'}
    foreach($cmd in '/restart','/exit'){
        $mode=if($cmd -eq '/restart'){'OFF'}else{'HIGH'}
        @{schemaVersion=1;settings=@{'Privacy.Mode'=$mode;'Epistemic.Mode'='OFF'}} | ConvertTo-Json | Set-Content "$dir/config/user-settings.json" -Encoding UTF8
        $lines=& powershell.exe -NoProfile -File $PSCommandPath -Fixture $dir -Command $cmd
        $expected=if($cmd -eq '/restart'){75}else{0}
        $notice=@(
            'Red|IMPORTANT NOTICE'
            'Red|FRONTIER providers may receive conversation context.'
            'Red|Codex may also access readable local files.'
            'Red|Privacy Advisor protects delegated prompt content, not filesystem access.'
            'Red|Use FRONTIER only in environments appropriate for external AI processing.'
        )
        $start=[array]::IndexOf($lines,$notice[0])
        if ($cmd -eq '/exit' -and ($start -lt 3 -or $lines[$start-3] -notlike '*Memory store:*' -or
            $lines[$start-2] -ne '|' -or $lines[$start-1] -ne '|')) { throw 'Expected two blank lines before notice' }
        $buildLines=@($lines -match '\|(Environment|Runtime contract|Installed release|Build):')
        $badBuild=if($cmd -eq '/exit'){$buildLines.Count -ne 0}else{
            $buildLines.Count -ne 4 -or !($lines -like '*Environment:*DEV') -or
            !($lines -like '*Runtime contract:*v9.7.3-dev') -or !($lines -like '*Installed release:*') -or
            !($lines -like "Yellow|Build:*$($sha.Substring(0,12)) ($tree)")
        }
        if($LASTEXITCODE -ne $expected -or $start -lt 0 -or
            ($lines[$start..($start+4)] -join '|') -cne ($notice -join '|') -or
            !($lines -like "*Privacy Advisor $mode *") -or $badBuild -or
            ($lines -like "*$sha*") -or !(($lines -join ' ') -match 'G2/CES[^|]*\w+\|OFF') -or
            ($lines -match 'path binding mismatch|G2 installed;|G2 installed runtime unavailable')){
            $lines
            throw "Startup/restart failed $cmd"
        }
    }
    Write-Host 'PASS isolated chat restart 75, exit 0, OFF/HIGH reload, red notice and DEV HEAD'
} finally {
    if((Split-Path -Parent ([IO.Path]::GetFullPath($dir))) -eq (Split-Path -Parent $root) -and (Split-Path -Leaf $dir) -match '^g13-test-[a-f0-9]{32}$'){
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
}
