# P99: lossless syntactic evidence units. Not a semantic claim extractor.
. (Join-Path $PSScriptRoot 'LfoG2EvidenceFirstProposal.ps1')
function New-LfoG2UnitEvidence {
    param($Packet)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $units=New-Object 'System.Collections.Generic.List[object]'
    $refs=New-Object 'System.Collections.Generic.List[object]'
    $spans=New-Object 'System.Collections.Generic.List[object]'
    $boundary=[regex]::new(';[ \t]*|(?:\r\n|\r|\n)+|(?<=[.!?])[ \t]+(?=[A-Z])')
    for($i=0;$i -lt $Packet.records.Count;$i++){
        $rec=$Packet.records[$i];$src=[string]$rec.text
        $ends=New-Object 'System.Collections.Generic.List[int]'
        $last=0
        foreach($m in $boundary.Matches($src)){
            $end=$m.Index+$m.Length
            if($end -lt $src.Length -and ![string]::IsNullOrWhiteSpace($src.Substring($last,$end-$last)) -and ![string]::IsNullOrWhiteSpace($src.Substring($end))){
                $ends.Add($end);$last=$end
            }
        }
        $ends.Add($src.Length)
        $start=0;$part=0
        foreach($end in $ends){
            $uid=if($ends.Count -eq 1){$rec.record}else{$rec.record+'s'+$part}
            $values=[ordered]@{};$unitIndex=$units.Count
            foreach($rr in @($Packet.refs|Where-Object source_index -eq $i)){
                if($rr.start -ge $start -and ($rr.start+$rr.length) -le $end){
                    $values[$rr.ref]=$rr.literal
                    # Adapter index is unit-local, original provenance remains explicit.
                    $refs.Add([pscustomobject]@{ref=$rr.ref;token_id=$rr.token_id;source_index=$unitIndex;original_source_index=$i;source_sha256=$rr.source_sha256;start=$rr.start;length=$rr.length;literal=$rr.literal})
                }
            }
            $u=[ordered]@{record=$uid;text=$src.Substring($start,$end-$start);values=$values}
            if($ends.Count -gt 1){$u.parent=$rec.record}
            $units.Add([pscustomobject]$u)
            $spans.Add([pscustomobject]@{id=$uid;parent=$rec.record;source_index=$i;start=$start;length=$end-$start})
            $start=$end;$part++
        }
        $rebuilt=(@($units|Where-Object {$_.record -ceq $rec.record -or $_.parent -ceq $rec.record}|ForEach-Object text) -join '')
        if($rebuilt -cne $src){throw 'UNIT_ROUNDTRIP_FAILED'}
    }
    if($refs.Count -ne @($Packet.refs).Count -or @($refs.ref|Sort-Object -Unique).Count -ne $refs.Count){throw 'UNIT_REFERENCE_PARTITION_FAILED'}
    foreach($rr in $Packet.refs){
        $hit=@($refs|Where-Object ref -ceq $rr.ref)
        if($hit.Count -ne 1 -or $hit[0].token_id -cne $rr.token_id -or $hit[0].original_source_index -ne $rr.source_index -or $hit[0].start -ne $rr.start -or $hit[0].length -ne $rr.length -or $hit[0].literal -cne $rr.literal -or $hit[0].source_sha256 -cne $rr.source_sha256){throw 'UNIT_REFERENCE_CHANGED'}
    }
    $sw.Stop()
    [pscustomobject]@{records=$units.ToArray();refs=$refs.ToArray();spans=$spans.ToArray();ms=$sw.Elapsed.TotalMilliseconds}
}
