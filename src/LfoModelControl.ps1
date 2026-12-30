# Shared by the interactive runtime and the configuration registry.
$script:LfoDefaultTurnSeconds=90

# Host controls the role and transport. All message content, even interpolated
# system context, is opaque data for this check. Never rewrite a source span.
function Read-LfoUtf8Text([string]$Path) {
    $bytes=[IO.File]::ReadAllBytes($Path)
    $start=0
    if($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191){$start=3}
    [Text.UTF8Encoding]::new($false,$true).GetString($bytes,$start,$bytes.Length-$start)
}

function Get-LfoControlTokenStatus([string]$Backend,[string]$Model,[string]$Renderer) {
    $settings=Get-Variable LfoUserSettings -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $mode='ON'
    if($settings -and $settings.ContainsKey('Models.ControlTokenIsolation')){
        $mode=$settings['Models.ControlTokenIsolation']
        if($mode -isnot [string] -or $mode -cnotin @('ON','OFF')){throw 'CTI_INVALID_SETTING'}
    }
    # No current adapter exposes verified per-segment special-token parsing.
    # A tag or a successful JSON response is never a capability grant.
    $support=if($Backend -ceq 'OLLAMA_CHAT'){'UNSUPPORTED'}else{'UNVERIFIED'}
    [pscustomobject]@{Requested=$mode;Backend=$Backend;Model=$Model;Renderer=$Renderer
        Native=$support;Effective=$(if($mode -ceq 'ON'){'REJECT_KNOWN_MARKERS'}else{'OFF'})}
}

function Assert-LfoContentBoundary([string]$Text,[string]$Origin) {
    # Inspect a disposable view only. PS 5.1 can HTML-escape nested JSON.
    $view=$Text -replace '\\+u003c','<' -replace '\\+u003e','>' -replace '\\+u007c','|'
    # Asymmetric boundaries in the verified Gemma 4 vocabulary.
    $gemma='<\|(?:turn|channel|tool|tool_call|tool_response|image|audio)>|<(?:turn|channel|tool|tool_call|tool_response|image|audio)\|>|<(?:mask|pad|unk)>'
    if($view -cmatch $gemma -or $view -cmatch '<\|[^<>\r\n]*\|>|</?(?:start_of_turn|end_of_turn|bos|eos|s|think|tool_call|tool_response|start_of_image|end_of_image)>|\[/?INST\]|<</?SYS>>'){
        throw [InvalidOperationException]::new("CTI_BLOCKED origin=$Origin native_isolation_unavailable")
    }
}

function Assert-LfoModelRequest([string]$Json,[string]$Backend='OLLAMA_CHAT') {
    if((Get-LfoControlTokenStatus $Backend).Requested -ceq 'OFF'){return}
    $null=[Text.UTF8Encoding]::new($false,$true).GetByteCount($Json)
    $req=ConvertFrom-Json -InputObject $Json -ErrorAction Stop
    if($Backend -ceq 'SYSTEMONE'){
        Assert-LfoContentBoundary $Json 'state'
        return
    }
    if($req.messages -isnot [array] -or !$req.messages.Count -or $req.model -isnot [string]){throw 'CTI_INVALID_REQUEST'}
    $index=0
    foreach($message in $req.messages){
        if($message.role -isnot [string] -or $message.role -cnotin @('system','user','assistant','tool') -or $message.content -isnot [string]){
            throw 'CTI_INVALID_SEGMENT'
        }
        Assert-LfoContentBoundary $message.content ("message[$index]."+$message.role)
        $index++
    }
    # Includes typed schema strings and optional fields outside content.
    Assert-LfoContentBoundary $Json 'request'
}

function ConvertTo-LfoModelBytes([string]$Json,[string]$Backend='OLLAMA_CHAT'){
    Assert-LfoModelRequest $Json $Backend
    return ,([Text.UTF8Encoding]::new($false,$true).GetBytes($Json))
}
