# Shared data-only settings; bootstrap state and frozen contracts remain untouched.
. (Join-Path $PSScriptRoot 'LfoG2ModelConfig.ps1')
. (Join-Path $PSScriptRoot 'LfoModelControl.ps1')
. (Join-Path $PSScriptRoot 'LfoBuild.ps1')
. (Join-Path $PSScriptRoot 'LfoKkmProvider.ps1')
. (Join-Path $PSScriptRoot 'LfoKnowledgeProvider.ps1')
. (Join-Path $PSScriptRoot 'LfoPrivacy.ps1')
$script:LfoSampling=[ordered]@{
    temperature='Temperature';top_k='Top-k';top_p='Top-p';min_p='Min-p'
    repeat_penalty='Repeat penalty';presence_penalty='Presence penalty'
}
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
    $build=Get-LfoBuild $InstallState $RepositoryRoot
    $section='Knowledge Retrieval'
    AddEntry 'Knowledge.Enabled' $section $false 'bool' @() 'Live' 'Enable local planning and bounded offline retrieval. Independent of inference routing.'
    AddEntry 'Knowledge.Endpoint' $section '' 'endpoint' @() 'Live' 'Enabled section entry checks capabilities. F8 retries. Trusted legacy KKM receives a fixed Aristotle probe. Enter - to clear.'
    AddEntry 'Knowledge.Scope' $section 'HOST_ONLY' 'enum' @('HOST_ONLY','HOST_LAN_VPN') 'Live' 'HOST_ONLY requires loopback and local storage. HOST_LAN_VPN also authorizes sending search terms to the configured private service and reading network sources.'
    AddEntry 'Knowledge.TrustedLegacyEndpoint' $section '' 'endpoint' @() 'Live' 'Only for HOST_LAN_VPN. Repeat the exact API origin after verifying every legacy backend stays within authorized host/LAN/VPN scope. Enter - to revoke.'
    foreach ($branch in 'Wikipedia','Kiwix','Semantic','Calibre','Bibliotheca') {
        AddEntry ('Knowledge.'+$branch) $section ($branch -in @('Wikipedia','Kiwix')) 'bool' @() 'Live' ('Allow '+$branch+' retrieval when supported by KKM. Calibre supplies metadata only.')
    }
    foreach ($id in @($r.Keys | Where-Object {$_ -like 'Knowledge.*'})) { $r[$id].DisplayLabel=$id.Substring(10) }
    $r['Knowledge.Kiwix'].DisplayLabel='Kiwix native fulltext'
    $r['Knowledge.TrustedLegacyEndpoint'].DisplayLabel='Trusted legacy endpoint'
    $r['Knowledge.Endpoint'].DisplayLabel='KKM API endpoint'
    $r['Knowledge.Scope'].DisplayLabel='Knowledge Scope'
    foreach($field in 'InstalledRelease','Source','Environment','Worktree','ReleaseTag','ReleasePublishedUtc','InstalledAt','DistributionCommit'){
        AddEntry ('Services.'+$field) 'Services' $build.$field 'string' @() 'Managed' $build.Summary $false
    }
    $levels=@('OFF','LOW','MEDIUM','HIGH')
    $helpText='Global OFF disables every category. LOW uses rules, MEDIUM adds local CPU recognition, HIGH expands detection and can change meaning. INHERIT follows the global level. Misses are possible. Files and local memory remain unchanged. Detector errors block dispatch.'
    AddEntry 'Privacy.Mode' 'Privacy Advisor' 'OFF' 'enum' $levels 'Live' 'Pseudonymize delegated FRONTIER prompts locally. No anonymity guarantee.'
    $r['Privacy.Mode'].LongHelp=$helpText
    $r['Privacy.Mode'].DisplayLabel='Global mode'
    foreach($key in $script:LfoPrivacyCategories.Keys){
        $id='Privacy.'+$key
        $label=$script:LfoPrivacyCategories[$key]
        AddEntry $id 'Privacy Advisor' 'INHERIT' 'enum' (@('INHERIT')+$levels) 'Live' ($label+' sensitivity for authorized outbound context.')
        $r[$id].DisplayLabel=$label
        $r[$id].LongHelp=$label+'. '+$helpText
    }
    if ($runtimeVersion) {
        AddEntry 'Runtime.Version' 'Services' $runtimeVersion 'string' @() 'Managed' 'Runtime compatibility contract.' $false
        $r['Runtime.Version'].DisplayLabel='Runtime contract'
        $capability = if (!$g2Enabled) { 'Not admitted by the installation' }
            elseif ($InstallState.LFO.DefaultProfile -eq 'UMA') { 'Deterministic; NPU/reviewer reference requires runtime checks' }
            else { 'Deterministic CPU/GPU; D2B and semantic NOT_EVALUATED' }
        AddEntry 'Runtime.G2Capability' 'Epistemic' $capability 'string' @() 'Managed' 'Profile capability at installation; /epistemic status shows runtime admission.' $false
    }
    if ($hasL1M) {
        $meta = $BaseConfig.Metacognitive
        AddEntry 'Chat.Metacognitive.PreMode' 'Routing' $(if($meta.PreMode){$meta.PreMode}else{'OBSERVE'}) 'enum' @('OFF','OBSERVE','ACTIVE') 'Restart' 'PRE metacognitive routing.'
        AddEntry 'Chat.Metacognitive.PostMode' 'Routing' $(if($meta.PostMode){$meta.PostMode}else{'OBSERVE'}) 'enum' @('OFF','OBSERVE','ACTIVE') 'Restart' 'POST metacognitive routing.'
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
    AddEntry 'Context.Length' 'Inference' 'AUTO' 'auto-int' @('AUTO',256,1024,2048,4096,8192,16384,32768,65536,131072) 'Restart' 'Requested local main-model context window. AUTO requests up to 65536 with Knowledge Retrieval ON, otherwise the installed profile; explicit requests require model metadata and actual capacity checks.'
    $r['Context.Length'] | Add-Member -NotePropertyName Minimum -NotePropertyValue 256
    $r['Context.Length'] | Add-Member -NotePropertyName Maximum -NotePropertyValue 131072
    AddEntry 'Generation.TurnBudgetSec' 'Generation' $script:LfoDefaultTurnSeconds 'int' @(30,60,90,120,180) 'Restart' 'Standard turn time limit in seconds (4 to 180). Planning, retrieval, generation and recovery share this limit. Complex turns use 180 seconds. Thinking and Research keep their own budgets.'
    AddEntry 'Generation.MaxTokens' 'Generation' 'AUTO' 'auto-int' @('AUTO',16,128,256,512,1024,2048,4096,8192,16384,32768) 'Restart' 'Maximum output tokens per main-model answer or recovery/synthesis request. AUTO uses 32768 with Knowledge Retrieval ON, otherwise the device and operation base budget. Context budgeting can reduce the effective maximum.'
    $r['Generation.MaxTokens'] | Add-Member -NotePropertyName Minimum -NotePropertyValue 16
    $r['Generation.MaxTokens'] | Add-Member -NotePropertyName Maximum -NotePropertyValue 32768
    AddEntry 'Research.TurnBudget' 'Research' 'STANDARD' 'enum' @('STANDARD','300s') 'Restart' '300s cumulative turn for HUMAN and FRONTIER AI bias research. Memory and KKM are reference evidence only. Does not authorize lookup, extra calls, context or a higher output ceiling.'
    foreach($key in $script:LfoSampling.Keys){
        $id='Sampling.'+$key
        $kind=if($key -eq 'top_k'){'auto-int'}else{'number'}
        AddEntry $id 'Inference' 'AUTO' $kind @('AUTO',0,10,20,40,80) 'Live' 'Unset with KKM OFF keeps the original phase defaults. Explicit AUTO uses the model setting. Manual values override both.'
        $r[$id].DisplayLabel=$script:LfoSampling[$key]
    }
    $r['Sampling.top_k'] | Add-Member NoteProperty Minimum 0
    $r['Sampling.top_k'] | Add-Member NoteProperty Maximum ([int]::MaxValue)
    AddEntry 'Generation.ThinkingRecovery' 'Generation' $true 'bool' @() 'Restart' 'Thinking Recovery. Allow one local retry with Thinking OFF. Reserve a quarter of the time and output tokens.'
    AddEntry 'Generation.ThinkingBudgetSec' 'Generation' 120 'int' @(30,60,90,120,180,300,600) 'Restart' 'Shared Thinking turn budget in seconds, including retrieval and recovery (4 to 600).'
    AddEntry 'Generation.ThinkingMultiplier' 'Generation' '1x' 'enum' @('1x','1.5x','2x','4x','8x') 'Restart' 'Thinking only. Multiply the normal output ceiling for this operation and device. Context and explicit maximum still apply.'
    AddEntry 'Session.Think' 'Inference' $false 'bool' @() 'Live' 'Ollama thinking mode.'
    AddEntry 'Session.Route' 'Routing' 'AUTO' 'enum' @('AUTO','LOCAL','FRONTIER') 'Live' 'Route policy.'
    AddEntry 'Frontier.Provider' 'Routing' 'CODEX' 'enum' @('CODEX','DEEPSEEK') 'Live' 'Select the external provider; routing and authorized memory handoff remain unchanged. DEEPSEEK requires an account-bound API key (F6 / k in configuration). Native web depends on accepted model capability. No automatic fallback.'
    AddEntry 'Frontier.DeepSeekModel' 'Routing' 'deepseek-flash' 'enum' @('deepseek-flash','deepseek-v4-pro') 'Live' 'DeepSeek API model; independent of the installed local Ollama model.'
    AddEntry 'Frontier.DeepSeekReasoning' 'Routing' 'high' 'enum' @('none','low','high','max') 'Live' 'DeepSeek reasoning effort. none disables thinking; local thinking settings are unaffected.'
    AddEntry 'Frontier.DeepSeekMaxTokens' 'Routing' 8192 'auto-int' @('AUTO',2048,4096,8192,16384,32768) 'Live' 'DeepSeek completion budget including reasoning tokens; AUTO uses 8192. Shared FRONTIER timeout is Chat.CodexTimeoutSec.'
    $r['Frontier.DeepSeekMaxTokens'] | Add-Member -NotePropertyName Minimum -NotePropertyValue 16
    $r['Frontier.DeepSeekMaxTokens'] | Add-Member -NotePropertyName Maximum -NotePropertyValue 32768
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
    if ($runtimeVersion -cin @('v9.7.2','v9.7.2-dev','v9.7.3','v9.7.3-dev','v9.7.4','v9.7.4-dev')) {
        AddEntry 'Models.ControlTokenIsolation' 'Models' 'ON' 'enum' @('ON','OFF') 'Live' 'All model roles. ON rejects known control markers before dispatch. Native segment isolation unavailable. OFF preserves legacy rendering.'
        $r['Models.ControlTokenIsolation'].DisplayLabel='Control Token Isolation'
    }
    if ($runtimeVersion -cin @('v9.7.2-dev','v9.7.3-dev')) {
        AddEntry 'Models.G2.Variant' 'Models' 'A' 'enum' @('A','B','C') 'Restart' 'Isolated DEV semantic evaluation: A baseline, B main, C auxiliary.'
        AddEntry 'Models.G2.Arbitration' 'Models' 'LEGACY' 'enum' @('LEGACY','H0','H0-DIRECT') 'Restart' 'DEV only. H0 is the existing neural-review veto. H0-DIRECT is the deterministic POST-only candidate. Requires LOCAL. Does not enable intervention or memory.'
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
    # Keep phase overrides readable for existing profiles, outside the interactive menu.
    foreach ($phase in 'LocalGeneration','SynthesisGeneration') {
        foreach ($key in 'Temperature','PresencePenalty','NumPredictNormal','UmaNumPredictNormal') {
            if ($BaseConfig[$phase].ContainsKey($key)) {
                AddEntry "Chat.$phase.$key" Compatibility $BaseConfig[$phase][$key] $(if ($key -like '*Predict*') {'int'} else {'number'}) @() Restart 'Saved phase override.'
            }
        }
    }
    AddEntry 'Chat.CodexTimeoutSec' 'Routing' $BaseConfig.CodexTimeoutSec 'int' @() 'Restart' 'Timeout for authorized frontier calls in seconds.'
    AddEntry 'Chat.EFCM.Policy' EFCM AUTO enum @('AUTO','COMPACT','BALANCED','EXTENDED') Restart 'Automatic or fixed utilization of the model window. Explicit percentages take precedence.'
    AddEntry 'Chat.EFCM.Compression' EFCM $true bool @() Restart 'Compact the context without rewriting evidence.'
    AddEntry 'Chat.EFCM.Intensity' EFCM MEDIUM enum @('LOW','MEDIUM','HIGH') Restart 'LOW shortens labels. MEDIUM combines adjacent reference messages. HIGH also minimizes framing.'
    AddEntry 'Chat.EFCM.Deduplication' EFCM $true bool @() Restart 'Keep a single copy of identical context from the same source.'
    AddEntry 'Chat.EFCM.Utilization' EFCM AUTO auto-int @('AUTO',50,65,75,85,90,95,100) Restart 'Percentage of the physical window for input and output together. Safety checks always apply.'
    $r['Chat.EFCM.Utilization'] | Add-Member NoteProperty Minimum 1
    $r['Chat.EFCM.Utilization'] | Add-Member NoteProperty Maximum 100
    foreach ($key in 'Policy','Compression','Intensity','Deduplication','Utilization') {
        $r["Chat.EFCM.$key"].DisplayLabel=@{Policy='Context policy';Compression='Compression';Intensity='Compression intensity';Deduplication='Deduplication';Utilization='Utilization limit (%)'}[$key]
    }
    $memory=[ordered]@{
        Enabled='Executive memory and source recording'
        StructuredEnabled='SQLite'
        StructuredReadEnabled='L2 read'
        StructuredWriteEnabled='L2 write'
        SurrealEnabled='SurrealDB'
        L3ReadEnabled='L3 read'
        L3IndexEnabled='L3 write'
        ResearchEnabled='L4 Research (authorized project)'
    }
    foreach ($key in $memory.Keys) {
        $id="Chat.Memory.$key"
        $default=if ($BaseConfig.Memory.ContainsKey($key)) { [bool]$BaseConfig.Memory[$key] } else { $key -eq 'StructuredWriteEnabled' }
        AddEntry $id Memory $default bool @() Restart ($memory[$key]+'. Uses the configured local store and existing access permissions.')
        $r[$id].DisplayLabel=$memory[$key]
    }
    AddEntry 'Chat.AdaptiveRetrieval.Enabled' ARL $true bool @() Restart 'Adaptive evidence retrieval. OFF retains ordinary retrieval.'
    AddEntry 'Chat.AdaptiveRetrieval.MaxRounds' ARL (Get-LfoAdaptiveMaxRounds $BaseConfig.AdaptiveRetrieval) int @() Restart 'Maximum rounds per turn, 1 to 100.'
    $r['Chat.AdaptiveRetrieval.Enabled'].DisplayLabel='ARL'
    $r['Chat.AdaptiveRetrieval.MaxRounds'].DisplayLabel='Maximum rounds'
    $r['Epistemic.Mode'].DisplayLabel='G2/CES mode'
    foreach ($key in 'Enabled','IncludeRawText','IncludeMemorySnapshots') {
        AddEntry "Chat.ResearchLogging.$key" Research ([bool]$BaseConfig.ResearchLogging[$key]) bool @() Restart 'Research logging and retained evidence.'
    }
    AddEntry 'Chat.Frontier.MaxPromptChars' Routing $BaseConfig.Frontier.MaxPromptChars int @() Restart 'Maximum authorized outbound prompt length.'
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
    if ($Entry.Id -like 'Sampling.*' -and [string]$Value -eq 'AUTO') { return 'AUTO' }
    switch($Entry.Kind){
        'endpoint' {
            if ($Value -isnot [string] -or ($Value -and $Value -cnotmatch '\Ahttps?://(?:localhost|[0-9]{1,3}(?:\.[0-9]{1,3}){3}):[1-9][0-9]{0,4}/?\z')) { throw 'Use an HTTP(S) IP origin with an explicit port.' }
            if ($Value) {
                $uri=[uri]$Value
                if ($uri.Host -ne 'localhost' -and ($uri.HostNameType -ne 'IPv4' -or $uri.Host -notmatch '^(127\.|10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.)')) { throw 'Use a loopback, LAN or VPN address.' }
            }
            return $Value
        }
        'bool' {if($Value -isnot [bool]){throw 'Boolean required.'};return $Value}
        'enum' {if((($Entry.Id -like 'Privacy.*' -or $Entry.Id -cin @('Knowledge.Scope','Models.ControlTokenIsolation','Models.G2.Arbitration')) -and $Value -isnot [string]) -or $Value -cnotin $Entry.Choices){throw 'Unknown choice.'};return [string]$Value}
        'model' {if($Value -isnot [string]){throw 'Model id required'};Assert-LfoG2ModelId $Value;return [string]$Value}
        'auto-int' {
            if ($Value -is [string] -and $Value -ceq 'AUTO') { return 'AUTO' }
            if ($Value -isnot [string] -and $Value -isnot [int] -and $Value -isnot [long]) { throw 'AUTO or whole number required.' }
            $n=0
            if ([string]$Value -cnotmatch '\A[0-9]+\z' -or ![int]::TryParse([string]$Value,[ref]$n) -or $n -lt $Entry.Minimum -or $n -gt $Entry.Maximum) { throw ('AUTO or integer '+$Entry.Minimum+'..'+$Entry.Maximum+' required.') }
            return $n
        }
        'int' {
            $n=0
            if(-not [int]::TryParse([string]$Value,[ref]$n) -or $n -lt 0 -or $n -gt 10000000){throw 'Integer 0..10000000 required.'}
            if($Entry.Id -eq 'Generation.TurnBudgetSec' -and ($n -lt 4 -or $n -gt 180)){throw 'Standard turn budget requires 4 to 180 seconds.'}
            if($Entry.Id -eq 'Generation.ThinkingBudgetSec' -and ($n -lt 4 -or $n -gt 600)){throw 'Thinking budget requires 4 to 600 seconds.'}
            if($Entry.Id -match 'CodexTimeoutSec|HistoryMaxMessages|NumPredict|MaxChars|RecentTurns|MaxItems|ScanMaxTurns|MaxPending|NoteMaxChars|StateMaxChars' -and $n -eq 0){throw 'Positive integer required.'}
            return $n
        }
        'number' {
            $n=0.0
            if(-not [double]::TryParse([string]$Value,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$n) -or [double]::IsNaN($n) -or [double]::IsInfinity($n)){throw 'Finite number required (decimal point).'}
            if($Entry.Id -match 'Temperature' -and ($n -lt 0 -or $n -gt 2)){throw 'Temperature range 0..2.'}
            if($Entry.Id -in 'Sampling.top_p','Sampling.min_p' -and ($n -lt 0 -or $n -gt 1)){throw 'Probability range 0..1.'}
            if($Entry.Id -eq 'Sampling.repeat_penalty' -and $n -le 0){throw 'Repeat penalty must be positive.'}
            if($Entry.Id -match 'Presence_?Penalty' -and ($n -lt -2 -or $n -gt 2)){throw 'Presence penalty range -2..2.'}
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
        if ($p.Name -eq 'Chat.Metacognitive.ContextCompression' -and !$data.settings.PSObject.Properties['Chat.EFCM.Compression']) {
            $values['Chat.EFCM.Compression']=ConvertTo-LfoConfigurationValue $Registry['Chat.EFCM.Compression'] $p.Value
        }
        if (!$Registry.Contains($p.Name) -and $p.Name -match '^Chat\.(HistoryMaxMessages$|Metacognitive\.Context|LocalGeneration\.|SynthesisGeneration\.|HardGates\.|L4\.)') { continue }
        if ($p.Name -match '^Chat\.Memory\.(Recent|Retrieval|Compaction|Note|StateMax|ContextMax|Temperature|StructuredReadMax|L3ReadMax|L3TopicRules)') { continue }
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
    if ($Values['Models.G2.Arbitration'] -cin @('H0','H0-DIRECT') -and $Values['Models.G2.Variant'] -cnotin @('B','C')) {
        throw 'H0 requires an admitted DEV B or C review path.'
    }
    foreach($id in $Values.Keys){
        if(-not $Registry.Contains($id)){throw ('Unknown setting: '+$id)}
        $null=ConvertTo-LfoConfigurationValue $Registry[$id] $Values[$id]
    }
    if ($Registry.Contains('Context.Length') -and $Registry.Contains('Generation.MaxTokens')) {
        $ctx=ConvertTo-LfoConfigurationValue $Registry['Context.Length'] (Get-LfoConfigurationValue $Registry $Values 'Context.Length')
        $out=ConvertTo-LfoConfigurationValue $Registry['Generation.MaxTokens'] (Get-LfoConfigurationValue $Registry $Values 'Generation.MaxTokens')
        if ($ctx -is [int] -and $out -is [int] -and $out -ge $ctx) { throw 'Generation.MaxTokens must leave space for input in Context.Length.' }
    }
    if($Registry.Contains('Models.G2.Secondary1')){
        $slots=@(@(foreach($i in 1..3){Get-LfoConfigurationValue $Registry $Values ('Models.G2.Secondary'+$i)})|Where-Object {$_ -cne 'NONE'})
        if(@($slots|Group-Object|Where-Object Count -ne 1).Count){throw 'Duplicate secondary slot'}
    }
    if ($Values.ContainsKey('Chat.AdaptiveRetrieval.MaxRounds') -and ($Values['Chat.AdaptiveRetrieval.MaxRounds'] -lt 1 -or $Values['Chat.AdaptiveRetrieval.MaxRounds'] -gt 100)) { throw 'ARL requires 1 to 100 rounds.' }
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
function Set-LfoAnswerSampling($Options,$Values,[string]$Phase){
    $group=if($Phase -eq 'frontier_synthesis'){'SynthesisGeneration'}else{'LocalGeneration'}
    foreach($key in $script:LfoSampling.Keys){
        $id='Sampling.'+$key
        # Older installations may have explicitly saved different values per phase.
        if (!$Values.ContainsKey($id) -and (!$Values['Knowledge.Enabled'] -or $Values.ContainsKey("Chat.$group."+$key.Replace('_','')))) { continue }
        $Options.PSObject.Properties.Remove($key)
        if ($Values.ContainsKey($id) -and [string]$Values[$id] -cne 'AUTO') {
            $Options | Add-Member NoteProperty $key $Values[$id]
        }
    }
}
function Set-LfoChatConfiguration($Config,$Values){
    if (!$Config.EFCM) {
        $Config.EFCM=@{Policy='AUTO';Compression=$true;Intensity='MEDIUM';Deduplication=$true;Utilization='AUTO'}
    }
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
