# P115: bounded lexical alternative discovery on a validated blocked singleton.
. (Join-Path $PSScriptRoot 'LfoG2DeltaProposal.ps1')

function Get-LfoG2P115PpvExact($Scenario){
    $v=@{}
    foreach($b in $Scenario.bindings){$v[$b.role]=[decimal]::Parse($b.value,[Globalization.CultureInfo]::InvariantCulture)}
    foreach($k in @('prevalence_pct','sensitivity_pct','specificity_pct')){
        if(!$v.ContainsKey($k) -or $v[$k] -lt 0 -or $v[$k] -gt 100){throw 'PPV_DOMAIN'}
    }
    # Compare masses before division, exact decimal inputs with <=6 fractional digits.
    $tp=$v.prevalence_pct*$v.sensitivity_pct
    $fp=([decimal]100-$v.prevalence_pct)*([decimal]100-$v.specificity_pct)
    if($tp+$fp -eq 0){throw 'PPV_UNDEFINED'}
    [ordered]@{true_positive_mass=($tp/[decimal]10000);false_positive_mass=($fp/[decimal]10000);positive_predictive_value=($tp/($tp+$fp));more_likely_true=($tp -gt $fp)}
}
function Get-LfoG2P115Ref($Packet,[int]$Source,$Group){
    $hit=@($Packet.refs|Where-Object {$_.source_index -eq $Source -and $_.start -eq $Group.Index -and $_.length -eq $Group.Length -and $_.literal -ceq $Group.Value})
    if($hit.Count -ne 1){throw 'UNBOUND_LEXICAL_CAPTURE'}
    $hit[0].ref
}
function Get-LfoG2P115Alternative {
    param([string[]]$Evidence,$Packet,$Q)
    $d=[ordered]@{}
    $num='[0-9]{1,9}(?:\.[0-9]{1,6})?'
    $count='[0-9]{1,9}'
    $rxP='(?i)\A\s*(?:current\s+)?prevalence(?:\s+(?:report|estimates?)(?:\s+for\s+(?:the\s+)?same\s+population)?)?\s*:?\s*(?<a>'+ $num +')\s*%\s*(?:\s+(?:or|and)\s+|;\s*(?:alternative|competing)\s+(?:report|estimate)(?:\s+for\s+(?:the\s+)?same\s+population)?\s*:\s*)(?<b>'+ $num +')\s*%\s*(?:;\s*(?:neither(?:\s+has\s+priority|\s+accepted\s+over\s+the\s+other)))?\s*\.?\s*\z'
    $rxR='(?i)\A\s*(?<phase>after|before)\s*:\s*(?<a>'+ $count +')\s+(?:incidents|hits|successes)\s+in\s+(?<total>'+ $count +')\s+(?:checks|trials|attempts)\s*;\s*(?:an?\s+)?(?:incompatible|alternative|competing)\s+report\s+for\s+the\s+same\s+(?:checks|trials|attempts)\s+gives\s+(?<b>'+ $count +')\s+(?:incidents|hits|successes)\s*\.?\s*\z'
    $rxPair='(?i)\A\s*(?<phase>after|before)\s*:\s*(?<hits>'+ $count +')\s+(?<event>incidents|hits|successes)\s+in\s+(?<total>'+ $count +')\s+(?<den>checks|trials|attempts)\s*(?:;\s*neither\s+(?:after|before)\s+report\s+has\s+priority)?\s*\.?\s*\z'
    $rxField='(?i)\A\s*(?<phase>after|before)_hits\s*=\s*(?<hits>'+ $count +')\s*;\s*\k<phase>_total\s*=\s*(?<total>'+ $count +')\s*\z'
    # All matches are full-record grammars; no arbitrary number permutation.
    if($Q.op -ceq 'PREDICTIVE_VALUE'){
        $base=@($Packet.refs|Where-Object ref -ceq $Q.bind.prevalence_pct)
        if($base.Count -ne 1){return $d}
        $i=$base[0].source_index
        $m=[regex]::Match($Evidence[$i],$rxP)
        if($m.Success){
            $a=Get-LfoG2P115Ref $Packet $i $m.Groups['a'];$b=Get-LfoG2P115Ref $Packet $i $m.Groups['b']
            if($base[0].ref -ceq $a){$d.prevalence_pct=$b}elseif($base[0].ref -ceq $b){$d.prevalence_pct=$a}
        }
    }elseif($Q.op -ceq 'RATE_CHANGE'){
        $candidates=New-Object 'System.Collections.Generic.List[object]'
        foreach($phase in @('after','before')){
            $hr=$phase+'_hits';$tr=$phase+'_total'
            $h=@($Packet.refs|Where-Object ref -ceq $Q.bind.PSObject.Properties[$hr].Value)
            $t=@($Packet.refs|Where-Object ref -ceq $Q.bind.PSObject.Properties[$tr].Value)
            if($h.Count -ne 1 -or $t.Count -ne 1 -or $h[0].source_index -ne $t[0].source_index){continue}
            $i=$h[0].source_index
            $m=[regex]::Match($Evidence[$i],$rxR)
            if($m.Success -and $m.Groups['phase'].Value.ToLowerInvariant() -ceq $phase -and (Get-LfoG2P115Ref $Packet $i $m.Groups['total']) -ceq $t[0].ref){
                $a=Get-LfoG2P115Ref $Packet $i $m.Groups['a'];$b=Get-LfoG2P115Ref $Packet $i $m.Groups['b']
                if($h[0].ref -ceq $a){$candidates.Add(@{$hr=$b})}elseif($h[0].ref -ceq $b){$candidates.Add(@{$hr=$a})}
            }
            foreach($pattern in @($rxPair,$rxField)){
                $m=[regex]::Match($Evidence[$i],$pattern)
                if(!$m.Success -or $m.Groups['phase'].Value.ToLowerInvariant() -cne $phase){continue}
                if((Get-LfoG2P115Ref $Packet $i $m.Groups['hits']) -cne $h[0].ref -or (Get-LfoG2P115Ref $Packet $i $m.Groups['total']) -cne $t[0].ref){continue}
                for($j=0;$j -lt $Evidence.Count;$j++){
                    if($j -eq $i){continue}
                    $n=[regex]::Match($Evidence[$j],$pattern)
                    if(!$n.Success -or $n.Groups['phase'].Value.ToLowerInvariant() -cne $phase){continue}
                    if($pattern -ceq $rxPair -and ($m.Groups['event'].Value -ine $n.Groups['event'].Value -or $m.Groups['den'].Value -ine $n.Groups['den'].Value)){continue}
                    # No arbitrary pairing across counts; whole matching role record substituted.
                    if($m.Groups['hits'].Value -ceq $n.Groups['hits'].Value -and $m.Groups['total'].Value -ceq $n.Groups['total'].Value){continue}
                    $candidates.Add(@{$hr=(Get-LfoG2P115Ref $Packet $j $n.Groups['hits']);$tr=(Get-LfoG2P115Ref $Packet $j $n.Groups['total'])})
                }
            }
        }
        if($candidates.Count -eq 1){foreach($k in $candidates[0].Keys){$d[$k]=$candidates[0][$k]}}
    }
    $d
}
function Invoke-LfoG2P115Explore {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$Raw,[bool]$Complete,[switch]$ProtectedScope)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $old=Convert-LfoG2DeltaProposal -Request $Request -Evidence $Evidence -ScopeId $ScopeId -Raw $Raw -Complete $Complete -ProtectedScope:$ProtectedScope
    $r=[ordered]@{state='NOT_APPLICABLE';reason='NO_VALID_BLOCKED_SINGLETON';prior=$old;projection=$old.projection;generated_delta=$null;new_scenarios=0;semantic_trust='UNVERIFIED';production_enabled=$false;ms=0}
    try{
        if($old.scenario_state -cne 'COMPUTED' -or @($old.scenarios).Count -ne 1){return [pscustomobject]$r}
        # Fail closed for a lone blocked hypothesis: retain neutral hints, no arithmetic anchoring.
        $r.projection=New-LfoG2CompactD3Handoff $old.plan $Request $Evidence $old.core_raw
        $r.state='ABSTAIN';$r.reason='NO_UNIQUE_BOUNDED_ALTERNATIVE'
        if($ProtectedScope -or $Evidence.Count -gt 64 -or @($Evidence|Where-Object {$_.Length -gt 4096}).Count -gt 0){throw 'EXPLORATION_LIMIT'}
        $q=(Convert-LfoG2ReviewJson $Raw @('cover','intent','op','bind','delta')).value
        if($q.intent -cne 'BLOCKED' -or @($q.delta.PSObject.Properties).Count -ne 0){throw 'NOT_EMPTY_BLOCKED_DELTA'}
        # A conservative lexical veto is not a general withdrawal detector.
        if(@($Evidence|Where-Object {$_ -match '(?i)\b(?:withdrawn|retracted|rescinded|superseded|revoked)\b'}).Count -gt 0){$r.reason='WITHDRAWAL_CUE';return [pscustomobject]$r}
        $packet=New-LfoG2RecordEvidence $Evidence
        if(@($packet.refs).Count -gt 128){throw 'TOKEN_LIMIT'}
        $delta=Get-LfoG2P115Alternative $Evidence $packet $q
        if($delta.Count -eq 0){return [pscustomobject]$r}
        $newRaw=[ordered]@{cover=$q.cover;intent=$q.intent;op=$q.op;bind=$q.bind;delta=$delta}|ConvertTo-Json -Depth 10 -Compress
        $next=Convert-LfoG2DeltaProposal $Request $Evidence $ScopeId $newRaw $true
        if($next.scenario_state -cne 'COMPUTED' -or @($next.scenarios).Count -ne 2 -or $next.plan.route -cne 'D3' -or $next.plan.decision.disposition -cne 'BLOCKED' -or $next.projection.state -cne 'READY'){
            $r.reason='ALTERNATIVE_VALIDATION_REJECTED: '+$next.reason;return [pscustomobject]$r
        }
        if($q.op -ceq 'PREDICTIVE_VALUE'){
            foreach($s in $next.projection.context.scenarios){$s.computed=Get-LfoG2P115PpvExact $s}
        }
        $next.projection.context.scenario_scope='Two bounded lexical hypotheses, not adjudicated or exhaustive; check source meaning and scope before use.'
        $j=$next.projection.context|ConvertTo-Json -Depth 20 -Compress
        if($j.Length -gt 4096){$r.reason='CONTEXT_LIMIT';return [pscustomobject]$r}
        $next.projection.context_sha256=Get-LfoG2ConstructionHash $j
        $r.projection=$next.projection;$r.state='EXPANDED';$r.reason='VALIDATED_LEXICAL_PAIR';$r.generated_delta=$delta;$r.new_scenarios=1
    }catch{$r.reason=$_.Exception.Message;if($r.state -ceq 'NOT_APPLICABLE'){$r.state='INVALID'}}
    finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
