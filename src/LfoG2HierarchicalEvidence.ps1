# P100: preserve parent context, classify leaf units; no inferred claim boundaries.
. (Join-Path $PSScriptRoot 'LfoG2UnitEvidence.ps1')
function New-LfoG2HierarchicalEvidence {
    param($Packet)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $unit=New-LfoG2UnitEvidence $Packet
    $presented=New-Object 'System.Collections.Generic.List[object]'
    $split=0
    for($i=0;$i -lt $Packet.records.Count;$i++){
        $rec=$Packet.records[$i]
        $ss=@($unit.spans|Where-Object source_index -eq $i)
        if($ss.Count -eq 1){$presented.Add($rec);continue}
        $split++
        $children=@(foreach($s in $ss){
            $hit=@($unit.records|Where-Object record -ceq $s.id)
            if($hit.Count -ne 1){throw 'HIERARCHY_UNIT_MISSING'}
            [pscustomobject][ordered]@{record=$s.id;text=$hit[0].text;values=$hit[0].values}
        })
        if(($children.text -join '') -cne $rec.text){throw 'HIERARCHY_ROUNDTRIP_FAILED'}
        $presented.Add([pscustomobject][ordered]@{record=$rec.record;text=$rec.text;units=$children})
    }
    $sw.Stop()
    if($split -eq 0){
        return [pscustomobject]@{records=$Packet.records;refs=$Packet.refs;spans=$unit.spans;presented=$Packet.records;split_record_count=0;ms=$sw.Elapsed.TotalMilliseconds}
    }
    [pscustomobject]@{records=$unit.records;refs=$unit.refs;spans=$unit.spans;presented=$presented.ToArray();split_record_count=$split;ms=$sw.Elapsed.TotalMilliseconds}
}
