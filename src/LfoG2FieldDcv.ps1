# P103: independent exact field-label invariant; explicit structured cues only.
. (Join-Path $PSScriptRoot 'LfoG2Dcv.ps1')
function Get-LfoG2ExplicitFields {
    param([string[]]$Evidence,[string]$Operation)
    $roles=@((Get-LfoG2ObserveRoles)[$Operation])
    $tokens=@(Get-LfoG2ApplicabilityTokens $Evidence)
    foreach($t in $tokens){
        $src=$Evidence[$t.source_index]
        $prefix=$src.Substring(0,$t.start)
        $suffix=$src.Substring($t.start+$t.length)
        # Entire explicit field: name=value, delimited by start, colon, comma or semicolon.
        # No natural-language synonyms, no inference from order or magnitude.
        $m=[regex]::Match($prefix,'(?:\A|[:;,])[ \t]*([a-z][a-z0-9_]*)[ \t]*=[ \t]*\z')
        if(!$m.Success -or $suffix -cnotmatch '\A[ \t]*(?:[,;]|\z)'){continue}
        $key=$m.Groups[1].Value
        $subject=[regex]::Match($src,'\A[ \t]*([A-Z]):')
        $role=$null
        if($key -cin $roles){$role=$key}
        elseif($subject.Success){
            $candidate=$subject.Groups[1].Value.ToLowerInvariant()+'_'+$key
            if($candidate -cin $roles){$role=$candidate}
        }
        if($null -ne $role){
            [pscustomobject]@{role=$role;token_id=$t.id;source_index=$t.source_index;start=$t.start;length=$t.length;literal=$t.literal}
        }
    }
}
function Invoke-LfoG2FieldDcv {
    param([string]$Request,[string[]]$Evidence,[string]$ScopeId,$Packet,$Translation,$Original,$Dcv,$Baseline)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='NOT_APPLICABLE';reason='NOT_ACTIVE';inhibit=$false;fields=@();mismatches=@();repair=$null;ms=0;semantic_trust='UNVERIFIED'}
    try{
        if($Original.candidate -cin @('D1','D2B') -and $Translation.core_validated){
            if($Evidence.Count -gt 64 -or @($Evidence|Where-Object {$_.Length -gt 4096}).Count -gt 0){throw 'EVIDENCE_LIMIT'}
            $r.state='NO_CHALLENGE_FOUND';$r.reason='EXACT_FIELD_CUES_ONLY'
            $fields=@(Get-LfoG2ExplicitFields $Evidence $Original.operation)
            $r.fields=$fields
            $mismatches=@(foreach($b in $Original.bindings){
                $hit=@($fields|Where-Object {$_.source_index -eq $b.source_index -and $_.start -eq $b.start -and $_.length -eq $b.length})
                if($hit.Count -eq 1 -and $hit[0].role -cne $b.role){[pscustomobject]@{bound_role=$b.role;field_role=$hit[0].role;source_index=$b.source_index;literal=$b.literal}}
            })
            $r.mismatches=$mismatches
            if($mismatches.Count -gt 0){$r.inhibit=$true;$r.state='INHIBIT';$r.reason='EXPLICIT_FIELD_ROLE_MISMATCH'}
            # Reconstruction is a separate counterfactual, never the delivered decision.
            if($r.inhibit -or $Dcv.inhibit){
                $p=ConvertFrom-Json -InputObject $Translation.raw -ErrorAction Stop
                $map=[ordered]@{};$ok=$true
                foreach($role in @((Get-LfoG2ObserveRoles)[$Original.operation])){
                    $hit=@($fields|Where-Object role -ceq $role)
                    if($hit.Count -ne 1){$ok=$false;break}
                    $id=$Packet.records[$hit[0].source_index].record
                    if($Translation.coverage.PSObject.Properties[$id].Value -cne 'A'){$ok=$false;break}
                    $map[$role]=$hit[0].token_id
                }
                if($ok -and @($map.Values|Sort-Object -Unique).Count -eq $map.Count){
                    $refbind=[ordered]@{}
                    foreach($key in $map.Keys){
                        $hit=@($Packet.refs|Where-Object token_id -ceq $map[$key])
                        if($hit.Count -ne 1){throw 'REPAIR_REFERENCE_MISSING'}
                        $refbind[$key]=$hit[0].ref
                    }
                    $raw=[ordered]@{cover=$Translation.coverage;intent=$p.intent;op=$p.op;bind=$refbind}|ConvertTo-Json -Depth 8 -Compress
                    $t=Convert-LfoG2EvidenceFirstProposal $raw $true $Packet
                    $d=New-LfoG2ApplicabilityDecision -Request $Request -Evidence $Evidence -ScopeId $ScopeId -Raw $t.raw -Complete ($t.state -ceq 'TRANSLATED')
                    $v=Invoke-LfoG2Dcv $Request $Evidence $ScopeId $t $d
                    $eligible=$d.candidate -cin @('D1','D2B') -and !$v.inhibit -and $v.state -cne 'NOT_EVALUATED'
                    $r.repair=[pscustomobject]@{raw=$raw;decision=$d;dcv=$v;eligible=$eligible;semantic_trust='UNVERIFIED'}
                }
            }
        }
    }catch{$r.state='NOT_EVALUATED';$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
function New-LfoG2FieldDcvDecision($Baseline,$Field){
    $copy=[ordered]@{};foreach($p in $Baseline.PSObject.Properties){$copy[$p.Name]=$p.Value}
    if($Field.inhibit -and $Baseline.candidate -cin @('D1','D2B')){
        $copy.state='PROPOSED';$copy.candidate='D3';$copy.disposition='BLOCKED';$copy.reason='DCV: EXPLICIT_FIELD_ROLE_MISMATCH';$copy.operation='NONE';$copy.bindings=@()
    }
    [pscustomobject]$copy
}
