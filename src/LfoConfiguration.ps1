# Shared data-only settings; bootstrap state and frozen contracts remain untouched.
. (Join-Path $PSScriptRoot 'LfoG2ModelConfig.ps1')
. (Join-Path $PSScriptRoot 'LfoModelControl.ps1')
function Get-LfoConfigurationPath([string]$InstallRoot){Join-Path $InstallRoot 'config/user-settings.json'}
function Get-LfoConfigurationRegistry {
    param([hashtable]$BaseConfig,$InstallState,[string]$RepositoryRoot)
    $r=[ordered]@{}
    function AddEntry($id,$section,$value,$kind,$choices,$apply,$description,$editable=$true){
        $r[$id]=[pscustomobject]@{Id=$id;Section=$section;Default=$value;Kind=$kind;Choices=@($choices);Apply=$apply;Description=$description;LongHelp='';DisplayLabel=($id -replace '^(Chat\.|Epistemic\.|Session\.|Runtime\.|Services\.|Models\.)','');Editable=$editable}
    }
    $profile=Get-Content -LiteralPath (Join-Path $RepositoryRoot 'config/EpistemicProfile.json') -Raw -Encoding UTF8|ConvertFrom-Json
    $ep=Import-PowerShellDataFile -LiteralPath (Join-Path $RepositoryRoot 'config/EpistemicRegistry.psd1')
    $runtimeVersion = [string]$InstallState.LFO.RuntimeContract
    $hasL1M = $runtimeVersion -cmatch '^v9\.7\.[1-9][0-9]*(?:-|$)' -and
        (Test-Path -LiteralPath (Join-Path $RepositoryRoot 'src/LfoMetacognitiveRouting.ps1') -PathType Leaf)
    $g2Enabled = $InstallState.LFO.G2RuntimeEnabled -eq $true
    if ($runtimeVersion) {
        AddEntry 'Runtime.Version' 'Services' $runtimeVersion 'string' @() 'Managed' 'Installed runtime. This manager supports LFO v9.7.0 and later.' $false
        $capability = if (!$g2Enabled) { 'Not admitted by the installation' }
            elseif ($InstallState.LFO.DefaultProfile -eq 'UMA') { 'Deterministic; NPU/reviewer reference requires runtime checks' }
            else { 'Deterministic CPU/GPU; D2B and semantic NOT_EVALUATED' }
        AddEntry 'Runtime.G2Capability' 'Epistemic' $capability 'string' @() 'Managed' 'Profile capability at installation; /epistemic status shows runtime admission.' $false
    }
    if ($hasL1M) {
        $meta = $BaseConfig.Metacognitive
        AddEntry 'Chat.Metacognitive.PreMode' 'Routing' $(if($meta.PreMode){$meta.PreMode}else{'OBSERVE'}) 'enum' @('OFF','OBSERVE','ACTIVE') 'Restart' 'PRE metacognitive routing.'
        AddEntry 'Chat.Metacognitive.PostMode' 'Routing' $(if($meta.PostMode){$meta.PostMode}else{'OBSERVE'}) 'enum' @('OFF','OBSERVE','ACTIVE') 'Restart' 'POST metacognitive routing.'
        AddEntry 'Chat.Metacognitive.ContextPolicy' 'Memory' $(if($meta.ContextPolicy){$meta.ContextPolicy}else{'BASELINE'}) 'enum' @('BASELINE','FULL','COMPACT','VALIDATED','SEPARATED') 'Restart' 'Authority framing for local model requests.'
        AddEntry 'Chat.Metacognitive.ContextCompression' 'Memory' ([bool]$meta.ContextCompression) 'bool' @() 'Restart' 'Enable selective compression with SEPARATED context.'
        AddEntry 'Runtime.L1MCalibration' 'Routing' 'Frozen P143C observations' 'string' @() 'Managed' 'Separate Complexity and ExternalNeed dimensions; no numerical escalation threshold.' $false
    }
    AddEntry 'Epistemic.Mode' 'Epistemic' $profile.mode 'enum' @('OFF','OBSERVE','ADVISE','INTERVENE') 'Live' 'Observe, advise or intervene.'
    AddEntry 'Epistemic.InterventionPolicy' 'Epistemic' $profile.interventionPolicy 'enum' @('MINIMAL','STANDARD','CASCADE') 'Live' 'Only active in INTERVENE; maximum two corrective calls.'
    $r['Epistemic.InterventionPolicy'].DisplayLabel='Intervention policy'
    foreach($axis in @($ep.Axes.Keys|Sort-Object)){
        $prop=$profile.axes.PSObject.Properties[$axis];$level=if($prop){[string]$prop.Value}else{'OFF'}
        $count=@($ep.Detectors|Where-Object Axis -eq $axis).Count
        AddEntry ('Epistemic.Axis.'+$axis) 'Epistemic' $level 'enum' @('OFF','LOW','MEDIUM','HIGH') 'Live' ($ep.Axes[$axis]+'; registered detectors: '+$count)
        # Display names are derived from the canonical axis registry, not a second taxonomy.
        $r['Epistemic.Axis.'+$axis].DisplayLabel=($axis+' - '+[string]$ep.Axes[$axis])
    }
    foreach($d in @($ep.Detectors|Sort-Object Id)){
        $p=$profile.detectors.PSObject.Properties[$d.Id]
        AddEntry ('Epistemic.Detector.'+$d.Id) 'Epistemic' ([bool]($p -and $p.Value)) 'bool' @() 'Live' ($d.Axis+' / '+$d.Version)
    }
    AddEntry 'Session.Think' 'Inference' $false 'bool' @() 'Live' 'Ollama thinking mode.'
    AddEntry 'Session.Route' 'Routing' 'AUTO' 'enum' @('AUTO','LOCAL','FRONTIER') 'Live' 'Route policy.'
    AddEntry 'Session.Stream' 'Interface' 'AUTO' 'enum' @('AUTO','ON','OFF') 'Live' 'AUTO uses device-specific streaming default.'
    AddEntry 'Runtime.Device' 'Hardware' 'Auto' 'enum' @('Auto','CPU','GPU','UMA') 'Restart' 'Default runtime device; explicit -Device wins.'
    $priority=if($InstallState.LFO.DefaultPriority -in @('Normal','High','Realtime')){[string]$InstallState.LFO.DefaultPriority}else{'High'}
    AddEntry 'Runtime.Priority' 'Hardware' $priority 'enum' @('Normal','High','Realtime') 'Restart' 'Explicit -Priority wins.'
    foreach($device in @('CPU','GPU','UMA')){
        $name=$device+'Model'
        AddEntry ('Models.'+$device) 'Models' ([string]$InstallState.Ollama.$name) 'string' @() 'Provision' 'Installed alias; selection/pull reserved for model manager.' $false
    }
    $roles=Read-LfoG2ModelConfig $RepositoryRoot
    $inventory=Get-LfoG2ModelInventory ([string]$InstallState.Ollama.BaseUri)
    $available=@($inventory.Models)
    AddEntry 'Models.G2.Main' 'Models' $roles.Main 'model' (@('AUTO')+$available) 'Restart' 'AUTO uses the host profile; only listed installed Ollama models can be selected in this menu.'
    if ($runtimeVersion -cin @('v9.7.2','v9.7.2-dev')) {
        AddEntry 'Models.ControlTokenIsolation' 'Models' 'ON' 'enum' @('ON','OFF') 'Live' 'All model roles. ON rejects known control markers before dispatch. Native segment isolation unavailable. OFF preserves legacy rendering.'
        $r['Models.ControlTokenIsolation'].DisplayLabel='Control Token Isolation'
    }
    if ($runtimeVersion -ceq 'v9.7.2-dev') {
        AddEntry 'Models.G2.Variant' 'Models' 'A' 'enum' @('A','B','C') 'Restart' 'Isolated DEV semantic evaluation: A baseline, B main, C auxiliary.'
        AddEntry 'Models.G2.Auxiliary' 'Models' 'qwen3.5:4b' 'model' (@('NONE')+$available) 'Restart' 'C PRE and POST detector. Select an installed tag explicitly. NONE disables it. No fallback.'
        AddEntry 'Models.G2.KeepAlive' 'Models' '5m' 'enum' @('1m','5m','15m','30m') 'Restart' 'Ollama residency after a role call.'
        AddEntry 'Models.G2.UnloadAfter' 'Models' 'TTL' 'enum' @('TTL','ROLE') 'Restart' 'ROLE releases weights at each role boundary. TTL allows reuse.'
    }
    AddEntry 'Models.G2.Reviewer' 'Models' $roles.Reviewer 'model' (@('MAIN','NONE')+$available) 'Restart' 'MAIN reuses the main model. NONE disables reference review. Deterministic G2 works independently.'
    AddEntry 'Models.G2.Primary' 'Models' ([string]$roles.Primary.ModelId) 'string' @() 'Managed' 'SystemOne primary binding in G2Hybrid.config.psd1; model readiness is checked by inference.' $false
    $npuStatus=if($InstallState.LFO.DefaultProfile -in 'CPU','GPU'){'inactive'}else{'conditional'}
    $r['Models.G2.Primary'].DisplayLabel="G2.Primary (NPU $npuStatus)"
    $pool=@($roles.Secondaries|ForEach-Object {$_.ModelId})
    for($i=0;$i -lt 3;$i++){
        $v=if($i -lt $pool.Count){[string]$pool[$i]}else{'NONE'}
        AddEntry ('Models.G2.Secondary'+($i+1)) 'Models' $v 'enum' (@('NONE')+$pool) 'Restart' 'Select a configured secondary binding; runtime identity checks are mandatory.'
        $r['Models.G2.Secondary'+($i+1)].DisplayLabel="G2.Secondary$($i+1) (NPU $npuStatus)"
    }
    $i=0
    foreach($m in $roles.Catalog){
        $i++
        $isOllama=$m.Adapter -ceq 'OLLAMA_CHAT'
        $ready=$isOllama -and ([string]$m.ModelId -cin $available)
        $status=if($ready){'INSTALLED'}elseif($isOllama -and $inventory.Known){'NOT INSTALLED'}elseif($isOllama){'INVENTORY UNKNOWN'}else{'NPU - PROBE REQUIRED'}
        $id='Models.Catalog.'+$i
        AddEntry $id 'Models' $status 'string' @() 'Catalog' ([string]$m.Note) $false
        $r[$id].DisplayLabel=[string]$m.ModelId
        $r[$id]|Add-Member -NotePropertyName Dimmed -NotePropertyValue (!$ready)
    }
    AddEntry 'Services.Ollama' 'Services' ([string]$InstallState.Ollama.BaseUri) 'string' @() 'Provision' 'Bootstrap-managed endpoint.' $false
    AddEntry 'Services.SurrealDB' 'Services' ([string]$InstallState.SurrealDB.BaseUri) 'string' @() 'Provision' 'Bootstrap-managed endpoint.' $false
    foreach($name in @('ImportDirectory','ExportDirectory','MemoryDirectory')){
        AddEntry ('Services.'+$name) 'Services' ([string]$InstallState.LFO.$name) 'string' @() 'Provision' 'Bootstrap-managed path.' $false
    }
    foreach($key in @('HistoryMaxMessages','CodexTimeoutSec')){
        AddEntry ('Chat.'+$key) 'Inference' $BaseConfig[$key] 'int' @() 'Restart' 'Existing QwenChat setting.'
    }
    foreach($group in @('Memory','LocalGeneration','SynthesisGeneration','Frontier','ResearchLogging','L4','HardGates')){
        if(-not $BaseConfig.ContainsKey($group)){continue}
        $section=switch($group){'Memory'{'Memory'} 'ResearchLogging'{'Research'} 'L4'{'Memory'} 'HardGates'{'Routing'} 'Frontier'{'Routing'} default{'Inference'}}
        foreach($key in @($BaseConfig[$group].Keys|Sort-Object)){
            if($key -match 'Credential|Password|Token|Secret'){continue}
            $v=$BaseConfig[$group][$key]
            $kind=if($v -is [bool]){'bool'}elseif($v -is [int] -or $v -is [long]){'int'}elseif($v -is [double] -or $v -is [decimal]){'number'}elseif($v -is [string]){'string'}else{'complex'}
            $edit=($kind -in @('bool','int','number') -and $group -ne 'L4' -and $key -ne 'L0StageSourcesEnabled')
            $display=if($kind -eq 'complex'){'[structured value: repository managed]'}else{$v}
            AddEntry ('Chat.'+$group+'.'+$key) $section $display $kind @() $(if($edit){'Restart'}else{'Managed'}) ($group+'.'+$key+'; existing runtime parameter.') $edit
        }
    }
    $helpPath=Join-Path $RepositoryRoot 'config/ConfigurationHelp.json'
    if(Test-Path -LiteralPath $helpPath -PathType Leaf){
        $help=Get-Content -LiteralPath $helpPath -Raw -Encoding UTF8|ConvertFrom-Json
        foreach($id in $r.Keys){
            $entry=$r[$id];$h=$help.PSObject.Properties[$id]
            if($h){$entry.Description=[string]$h.Value[0];$entry.LongHelp=[string]$h.Value[1]}
        }
    }
    foreach($entry in $r.Values){
        if($entry.LongHelp){continue}
        if($entry.Id -match '^Chat\.(LocalGeneration|SynthesisGeneration)\..*NumPredict'){
            $entry.Description='Maximum generated token budget for the named generation path.'
            $entry.LongHelp='Normal/Think and UMA variants apply to their corresponding generation conditions. Higher budgets can increase latency and reduce available context. Actual output can stop earlier and is subject to runtime budgeting.'
        }elseif($entry.Id -match '^Chat\..*\.Temperature$'){
            $entry.Description='Sampling temperature for the named generation or memory path.'
            $entry.LongHelp='Lower values generally reduce sampling variability; higher values increase it. Temperature is not a factual-accuracy or bias score. Keep fixed in comparative experiments.'
        }else{$entry.LongHelp=$entry.Description}
    }
    return $r
}
function ConvertTo-LfoConfigurationValue($Entry,$Value){
    if(-not $Entry.Editable){throw 'Managed setting is read-only.'}
    switch($Entry.Kind){
        'bool' {if($Value -isnot [bool]){throw 'Boolean required.'};return $Value}
        'enum' {if(($Entry.Id -ceq 'Models.ControlTokenIsolation' -and $Value -isnot [string]) -or $Value -cnotin $Entry.Choices){throw 'Unknown choice.'};return [string]$Value}
        'model' {if($Value -isnot [string]){throw 'Model id required'};Assert-LfoG2ModelId $Value;return [string]$Value}
        'int' {
            $n=0
            if(-not [int]::TryParse([string]$Value,[ref]$n) -or $n -lt 0 -or $n -gt 10000000){throw 'Integer 0..10000000 required.'}
            if($Entry.Id -match 'CodexTimeoutSec|HistoryMaxMessages|NumPredict|MaxChars|RecentTurns|MaxItems|ScanMaxTurns|MaxPending|NoteMaxChars|StateMaxChars' -and $n -eq 0){throw 'Positive integer required.'}
            return $n
        }
        'number' {
            $n=0.0
            if(-not [double]::TryParse([string]$Value,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$n) -or [double]::IsNaN($n) -or [double]::IsInfinity($n)){throw 'Finite number required (decimal point).'}
            if($Entry.Id -match 'Temperature' -and ($n -lt 0 -or $n -gt 2)){throw 'Temperature range 0..2.'}
            if($Entry.Id -match 'PresencePenalty' -and ($n -lt -2 -or $n -gt 2)){throw 'Presence penalty range -2..2.'}
            return $n
        }
        default{throw 'Unsupported setting type.'}
    }
}
function Read-LfoConfiguration($Registry,[string]$Path){
    $values=@{}
    # Migrate in memory only. Explicit values below always win.
    if($Registry.Contains('Models.ControlTokenIsolation')){$values['Models.ControlTokenIsolation']=$Registry['Models.ControlTokenIsolation'].Default}
    if($Registry.Contains('Models.G2.Auxiliary')){$values['Models.G2.Auxiliary']=$Registry['Models.G2.Auxiliary'].Default}
    if(-not (Test-Path -LiteralPath $Path -PathType Leaf)){return $values}
    $data=Read-LfoUtf8Text $Path | ConvertFrom-Json
    if($data.schemaVersion -ne 1 -or $null -eq $data.settings){throw 'Unsupported configuration file.'}
    foreach($p in $data.settings.PSObject.Properties){
        if(-not $Registry.Contains($p.Name)){throw ('Unknown configuration setting: '+$p.Name)}
        $values[$p.Name]=ConvertTo-LfoConfigurationValue $Registry[$p.Name] $p.Value
    }
    return $values
}
function Get-LfoConfigurationValue($Registry,$Values,[string]$Id){
    if($Values.ContainsKey($Id)){return $Values[$Id]}
    return $Registry[$Id].Default
}
function Assert-LfoConfiguration($Registry,$Values){
    foreach($id in $Values.Keys){
        if(-not $Registry.Contains($id)){throw ('Unknown setting: '+$id)}
        $null=ConvertTo-LfoConfigurationValue $Registry[$id] $Values[$id]
    }
    if($Registry.Contains('Models.G2.Secondary1')){
        $slots=@(@(foreach($i in 1..3){Get-LfoConfigurationValue $Registry $Values ('Models.G2.Secondary'+$i)})|Where-Object {$_ -cne 'NONE'})
        if(@($slots|Group-Object|Where-Object Count -ne 1).Count){throw 'Duplicate secondary slot'}
    }
    if((Get-LfoConfigurationValue $Registry $Values 'Chat.Memory.StructuredReadEnabled') -and -not (Get-LfoConfigurationValue $Registry $Values 'Chat.Memory.StructuredEnabled')){throw 'Structured read requires structured memory.'}
    if((Get-LfoConfigurationValue $Registry $Values 'Chat.LocalGeneration.LeanReadPolicyEnabled') -and -not (Get-LfoConfigurationValue $Registry $Values 'Chat.LocalGeneration.CompactReadSchemaEnabled')){throw 'Lean read policy requires compact schema.'}
    if((Get-LfoConfigurationValue $Registry $Values 'Chat.LocalGeneration.LowerTrustL2EvidenceEnabled') -and -not (Get-LfoConfigurationValue $Registry $Values 'Chat.LocalGeneration.LeanReadPolicyEnabled')){throw 'Lower-trust evidence requires lean read policy.'}
}
function Save-LfoConfiguration($Registry,$Values,[string]$Path){
    Assert-LfoConfiguration $Registry $Values
    $payload=[ordered]@{schemaVersion=1;settings=[ordered]@{}}
    foreach($id in @($Values.Keys|Sort-Object)){$payload.settings[$id]=$Values[$id]}
    $dir=Split-Path -Parent $Path
    $null=New-Item -ItemType Directory -Force -Path $dir
    $temp=Join-Path $dir ('.settings-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try{
        [IO.File]::WriteAllText($temp,($payload|ConvertTo-Json -Depth 8),([Text.UTF8Encoding]::new($false,$true)))
        if([IO.File]::Exists($Path)){
            # Windows PowerShell 5.1 can marshal $null as an empty string.
            # Use a unique real backup path for atomic replacement.
            $backup=$temp+'.bak'
            [IO.File]::Replace($temp,$Path,$backup)
            if([IO.File]::Exists($backup)){[IO.File]::Delete($backup)}
        }else{[IO.File]::Move($temp,$Path)}
    }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
}
function Set-LfoChatConfiguration($Config,$Values){
    foreach($id in $Values.Keys){
        if($id -notlike 'Chat.*'){continue}
        $parts=$id.Split('.')
        if($parts.Count -eq 2){$Config[$parts[1]]=$Values[$id]}
        elseif($parts.Count -eq 3){
            if (!$Config.ContainsKey($parts[1])) { $Config[$parts[1]] = @{} }
            $Config[$parts[1]][$parts[2]]=$Values[$id]
        }
    }
}
function Set-LfoEpistemicConfiguration($Controller,$Values){
    if($null -eq $Controller){return}
    if($Values.ContainsKey('Epistemic.Mode')){$Controller.Mode=$Values['Epistemic.Mode']}
    if($Values.ContainsKey('Epistemic.InterventionPolicy')){$Controller.InterventionPolicy=$Values['Epistemic.InterventionPolicy']}
    foreach($axis in @($Controller.Axes.Keys)){
        $id='Epistemic.Axis.'+$axis
        if($Values.ContainsKey($id)){$Controller.Axes[$axis]=$Values[$id]}
    }
    foreach($det in @($Controller.Modules.Keys)){
        $id='Epistemic.Detector.'+$det
        if($Values.ContainsKey($id)){$Controller.Modules[$det].Enabled=$Values[$id]}
    }
}
