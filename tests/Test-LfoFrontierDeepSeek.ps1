# PS5.1 offline; no API call, no installed configuration or memory mutation.
param([switch]$Privacy)
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) { throw 'Use Windows PowerShell 5.1' }
$root=Split-Path -Parent $PSScriptRoot
$script:checks=0
function Check([bool]$Ok,[string]$Label) { if (!$Ok) {throw $Label}; $script:checks++ }
function Reject([scriptblock]$Action,[string]$Expected) {
    $message=$null; try { $null=& $Action } catch {$message=$_.Exception.Message}
    Check ($message -and $message.Contains($Expected)) ('Expected rejection: '+$Expected+'; got '+$message)
}
$asts=@{}
foreach ($file in 'LfoDeepSeekProvider','LfoConfiguration','LfoConfigurationTui','QwenChat','QwenMemory','LfoTurnTelemetry') {
    $tokens=$null; $errors=$null
    $asts[$file]=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root ('src/'+$file+'.ps1')),[ref]$tokens,[ref]$errors)
    Check (!$errors.Count) ('Parse '+$file+': '+($errors -join ';'))
}
. (Join-Path $root 'src/LfoConfiguration.ps1')
. (Join-Path $root 'src/LfoConfigurationTui.ps1')
. (Join-Path $root 'src/LfoDeepSeekProvider.ps1')
. (Join-Path $root 'src/LfoTurnTelemetry.ps1')
foreach ($file in 'QwenChat','QwenMemory') {
    $wanted=if($file -eq 'QwenChat'){@('Get-LfoLocalModelLabel','Get-LfoFrontierSelection','Invoke-DeepSeekReadOnly','Invoke-LfoFrontierHandoff','Get-LfoProviderFailureReason')}else{@('Add-LfoL0StageSource','Add-LfoRuntimeDiagnostic')}
    foreach($name in $wanted) {
        $fn=@($asts[$file].EndBlock.Statements|Where-Object {$_ -is [Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -ceq $name})
        Check ($fn.Count -eq 1) ('Function '+$name)
        . ([scriptblock]::Create($fn[0].Extent.Text))
    }
}
$script:Config=Import-PowerShellDataFile (Join-Path $root 'config/QwenChat.config.psd1')
$state=[pscustomobject]@{LFO=[pscustomobject]@{};Ollama=[pscustomobject]@{};SurrealDB=[pscustomobject]@{}}
$reg=Get-LfoConfigurationRegistry $script:Config $state $root
Check ($reg['Frontier.Provider'].Default -ceq 'CODEX') 'Legacy provider default'
Check ((Format-LfoConfigurationDisplayValue $reg['Session.Route'] 'LOCAL') -ceq 'LOCAL ONLY' -and (Format-LfoConfigurationDisplayValue $reg['Session.Route'] 'AUTO') -ceq 'AUTO' -and (Format-LfoConfigurationDisplayValue $reg['Session.Route'] 'FRONTIER') -ceq 'FRONTIER') 'Route display labels preserve persisted IDs'
Check ((ConvertTo-LfoConfigurationValue $reg['Session.Route'] 'LOCAL') -ceq 'LOCAL' -and (Get-LfoConfigurationHint $reg['Session.Route'] $true 1).Action -match 'AUTO / LOCAL ONLY / FRONTIER') 'Local-only help and unchanged internal contract'
$script:LfoUserSettings=@{}
Check ((Get-LfoFrontierSelection).Provider -ceq 'CODEX') 'Legacy settings'
$selected=@{'Frontier.Provider'='DEEPSEEK';'Frontier.DeepSeekModel'='deepseek-v4-pro';'Frontier.DeepSeekReasoning'='max';'Frontier.DeepSeekMaxTokens'=16384}
Assert-LfoConfiguration $reg $selected
foreach ($bad in @(@{'Frontier.Provider'='UNKNOWN'},@{'Frontier.DeepSeekModel'='deepseek-chat'},@{'Frontier.DeepSeekReasoning'='medium'},@{'Frontier.DeepSeekMaxTokens'=32769},@{'Frontier.DeepSeekMaxTokens'=0},@{'Frontier.APIKey'='fixture'})) {
    $caught=$false; try {Assert-LfoConfiguration $reg $bad} catch {$caught=$true}; Check $caught 'Invalid profile or secret setting rejected'
}
$temp=Join-Path ([IO.Path]::GetTempPath()) ('lfo-frontier-'+[guid]::NewGuid().ToString('N'))
try {
    $path=Join-Path $temp 'user-settings.json'
    Save-LfoConfiguration $reg $selected $path
    $script:LfoUserSettings=Read-LfoConfiguration $reg $path
    $sel=Get-LfoFrontierSelection
    Check ($sel.Provider -ceq 'DEEPSEEK' -and $sel.Model -ceq 'deepseek-v4-pro' -and $sel.Effort -ceq 'max' -and $sel.MaxTokens -eq 16384) 'Profile roundtrip'
} finally {if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Recurse -Force}}
$script:LfoUserSettings=@{'Frontier.Provider'='DEEPSEEK'}
$sel=Get-LfoFrontierSelection
Check ($sel.Model -ceq 'deepseek-flash' -and $sel.Effort -ceq 'high' -and $sel.MaxTokens -eq 8192) 'Minimal opt-in defaults'
$task='Z'+[char]0x017E+[char]0x00F4+"`nTask"
foreach($effort in 'none','low','high','max') {
    $req=New-LfoDeepSeekRequest $task 'deepseek-flash' $effort
    Check ($req.messages.Count -eq 2 -and $req.messages[1].content -ceq $task -and $req.messages[0].role -ceq 'system') 'Exact authorized user payload'
    Check ($req.thinking.type -ceq $(if($effort -eq 'none'){'disabled'}else{'enabled'}) -and $req.reasoning_effort -ceq $effort) 'Effort mapping'
    Check (!$req.stream -and !$req.Contains('tools') -and !$req.Contains('tool_choice') -and $req.max_tokens -eq 8192) 'No tools; bounded nonstreaming request'
}
$script:answer=" raw`nanswer "
function New-FixtureResponse([string]$Finish='stop',[string]$Content=$script:answer) {
    [pscustomobject]@{id='fixture-1';model='deepseek-flash';choices=@([pscustomobject]@{finish_reason=$Finish;message=[pscustomobject]@{role='assistant';content=$Content;reasoning_content='private reasoning fixture'}});usage=[pscustomobject]@{prompt_tokens=23;completion_tokens=17}}
}
$r=ConvertFrom-LfoDeepSeekResponse (New-FixtureResponse) 'deepseek-flash' 'high'
Check ($r.Success -and $r.Text -ceq $script:answer -and $r.Metadata.returned_model -ceq 'deepseek-flash' -and $r.Metadata.prompt_tokens -eq 23 -and $r.Metadata.completion_tokens -eq 17) 'Exact content and token usage'
Check (($r|ConvertTo-Json -Depth 8) -notmatch 'private reasoning fixture') 'No hidden reasoning passed or logged'
foreach($finish in 'length','content_filter','tool_calls','aborted','insufficient_system_resource') {
    $r=ConvertFrom-LfoDeepSeekResponse (New-FixtureResponse $finish) 'deepseek-flash' 'high'
    Check (!$r.Success -and $null -eq $r.Text -and $r.Metadata.finish_reason -ceq $finish) ('Reject '+$finish)
}
foreach($blank in '',' ','-') {Check (!(ConvertFrom-LfoDeepSeekResponse (New-FixtureResponse 'stop' $blank) 'deepseek-flash' 'high').Success) 'Reject empty/sentinel'}
Check (!(ConvertFrom-LfoDeepSeekResponse @{} 'deepseek-flash' 'high').Success) 'Reject missing choice'
Check ((Get-LfoDeepSeekWebCapability 'deepseek-flash').Supported -and (Get-LfoDeepSeekWebCapability 'deepseek-flash').Enabled -and !(Get-LfoDeepSeekWebCapability 'deepseek-v4-pro').Supported -and !(Get-LfoDeepSeekWebCapability 'deepseek-v4-pro').Enabled) 'Accepted Flash web enabled by default; Pro unsupported'
Check ((Get-LfoFrontierSelection).WebEnabled) 'Production selection enables accepted Flash web'
# Retain the no-web comparator as a test-only override, not a runtime setting.
function Test-LfoDeepSeekWebAccepted { return $false }
$webRequest=New-LfoDeepSeekRequest $task 'deepseek-flash' 'high' 2048 $true
Check (($webRequest.tools.type -join ',') -ceq 'deepseek_web_search,deepseek_read_url' -and $webRequest.messages[1].content -ceq $task -and !$webRequest.Contains('tool_choice')) 'Native web tool declaration and exact authorized payload'
Reject {New-LfoDeepSeekRequest $task 'deepseek-v4-pro' 'high' 2048 $true} 'DEEPSEEK_WEB_UNSUPPORTED_MODEL'
$webText='A'+[char]::ConvertFromUtf32(0x1F600)+'B'
$fixture=New-FixtureResponse 'stop' $webText
$fixture.usage|Add-Member -NotePropertyName completion_tokens_details -NotePropertyValue ([pscustomobject]@{reasoning_tokens=10})
$fixture.usage|Add-Member -NotePropertyName server_tool_use -NotePropertyValue ([pscustomobject]@{tool_search=1;tool_fetch=1})
$fixture.choices[0].message|Add-Member -NotePropertyName server_tool_calls -NotePropertyValue @([pscustomobject]@{reasoning_content='private step fixture';calls=@([pscustomobject]@{type='deepseek_read_url';kind='read_link';status='completed';page=[pscustomobject]@{url='https://example.com/';title='Example'};signature='encrypted fixture signature'},[pscustomobject]@{type='deepseek_web_search';kind='search';status='failed';error=@{code='fixture'}})})
$fixture.choices[0].message|Add-Member -NotePropertyName annotations -NotePropertyValue @(
    [pscustomobject]@{type='url_citation';url_citation=[pscustomobject]@{url='https://example.com/';title='Example';start_index=1;end_index=3}},
    [pscustomobject]@{type='url_citation';url_citation=[pscustomobject]@{url='https://unmatched.example/';title='Not matched';start_index=0;end_index=1}},
    [pscustomobject]@{type='url_citation';url_citation=[pscustomobject]@{url='https://example.com/';title='Bad offset';start_index=0;end_index=4}})
