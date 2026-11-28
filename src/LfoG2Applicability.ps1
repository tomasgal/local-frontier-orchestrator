# P94: bounded calculation applicability only. D3 is the normal generation route.
. (Join-Path $PSScriptRoot 'LfoG2ObserveOrchestration.ps1')
. (Join-Path $PSScriptRoot 'LfoCesWitness.ps1')
function Get-LfoG2ApplicabilityTokens {
    param([string[]]$Evidence)
    # Exact ASCII decimal tokens. Unsupported formats are not silently split.
    $rx=[regex]::new('(?<![\p{L}\p{N}.+/-])(?<![0-9],)[+-]?[0-9]{1,9}(?:\.[0-9]{1,6})?(?![\p{L}\p{N}+/-]|[.,][0-9])')
    $tokens=New-Object 'System.Collections.Generic.List[object]'
    for($i=0;$i -lt $Evidence.Count;$i++){
        foreach($m in $rx.Matches($Evidence[$i])){
            $tokens.Add([pscustomobject]@{id=('t'+$tokens.Count);source_index=$i;literal=$m.Value;start=$m.Index;length=$m.Length})
        }
    }
    $tokens.ToArray()
}
function New-LfoG2ApplicabilityDecision {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$Raw,[bool]$Complete,[switch]$CpuSkip)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';candidate='D3';disposition='INVALID_PROPOSAL';reason='INVALID_PROPOSAL';operation='NONE';bindings=@();semantic_trust='UNVERIFIED';execution='OBSERVE_ONLY';allowed_route='D3';production_enabled=$false;ms=0}
    try {
        $tokens=@(Get-LfoG2ApplicabilityTokens $Evidence)
        if($CpuSkip){
            if($tokens.Count -ge 2){throw 'INVALID_CPU_SKIP'}
            $r.state='PROPOSED';$r.disposition='NOT_EVALUATED';$r.reason='NO_ELIGIBLE_TOKEN_SET'
        }else{
            if(!$Complete -or [string]::IsNullOrWhiteSpace($Raw) -or $Raw.Length -gt 8192){throw 'INCOMPLETE_PROPOSAL'}
            $p=ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
            if($null -eq $p -or $p -is [array] -or @($p.PSObject.Properties).Count -ne 3){throw 'INVALID_SCHEMA'}
            foreach($k in @('intent','op','bind')){if($k -cnotin @($p.PSObject.Properties.Name)){throw 'INVALID_SCHEMA'}}
            if($p.intent -isnot [string] -or $p.intent -cnotin @('NONE','EXACT','MIXED','BLOCKED') -or $p.op -isnot [string] -or $p.op -cnotin (@('NONE')+@(Get-LfoG2ObserveRoles).Keys) -or $null -eq $p.bind -or $p.bind -isnot [pscustomobject]){throw 'INVALID_ENUM'}
            $r.operation=$p.op
            $props=@($p.bind.PSObject.Properties)
            if($p.intent -cin @('NONE','BLOCKED')){
                if($p.op -cne 'NONE' -or $props.Count -ne 0){throw 'NONEMPTY_INACTIVE_BINDING'}
                $r.state='PROPOSED'
                if($p.intent -ceq 'NONE'){$r.disposition='NORMAL';$r.reason='NO_SUPPORTED_CALCULATION_REQUESTED'}
                else{$r.disposition='BLOCKED';$r.reason='SEMANTIC_UNRESOLVED'}
            }else{
                $roles=(Get-LfoG2ObserveRoles)[$p.op]
                if($p.op -ceq 'NONE' -or $props.Count -ne $roles.Count){throw 'INCOMPLETE_BINDINGS'}
                $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                $bound=New-Object 'System.Collections.Generic.List[object]'
                foreach($prop in $props){
                    if($prop.Name -cnotin $roles -or $prop.Value -isnot [string] -or !$seen.Add($prop.Value)){throw 'INVALID_OR_REUSED_TOKEN'}
                    $hit=@($tokens|Where-Object {$_.id -ceq $prop.Value})
                    if($hit.Count -ne 1){throw 'UNKNOWN_TOKEN'}
                    $t=$hit[0];$src=$Evidence[$t.source_index]
                    $bound.Add([pscustomobject]@{role=$prop.Name;source_index=$t.source_index;literal=$t.literal;start=$t.start;length=$t.length;source_sha256=(Get-LfoG2ConstructionHash $src)})
                }
                $r.bindings=$bound.ToArray()
                $d1=$p.op -cin @('SUM','DIFFERENCE','RATE_CHANGE')
                $r.state='PROPOSED';$r.disposition='BLOCKED';$r.reason='UNSUPPORTED_COVERAGE_OPERATION'
                if(($p.intent -ceq 'EXACT' -and $d1) -or ($p.intent -ceq 'MIXED' -and !$d1)){
                    # Numerical-domain check is conditional on proposed roles. No trust attestation.
                    try {
                        $v=@{};foreach($b in $bound){$v[$b.role]=[decimal]::Parse($b.literal,[Globalization.CultureInfo]::InvariantCulture)}
                        foreach($k in $v.Keys){
                            if($k -match '(_hits|_total|_false|_success|_yes|_no|_unknown)$' -and ($v[$k] -lt 0 -or $v[$k] -ne [decimal]::Truncate($v[$k]))){throw 'INVALID_COUNT'}
                        }
                        if($p.op -ceq 'RATE_CHANGE'){
                            $null=Get-LfoG2ExactRatePercent $v.after_hits $v.after_total
                            $null=Get-LfoG2ExactRatePercent $v.before_hits $v.before_total
                        }elseif(!$d1){
                            $segments=@(for($i=0;$i -lt $Evidence.Count;$i++){@{id=('e'+$i);role='EVIDENCE';text=$Evidence[$i]}})
                            $inputs=@(foreach($b in $bound){@{name=$b.role;source_id=('e'+$b.source_index);start=$b.start;length=$b.length;lexeme=$b.literal}})
                            $w=Get-LfoCesWitness @{segments=$segments;witness=@{operation=$p.op;inputs=$inputs}}
                            if($w.status -cne 'COMPUTED'){throw 'WITNESS_NOT_COMPUTABLE'}
                        }
                        $r.candidate=if($d1){'D1'}else{'D2B'}
                        $r.disposition='CANDIDATE';$r.reason='CONDITIONAL_APPLICABILITY'
                    }catch{$r.reason='DOMAIN_BLOCKED: '+$_.Exception.Message}
                }
            }
        }
    }catch{$r.reason=$_.Exception.Message;$r.state='INVALID';$r.candidate='D3';$r.disposition='INVALID_PROPOSAL'}
    finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
