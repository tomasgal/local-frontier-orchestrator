# DEV-only model selection. No Ollama service or inference needed.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/src/LfoConfiguration.ps1"
. "$root/src/LfoG2TurnReview.ps1"
. "$root/src/LfoConfigurationTui.ps1"
function Get-LfoG2ModelInventory([string]$BaseUri){
    [pscustomobject]@{Known=$true;Models=@('gemma4:e4b-it-q4_K_M','qwen3.5:4b','fixture:main');Details=@()}
}
$cfg=Import-PowerShellDataFile "$root/config/QwenChat.config.psd1"
$state=@{LFO=@{RuntimeContract='v9.7.2-dev';DefaultPriority='High'};Ollama=@{};SurrealDB=@{}}
$r=Get-LfoConfigurationRegistry $cfg $state $root
$id='Models.G2.Auxiliary'
$q='qwen3.5:4b'
$g='gemma4:e4b-it-q4_K_M'
$entry=$r[$id]
if(!$entry.Editable -or $entry.Kind -ne 'model' -or $entry.Default -cne $q -or $entry.Apply -ne 'Restart' -or
    $g -cnotin $entry.Choices -or $q -cnotin $entry.Choices -or (Get-LfoConfigurationHint $entry $false).Action -notmatch 'cycle available models'){throw 'Config Tool selection'}
if($r['Models.G2.Variant'].Default -cne 'A' -or $r['Models.ControlTokenIsolation'].Default -cne 'ON'){throw 'DEV defaults'}
$file=Join-Path ([IO.Path]::GetTempPath()) ('lfo-aux-'+[guid]::NewGuid().ToString('N')+'.json')
try{
    if((Read-LfoConfiguration $r $file)[$id] -cne $q){throw 'fresh default'}
    Save-LfoConfiguration $r @{'Models.G2.Variant'='C'} $file
    $hash=(Get-FileHash $file).Hash
    $s=Read-LfoConfiguration $r $file
    if($s[$id] -cne $q -or (Get-FileHash $file).Hash -ne $hash){throw 'in-memory default'}
    foreach($main in 'fixture:main','fixture:other'){
        foreach($aux in $g,$q,'NONE','missing:tag'){
            Save-LfoConfiguration $r @{'Models.G2.Main'=$main;'Models.G2.Variant'='C';$id=$aux} $file
            $s=Read-LfoConfiguration $r $file
            $turn=New-LfoTurnReview C $s OBSERVE $main alpha
            if($s[$id] -cne $aux -or $s['Models.G2.Main'] -cne $main -or $turn.detector -cne $aux -or $turn.main -cne $main){throw 'role drift'}
            if((New-LfoTurnReview B $s OBSERVE $main alpha).detector -cne $main){throw 'self review drift'}
            $seen=[Collections.Generic.List[string]]::new()
            $transport={param($body,$name) $seen.Add($body.model);throw 'MODEL_UNAVAILABLE'}
            $snap=[pscustomobject]@{user='Question';admitted=@();context=@();retrieval_status='OK';host_quotes_sources=$true}
            foreach($stage in 'PRE','POST'){
                $out=Invoke-LfoTurnReviewPhase $turn $snap $stage 'Candidate' $transport
                if($out.decision -ne 'ABSTAIN' -or $out.warrant -ne 'NONE'){throw 'unavailable gate'}
            }
            if($aux -eq 'NONE'){
                if($seen.Count){throw 'disabled transport'}
            }elseif(($seen -join ',') -cne "$aux,$aux"){throw 'unexpected model or fallback'}
        }
    }
    $state.LFO.RuntimeContract='v9.7.1'
    if((Get-LfoConfigurationRegistry $cfg $state $root).Contains($id)){throw 'stable registry'}
}finally{
    if(Test-Path -LiteralPath $file){Remove-Item -LiteralPath $file}
}
Write-Host 'M07 auxiliary configuration PASS'