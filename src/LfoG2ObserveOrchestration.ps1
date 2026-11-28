# P93: experimental observe-only semantic proposal adapter.
. (Join-Path $PSScriptRoot 'LfoG2CesPlan.ps1')
. (Join-Path $PSScriptRoot 'LfoG2ConstructOutput.ps1')
$script:G2ObserveRoles=@{
    SUM=@('left','right');DIFFERENCE=@('left','right');RATE_CHANGE=@('after_hits','after_total','before_hits','before_total')
    UTILITY=@('a_hits','a_false','b_hits','b_false','benefit','cost')
    STRATIFIED_RATES=@('a_easy_hits','a_easy_total','a_hard_hits','a_hard_total','b_easy_hits','b_easy_total','b_hard_hits','b_hard_total')
    PREDICTIVE_VALUE=@('prevalence_pct','sensitivity_pct','specificity_pct')
    MISSING_BOUNDS=@('a_yes','a_no','a_unknown','b_yes','b_no','b_unknown')
    COST_PER_SUCCESS=@('a_cost','a_success','b_cost','b_success')
}
function Get-LfoG2ObserveRoles { $script:G2ObserveRoles }
function New-LfoG2ObserveDecision {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$Raw,[bool]$Complete)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';candidate='ABSTAIN';operation='NONE';modality=$null;coverage=$null;evidence_status=$null;risk=$null;reason='INVALID_PROPOSAL';bindings=@();semantic_trust='UNVERIFIED';ces_plan=$null;execution='OBSERVE_ONLY';allowed_route='D3';production_enabled=$false;ms=0}
    try {
        if(!$Complete -or [string]::IsNullOrWhiteSpace($Raw) -or $Raw.Length -gt 16384){throw 'INCOMPLETE_PROPOSAL'}
        $p=ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
        if($null -eq $p -or $p -is [array] -or @($p.PSObject.Properties).Count -ne 6){throw 'INVALID_SCHEMA'}
        foreach($k in @('modality','coverage','evidence_status','operation','risk','bindings')){if($k -cnotin @($p.PSObject.Properties.Name)){throw 'INVALID_SCHEMA'}}
        if($p.modality -cnotin @('ASSERTIVE','PROTECTED','UNKNOWN') -or $p.coverage -cnotin @('EXACT','MIXED','OPEN','UNKNOWN') -or $p.evidence_status -cnotin @('SUFFICIENT','INSUFFICIENT','CONFLICT','UNKNOWN') -or $p.risk -cnotin @('NONE','PREMISE','CONFLICT','AMBIGUITY','SCOPE','OTHER') -or $p.operation -cnotin (@('NONE')+@($script:G2ObserveRoles.Keys)) -or $p.bindings -isnot [array]){throw 'INVALID_ENUM'}
        $r.modality=$p.modality;$r.coverage=$p.coverage;$r.evidence_status=$p.evidence_status;$r.operation=$p.operation;$r.risk=$p.risk
        $findings=@()
        if($p.risk -cne 'NONE'){
            $findings=@(@{scope_id=$ScopeId;target_ref='request';invariant=('semantic_'+$p.risk);source_ref='request';producer='p93-semantic-proposer';version='1';state='UNKNOWN';status='PROVISIONAL'})
        }
        # Runtime owns the envelope, not semantic trust. No verified findings or eligibility invented.
        $r.ces_plan=New-LfoG2CesPlan -RequestedShape S0 -ScopeId $ScopeId -Findings $findings -TrustedEnvelope
        if($r.ces_plan.state -cne 'PLANNED'){throw 'CES_ENVELOPE_INVALID'}
        if($p.modality -ceq 'PROTECTED'){
            $r.candidate='D3';$r.reason='PRESERVE_TASK_SCOPE';$r.state='PROPOSED';return [pscustomobject]$r
        }
        if($p.evidence_status -cin @('CONFLICT','INSUFFICIENT','UNKNOWN') -or $p.modality -ceq 'UNKNOWN' -or $p.coverage -ceq 'UNKNOWN' -or $p.risk -cin @('CONFLICT','AMBIGUITY')){
            $r.reason='INHIBIT_UNRESOLVED';$r.state='PROPOSED';return [pscustomobject]$r
        }
        if($p.coverage -ceq 'OPEN' -or $p.operation -ceq 'NONE'){
            $r.candidate='D3';$r.reason='OPEN_OR_UNSUPPORTED';$r.state='PROPOSED';return [pscustomobject]$r
        }
        $roles=$script:G2ObserveRoles[$p.operation]
        if(@($p.bindings).Count -ne $roles.Count){throw 'INCOMPLETE_BINDINGS'}
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $bound=New-Object 'System.Collections.Generic.List[object]'
        foreach($b in $p.bindings){
            if($null -eq $b -or @($b.PSObject.Properties).Count -ne 3 -or $b.role -cnotin $roles -or !$seen.Add([string]$b.role) -or $b.source -isnot [string] -or $b.literal -isnot [string] -or $b.literal -cnotmatch '\A[+-]?[0-9]{1,9}(?:\.[0-9]{1,6})?\z'){throw 'INVALID_BINDING'}
            $indices=@(for($i=0;$i -lt $Evidence.Count;$i++){if($Evidence[$i] -ceq $b.source){$i}})
            if($indices.Count -ne 1){throw 'SOURCE_NOT_UNIQUE_OR_MISSING'}
            $src=$Evidence[$indices[0]]
            $rx='(?<![\p{L}\p{N}.,+-])'+[regex]::Escape($b.literal)+'(?![\p{L}\p{N}.,+-])'
            $m=[regex]::Matches($src,$rx)
            if($m.Count -ne 1){throw 'TOKEN_NOT_UNIQUE_OR_MISSING'}
            foreach($old in $bound){if($old.source_index -eq $indices[0] -and $old.start -lt ($m[0].Index+$m[0].Length) -and $m[0].Index -lt ($old.start+$old.length)){throw 'OVERLAPPING_BINDINGS'}}
            $bound.Add([pscustomobject]@{role=$b.role;source_index=$indices[0];source=$src;source_sha256=(Get-LfoG2ConstructionHash $src);literal=$b.literal;start=$m[0].Index;length=$m[0].Length})
        }
        $r.bindings=$bound.ToArray()
        $d1=$p.operation -cin @('SUM','DIFFERENCE','RATE_CHANGE')
        if($p.coverage -ceq 'EXACT' -and $d1){
            if($p.operation -ceq 'RATE_CHANGE'){
                $v=@{};foreach($b in $bound){$v[$b.role]=[decimal]::Parse($b.literal,[Globalization.CultureInfo]::InvariantCulture)}
                foreach($x in $v.Values){if($x -lt 0 -or $x -ne [decimal]::Truncate($x)){throw 'INVALID_COUNT'}}
                try {
                    $null=Get-LfoG2ExactRatePercent $v.after_hits $v.after_total
                    $null=Get-LfoG2ExactRatePercent $v.before_hits $v.before_total
                } catch {
                    if($_.Exception.Message -cnotin @('ROUNDING_UNSPECIFIED','INVALID_RATE')){throw}
                    $r.state='PROPOSED';$r.reason=$_.Exception.Message;return [pscustomobject]$r
                }
            }
            $r.candidate='D1';$r.reason='EXACT_LEXICAL_CANDIDATE'
        }elseif($p.coverage -ceq 'MIXED' -and !$d1){
            $r.candidate='D2B';$r.reason='HYBRID_LEXICAL_CANDIDATE'
        }else{$r.candidate='D3';$r.reason='UNSUPPORTED_COVERAGE_OPERATION'}
        $r.state='PROPOSED'
    }catch{$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
