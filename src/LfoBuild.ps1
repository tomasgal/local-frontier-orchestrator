function Get-LfoBuild($State,[string]$Root) {
    $contract=[string]$State.LFO.RuntimeContract
    if(!$contract){$contract='unknown'}
    $release='unknown'
    $source='unknown'
    $tree='unknown'
    $target='unknown'
    $pinned=@{
        '3b511f4f85be5611191214716ca1a5ff18363d3d'='v9.7.3.3'
        '8f68af34ff196af2d24faea9198bfeae6810b9fc'='v9.7.3.2'
        '6a3f4f941bbff285bacc503718119a452f45937c'='v9.7.3.1'
        '5318886949fdf2bdcc75ae8ba907a51aa8cb4fce'='v9.7.3'
        '384a356a3cfb5f5f2342bb90840269037c4d96fe'='v9.7.2'
    }
    $bound=$false
    try { $bound=$State.AppRoot -and ([IO.Path]::GetFullPath($Root).TrimEnd('\') -ieq [IO.Path]::GetFullPath($State.AppRoot).TrimEnd('\')) } catch {}
    $record=[string]$State.SourceCommit
    if($bound -and $record -match '^[a-f0-9]{40}$'){
        if ($State.ReleaseVersion -cmatch '^v\d+\.\d+\.\d+(?:\.\d+)?$' -and $State.ReleaseTag -ceq $State.ReleaseVersion -and
            $State.ReleaseSource -ceq $record -and !$pinned[$record] -and $contract -cmatch '^v\d+\.\d+\.\d+$' -and
            $State.ReleaseRuntimeContract -ceq $contract) {
            $pinned[$record]=$State.ReleaseVersion
        }
        if($contract -ceq 'v9.7.3' -and $State.ReleaseVersion -ceq 'v9.7.3.3' -and $State.ReleaseSource -ceq $record -and !$pinned[$record]){
            $pinned[$record]='v9.7.3.3'
        }
        $source=$record+' (install record)'
        if($pinned[$record] -and ($pinned[$record] -eq $contract -or ($contract -eq 'v9.7.3' -and $pinned[$record].StartsWith('v9.7.3.')) -or
            ($State.ReleaseRuntimeContract -ceq $contract -and $State.ReleaseTag -ceq $pinned[$record] -and $State.ReleaseSource -ceq $record))){
            $release=$pinned[$record]
            $target='PROD'
        }
    }
    if($contract -match '-dev$' -or $Root -match '[\\/]LFO-dev[\\/]'){$target='DEV'}
    if(Test-Path -LiteralPath (Join-Path $Root '.git')){
        $source='unknown'
        $release='unknown'
        try {
            $git=(Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
            $head=& $git -C $Root rev-parse --verify HEAD 2>$null
            if(!$LASTEXITCODE -and $head -cmatch '^[a-f0-9]{40}$'){
                $source=$head
                if($bound -and $head -ceq $record -and $target -eq 'PROD'){$release=$pinned[$record]}
                if($target -eq 'DEV' -and $bound -and !$pinned[$head]){
                    # Require a known release ancestor and no local release containing HEAD.
                    $tags=@(& $git -C $Root tag --contains $head --list 'v[0-9]*' 2>$null)
                    if(!$LASTEXITCODE -and !$tags.Count){
                        $base=& $git -C $Root describe --tags --match 'v[0-9]*' --abbrev=0 $head 2>$null
                        if(!$LASTEXITCODE -and $base -cin $pinned.Values){
                            $release='Unreleased'
                        }
                    }
                }
                $changes=@(& $git -C $Root status --porcelain --untracked-files=normal 2>$null |
                    Where-Object {$_ -cnotmatch '^\?\? src/QwenChat\.lfo963\.[0-9a-f]{32}\.ps1$'})
                if(!$LASTEXITCODE){$tree=if($changes.Count){'dirty'}else{'clean'}}
            }
        } catch {}
    }
    $published=$installed=$distribution=$tag='unknown'
    $candidate=[string]$State.CandidateVersion
    if ($bound -and $contract -and ($candidate -ceq $contract -or ($contract -ceq 'v9.7.4' -and $candidate -cin @('v9.7.4.1','v9.7.4.4'))) -and $State.ReleaseSource -ceq $record -and
        $record -cmatch '^[a-f0-9]{40}$' -and !(Test-Path -LiteralPath (Join-Path $Root '.git'))) {
        $release="$candidate RC"
        $installed=Get-LfoUtcStamp $State.InstalledAt
        $target='RC'
    } elseif ($bound -and $target -eq 'PROD' -and $release -ne 'unknown') {
        $installed=Get-LfoUtcStamp $State.InstalledAt
        if ($State.ReleaseTag -ceq $release -and $State.ReleaseSource -ceq $record -and $State.ReleaseVersion -ceq $release) {
            $tag=$release
            $published=Get-LfoUtcStamp $State.ReleasePublishedUtc
            if ($State.DistributionCommit -cmatch '^[a-f0-9]{40}$') { $distribution=$State.DistributionCommit }
        }
    }
    [pscustomobject]@{
        ReleaseTag=$tag;ReleasePublishedUtc=$published;InstalledAt=$installed;DistributionCommit=$distribution
        Contract=$contract;InstalledRelease=$release;Source=$source;Environment=$target;Worktree=$tree
        Summary="Runtime contract $contract | Installed release $release | Published UTC $published | Installed UTC $installed | $target | Source $source | Worktree $tree"
    }
}

function Show-LfoHeader([string]$Environment) {
    $title='Local  Frontier  Orchestrator'
    $dev=$Environment -eq 'DEV'
    $color=if ($dev) { 'Blue' } else { 'Cyan' }
    $width=0
    try { $width=[Math]::Min(96,$Host.UI.RawUI.WindowSize.Width-1) } catch {}
    if ($width -lt 79 -or [Console]::IsOutputRedirected -or $env:LFO_CONFIG_ASCII -eq '1') {
        if ($width -gt 0 -and $width -lt 34) { Write-Host 'LFO' -ForegroundColor $color }
        else { Write-Host "$title (LFO)" -ForegroundColor $color }
        return
    }
    $logo=@(
        '████        ███████████     ▄████████▄'
        '████        ███████████    ████████████'
        '████        ████           ████    ████'
        '████        ████           ████    ████'
        '████        █████████      ████    ████'
        '████        █████████      ████    ████'
        '████        ████           ████    ████'
        '████        ████           ████    ████'
        '██████████  ████           ████████████'
        '██████████  ████            ▀████████▀'
        ('     '+$title)
    )
    $net=@(
        '         ╭───●───╮ ╭───●───╮'
        '     ╭───●       ●─●       ●───╮'
        '  ╭──●   ╰───●───┤ ├───●───╯   ●──╮'
        '  │  ╰───●   │   │ │   │   ●───╯  │'
        '╭─●      ├───●───●─●───●───┤      ●─╮'
        '●    ●───╯   │   │ │   │   ╰───●    ●'
        '╰─●──┤   ╭───●───┤ ├───●───╮   ├──●─╯'
        '  │  ╰───●       ●─●       ●───╯  │'
        '  ╰──●───┴───●───┤ ├───●───┴───●──╯'
        '     ╰───────┴───╯ ╰───┴───────╯'
        '             ╰────●────╯'
    )
    $left='166;255;222','139;252;216','109;248;213','78;240;210','58;232;209','26;211;206','12;195;204','12;185;202','10;180;200','10;175;198','50;146;151'
    $right='66;236;220','53;224;228','40;212;236','47;197;246','54;182;255','65;168;255','76;154;255','91;145;255','98;141;255','102;138;255','105;136;255'
    if ($dev) {
        $left='185;231;255','159;220;255','132;209;255','105;197;255','82;185;255','65;171;255','54;158;255','49;145;255','49;132;255','54;121;250','83;125;177'
        $right='110;214;255','89;202;255','72;190;255','60;178;255','53;166;255','50;155;255','53;144;255','61;135;255','70;128;255','80;121;255','91;115;255'
    }
    $ansi=$Host.UI.SupportsVirtualTerminal -and !(Test-Path Env:NO_COLOR)
    $esc=[char]27
    for ($i=0;$i -lt $logo.Count;$i++) {
        $line=$logo[$i].PadRight($width-37)
        if ($ansi) {
            Write-Host "$esc[38;2;$($left[$i])m$line$esc[38;2;$($right[$i])m$($net[$i])$esc[0m"
        } else {
            $shade=if ($i -lt $logo.Count-1) { $color } elseif ($dev) { 'DarkBlue' } else { 'DarkCyan' }
            Write-Host $line -ForegroundColor $shade -NoNewline
            Write-Host $net[$i] -ForegroundColor $color
        }
    }
}

function Show-LfoStartupBuild($Build) {
    Show-LfoHeader $Build.Environment
    Write-Host ''
    $id=if($Build.Source -cmatch '^([a-f0-9]{12})[a-f0-9]{28}$'){$Matches[1]}else{$Build.Source}
    $envColor=if ($Build.Environment -eq 'DEV') { 'Blue' } else { 'White' }
    Write-Host 'Environment:       ' -ForegroundColor White -NoNewline
    Write-Host $Build.Environment -ForegroundColor $envColor -NoNewline
    Write-Host ('@'+[Environment]::MachineName) -ForegroundColor White
    Write-Host ("Runtime contract:  "+$Build.Contract)
    Write-Host ("Installed release: "+$Build.InstalledRelease+" | Published UTC "+$Build.ReleasePublishedUtc)
    Write-Host ("Build:             $id ("+$Build.Worktree+")") -ForegroundColor Yellow
}

function Get-LfoUtcStamp($Value) {
    if ($Value -is [datetime]) { return $Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
    if ($Value -is [string] -and $Value -cmatch '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$') {
        try { return [DateTimeOffset]::Parse($Value,[cultureinfo]::InvariantCulture).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') } catch {}
    }
    'unknown'
}

# Enrich the pending install record before atomic replacement. Never infer publication time.
function Set-LfoReleaseIdentity($State,[string]$Tag,[string]$Source,$PublishedUtc,[string]$DistributionCommit) {
    $stamp=Get-LfoUtcStamp $PublishedUtc
    if ($State.LFO.RuntimeContract -cnotmatch '^v\d+\.\d+\.\d+$' -or
        $Tag -cnotmatch '^v\d+\.\d+\.\d+(?:\.\d+)?$' -or $Source -cnotmatch '^[a-f0-9]{40}$' -or
        $State.SourceCommit -cne $Source -or $stamp -eq 'unknown' -or
        ($DistributionCommit -and $DistributionCommit -cnotmatch '^[a-f0-9]{40}$')) { throw 'Invalid release identity.' }
    # During bootstrap this module runs from the verified runtime archive.
    $manifest=Join-Path $PSScriptRoot '../knowledge/lfo-self-manifest.json'
    if (Test-Path -LiteralPath $manifest -PathType Leaf) {
        $State | Add-Member -Force NoteProperty SelfManifestSHA256 (Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash
    }
    $State | Add-Member -Force -NotePropertyMembers @{ReleaseVersion=$Tag;ReleaseTag=$Tag;ReleaseSource=$Source
        ReleaseRuntimeContract=$State.LFO.RuntimeContract;ReleasePublishedUtc=$stamp;DistributionCommit=$DistributionCommit}
}

function Show-LfoVersion($Build,$Device,$Profile,$Backend) {
    Write-Host $Build.Summary
    Write-Host ("Release tag {0} | Distribution commit {1}" -f $Build.ReleaseTag,$Build.DistributionCommit)
    $values=foreach ($value in @($Device,$Profile,$Backend)) { if ($value) { $value } else { 'unknown' } }
    Write-Host ("Device {0} | Profile {1} | Ollama {2}" -f $values)
}

function Update-LfoBuildSettings($Registry,$State) {
    $build=Get-LfoBuild $State (Split-Path -Parent $PSScriptRoot)
    foreach($field in 'InstalledRelease','Source','Environment','Worktree','ReleaseTag','ReleasePublishedUtc','InstalledAt','DistributionCommit'){
        $entry=$Registry['Services.'+$field]
        $entry.Default=$build.$field
        $entry.Description=$entry.LongHelp=$build.Summary
    }
}