$webResult=ConvertFrom-LfoDeepSeekResponse $fixture 'deepseek-flash' 'high' 2048 $true
Check ($webResult.Success -and $webResult.Text -ceq $webText -and $webResult.Metadata.web.state -ceq 'PARTIAL' -and $webResult.Metadata.web.evidence_status -ceq 'OBSERVED') 'Successful access plus failed search explicitly distinguished'
Check ($webResult.Metadata.web.citations.Count -eq 2 -and $webResult.Metadata.web.citations[0].source_matched -and !$webResult.Metadata.web.citations[1].source_matched -and $webResult.Metadata.web.omitted -eq 1 -and $webResult.Metadata.web.citations[0].offset_unit -ceq 'UNICODE_CODE_POINT') 'Unicode offsets; unmatched citation not treated as source evidence'
Check (($webResult|ConvertTo-Json -Depth 12) -notmatch 'private reasoning fixture|private step fixture|encrypted fixture signature') 'No hidden reasoning or signature in persisted metadata'
Check ($webResult.Metadata.reasoning_tokens -eq 10 -and $webResult.Metadata.requested_max_tokens -eq 2048 -and $null -eq $webResult.Metadata.visible_output_tokens -and !$webResult.Metadata.budget_exhausted) 'Budget and reasoning telemetry without invented visible token count'
Check (!(ConvertFrom-LfoDeepSeekResponse $fixture 'deepseek-flash' 'high' 2048 $false).Success) 'Unexpected web tool metadata rejected when tools disabled'
$failed=New-FixtureResponse
$failed.choices[0].message|Add-Member -NotePropertyName server_tool_calls -NotePropertyValue @([pscustomobject]@{calls=@([pscustomobject]@{type='deepseek_web_search';kind='search';status='failed'})})
$failedResult=ConvertFrom-LfoDeepSeekResponse $failed 'deepseek-flash' 'high' 2048 $true
Check ($failedResult.Success -and $failedResult.Metadata.web.state -ceq 'FAILED' -and $failedResult.Metadata.web.evidence_status -ceq 'REQUESTED') 'Failed search not observed access'
$unused=ConvertFrom-LfoDeepSeekResponse (New-FixtureResponse) 'deepseek-flash' 'high' 2048 $true
Check ($unused.Success -and $unused.Metadata.web.state -ceq 'NOT_USED' -and $unused.Metadata.web.evidence_status -ceq 'NONE' -and $null -eq $unused.Metadata.reasoning_tokens) 'Tools requested but not used; missing count unknown'
$apiError=ConvertFrom-LfoDeepSeekResponse @{error=@{message='secret error fixture'};usage=@{prompt_tokens=23;completion_tokens=17;completion_tokens_details=@{reasoning_tokens=17}}} 'deepseek-flash' 'high' 2048 $true
Check (!$apiError.Success -and $apiError.Error -ceq 'DEEPSEEK_API_ERROR_BODY' -and $apiError.Metadata.reasoning_tokens -eq 17 -and $null -eq $apiError.Metadata.budget_exhausted -and ($apiError|ConvertTo-Json -Depth 12) -notmatch 'secret error fixture') 'HTTP 200 API error; usage retained; raw error discarded'
$limited=ConvertFrom-LfoDeepSeekResponse (New-FixtureResponse 'length') 'deepseek-flash' 'high' 1024 $false
Check (!$limited.Success -and $limited.Metadata.budget_exhausted -and $limited.Metadata.requested_max_tokens -eq 1024 -and $null -eq $limited.Text) 'Length failure retains requested budget and exhaustion'

