# P98: evidence-first accounting; coverage is a hypothesis, never a trust attestation.
. (Join-Path $PSScriptRoot 'LfoG2CoverageProposal.ps1')
function Convert-LfoG2EvidenceFirstProposal {
    param([string]$Raw,[bool]$Complete,$Packet)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';reason='INVALID_EVIDENCE_FIRST';raw=$null;coverage=$null;coverage_first=$false;inhibited=$false;used_records=@();core_validated=$false;ms=0}
    try {
        if(!$Complete -or [string]::IsNullOrWhiteSpace($Raw) -or $Raw.Length -gt 8192){throw 'INCOMPLETE_PROPOSAL'}
        $p=ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
        if($null -eq $p -or $p -is [array] -or @($p.PSObject.Properties).Count -ne 4){throw 'INVALID_SCHEMA'}
        foreach($k in @('cover','intent','op','bind')){if($k -cnotin @($p.PSObject.Properties.Name)){throw 'INVALID_SCHEMA'}}
        $names=@($p.PSObject.Properties.Name);$r.coverage_first=($names[0] -ceq 'cover')
        if($p.intent -isnot [string] -or $p.intent -cnotin @('NONE','BLOCKED','EXACT','MIXED') -or $p.cover -isnot [pscustomobject]){throw 'INVALID_COVERAGE'}
        $ids=@($Packet.records|ForEach-Object record);$props=@($p.cover.PSObject.Properties)
        if($props.Count -ne $ids.Count){throw 'INCOMPLETE_RECORD_ACCOUNTING'}
        foreach($prop in $props){
            if($prop.Name -cnotin $ids -or $prop.Value -isnot [string] -or $prop.Value -cnotin @('A','I','S','C','Q')){throw 'INVALID_RECORD_ACCOUNTING'}
        }
        foreach($id in $ids){if($id -cnotin @($props.Name)){throw 'MISSING_RECORD_ACCOUNTING'}}
        $r.coverage=$p.cover
        $unresolved=@($props|Where-Object {$_.Value -cin @('C','Q')}).Count -gt 0
        $active=$p.intent -cin @('EXACT','MIXED')
        if($p.intent -ceq 'NONE' -and $unresolved){throw 'INCONSISTENT_NONE'}
        # A complete conflict declaration inhibits calculation even if operands are malformed.
        # This is not a successful operand validation; the original proposal is retained.
        if($unresolved){
            $r.raw=(@{intent='BLOCKED';op='NONE';bind=@{}}|ConvertTo-Json -Compress)
            $r.inhibited=$active;$r.reason='DECLARED_UNRESOLVED_EVIDENCE'
        }else{
            $core=@{intent=$p.intent;op=$p.op;bind=$p.bind}|ConvertTo-Json -Depth 8 -Compress
            $t=Convert-LfoG2RecordProposal $core $true $Packet
            if($t.state -cne 'TRANSLATED'){throw $t.reason}
            $selected=@(foreach($b in $p.bind.PSObject.Properties){
                $hit=@($Packet.refs|Where-Object ref -ceq $b.Value)
                if($hit.Count -ne 1){throw 'UNKNOWN_RECORD_REF'}
                $Packet.records[$hit[0].source_index].record
            })
            if(!$active -and ($selected.Count -ne 0 -or $p.op -cne 'NONE')){throw 'NONEMPTY_INACTIVE_BINDING'}
            if($p.intent -ceq 'NONE' -and @($props|Where-Object Value -cne 'I').Count -ne 0){throw 'INCONSISTENT_NONE'}
            foreach($id in $selected){if($p.cover.PSObject.Properties[$id].Value -cne 'A'){throw 'SELECTED_RECORD_NOT_ADMISSIBLE'}}
            $r.used_records=@($selected|Sort-Object -Unique)
            $r.raw=$t.raw;$r.reason='ACCOUNTED_NOT_CERTIFIED';$r.core_validated=$true
        }
        $r.state='TRANSLATED'
    }catch{$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
