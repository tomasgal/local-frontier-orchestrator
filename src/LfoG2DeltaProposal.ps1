# P114: one base map and a bounded delta, with P113 validator unchanged.
. (Join-Path $PSScriptRoot 'LfoG2ConditionalProposal.ps1')

function Convert-LfoG2DeltaProposal {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$Raw,[bool]$Complete,[switch]$ProtectedScope)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $expanded='';$expandedComplete=$false;$parseError=$null;$deltaError=$null;$deltaCount=0
    if(!$ProtectedScope -and ($Complete -or ![string]::IsNullOrWhiteSpace($Raw))){
        try{
            if(!$Complete -or [string]::IsNullOrWhiteSpace($Raw) -or $Raw.Length -gt 8192){throw 'INCOMPLETE_DELTA_PROPOSAL'}
            $q=(Convert-LfoG2ReviewJson $Raw @('cover','intent','op','bind','delta')).value
            if($q.intent -isnot [string] -or $q.intent -cnotin @('NONE','EXACT','MIXED','BLOCKED') -or $q.op -isnot [string] -or $q.bind -isnot [pscustomobject]){throw 'INVALID_CORE_TYPES'}
            $v=[ordered]@{cover=$q.cover;intent=$q.intent;op=$q.op;bind=$q.bind;conditional_op='NONE';scenario1=@{};scenario2=@{}}
            # BLOCKED must stay BLOCKED regardless of whether an illustrative computation succeeds.
            if($q.intent -ceq 'BLOCKED'){$v.op='NONE';$v.bind=@{}}
            try{
                if($q.delta -isnot [pscustomobject]){throw 'INVALID_DELTA_TYPE'}
                $deltaCount=@($q.delta.PSObject.Properties).Count
                if($q.intent -ceq 'BLOCKED'){
                    if($q.op -ceq 'NONE'){
                        if(@($q.bind.PSObject.Properties).Count -ne 0 -or $deltaCount -ne 0){throw 'INACTIVE_CONDITIONAL_BINDINGS'}
                    }else{
                        if($q.op -cnotin @((Get-LfoG2ObserveRoles).Keys) -or @($q.bind.PSObject.Properties).Count -eq 0){throw 'INVALID_CONDITIONAL_BASE'}
                        $v.conditional_op=$q.op;$v.scenario1=$q.bind
                        if($deltaCount -gt 0){
                            $map=[ordered]@{};foreach($b in $q.bind.PSObject.Properties){$map[$b.Name]=$b.Value}
                            foreach($b in $q.delta.PSObject.Properties){
                                if($b.Name -cnotin @($q.bind.PSObject.Properties.Name) -or $b.Value -isnot [string] -or $b.Value -ceq $map[$b.Name]){throw 'INVALID_OR_REDUNDANT_DELTA'}
                                $map[$b.Name]=$b.Value
                            }
                            $v.scenario2=$map
                        }
                    }
                }elseif($deltaCount -ne 0){throw 'DELTA_ON_UNBLOCKED_CORE'}
            }catch{
                $deltaError=$_.Exception.Message
                $v.conditional_op='NONE';$v.scenario1=@{};$v.scenario2=@{}
            }
            $expanded=$v|ConvertTo-Json -Depth 10 -Compress
            $expandedComplete=$true
        }catch{$parseError=$_.Exception.Message}
    }
    $r=Convert-LfoG2ConditionalProposal -Request $Request -Evidence $Evidence -ScopeId $ScopeId -Raw $expanded -Complete $expandedComplete -ProtectedScope:$ProtectedScope
    if($parseError){$r.state='INVALID';$r.reason=$parseError}
    if($deltaError -and $r.state -ceq 'PARSED'){$r.scenario_state='REJECTED';$r.reason=$deltaError}
    $r|Add-Member -NotePropertyName delta_count -NotePropertyValue $deltaCount
    $r|Add-Member -NotePropertyName expanded_raw -NotePropertyValue $expanded
    $sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds
    $r
}
