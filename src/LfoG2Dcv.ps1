# P102: bounded deterministic counterfactual verification (observe only).
. (Join-Path $PSScriptRoot 'LfoG2RoleSignature.ps1')

function Get-LfoG2DcvOutcome {
    param([string[]]$Evidence,$Decision)
    if($Decision.candidate -cnotin @('D1','D2B')){throw 'NO_COMPUTABLE_CANDIDATE'}
    $v=@{}
    foreach($b in $Decision.bindings){$v[$b.role]=[decimal]::Parse($b.literal,[Globalization.CultureInfo]::InvariantCulture)}
    if($Decision.candidate -ceq 'D1'){
        switch -CaseSensitive ($Decision.operation){
            'SUM' {return [ordered]@{result=($v.left+$v.right)}}
            'DIFFERENCE' {return [ordered]@{result=($v.left-$v.right)}}
            'RATE_CHANGE' {
                $after=Get-LfoG2ExactRatePercent $v.after_hits $v.after_total
                $before=Get-LfoG2ExactRatePercent $v.before_hits $v.before_total
                return [ordered]@{after_pct=$after;before_pct=$before;change_pp=($after-$before)}
            }
            default {throw 'UNSUPPORTED_D1'}
        }
    }
    $segments=@(for($i=0;$i -lt $Evidence.Count;$i++){@{id=('e'+$i);role='EVIDENCE';text=$Evidence[$i]}})
    $inputs=@(foreach($b in $Decision.bindings){@{name=$b.role;source_id=('e'+$b.source_index);start=$b.start;length=$b.length;lexeme=$b.literal}})
    $w=Get-LfoCesWitness @{segments=$segments;witness=@{operation=$Decision.operation;inputs=$inputs}}
    if($w.status -cne 'COMPUTED'){throw 'WITNESS_NOT_COMPUTABLE'}
    return $w.results
}

function Test-LfoG2DcvOutcomeEqual($A,$B){
    if($null -eq $A -or $null -eq $B -or $A.Count -ne $B.Count){return $false}
    foreach($k in $A.Keys){
        if($k -cnotin @($B.Keys)){return $false}
        $x=$A[$k];$y=$B[$k]
        if($x -is [double] -and $y -is [double]){
            $scale=[Math]::Max(1.0,[Math]::Max([Math]::Abs($x),[Math]::Abs($y)))
            if([Math]::Abs($x-$y) -gt 1e-12*$scale){return $false}
        }elseif($x -cne $y){return $false}
    }
    return $true
}

function Get-LfoG2DcvTemplates {
    param([string[]]$Evidence,[object[]]$Tokens)
    for($i=0;$i -lt $Evidence.Count;$i++){
        $src=$Evidence[$i];$tt=@($Tokens|Where-Object source_index -eq $i|Sort-Object start)
        $chunks=New-Object 'System.Collections.Generic.List[string]';$pos=0
        foreach($t in $tt){
            $chunks.Add($src.Substring($pos,$t.start-$pos));$pos=$t.start+$t.length
        }
        $chunks.Add($src.Substring($pos))
        # Serialize the exact nonnumeric chunks, avoiding placeholder collisions.
        $shape=ConvertTo-Json -InputObject ($chunks.ToArray()) -Compress
        # A leading standalone uppercase label is only a lexical cue, not an identity proof.
        $m=[regex]::Match($src,'\A[ \t]*([A-Z])(?=[: \t])')
        $label=if($m.Success){$m.Groups[1].Value.ToLowerInvariant()}else{$null}
        [pscustomobject]@{source_index=$i;shape=$shape;tokens=$tt;label=$label}
    }
}

function Invoke-LfoG2DcvAlternative {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,[string]$Intent,[string]$Operation,$Map,[string]$Kind,[int]$From=-1,[int]$To=-1,$OriginalOutcome)
    $raw=@{intent=$Intent;op=$Operation;bind=$Map}|ConvertTo-Json -Depth 8 -Compress
    $d=New-LfoG2ApplicabilityDecision -Request $Request -Evidence $Evidence -ScopeId $ScopeId -Raw $raw -Complete $true
    $out=$null;$status='DOMAIN_OR_CONTRACT_UNRESOLVED'
    if($d.candidate -cin @('D1','D2B')){
        $out=Get-LfoG2DcvOutcome $Evidence $d
        $status=if(Test-LfoG2DcvOutcomeEqual $OriginalOutcome $out){'STABLE'}else{'CHANGED'}
    }
    [pscustomobject]@{kind=$Kind;from_source=$From;to_source=$To;raw=$raw;decision=$d;outcome=$out;status=$status}
}

