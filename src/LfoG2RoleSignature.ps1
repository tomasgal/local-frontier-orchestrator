# P101: counterfactual role-signature normalization; never authorizes intervention.
. (Join-Path $PSScriptRoot 'LfoG2EvidenceFirstProposal.ps1')
function Get-LfoG2RoleSignatureProposal {
    param($Translation,$Decision)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='UNCHANGED';reason='NOT_ELIGIBLE';raw=$null;original_operation=$null;proposed_operation=$null;matching_operations=@();ms=0}
    try {
        if($Translation.state -ceq 'TRANSLATED' -and $Translation.core_validated -and $Decision.state -ceq 'INVALID' -and $Decision.reason -cin @('INCOMPLETE_BINDINGS','INVALID_OR_REUSED_TOKEN')){
            $p=ConvertFrom-Json -InputObject $Translation.raw -ErrorAction Stop
            $roles=Get-LfoG2ObserveRoles
            $r.original_operation=$p.op
            if($p.intent -cin @('EXACT','MIXED') -and $p.op -cin @($roles.Keys) -and $p.bind -is [pscustomobject]){
                $props=@($p.bind.PSObject.Properties)
                $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                $valid=$true
                foreach($prop in $props){if($prop.Value -isnot [string] -or !$seen.Add($prop.Value)){$valid=$false;break}}
                if($valid){
                    $matches=@(foreach($op in $roles.Keys){
                        $expected=@($roles[$op])
                        if($expected.Count -eq $props.Count -and @($props|Where-Object {$_.Name -cnotin $expected}).Count -eq 0){$op}
                    })
                    $r.matching_operations=@($matches|Sort-Object)
                    if($matches.Count -eq 1 -and $matches[0] -cne $p.op){
                        $target=$matches[0];$d1=$target -cin @('SUM','DIFFERENCE','RATE_CHANGE')
                        if(($p.intent -ceq 'EXACT' -and $d1) -or ($p.intent -ceq 'MIXED' -and !$d1)){
                            $r.raw=(@{intent=$p.intent;op=$target;bind=$p.bind}|ConvertTo-Json -Depth 8 -Compress)
                            $r.proposed_operation=$target;$r.state='PROPOSED';$r.reason='UNIQUE_ROLE_SIGNATURE_NOT_SEMANTICALLY_CERTIFIED'
                        }else{$r.reason='INTENT_INCOMPATIBLE'}
                    }elseif($matches.Count -gt 1){$r.reason='AMBIGUOUS_SIGNATURE'}
                    else{$r.reason='NO_UNIQUE_ALTERNATIVE'}
                }else{$r.reason='INVALID_OR_REUSED_REFERENCE'}
            }
        }
    }catch{$r.state='INVALID';$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
