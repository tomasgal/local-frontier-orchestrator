param([string]$Endpoint,[string]$Incompatible,[string]$Missing,[string]$Folder)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/src/LfoConfiguration.ps1"
. "$root/src/LfoConfigurationTui.ps1"
function Assert-Setting($Condition,$Label) { if (!$Condition) { throw $Label } }
$r=Get-LfoConfigurationRegistry (Import-PowerShellDataFile "$root/config/QwenChat.config.psd1") $null $root
$file=Join-Path $Folder ('settings-'+[guid]::NewGuid().ToString('N')+'.json')
try {
    $v=Read-LfoConfiguration $r $file
    Assert-Setting (!(New-LfoConfiguredKkmTurn $r $v) -and !$r['Knowledge.Enabled'].Default -and
        !$r['Knowledge.Endpoint'].Default -and $r['Knowledge.Scope'].Default -eq 'HOST_ONLY') 'Fresh disabled'
    Assert-Setting (!$r['Knowledge.TrustedLegacyEndpoint'].Default) 'Legacy trust must be opt-in'
    Save-LfoConfiguration $r @{'Session.Route'='AUTO'} $file
    $v=Read-LfoConfiguration $r $file
    Assert-Setting (!(New-LfoConfiguredKkmTurn $r $v) -and $v['Session.Route'] -eq 'AUTO') 'Legacy settings'
    $v['Knowledge.Endpoint']=$Missing
    $sw=[Diagnostics.Stopwatch]::StartNew()
    Assert-Setting ((Test-LfoKkmConnection $r $v) -notlike 'Connected*' -and $sw.ElapsedMilliseconds -lt 3000) 'Unavailable bound'
    $v['Knowledge.Endpoint']=$Incompatible
    Assert-Setting ((Test-LfoKkmConnection $r $v) -notlike 'Connected*') 'Incompatible accepted'
    $v['Knowledge.Endpoint']=$Endpoint
    $caps=@{}
    function Rows { Get-LfoConfigurationRows $r $v 'Knowledge Retrieval' $caps }
    Assert-Setting (@(Rows | Where-Object { $_.Dimmed -and $_.Apply -eq 'Untested' -and !$_.Editable }).Count -eq 5) 'Unprobed switches'
    $status=Test-LfoKkmConnection $r $v $caps
    $rows=@(Rows)
    Assert-Setting (@($rows | Where-Object Dimmed).Count -eq 3 -and $rows[4].Editable -and $rows[5].Editable) 'Native capabilities'
    Assert-Setting ((Move-LfoConfigurationRow $rows 5 1) -eq 5) 'Skip unavailable rows'
    if([Console]::IsInputRedirected){
        function Test-PlainKnowledge {
            $keys=[Collections.Generic.Queue[string]]::new()
            foreach($key in '5','t','7','5','q'){$keys.Enqueue($key)}
            function Read-Host { $keys.Dequeue() }
            $edited=Show-LfoConfigurationTui $r $v $file 'Knowledge Retrieval' -Session 6>$null
            Assert-Setting ($edited.ContainsKey('Knowledge.Wikipedia') -and !$edited['Knowledge.Wikipedia'] -and
                !$edited.ContainsKey('Knowledge.Semantic')) 'Plain mode locked and enabled switches'
        }
        Test-PlainKnowledge
        function Test-SectionProbe {
            $v['Knowledge.Enabled']=$true
            $script:checks=0
            function Test-LfoKkmConnection { $script:checks++; 'Checked' }
            $keys=[Collections.Generic.Queue[string]]::new()
            foreach($key in 'v','p','n','t','q'){$keys.Enqueue($key)}
            function Read-Host { $keys.Dequeue() }
            $null=Show-LfoConfigurationTui $r $v $file 'Knowledge Retrieval' -Session 6>$null
            Assert-Setting ($script:checks -eq 3) 'Expected entry, re-entry and manual retry only'
            $v.Remove('Knowledge.Enabled')
        }
        Test-SectionProbe
    }
    $v['Knowledge.Semantic']=$true
    Save-LfoConfiguration $r $v $file
    Assert-Setting ((Read-LfoConfiguration $r $file)['Knowledge.Semantic'] -and !$rows[6].Editable) 'Preserve disabled preference'
    $snapshot=$caps.Clone()
    foreach($key in 'Knowledge.Endpoint','Knowledge.Scope','Knowledge.TrustedLegacyEndpoint'){
        $caps=$snapshot.Clone()
        $old=$v[$key]
        $v[$key]=if($key -eq 'Knowledge.Scope'){'HOST_LAN_VPN'}else{$Missing}
        Assert-Setting (@(Rows | Where-Object Dimmed).Count -eq 5 -and !$caps.Count) "Invalidate $key"
        if($null -eq $old){$v.Remove($key)}else{$v[$key]=$old}
    }
    $caps=$snapshot.Clone()
    $v['Knowledge.Endpoint']=$Missing
    $null=Test-LfoKkmConnection $r $v $caps
    Assert-Setting (!$caps.Branches.Count -and @(Rows | Where-Object Apply -eq 'Unavailable').Count -eq 5) 'Failed probe retained cache'
    $v['Knowledge.Endpoint']=$Endpoint
    Assert-Setting ($status -like 'Connected*' -and !(New-LfoConfiguredKkmTurn $r $v)) "Probe $status"
    $v['Knowledge.Enabled']=$true
    foreach ($branch in 'Wikipedia','Kiwix','Semantic','Calibre','Bibliotheca') {
        foreach ($b in 'Wikipedia','Kiwix','Semantic','Calibre','Bibliotheca') { $v['Knowledge.'+$b]=$b -eq $branch }
        Save-LfoConfiguration $r $v $file
        $v=Read-LfoConfiguration $r $file
        $turn=New-LfoConfiguredKkmTurn $r $v
        $choices=$turn.Adapter.Operations.KKM_SEARCH.PlanArguments.branch.enum
        Assert-Setting ($choices.Count -eq 1 -and $choices[0] -ceq $branch.ToLowerInvariant()) 'Branch binding'
        $plan=@{provider='kkm';corpus='kkm';capability='KKM_SEARCH';arguments=@{query='Mars';limit=2;branch='outside'}}
        Assert-Setting ((Invoke-LfoKnowledgeRetrieval $turn $plan).Status -eq 'INVALID_PLAN' -and !$turn.Dispatched) 'Branch override'
        $plan.arguments.branch=$choices[0]
        $out=Invoke-LfoKnowledgeRetrieval $turn $plan
        if ($branch -in @('Wikipedia','Kiwix')) {
            Assert-Setting ($out.Items.Count -eq 2 -and $out.Stores -contains 'HOST' -and $out.Items[0].provenance.revision) "$branch $($out.Status)"
            if ($branch -eq 'Wikipedia') { Assert-Setting ($out.Omission -eq 'KKM_CANDIDATE') 'Candidate status' }
        } else { Assert-Setting ($out.Status -eq 'PARTIAL' -and !$out.Items.Count) 'Unsupported branch' }
        Write-Host "$branch $($out.Status) hits=$($out.Items.Count)"
    }
    . "$root/src/QwenMemory.ps1"
    . "$root/src/LfoProjectContext.ps1"
    function Get-MemoryContextData { @{Block='';Core='';RetrievedOldData='';State='';Pending=@()} }
    function Get-RecentConversationMessages { @() }
    function Add-LfoTurnPhase {}
    function Test-ExplicitMemoryIntentPrompt { $false }
    function Test-ExplicitCorrectionPrompt { $false }
    function Invoke-LfoProjectKnowledgePlan($Turn,$Query,$Policy,$MemoryRecords,$MemoryScope) {
        if ($MemoryRecords.Count) { throw 'Unexpected planner memory' }
        Invoke-LfoKnowledgePlanning $Turn $Query $Policy {
            [pscustomobject]@{message=@{content='{"capability":"KKM_SEARCH","arguments":{"branch":"kiwix","query":"Mars","limit":2}}'};done_reason='stop'}
        }
    }
    $v['Knowledge.Kiwix']=$true
    $v['Knowledge.Bibliotheca']=$false
    Start-LfoTurnContext 'Mars' (New-LfoConfiguredKkmTurn $r $v)
    Assert-Setting (!$script:LfoProject -and $script:LfoTurnContext.ProjectEvidence.Items.Count -eq 2) 'Non-project evidence binding'
    $v['Knowledge.Scope']='HOST_LAN_VPN'
    $v['Knowledge.TrustedLegacyEndpoint']=$Endpoint
    $v['Knowledge.Endpoint']='http://10.0.0.1:8097'
    Save-LfoConfiguration $r $v $file
    $saved=Read-LfoConfiguration $r $file
    Assert-Setting ($saved['Knowledge.TrustedLegacyEndpoint'] -ceq $Endpoint -and $saved['Knowledge.Endpoint'] -cne $Endpoint) 'Trust follows only the authorized origin'
    Assert-Setting ($saved['Knowledge.Scope'] -eq 'HOST_LAN_VPN' -and $saved['Session.Route'] -eq 'AUTO') 'Independent persistence'
    $v['Knowledge.Scope']='HOST_ONLY'
    Assert-Setting ((Test-LfoKkmConnection $r $v) -like 'HOST_ONLY*') 'Remote endpoint preflight'
    $v['Knowledge.Enabled']=$false
    Assert-Setting (!(New-LfoConfiguredKkmTurn $r $v)) 'Master disabled'
    Write-Host 'PASS fresh, upgrade, persistence, independent scope, manual connection and G11 selection'
} finally { if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file } }
