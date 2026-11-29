# P133 installed runtime admission. No DEV marker or experimental data import.
function Test-LfoG2SamePath([string]$Left,[string]$Right){
    if(!$Left -or !$Right){return $false}
    try{return [string]::Equals([IO.Path]::GetFullPath($Left).TrimEnd('\','/'),[IO.Path]::GetFullPath($Right).TrimEnd('\','/'),[StringComparison]::OrdinalIgnoreCase)}catch{return $false}
}
function Test-LfoG2InstalledAdmission($State,[string]$InstallRoot,[string]$AppRoot,[string]$DataRoot,[string]$ConfigPath,[string]$Batch){
    if($Batch -ceq '1' -or !$State -or $State.LFO.RuntimeContract -cne 'v9.7.0' -or $State.LFO.G2RuntimeEnabled -isnot [bool] -or !$State.LFO.G2RuntimeEnabled){return $false}
    return ((Test-LfoG2SamePath $State.InstallRoot $InstallRoot) -and (Test-LfoG2SamePath $State.AppRoot $AppRoot) -and (Test-LfoG2SamePath $State.LFO.MemoryDirectory $DataRoot) -and (Test-LfoG2SamePath $State.LFO.ConfigPath $ConfigPath))
}
function Test-LfoG2ReleaseReference($Roles,[string]$Main,[string]$Reviewer,$Inventory,[int]$ContextLength){
    if(!(Test-LfoG2P128ReferenceBindings $Roles $Main $Reviewer) -or $ContextLength -ne 16384 -or !$Inventory.Known){return $false}
    $rows=@($Inventory.Details|Where-Object name -ceq $Main)
    return ($rows.Count -eq 1 -and $rows[0].digest -ceq '0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954')
}
