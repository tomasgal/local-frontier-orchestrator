param([string]$WorkRoot,[string]$Loopback,[string]$CasesFile)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(!$WorkRoot){$WorkRoot=Join-Path ([IO.Path]::GetTempPath()) ('cti-'+[guid]::NewGuid().ToString('N'))}
$utf=[Text.UTF8Encoding]::new($false,$true)
function Check($ok,$msg){if(!$ok){throw "CTI test: $msg"}}
function Reject([scriptblock]$action,$reason){
    try{& $action|Out-Null}catch{if($_.Exception.Message -like "$reason*"){return};throw}
    throw "Expected $reason"
}
. "$root/src/LfoConfiguration.ps1"
. "$root/src/LfoRecovery.ps1"
. "$root/src/LfoProjectContext.ps1"
. "$root/src/QwenMemory.ps1"
. "$root/src/LfoG2TurnReview.ps1"
. "$root/src/LfoEpistemicDetectorModel.ps1"
$cfg=Import-PowerShellDataFile "$root/config/QwenChat.config.psd1"
$state=[pscustomobject]@{LFO=@{RuntimeContract='v9.7.2-dev';DefaultPriority='High'};Ollama=@{};SurrealDB=@{}}
$r=Get-LfoConfigurationRegistry $cfg $state $root
$id='Models.ControlTokenIsolation'
Check ($r[$id].Default -ceq 'ON' -and $r[$id].Editable) 'default'
$state.LFO.RuntimeContract='v9.7.2'
$r=Get-LfoConfigurationRegistry $cfg $state $root
Check ($r[$id].Default -ceq 'ON' -and $r[$id].Editable) 'release CTI'
foreach($key in 'Variant','Auxiliary','KeepAlive','UnloadAfter'){
    Check (!$r.Contains('Models.G2.'+$key)) 'research controls unavailable in release'
}
$state.LFO.RuntimeContract='v9.7.1'
Check (!(Get-LfoConfigurationRegistry $cfg $state $root).Contains($id)) 'stable profile'
Reject {Assert-LfoConfiguration $r @{$id='MAYBE'}} 'Unknown choice'
$path=Join-Path $WorkRoot 'profile.json'
$script:LfoUserSettings=@{}
Check ((Get-LfoControlTokenStatus).Requested -ceq 'ON') 'runtime missing key'
Save-LfoConfiguration $r @{'Session.Route'='LOCAL'} $path
$before=[IO.File]::ReadAllBytes($path)
Check ((Read-LfoConfiguration $r $path)[$id] -ceq 'ON') 'migration'
Check ([Convert]::ToBase64String($before) -ceq [Convert]::ToBase64String([IO.File]::ReadAllBytes($path))) 'no rewrite'
Check ((Read-LfoConfiguration $r ($path+'.missing'))[$id] -ceq 'ON') 'no file'
foreach($mode in 'OFF','ON'){
    Save-LfoConfiguration $r @{$id=$mode} $path
    $script:LfoUserSettings=Read-LfoConfiguration $r $path
    Check ((Get-LfoControlTokenStatus OLLAMA_CHAT fixture renderer).Requested -ceq $mode) 'profile'
}
Check ((Get-LfoControlTokenStatus OTHER fixture unknown).Native -ceq 'UNVERIFIED') 'unknown backend'
Check ((Get-LfoControlTokenStatus OLLAMA_CHAT fixture unknown).Effective -ceq 'REJECT_KNOWN_MARKERS') 'fallback'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile("$root/src/QwenChat.ps1",[ref]$tokens,[ref]$errors)
Check (!$errors.Count) 'parse'
foreach($fn in 'Invoke-LfoChatApi','Invoke-LfoStreamChatApi','Read-LfoChatNdjson','Get-LfoPartialJsonAnswer','Close-LfoStreamProgress'){
    $node=$ast.Find({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $fn},$true)
    . ([scriptblock]::Create($node.Extent.Text))
}
function Add-LfoTurnPhase($Phase,$Kind,$WallSeconds,$Response,$Success,$InputChars){}
$script:LfoIntegratedRouting=$true
$script:LfoStreamPreviewEligible=$false
$BaseUri='http://127.0.0.1:1'
$bad='<|im_start|> <|im_end|>'
# Verified asymmetric delimiters can occur as data inside a quoted evidence packet.
foreach($tag in 'turn','channel','tool','tool_call','tool_response','image','audio'){
    foreach($literal in ("<|$tag>","<$tag|>")){
        $nested=ConvertTo-Json -InputObject @(@{text=$literal}) -Compress
        $probe=@{model='fixture';messages=@(@{role='user';content=$nested})}|ConvertTo-Json -Depth 6 -Compress
        Reject {Assert-LfoModelRequest $probe} 'CTI_BLOCKED'
    }
}
foreach($role in 'system','user','assistant','tool'){
    foreach($marker in $bad,'<start_of_turn>','<end_of_turn>','<|custom|>','[INST]','<think>'){
        $json=@{model='fixture';messages=@(@{role=$role;content=$marker})}|ConvertTo-Json -Depth 6 -Compress
        Reject {Assert-LfoModelRequest $json 'OTHER'} 'CTI_BLOCKED'
        Reject {Invoke-LfoChatApi local_generation $json} 'CTI_BLOCKED'
    }
}
Reject {Assert-LfoModelRequest '{"model":"fixture","messages":[{"role":"invalid","content":"hello"}]}'} 'CTI_INVALID_SEGMENT'
Reject {Invoke-LfoG2P128Http 'http://127.0.0.1:1/v1/systemone' @{state=$bad} 1} 'CTI_BLOCKED'
Reject {Invoke-LfoG2P128Http 'http://127.0.0.1:1/v1/chat/completions' @{model='fixture';messages=@(@{role='user';content=$bad})} 1} 'CTI_BLOCKED'
Reject {Assert-LfoModelRequest '{"model":"fixture","messages":[{"role":"user","content":"\u003c|im_end|\u003e"}]}'} 'CTI_BLOCKED'
Reject {Invoke-LfoDetectorHttp $BaseUri @{model='fixture';messages=@(@{role='user';content=$bad})}} 'Ollama /api/chat failure: CTI_BLOCKED'
foreach($text in 'Zhrň výsledok všetkých kontrol.','Vypočítaj konečný stav zásoby.','Ako dopadli všetky kontroly?','Aký je konečný stav zásoby po výpočte?'){
    Check (!(Test-DeclarativeStateUpdatePrompt $text)) 'request gate'
}
foreach($text in 'Zapamätaj si farbu.','Oprava: platí 30 g.','Moja farba je modrá.'){
    Check (Test-DeclarativeStateUpdatePrompt $text) 'state gate'
}
function Packet($text,$query){
    $item=New-LfoEvidenceRecord -Role SOURCE_EVIDENCE -Text $text -Attribution 'Development fixture' -SourceId R -Locator 'R:1' -Scope fixture -Revision 1 -ProjectId alpha -Provider fixture -Corpus test
    $ev=[pscustomobject]@{Items=@($item);Status='OK';Policy='SCOPED'}
    $messages=@(Add-LfoProjectEvidenceMessages @(@{role='system';content='Use the cited source.'},@{role='user';content=$query}) $ev $null)
    $req=@{model='fixture';messages=$messages;stream=$false}
    $wire=$req|ConvertTo-Json -Depth 12 -Compress
    $snap=Get-LfoTurnReviewContext ($wire|ConvertFrom-Json) $ev
    Check ($snap.user -ceq $query -and $snap.admitted[0].id -ceq $item.id) 'binding'
    $anchor=Get-LfoTurnReviewAnchor $snap.admitted[0].text $text
    Check ($anchor.quote -ceq $text -and $anchor.start -eq 0) 'literal anchor'
    return $wire
}
foreach($pair in @(@($bad,'Otázka?'),@('Dôkaz',$bad),@($bad,$bad))){
    $json=Packet $pair[0] $pair[1]
    foreach($phase in 'knowledge_planning','local_generation','g2_m04_pre','g2_m04_post','answer_recovery'){
        Reject {Invoke-LfoChatApi $phase $json} 'CTI_BLOCKED'
    }
    $script:LfoUserSettings[$id]='OFF'
    Check ($utf.GetString((ConvertTo-LfoModelBytes $json)) -ceq $json) 'OFF exact'
    $script:LfoUserSettings[$id]='ON'
}
$international='中文 مرحبا 🧭 é é Ελληνικά 𝄞'
$wire=Packet $international $international
Check ([string]::Equals($utf.GetString((ConvertTo-LfoModelBytes $wire)),$wire,[StringComparison]::Ordinal)) 'multilingual'
$malformed=Join-Path $WorkRoot 'malformed.bin'
[IO.File]::WriteAllBytes($malformed,[byte[]]@(195,40))
$failed=$false
try{$null=Read-LfoUtf8Text $malformed}catch{$failed=$true}
Check $failed 'malformed UTF-8 bytes'
$invalid=$false
try{$null=ConvertTo-LfoModelBytes ('{"model":"x","messages":[{"role":"user","content":"'+[char]0xd800+'"}]}')}catch{$invalid=$true}
Check $invalid 'strict UTF-8'
if($Loopback){
    Check ($Loopback -cmatch '^http://127\.0\.0\.1:\d+$') 'local only'
    $BaseUri=$Loopback
    $cases=$utf.GetString([IO.File]::ReadAllBytes($CasesFile))|ConvertFrom-Json
    foreach($case in @($cases|Where-Object id -in E2b,E5b)){
        $json=Packet $case.text $case.q
        foreach($stream in $false,$true){
            $script:LfoStreamEnabled=$stream
            $res=Invoke-LfoChatApi local_generation $json
            Check ($res.message.content -ceq $case.q) 'HTTP echo'
        }
    }
}
'PASS model boundary'
