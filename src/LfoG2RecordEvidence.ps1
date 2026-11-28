# P96: record-scoped references, source order preserved, no inferred entity labels.
. (Join-Path $PSScriptRoot 'LfoG2Applicability.ps1')
function New-LfoG2RecordEvidence {
    param([string[]]$Evidence)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $tokens=@(Get-LfoG2ApplicabilityTokens $Evidence)
    $hashes=@(foreach($line in $Evidence){Get-LfoG2ConstructionHash $line})
    $sorted=@($hashes|Sort-Object -Unique)
    $records=New-Object 'System.Collections.Generic.List[object]'
    $refs=New-Object 'System.Collections.Generic.List[object]'
    $occurrences=@{}
    for($i=0;$i -lt $Evidence.Count;$i++){
        $hash=$hashes[$i];$rank=[array]::IndexOf($sorted,$hash)
        if(!$occurrences.ContainsKey($hash)){$occurrences[$hash]=0}
        $occ=[int]$occurrences[$hash];$occurrences[$hash]=$occ+1
        $rid='r'+$rank
        # Identical records have no distinct content identity; distinguish occurrences only.
        if(@($hashes|Where-Object {$_ -ceq $hash}).Count -gt 1){$rid+='d'+$occ}
        $values=[ordered]@{};$n=0
        foreach($t in ($tokens|Where-Object source_index -eq $i)){
            $key=$rid+'n'+$n;$n++
            $values[$key]=$t.literal
            $refs.Add([pscustomobject]@{ref=$key;token_id=$t.id;source_index=$i;source_sha256=$hash;start=$t.start;length=$t.length;literal=$t.literal})
        }
        $records.Add([pscustomobject][ordered]@{record=$rid;text=$Evidence[$i];values=$values})
    }
    $sw.Stop()
    [pscustomobject]@{records=$records.ToArray();refs=$refs.ToArray();tokens=$tokens;ms=$sw.Elapsed.TotalMilliseconds}
}
function Convert-LfoG2RecordProposal {
    param([string]$Raw,[bool]$Complete,$Packet)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';reason='INVALID_RECORD_PROPOSAL';raw=$null;ms=0}
    try {
        if(!$Complete -or [string]::IsNullOrWhiteSpace($Raw) -or $Raw.Length -gt 8192){throw 'INCOMPLETE_PROPOSAL'}
        $p=ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
        if($null -eq $p -or $p -is [array] -or @($p.PSObject.Properties).Count -ne 3){throw 'INVALID_SCHEMA'}
        foreach($k in @('intent','op','bind')){if($k -cnotin @($p.PSObject.Properties.Name)){throw 'INVALID_SCHEMA'}}
        if($p.bind -isnot [pscustomobject]){throw 'INVALID_BINDINGS'}
        $bind=[ordered]@{}
        foreach($prop in $p.bind.PSObject.Properties){
            if($prop.Value -isnot [string] -or $prop.Value -cnotmatch '\Ar[0-9]+(?:d[0-9]+)?n[0-9]+\z'){throw 'INVALID_RECORD_REF'}
            $hit=@($Packet.refs|Where-Object ref -ceq $prop.Value)
            if($hit.Count -ne 1){throw 'UNKNOWN_RECORD_REF'}
            $bind[$prop.Name]=$hit[0].token_id
        }
        $r.raw=(@{intent=$p.intent;op=$p.op;bind=$bind}|ConvertTo-Json -Depth 8 -Compress)
        $r.state='TRANSLATED';$r.reason='EXACT_REFERENCE_MAPPING'
    }catch{$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
