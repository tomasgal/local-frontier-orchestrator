# Installed admission and reference bindings. No DEV marker or experimental data import.
function Test-LfoG2SamePath([string]$Left,[string]$Right){
    if(!$Left -or !$Right){return $false}
    try{return [string]::Equals([IO.Path]::GetFullPath($Left).TrimEnd('\','/'),[IO.Path]::GetFullPath($Right).TrimEnd('\','/'),[StringComparison]::OrdinalIgnoreCase)}catch{return $false}
}
function Test-LfoG2RuntimeContract([string]$Version){
    return ($Version -cmatch '^v9\.(?:7\.[0-9]+|(?:[89]|[1-9][0-9]+)\.[0-9]+)(?:-[a-zA-Z0-9.-]+)?$')
}
function Test-LfoG2InstalledAdmission($State,[string]$InstallRoot,[string]$AppRoot,[string]$DataRoot,[string]$ConfigPath,[string]$Batch){
    if($Batch -ceq '1' -or !$State -or !(Test-LfoG2RuntimeContract $State.LFO.RuntimeContract) -or $State.LFO.G2RuntimeEnabled -isnot [bool] -or !$State.LFO.G2RuntimeEnabled){return $false}
    return ((Test-LfoG2SamePath $State.InstallRoot $InstallRoot) -and (Test-LfoG2SamePath $State.AppRoot $AppRoot) -and (Test-LfoG2SamePath $State.LFO.MemoryDirectory $DataRoot) -and (Test-LfoG2SamePath $State.LFO.ConfigPath $ConfigPath))
}
function Test-LfoG2UmaProfile($State,[string]$Device){
    return ($State.LFO.DefaultProfile -eq 'UMA' -and $Device -eq 'UMA')
}
function Test-LfoG2ReleaseGenerator([string]$Main,$Inventory,[int]$ContextLength){
    if($Main -cne 'lfo-qwen3.5-35b-uma16k:latest' -or $ContextLength -ne 16384 -or !$Inventory.Known){return $false}
    $rows=@($Inventory.Details|Where-Object name -ceq $Main)
    return ($rows.Count -eq 1 -and $rows[0].digest -ceq '0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954')
}
function Test-LfoG2ReleaseReference($Roles,[string]$Main,[string]$Reviewer,$Inventory,[int]$ContextLength){
    return ((Test-LfoG2P128ReferenceBindings $Roles $Main $Reviewer) -and (Test-LfoG2ReleaseGenerator $Main $Inventory $ContextLength))
}
function Test-LfoG2DetectorListener([string]$Endpoint){
    # Only called after exact reference binding checks. This is a TCP readiness check.
    $client=$null
    try{
        $uri=[uri]$Endpoint
        $client=New-Object Net.Sockets.TcpClient
        $connection=$client.ConnectAsync($uri.Host,$uri.Port)
        return ($connection.Wait(300) -and $client.Connected)
    }
    catch{return $false}
    finally{if($client){$client.Dispose()}}
}
function Get-LfoG2InstalledCompetencies($State,[string]$Device,[bool]$Admitted,$Roles,[string]$Main,[string]$Reviewer,$Inventory,[int]$ContextLength){
    $result=[pscustomobject]@{Deterministic=$Admitted;D2b='NOT_EVALUATED';D2bReason='INSTALLED_ADMISSION_REQUIRED';Semantic='NOT_EVALUATED';SemanticReason='INSTALLED_ADMISSION_REQUIRED'}
    if(!$Admitted){return $result}
    $reason=if(!(Test-LfoG2UmaProfile $State $Device)){'DETECTOR_FREE_PROFILE'}
        elseif(!$Reviewer -or ($Inventory.Known -and $Reviewer -cnotin @($Inventory.Details.name))){'REVIEWER_UNAVAILABLE'}
        elseif($Reviewer -cne $Main -or !(Test-LfoG2ReleaseGenerator $Main $Inventory $ContextLength)){'REFERENCE_GENERATOR_OR_REVIEWER_REQUIRED'}
    if($reason){$result.D2bReason=$reason;$result.SemanticReason=$reason;return $result}

    # P120/P122B use the reference Ollama generator/reviewer, independently of FLM.
    $result.D2b='AVAILABLE';$result.D2bReason=$null
    if(Test-LfoG2P128ReferenceBindings $Roles $Main $Reviewer){
        $result.SemanticReason='DETECTOR_UNAVAILABLE'
        if(Test-LfoG2DetectorListener $Roles.Primary.Endpoint){
            $result.SemanticReason=$null
            $result.Semantic='REFERENCE_READY'
        }
    }else{$result.SemanticReason='REFERENCE_DETECTOR_BINDINGS_REQUIRED'}
    return $result
}