# The real HTTP adapter runs against a local PowerShell function, never the network.
$script:httpCalls=0;$script:codexCalls=0;$script:synthCalls=0;$script:mode='ok'
function Invoke-RestMethod {
    param($Uri,$Method,$Headers,$ContentType,$Body,$TimeoutSec,$MaximumRedirection,[switch]$UseBasicParsing,$ErrorAction)
    $script:httpCalls++
    Check ($Uri -ceq 'https://api.deepseek.com/chat/completions' -and $Method -ceq 'Post' -and $MaximumRedirection -eq 0 -and $TimeoutSec -eq 30 -and $UseBasicParsing) 'Fixed HTTPS transport'
    Check ($Headers.Authorization -ceq 'Bearer fixture-only-key' -and $ContentType -ceq 'application/json; charset=utf-8') 'Auth header and UTF8 content type'
    $script:request=[Text.Encoding]::UTF8.GetString([byte[]]$Body)|ConvertFrom-Json
    if ($script:mode -eq 'http-error') {throw 'fixture-only-key must never be logged'}
    if ($script:mode -eq 'length') {return (New-FixtureResponse 'length')}
    if ($script:mode -eq 'web') {return $script:fixture}
    return (New-FixtureResponse)
}
function Invoke-CodexReadOnly($Prompt) { $script:codexCalls++; $script:codexPayload=$Prompt; return 'Codex fixture' }
function Get-LfoTurnMemoryBlock {return 'authorized memory'}
function Get-RecentConversationText {param([switch]$ExcludeLastUser) return 'authorized recent'}
function Invoke-QwenSynthesis($OriginalPrompt,$FrontierResult) {
    $script:synthCalls++; $script:synthInput=$FrontierResult
    if ($script:mode -eq 'synthesis-error') {throw 'fixture synthesis unavailable'}
    return [pscustomobject]@{done_reason='stop';message=@{content='Synthesized'}}
}
function Show-QwenThinking {}
function Get-CleanQwenContent($Response) {return $Response.message.content}
function ConvertFrom-QwenStructuredContent($Text) {return [pscustomobject]@{Success=$true;Answer=$Text;MemoryNote=$null;MemoryOps=@()}}
function Test-QwenInvalidFinalAnswer {return $false}
function Test-UnfinishedSynthesis {return $false}
$script:LfoProject=$null;$script:LfoP143Session=$null;$script:LfoP144Session=$null
$script:L0StageSourcesEnabled=$true;$script:LfoStreamShownPrefix='';$script:Model='local-fixture';$CodexTimeoutSec=30
function Run-Handoff([string[]]$Clauses=@()) {
    Start-LfoTurnTelemetry
    $script:stages=New-Object 'System.Collections.Generic.List[object]'
    $script:errors=New-Object 'System.Collections.Generic.List[object]'
    $script:execution=[ordered]@{outcome='SUCCEEDED';cause_category='NONE';reason=$null}
    Invoke-LfoFrontierHandoff $task $script:fixtureAnchor $null $script:execution $script:errors $script:stages $Clauses
}
$previousKey=[Environment]::GetEnvironmentVariable('DEEPSEEK_API_KEY','Process')
$credRoot=Join-Path ([IO.Path]::GetTempPath()) ('lfo-frontier-credentials-'+[guid]::NewGuid().ToString('N'))
$script:LfoUserSettingsPath=Join-Path $credRoot 'config/user-settings.json'
$credentialPath=Get-LfoDeepSeekCredentialPath $script:LfoUserSettingsPath
try {
    # Synthetic key only; the adapter must ignore even a process environment key.
    [Environment]::SetEnvironmentVariable('DEEPSEEK_API_KEY','fixture-env-must-not-be-used','Process')
    Reject {Invoke-DeepSeekReadOnly $task $sel} 'DEEPSEEK_API_KEY_MISSING'
    Check ($script:httpCalls -eq 0) 'Missing key does not call network or fall back to env'
    $checkSettings=@{'Frontier.Provider'='DEEPSEEK';'Session.Route'='FRONTIER'}
    Check ((Get-LfoConfigurationCheckStatus $reg $checkSettings $script:LfoUserSettingsPath) -match '^Check failed: DeepSeek key MISSING') 'F9 detects missing key despite legacy process env'
    $checkSettings['Session.Route']='LOCAL'
    Check ((Get-LfoConfigurationCheckStatus $reg $checkSettings $script:LfoUserSettingsPath) -match 'DeepSeek key MISSING.*LOCAL ONLY available') 'F9 warns without invalidating local-only operation'
    $checkSettings['Frontier.Provider']='CODEX'
    Check ((Get-LfoConfigurationCheckStatus $reg $checkSettings $script:LfoUserSettingsPath) -match 'DeepSeek not selected') 'F9 does not require DeepSeek for Codex'
    $checkSettings['Frontier.Provider']='DEEPSEEK'
    $checkSettings['Session.Route']='AUTO'
    [Environment]::SetEnvironmentVariable('DEEPSEEK_API_KEY',$null,'Process')
    $secret=ConvertTo-SecureString 'fixture-only-key' -AsPlainText -Force
    try {Save-LfoDeepSeekCredential $credentialPath $secret} finally {$secret.Dispose()}
    Check ((Get-LfoConfigurationCheckStatus $reg $checkSettings $script:LfoUserSettingsPath) -ceq 'Configuration valid; DeepSeek key READABLE (API not tested).') 'F9 confirms DPAPI readability without API authentication claim'
    Check ($script:httpCalls -eq 0) 'F9 made no paid provider calls'
    $serialized=[IO.File]::ReadAllText($credentialPath)
    Check ($serialized -notmatch 'fixture-only-key' -and ($serialized|ConvertFrom-Json).schemaVersion -eq 1) 'DPAPI credential persisted without plaintext'
    Check ($null -eq [Environment]::GetEnvironmentVariable('DEEPSEEK_API_KEY','Process')) 'Credential not injected into process environment'
    # Reopening F6 and pressing Enter must retain a readable credential without prompting for a replacement.
    $kept=& {
        function Read-Host { param([string]$Prompt,[switch]$AsSecureString); if($AsSecureString){throw 'Unexpected key-entry prompt'}; return '' }
        Show-LfoDeepSeekCredentialMenu $script:LfoUserSettingsPath
    }
    Check ($kept -ceq 'DeepSeek credential already stored and readable; unchanged (API not tested).') 'Existing credential is informational and reusable'
    Check ([IO.File]::ReadAllText($credentialPath) -ceq $serialized -and $script:httpCalls -eq 0) 'Keep leaves exact encrypted envelope unchanged; no API call'
    # A fresh Windows PowerShell process reads the same DPAPI envelope under CurrentUser.
    $probe=Join-Path $credRoot 'probe.ps1'
    $probeText=@'
param([string]$Provider,[string]$CredentialPath)
$ErrorActionPreference='Stop'
. $Provider
if([Environment]::GetEnvironmentVariable('DEEPSEEK_API_KEY','Process')){throw 'Unexpected subprocess environment key'}
$s=Read-LfoDeepSeekCredential $CredentialPath
try{if(([Management.Automation.PSCredential]::new('fixture',$s)).GetNetworkCredential().Password -cne 'fixture-only-key'){throw 'DPAPI restart mismatch'}}finally{$s.Dispose()}
'@
    [IO.File]::WriteAllText($probe,$probeText,[Text.UTF8Encoding]::new($false))
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $probe -Provider (Join-Path $root 'src/LfoDeepSeekProvider.ps1') -CredentialPath $credentialPath
    Check ($LASTEXITCODE -eq 0) 'Credential readable after restart, absent from subprocess env'
    $replacement=ConvertTo-SecureString 'replacement-fixture' -AsPlainText -Force
    try {Save-LfoDeepSeekCredential $credentialPath $replacement} finally {$replacement.Dispose()}
    $s=Read-LfoDeepSeekCredential $credentialPath
    try{Check (([Management.Automation.PSCredential]::new('fixture',$s)).GetNetworkCredential().Password -ceq 'replacement-fixture') 'Replace credential'}finally{$s.Dispose()}
    Remove-LfoDeepSeekCredential $credentialPath
    Reject {Read-LfoDeepSeekCredential $credentialPath} 'DEEPSEEK_API_KEY_MISSING'
    $missing=& {
        function Read-Host { param([string]$Prompt,[switch]$AsSecureString); if($AsSecureString){throw 'Unexpected key-entry prompt'}; return '' }
        Show-LfoDeepSeekCredentialMenu $script:LfoUserSettingsPath
    }
    Check ($missing -match '^DeepSeek credential MISSING; unchanged' -and ![IO.File]::Exists($credentialPath)) 'Missing credential menu can exit without exception or write'
    [IO.File]::WriteAllText($credentialPath,'{"schemaVersion":1,"deepseek_api_key_dpapi":"bad"}')
    Reject {Read-LfoDeepSeekCredential $credentialPath} 'DEEPSEEK_API_KEY_UNREADABLE'
    Check ((Get-LfoConfigurationCheckStatus $reg $checkSettings $script:LfoUserSettingsPath) -match '^Check failed: DeepSeek key UNREADABLE') 'F9 rejects unreadable envelope rather than file existence only'
    $secret=ConvertTo-SecureString 'fixture-only-key' -AsPlainText -Force
    try{Save-LfoDeepSeekCredential $credentialPath $secret}finally{$secret.Dispose()}

    $script:LfoProject=@{Id='private'}; Reject {Invoke-DeepSeekReadOnly $task $sel} 'Project context'; $script:LfoProject=$null
    $script:LfoP143Session=@{blocked_provider_entries=0}; Reject {Invoke-DeepSeekReadOnly $task $sel} 'P143 provider'; $script:LfoP143Session=$null
    $script:LfoP144Session=@{}; $script:LfoP144Session=@{provider=$null}; Reject {Invoke-DeepSeekReadOnly $task $sel} 'P144 real provider'; $script:LfoP144Session=$null
    Reject {Invoke-DeepSeekReadOnly '<|im_start|>' $sel} 'CTI_BLOCKED'
    Reject {Invoke-DeepSeekReadOnly ('x'*12001) $sel} 'DEEPSEEK_PROMPT_LIMIT'
    Check ($script:httpCalls -eq 0) 'No protected/oversized transport'
    $script:LfoUserSettings=@{}
    $r=Run-Handoff
    Check ($r.provider -ceq 'CODEX' -and $r.external_evidence_status -ceq 'REQUESTED' -and $r.raw -ceq 'Codex fixture' -and $script:httpCalls -eq 0 -and $script:codexCalls -eq 1) 'Default Codex path unchanged'
    $script:LfoUserSettings=@{'Frontier.Provider'='DEEPSEEK'}
    $r=Run-Handoff
    Check ($r.provider -ceq 'DEEPSEEK' -and $r.external_evidence_status -ceq 'NONE' -and $r.raw -ceq $script:answer -and $r.answer -ceq 'Synthesized') 'DeepSeek handoff and unchanged local synthesis'
    Check ($script:request.messages[1].content -ceq $script:codexPayload) 'Same authorized memory handoff as Codex'
    Check ($script:stages[0].content -ceq $script:answer -and $script:stages[0].model -ceq 'deepseek-flash' -and $script:stages[0].frontier_provider.provider -ceq 'DEEPSEEK') 'Raw L0 source and provider metadata'
    $phase=@(Get-LfoTurnPhases)[0]
    Check ($phase.frontier_provider.provider -ceq 'DEEPSEEK' -and $phase.prompt_eval_count -eq 23 -and $phase.eval_count -eq 17 -and $phase.success) 'Phase telemetry'
    Check ($script:synthInput.Contains('no web lookup') -and $script:synthInput.EndsWith($script:answer)) 'No-web provenance provided to synthesis'
    $r=Run-Handoff @('public clause only')
    Check ($script:request.messages[1].content -ceq "AUTHORIZED PUBLIC VERIFICATION TASKS:`npublic clause only" -and $r.external_evidence_status -ceq 'NONE') 'Scoped public clause excludes memory'
    $before=$script:synthCalls; $script:mode='length'; $r=Run-Handoff
    Check ($r.phase -ceq 'frontier_failed' -and $null -eq $r.raw -and $script:synthCalls -eq $before -and $script:codexCalls -eq 1) 'Incomplete response no synthesis or fallback'
    $script:mode='http-error'; $r=Run-Handoff
    Check ($r.phase -ceq 'frontier_failed' -and $script:synthCalls -eq $before -and $script:codexCalls -eq 1 -and ($script:errors|ConvertTo-Json -Depth 8) -notmatch 'fixture-only-key') 'Failure does not leak secret or switch provider'
    $script:mode='synthesis-error'; $r=Run-Handoff
    Check ($r.phase -ceq 'synthesis_fallback' -and $r.raw -ceq $script:answer -and $r.answer -ceq $script:answer -and $r.external_evidence_status -ceq 'NONE') 'Existing local synthesis fallback preserved'
    $script:mode='ok';$n=$script:httpCalls
    $script:LfoP144Session=@{provider=@{response='fixture replay'};replay_payload=$null}
    $r=Run-Handoff
    Check ($r.provider -ceq 'REPLAY' -and $script:httpCalls -eq $n -and $script:codexCalls -eq 1) 'Frozen provider replay does not call API'
    $script:LfoP144Session=$null
    function Test-LfoDeepSeekWebAccepted { return $true }
    $script:mode='web';$before=$script:httpCalls
    $r=Run-Handoff @('Public URL only')
    Check ($script:httpCalls -eq $before+1 -and $script:request.tools.Count -eq 2 -and $script:request.messages[1].content -ceq "AUTHORIZED PUBLIC VERIFICATION TASKS:`nPublic URL only" -and $r.external_evidence_status -ceq 'OBSERVED' -and $r.raw -ceq $webText) 'Native web handoff exactly one provider call and no private memory added'
    Check ($script:stages[0].content -ceq $webText -and $script:stages[0].frontier_provider.web.state -ceq 'PARTIAL' -and $script:synthInput.Contains('https://example.com/') -and !$script:synthInput.Contains('https://unmatched.example/') -and !$script:synthInput.Contains('encrypted fixture signature')) 'Raw L0 preserved; bounded matched citation projection to synthesis'
    $script:LfoUserSettings['Frontier.DeepSeekModel']='deepseek-v4-pro'
    $script:mode='ok';$r=Run-Handoff
    Check (!$script:request.tools -and $r.external_evidence_status -ceq 'NONE') 'Unsupported Pro remains no-web even after Flash gate'
    $script:LfoUserSettings=@{'Frontier.Provider'='CODEX'}
    $r=Run-Handoff
    Check ($r.provider -ceq 'CODEX' -and $r.external_evidence_status -ceq 'REQUESTED' -and $script:codexCalls -eq 2) 'Switch back preserves Codex path'
    if($Privacy){. (Join-Path $PSScriptRoot 'G13PrivacyCases.ps1')}
} finally {
    Stop-LfoPrivacyWorker
    [Environment]::SetEnvironmentVariable('DEEPSEEK_API_KEY',$previousKey,'Process')
    if(Test-Path -LiteralPath $credRoot){Remove-Item -LiteralPath $credRoot -Recurse -Force}
}
Write-Host "PASS $script:checks DeepSeek Frontier configuration, transport and handoff checks (offline)"