function Invoke-LfoG2Dcv {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,$Translation,$Decision)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='NOT_APPLICABLE';reason='NOT_ACTIVE_CANDIDATE';inhibit=$false;semantic_trust='UNVERIFIED';identity_cues=@();identity_mismatches=@();original_outcome=$null;alternatives=@();alternative_count=0;ms=0}
    $alternatives=New-Object 'System.Collections.Generic.List[object]'
    $mismatches=New-Object 'System.Collections.Generic.List[object]'
    try{
        if($Decision.candidate -cin @('D1','D2B')){
            $r.state='NO_CHALLENGE_FOUND';$r.reason='BOUNDED_CHECK_NOT_CERTIFICATION'
            if($Translation.state -cne 'TRANSLATED' -or !$Translation.core_validated){throw 'INVALID_ORIGINAL_CORE'}
            if($Evidence.Count -gt 64 -or @($Evidence|Where-Object {$_.Length -gt 4096}).Count -gt 0){throw 'EVIDENCE_LIMIT'}
            $tokens=@(Get-LfoG2ApplicabilityTokens $Evidence)
            if($tokens.Count -gt 128){throw 'TOKEN_LIMIT'}
            $p=ConvertFrom-Json -InputObject $Translation.raw -ErrorAction Stop
            $templates=@(Get-LfoG2DcvTemplates $Evidence $tokens)
            $map=[ordered]@{}
            foreach($b in $Decision.bindings){
                $hit=@($tokens|Where-Object {$_.source_index -eq $b.source_index -and $_.start -eq $b.start -and $_.length -eq $b.length -and $_.literal -ceq $b.literal})
                if($hit.Count -ne 1 -or $b.source_sha256 -cne (Get-LfoG2ConstructionHash $Evidence[$b.source_index])){throw 'ORIGINAL_PROVENANCE_MISMATCH'}
                $map[$b.role]=$hit[0].id
                if($p.bind.PSObject.Properties[$b.role].Value -cne $hit[0].id){throw 'ORIGINAL_BINDING_MISMATCH'}
            }
            $groups=@($map.Keys|ForEach-Object {if($_ -cmatch '\A([a-z])_'){$Matches[1]}}|Sort-Object -Unique)
            $labels=@($templates|Where-Object {$null -ne $_.label -and $_.label -cin $groups}|ForEach-Object label|Sort-Object -Unique)
            $r.identity_cues=@($templates|Where-Object {$null -ne $_.label -and $_.label -cin $groups}|Select-Object source_index,label)
            # Only paired explicitly labelled subject groups. Do not infer aliases or label absent subjects.
            if($groups.Count -eq 2 -and $labels.Count -eq 2){
                foreach($b in $Decision.bindings){
                    if($b.role -cmatch '\A([a-z])_'){
                        $expected=$Matches[1];$actual=$templates[$b.source_index].label
                        if($null -ne $actual -and $actual -cin $groups -and $actual -cne $expected){
                            $mismatches.Add([pscustomobject]@{role=$b.role;expected_label=$expected;observed_label=$actual;source_index=$b.source_index})
                        }
                    }
                }
            }
            $r.identity_mismatches=$mismatches.ToArray()
            if($mismatches.Count -gt 0){
                $r.inhibit=$true;$r.state='INHIBIT';$r.reason='EXPLICIT_SUBJECT_LABEL_MISMATCH'
                # Counterfactual full exchange of paired role groups, never an automatic repair.
                $swap=[ordered]@{};$paired=$true
                foreach($k in $map.Keys){
                    if($k -cmatch '\A([a-z])_(.+)\z'){
                        $g=$Matches[1];$suffix=$Matches[2];$other=@($groups|Where-Object {$_ -cne $g})
                        if($other.Count -ne 1 -or !$map.Contains($other[0]+'_'+$suffix)){$paired=$false;break}
                        $swap[$k]=$map[$other[0]+'_'+$suffix]
                    }else{$swap[$k]=$map[$k]}
                }
                if($paired){
                    $r.original_outcome=Get-LfoG2DcvOutcome $Evidence $Decision
                    $alternatives.Add((Invoke-LfoG2DcvAlternative $Request $Evidence $ScopeId $p.intent $p.op $swap 'PAIRED_SUBJECT_EXCHANGE' -OriginalOutcome $r.original_outcome))
                }
            }
            # Alternate record: identical nonnumeric chunks and arity; unbound numeric
            # fields (potential scope/year/identifier) must be identical. No arbitrary permutations.
            $usedSources=@($Decision.bindings.source_index|Sort-Object -Unique)
            foreach($src in $usedSources){
                $orig=$templates[$src];$bound=@($Decision.bindings|Where-Object source_index -eq $src)
                $indices=@(foreach($b in $bound){
                    for($i=0;$i -lt $orig.tokens.Count;$i++){
                        if($orig.tokens[$i].start -eq $b.start){$i;break}
                    }
                })
                if($indices.Count -ne $bound.Count){throw 'SOURCE_ROLE_PARTITION_MISMATCH'}
                foreach($alt in $templates){
                    if($alt.source_index -cin $usedSources -or $alt.shape -cne $orig.shape -or $alt.tokens.Count -ne $orig.tokens.Count){continue}
                    $changed=$false;$sameScope=$true
                    for($i=0;$i -lt $orig.tokens.Count;$i++){
                        $x=[decimal]::Parse($orig.tokens[$i].literal,[Globalization.CultureInfo]::InvariantCulture)
                        $y=[decimal]::Parse($alt.tokens[$i].literal,[Globalization.CultureInfo]::InvariantCulture)
                        if($x -ne $y){
                            if($i -cin $indices){$changed=$true}else{$sameScope=$false;break}
                        }
                    }
                    if(!$changed -or !$sameScope){continue}
                    if($alternatives.Count -ge 32){throw 'ALTERNATIVE_LIMIT'}
                    $copy=[ordered]@{};foreach($k in $map.Keys){$copy[$k]=$map[$k]}
                    for($j=0;$j -lt $bound.Count;$j++){$copy[$bound[$j].role]=$alt.tokens[$indices[$j]].id}
                    if($null -eq $r.original_outcome){$r.original_outcome=Get-LfoG2DcvOutcome $Evidence $Decision}
                    $trial=Invoke-LfoG2DcvAlternative $Request $Evidence $ScopeId $p.intent $p.op $copy 'SAME_TEMPLATE_SUBSTITUTION' $src $alt.source_index $r.original_outcome
                    $alternatives.Add($trial)
                    if($trial.status -cne 'STABLE'){
                        $r.inhibit=$true;$r.state='INHIBIT'
                        if($r.reason -cne 'EXPLICIT_SUBJECT_LABEL_MISMATCH'){$r.reason='SAME_TEMPLATE_OUTCOME_UNRESOLVED'}
                    }
                }
            }
            if(!$r.inhibit -and $alternatives.Count -gt 0){$r.state='STABLE_ON_TESTED_ALTERNATIVES';$r.reason='BOUNDED_CHECK_NOT_CERTIFICATION'}
        }
    }catch{
        $r.state='NOT_EVALUATED';$r.reason=$_.Exception.Message
        # Preserve a previously established veto; do not certify a partial check.
    }finally{
        $r.alternatives=$alternatives.ToArray();$r.alternative_count=$alternatives.Count
        $sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds
    }
    [pscustomobject]$r
}

function New-LfoG2DcvDecision {
    param($Original,$Dcv)
    $copy=[ordered]@{};foreach($p in $Original.PSObject.Properties){$copy[$p.Name]=$p.Value}
    if($Dcv.inhibit){
        $copy.state='PROPOSED';$copy.candidate='D3';$copy.disposition='BLOCKED'
        $copy.reason=('DCV: '+$Dcv.reason);$copy.operation='NONE';$copy.bindings=@()
    }
    # No counterfactual substitution, no trust upgrade, no production activation.
    [pscustomobject]$copy
}
