param([switch]$Live)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
foreach ($file in 'LfoKnowledgeProvider','LfoKkmProvider','LfoConfiguration','LfoConfigurationTui','LfoEvidenceProvenance') {
    . "$root/src/$file.ps1"
}
$script:checks=0
function Assert-G23($Value,$Label) { if (!$Value) { throw $Label }; $script:checks++ }
$tokens=$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile("$root/src/QwenChat.ps1",[ref]$tokens,[ref]$errors)
Assert-G23 (!$errors) 'Chat parser'
foreach ($fn in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and
    $n.Name -in @('Get-LfoSlashCommands','Get-LfoSlashCommandState','Show-LfoSlashHelp')},$true)) {
    . ([scriptblock]::Create($fn.Extent.Text))
}
Assert-G23 ((Get-LfoSlashCommandState '/version') -eq 'VALID' -and (Get-LfoSlashCommandState '/version x') -eq 'USAGE') 'Command'
Assert-G23 (((Show-LfoSlashHelp '' -ExplicitHelp 6>&1) -join ' ') -match '/version') 'Help'
$state=[pscustomobject]@{AppRoot='';LFO=@{RuntimeContract='v9.7.3';DefaultProfile='UMA'}
    SourceCommit=('a'*40);InstalledAt='2026-12-24T11:00:00+01:00'}
# Use a synthetic non-DEV path for the installed state. No file is written.
$fixture=Join-Path ([IO.Path]::GetPathRoot($root)) ('fixture-'+[guid]::NewGuid().ToString('N'))
$state.AppRoot=$fixture
$legacy=Get-LfoBuild $state $fixture
Assert-G23 ($legacy.InstalledRelease -eq 'unknown' -and $legacy.ReleasePublishedUtc -eq 'unknown') 'Legacy'
Set-LfoReleaseIdentity $state v9.7.4 $state.SourceCommit '2026-12-20T08:00:00Z' ('b'*40)
$backup=$state | ConvertTo-Json -Depth 6
$build=Get-LfoBuild $state $fixture
Assert-G23 ($build.InstalledRelease -eq 'v9.7.4' -and $build.ReleaseTag -eq 'v9.7.4' -and
    $build.ReleasePublishedUtc -eq '2026-12-20T08:00:00Z' -and $build.InstalledAt -eq '2026-12-24T10:00:00Z') 'Fresh'
$startup=(Show-LfoStartupBuild $build 6>&1) -join ' '
$version=(Show-LfoVersion $build UMA UMA 'fixture' 6>&1) -join ' '
Assert-G23 ($startup.Contains($build.ReleasePublishedUtc) -and $version.Contains($build.DistributionCommit) -and
    $version.Contains($build.InstalledAt) -and $version.Contains('Ollama fixture')) 'Display'
$state.SourceCommit='c'*40
Assert-G23 ((Get-LfoBuild $state $fixture).InstalledRelease -eq 'unknown') 'Source mismatch'
Set-LfoReleaseIdentity $state v9.7.4.1 $state.SourceCommit '2026-12-23T09:00:00Z' ''
Assert-G23 ((Get-LfoBuild $state $fixture).InstalledRelease -eq 'v9.7.4.1') 'Upgrade'
$restored=Get-LfoBuild ($backup | ConvertFrom-Json) $fixture
Assert-G23 ($restored.Summary -eq $build.Summary -and $restored.DistributionCommit -eq $build.DistributionCommit) 'Rollback'
$state.ReleasePublishedUtc='broken'
Assert-G23 ((Get-LfoBuild $state $fixture).ReleasePublishedUtc -eq 'unknown') 'Invalid date'
$cfg=Import-PowerShellDataFile "$root/config/QwenChat.config.psd1"
$dev=@{AppRoot=$root;LFO=@{RuntimeContract='v9.7.3-dev';DefaultProfile='UMA'}}
$registry=Get-LfoConfigurationRegistry $cfg $dev $root
Update-LfoBuildSettings $registry $dev
$devBuild=Get-LfoBuild $dev $root
Assert-G23 ((Get-LfoConfigurationIdentity $registry).Contains($devBuild.InstalledRelease) -and
    !$registry['Services.ReleasePublishedUtc'].Editable -and $registry['Services.Source'].Default -eq $devBuild.Source) 'TUI identity'
$ctx=@{Stats=@{}}
$local=@{kind='model';phase='synthesis';success=$true}
$view=Get-LfoTurnEvidenceStatus $ctx '' @($local) NONE OK
Assert-G23 ($view.Phases -contains 'no lookup' -and $view.Status -eq 'OK') 'Plain local'
$ctx.Stats.l2_read_items=1
$ctx.ProjectEvidence=@{Status='PARTIAL';Adaptive=@{rounds=@(
    @{dispatched=$true;Status='OK';stores=@('K')},@{dispatched=$true;Status='PARTIAL';stores=@('DS')})}}
$view=Get-LfoTurnEvidenceStatus $ctx kkm @($local) NONE OK
Assert-G23 ($view.Status -eq 'PARTIAL' -and $view.Phases[0] -match 'memory' -and
    $view.Phases[1] -match 'K NAS' -and $view.Phases[2] -match 'DS' -and $view.Phases -notcontains 'no lookup') 'Repeated retrieval'
