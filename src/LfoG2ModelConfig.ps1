# P129 role configuration; inventory is read-only. No implicit downloads.
function Assert-LfoG2ModelId([string]$Id){
    if($Id -cnotmatch '^[A-Za-z0-9][A-Za-z0-9_.:/-]{0,199}$'){throw 'Invalid model identifier'}
}
function Assert-LfoG2NpuBinding($Binding,[string]$Adapter){
    if(!$Binding -or $Binding.Adapter -cne $Adapter){throw 'Unsupported NPU adapter'}
    Assert-LfoG2ModelId $Binding.ModelId
    if([string]$Binding.Endpoint -cnotmatch '^http://127\.0\.0\.1:[0-9]{1,5}$'){throw 'NPU endpoint must be loopback HTTP'}
    $port=([uri]$Binding.Endpoint).Port
    if($port -le 1 -or $port -gt 65535){throw 'Invalid NPU port'}
    if($Binding.TimeoutSec -isnot [int] -or $Binding.TimeoutSec -lt 1 -or $Binding.TimeoutSec -gt 60){throw 'Invalid NPU timeout'}
    if(@($Binding.Aliases).Count -lt 1 -or @($Binding.Aliases).Count -gt 8){throw 'Missing model response identities'}
    foreach($a in $Binding.Aliases){Assert-LfoG2ModelId $a}
}
function Read-LfoG2ModelConfig([string]$RepositoryRoot,[string]$Path='',$Settings=@{}){
    if(!$Path){$Path=Join-Path $RepositoryRoot 'config/G2Hybrid.config.psd1'}
    $cfg=Import-PowerShellDataFile -LiteralPath $Path
    $v=$cfg.RuntimeModels
    if(!$v){throw 'Missing RuntimeModels'}
    $main=[string]$v.Main;$review=[string]$v.Reviewer
    if($Settings.ContainsKey('Models.G2.Main')){$main=[string]$Settings['Models.G2.Main']}
    if($Settings.ContainsKey('Models.G2.Reviewer')){$review=[string]$Settings['Models.G2.Reviewer']}
    Assert-LfoG2ModelId $main
    if($review){Assert-LfoG2ModelId $review}else{$review='NONE'}
    if($null -ne $v.Primary){Assert-LfoG2NpuBinding $v.Primary 'FLM_SYSTEMONE'}
    $secondary=@($v.Secondaries|Where-Object {$_})
    if($secondary.Count -gt 3){throw 'At most 3 secondary models'}
    foreach($s in $secondary){Assert-LfoG2NpuBinding $s 'FLM_CHAT'}
    # TUI slots can select any configured binding, not an arbitrary uncalibrated adapter.
    # The catalog alone never authorizes or installs a model.
    $pool=@($secondary)
    if($Settings.ContainsKey('Models.G2.Secondary1') -or $Settings.ContainsKey('Models.G2.Secondary2') -or $Settings.ContainsKey('Models.G2.Secondary3')){
        $chosen=@()
        for($i=0;$i -lt 3;$i++){
            $key='Models.G2.Secondary'+($i+1)
            $id=if($Settings.ContainsKey($key)){[string]$Settings[$key]}elseif($i -lt $secondary.Count){[string]$secondary[$i].ModelId}else{'NONE'}
            if($id -ceq 'NONE'){continue}
            $b=@($pool|Where-Object {$_.ModelId -ceq $id})
            if($b.Count -ne 1){throw ('Secondary not configured: '+$id)}
            $chosen+=@($b[0])
        }
        $secondary=$chosen
    }
    if(@($secondary|Group-Object {$_.ModelId}|Where-Object Count -ne 1).Count){throw 'Duplicate secondary binding'}
    [pscustomobject]@{Main=$main;Reviewer=$review;Primary=$v.Primary;Secondaries=@($secondary);Catalog=@($cfg.Catalog);Path=$Path}
}
function Get-LfoG2ModelInventory([string]$BaseUri){
    $available=@();$known=$false;$modelRows=@()
    if($BaseUri){
        try{
            $r=Invoke-RestMethod -Uri ($BaseUri.TrimEnd('/')+'/api/tags') -TimeoutSec 2 -ErrorAction Stop
            $available=@($r.models|ForEach-Object {[string]$_.name}|Where-Object {$_}|Sort-Object -Unique)
            $modelRows=@($r.models|ForEach-Object {[pscustomobject]@{name=[string]$_.name;digest=[string]$_.digest;size=$_.size;modified_at=[string]$_.modified_at}})
            $known=$true
        }catch{}
    }
    [pscustomobject]@{Known=$known;Models=$available;Details=$modelRows}
}
function Resolve-LfoG2MainModel($Roles,[string]$Fallback,[string]$Explicit=''){
    if($Explicit){Assert-LfoG2ModelId $Explicit;return $Explicit}
    if($Roles.Main -ceq 'AUTO'){return $Fallback}
    [string]$Roles.Main
}
function Resolve-LfoG2Reviewer($Roles,[string]$Main){
    if($Roles.Reviewer -ceq 'MAIN'){return $Main}
    if($Roles.Reviewer -ceq 'NONE'){return ''}
    [string]$Roles.Reviewer
}
function Test-LfoG2P128ReferenceBindings($Roles,[string]$Main,[string]$Reviewer){
    # P128 calibration was performed on this exact profile; alternatives are
    # configurable, but a legacy policy cannot authorize an active transfer.
    return ($Main -ceq 'lfo-qwen3.5-35b-uma16k:latest' -and $Reviewer -ceq $Main -and $Roles.Primary.ModelId -ceq 'd3:nano' -and $Roles.Primary.Adapter -ceq 'FLM_SYSTEMONE' -and $Roles.Primary.Endpoint -ceq 'http://127.0.0.1:52625' -and $Roles.Primary.TimeoutSec -eq 12 -and (@($Roles.Primary.Aliases) -join ',') -ceq 'd3:nano,d3-nano' -and @($Roles.Secondaries).Count -eq 1 -and $Roles.Secondaries[0].ModelId -ceq 'nemotron3.5-bolt-dflash:e4b' -and $Roles.Secondaries[0].Adapter -ceq 'FLM_CHAT' -and $Roles.Secondaries[0].Endpoint -ceq 'http://127.0.0.1:52625' -and $Roles.Secondaries[0].TimeoutSec -eq 40 -and (@($Roles.Secondaries[0].Aliases) -join ',') -ceq 'nemotron3.5-bolt-dflash:e4b')
}
