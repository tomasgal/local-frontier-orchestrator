# P97: exhaustive record accounting, conditional inhibition, no semantic certification.
. (Join-Path $PSScriptRoot 'LfoG2RecordEvidence.ps1')
function Convert-LfoG2CoverageProposal {
    param([string]$Raw,[bool]$Complete,$Packet)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';reason='INVALID_COVERAGE_PROPOSAL';raw=$null;coverage=$null;inhibited=$false;ms=0}
    try {
        if(!$Complete -or [string]::IsNullOrWhiteSpace($Raw) -or $Raw.Length -gt 8192){throw 'INCOMPLETE_PROPOSAL'}
        $p=ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
        if($null -eq $p -or $p -is [array] -or @($p.PSObject.Properties).Count -ne 4){throw 'INVALID_SCHEMA'}
        foreach($k in @('intent','op','bind','cover')){if($k -cnotin @($p.PSObject.Properties.Name)){throw 'INVALID_SCHEMA'}}
        if($p.intent -isnot [string] -or $p.intent -cnotin @('NONE','BLOCKED','EXACT','MIXED') -or $p.cover -isnot [pscustomobject]){throw 'INVALID_COVERAGE'}
        $ids=@($Packet.records|ForEach-Object record)
        $props=@($p.cover.PSObject.Properties)
        if($props.Count -ne $ids.Count){throw 'INCOMPLETE_RECORD_ACCOUNTING'}
        foreach($prop in $props){
            if($prop.Name -cnotin $ids -or $prop.Value -isnot [string] -or $prop.Value -cnotin @('U','I','R','C','Q')){throw 'INVALID_RECORD_ACCOUNTING'}
        }
        foreach($id in $ids){if($id -cnotin @($props.Name)){throw 'MISSING_RECORD_ACCOUNTING'}}
        $core=@{intent=$p.intent;op=$p.op;bind=$p.bind}|ConvertTo-Json -Depth 8 -Compress
        $t=Convert-LfoG2RecordProposal $core $true $Packet
        if($t.state -cne 'TRANSLATED'){throw $t.reason}
        $selected=@(foreach($b in $p.bind.PSObject.Properties){
            $hit=@($Packet.refs|Where-Object ref -ceq $b.Value)
            if($hit.Count -ne 1){throw 'UNKNOWN_RECORD_REF'}
            $Packet.records[$hit[0].source_index].record
        })
        $active=$p.intent -cin @('EXACT','MIXED')
        if(!$active -and ($selected.Count -ne 0 -or $p.op -cne 'NONE')){throw 'NONEMPTY_INACTIVE_BINDING'}
        foreach($prop in $props){
            $used=$prop.Name -cin $selected
            if($prop.Value -ceq 'U' -and !$used){throw 'UNBOUND_USED_RECORD'}
            if($used -and $prop.Value -cnotin @('U','C','Q')){throw 'SELECTED_RECORD_MARKED_UNUSED'}
        }
        $r.coverage=$p.cover
        # The record accounting is a model assertion, not independent evidence.
        # Hard veto only for a declared unresolved conflict/uncertainty.
        $unresolved=@($props|Where-Object {$_.Value -cin @('C','Q')}).Count -gt 0
        if($unresolved -and $p.intent -cne 'NONE'){
            $r.raw=(@{intent='BLOCKED';op='NONE';bind=@{}}|ConvertTo-Json -Compress)
            $r.inhibited=$active;$r.reason='DECLARED_UNRESOLVED_EVIDENCE'
        }elseif($p.intent -ceq 'NONE' -and $unresolved){throw 'INCONSISTENT_NONE'}
        else{$r.raw=$t.raw;$r.reason='ACCOUNTED_NOT_CERTIFIED'}
        $r.state='TRANSLATED'
    }catch{$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