Assert-G23 (!(Test-LfoNoLookupNotice LOCAL $null NONE $true $ctx.ProjectEvidence)) 'KG notice'
$ctx.ProjectEvidence=@{Status='UNAVAILABLE'}
Assert-G23 ((Get-LfoTurnEvidenceStatus $ctx kkm @() NONE FAILED).Status -eq 'FAILED') 'Failure'
foreach ($w in 'OBSERVED','PARTIAL','FAILED','UNKNOWN','NOT_ENABLED','NOT_USED') {
    $absent=$w -in @('NOT_ENABLED','NOT_USED')
    $external=if ($absent) {'NONE'} elseif ($w -in @('PARTIAL','OBSERVED')) {'OBSERVED'} else {'REQUESTED'}
    $phase=@{kind='frontier';success=$true;frontier_provider=@{provider='DEEPSEEK';web=@{state=$w}}}
    $v=Get-LfoTurnEvidenceStatus @{} '' @($phase,$local) $external OK
    Assert-G23 (($v.Phases -contains 'no lookup') -eq $absent -and $v.Verification -eq 'not established' -and
        $v.Phases -contains "web $w" -and $v.Phases -contains 'local synthesis OK') $w
    Assert-G23 ((Test-LfoNoLookupNotice FRONTIER @{provider='DEEPSEEK';web_state=$w} $external $false $null) -eq $absent) 'False notice'
}
$reg=@{}
$testId='3da62a34-48db-b2ee-4043-b952911f35c4'
Register-LfoKkmProvider $reg bench @{FederatedRead=$true;Branches=@('kiwix');Python=(Get-Command python.exe).Source;ReadEditions=@($testId)}
$ops=$reg.kkm.Operations
Assert-G23 ($ops.KKM_SEARCH.TimeoutMs -eq 45000 -and $ops.KKM_READ.TimeoutMs -eq 15000 -and $ops.KKM_HEALTH.TimeoutMs -eq 1500) 'Deadlines'
$rejected=$false
try { Register-LfoKnowledgeProvider @{} other @{bench=@('other')} {} @{KKM_SEARCH=@{TimeoutMs=5001;Execute={};ValidateArguments={}}} } catch { $rejected=$true }
Assert-G23 $rejected 'Non-KKM timeout widened'
$turn=New-LfoKnowledgeTurn $reg bench kkm kkm
$plan=@{provider='kkm';corpus='kkm';capability='KKM_READ';arguments=@{limit=1;edition_id=$testId;source_id='x';representation_id='x';entry_path='x'}}
Assert-G23 ((Invoke-LfoKnowledgeRetrieval $turn $plan).Status -eq 'INVALID_PLAN' -and !$turn.Dispatched) 'Test edition preflight'
$plan.capability='KKM_SEARCH'
$plan.arguments=@{branch='semantic';query='thermodynamics';limit=2}
Assert-G23 ((Invoke-LfoKnowledgeRetrieval $turn $plan).Status -eq 'INVALID_PLAN' -and !$turn.Dispatched) 'Branch preflight'
$plan.arguments.branch='kiwix'
$turn | Add-Member NoteProperty DeadlineTicks ([Diagnostics.Stopwatch]::GetTimestamp()-1)
Assert-G23 ((Invoke-LfoKnowledgeRetrieval $turn $plan).TimeoutOrigin -eq 'ARL_DEADLINE') 'Parent deadline'
# A slow controlled callback crosses the old ceiling. No real service needs to stall.
$fixtureReg=@{}
Register-LfoKnowledgeProvider $fixtureReg kkm @{bench=@('kkm')} {} @{
    KKM_SEARCH=@{TimeoutMs=45000;ValidateArguments={param($a) $true};Execute={
        param($request)
        Start-Sleep -Milliseconds 5100
        [pscustomobject]@{Status='PARTIAL';Hits=@();Omission='KKM_NO_FULLTEXT';Stores=@('DS')}
    }}
}
$slow=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $fixtureReg bench kkm kkm) $plan
Assert-G23 ($slow.Status -eq 'PARTIAL' -and $slow.Omission -eq 'KKM_NO_FULLTEXT' -and $slow.Stores -contains 'DS') 'Late partial lost'
if ($Live) {
    $settings=$reg.kkm.HostSettings.Clone()
    $settings.TrustedLegacyEndpoint=$settings.Endpoint='http://127.0.0.1:8097'
    $settings.KnowledgeScope='HOST_LAN_VPN'
    $reg=@{}
    Register-LfoKkmProvider $reg bench $settings
    $turn=New-LfoKnowledgeTurn $reg bench kkm kkm
    $cts=[Threading.CancellationTokenSource]::new()
    try {
        $turn | Add-Member NoteProperty CancellationToken $cts.Token
        $sw=[Diagnostics.Stopwatch]::StartNew()
        $cts.CancelAfter(150)
        $r=Invoke-LfoKnowledgeRetrieval $turn $plan
        Assert-G23 ($r.Status -eq 'CANCELLED' -and $turn.Dispatched -and $sw.ElapsedMilliseconds -lt 2000) 'Live cancellation'
        Write-Host "Cancelled after $($sw.ElapsedMilliseconds) ms"
    } finally { $cts.Dispose() }
    $r=Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $reg bench kkm kkm) $plan
    Assert-G23 ($r.Items.Count -and $r.Stores -contains 'K') 'Post-cancel service and store provenance'
}
Write-Host "PASS $script:checks G23 M06/UIx checks"
