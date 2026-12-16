# Research-only projection of an admitted, structured source. No inference from prose.
function Read-G123SourceTuple([string]$Content,[string]$Span) {
    $parts=$Content.Split([char]10)
    if ($parts.Length -ne 2 -or !$parts[0].Equals($Span)) { return $null }
    $f=$parts[1].Split([char]'|')
    if ($f.Length -ne 11 -or !$f[0].Equals('SOURCE/1')) { return $null }
    foreach ($i in 1,2,3,6) { if ($f[$i] -cnotmatch '\A[a-z][a-z0-9-]{0,39}\z') {return $null} }
    $ci=[Globalization.CultureInfo]::InvariantCulture
    try {
        $start=[datetime]::ParseExact($f[4],'yyyyMMdd',$ci)
        $end=[datetime]::ParseExact($f[5],'yyyyMMdd',$ci)
    } catch {return $null}
    if ($start -gt $end -or $f[7] -cnotin @('asserted','possible','required') -or
        $f[8] -cnotin @('pos','neg') -or $f[9] -cnotmatch '\A(0|[1-9][0-9]{0,8})(\.[0-9]{1,6})?\z' -or
        $f[10] -cnotmatch '\A(flag|cm|m|g|kg|ml|l|s|min|h)\z') { return $null }
    $units=@{cm='length';m='length';g='mass';kg='mass';ml='capacity';l='capacity';s='time';min='time';h='time';flag='binary'}
    $factor=@{cm=1;m=100;g=1;kg=1000;ml=1;l=1000;s=1;min=60;h=3600;flag=1}
    $dimension=$units[$f[10]]
    $required=@{length='length';mass='mass';capacity='capacity';duration='time';delay='time'}
    if ($required.ContainsKey($f[2])) {
        if ($dimension -cne $required[$f[2]] -or $f[8] -cne 'pos') {return $null}
    } elseif ($f[2] -cnotin @('open','valid','lit','staffed','approved','operating','running','accessible','frozen','sealed','closed','admission') -or
              $dimension -cne 'binary' -or $f[9] -cne '1') { return $null }
    [pscustomobject]@{context=($f[1..7] -join '|');polarity=$f[8];dimension=$dimension
        quantity=([decimal]::Parse($f[9],$ci)*[decimal]$factor[$f[10]])}
}

function Compare-G123SourceTuple($Left,$Right) {
    if (!$Left -or !$Right) {return 'UNKNOWN'}
    if (!$Left.context.Equals($Right.context) -or $Left.dimension -cne $Right.dimension) {return 'DISTINCT'}
    if ($Left.polarity -ceq $Right.polarity -and $Left.quantity -eq $Right.quantity) {return 'SAME'}
    # Single-valued measurements and binary predicates only. No temporal overlap inference.
    'CONFLICT'
}

function Get-G123SourceProjection($Base,$Manifest,[string]$LogDirectory,[bool]$UseSource) {
    if ($Base.promoted -or $Base.authority -cne 'UNVERIFIED') { throw 'Authority violation' }
    $entries=@($Manifest.entries | Sort-Object {$_.source.turn_id})
    $facts=@{}
    $pairs=[ordered]@{}
    $ids=@()
    if (!$Manifest.enabled -or $Manifest.route -cne 'LOCAL' -or $Base.invalid.Count -or
        $Base.state -cnotin @('REPORTED','CONFLICT') -or $entries.Count -ne $Base.bindings.Count -or
        $entries.Count -lt 1 -or $entries.Count -gt 32) {throw 'Outside bounded report window'}
    foreach ($e in $entries) {
        # The study uses only a pre-authorized publisher format, never arbitrary chat tags.
        $s=$e.source
        $locator=Get-LfoG123LocatorKey $s
        $spanHash=Get-LfoEpistemicHash $e.value
        $binding="$($e.id)|$locator|$($e.role)|$($e.origin)|$($e.revision)|$spanHash"
        if ($e.operation -cne 'REPORT' -or $e.role -cne 'USER_ASSERTION' -or !$e.valid -or
            $Manifest.project_id -cne $e.project_id -or $s.store_id -cne $Manifest.store_id -or
            $s.epoch -ne $Manifest.epoch -or $s.turn_id -lt $Manifest.first_turn -or $s.turn_id -gt $Manifest.last_turn -or
            $e.topic -cne $entries[0].topic -or $binding -cnotin $Base.bindings -or $spanHash -cnotin $Base.active -or
            $s.turn_id -in $ids) { throw 'Unbound or inactive source' }
        $ids+=@($s.turn_id)
        if ($UseSource) {
            $r=Resolve-LfoEpistemicSource $LogDirectory $s
            if ($r.Stage.actor -cne 'USER' -or $r.Stage.producer -cne 'USER' -or
                $r.ContentSHA256 -cne $s.content_sha256) {throw 'Source mismatch'}
            $facts[$e.id]=Read-G123SourceTuple $r.Content $e.value
        }
    }
    for ($i=0;$i -lt $entries.Count;$i++) {
        for ($j=$i+1;$j -lt $entries.Count;$j++) {
            $a=$entries[$i]; $b=$entries[$j]
            $rel=if ($UseSource) {Compare-G123SourceTuple $facts[$a.id] $facts[$b.id]}
                 elseif ($a.value.Equals($b.value)) {'SAME'} else {'CONFLICT'}
            $pairs["$($a.source.turn_id):$($b.source.turn_id)"]=$rel
        }
    }
    $state=if (!$UseSource) {$Base.state}
           elseif ($pairs.Values -contains 'CONFLICT') {'CONFLICT'}
           elseif ($pairs.Values -contains 'UNKNOWN') {'UNKNOWN'}
           elseif ($pairs.Values -contains 'DISTINCT') {'COEXIST'}
           else {'REPORTED'}
    [pscustomobject][ordered]@{state=$state;pairs=$pairs;authority=$Base.authority;promoted=$Base.promoted
        retained=$Base.bindings.Count;independent=$Base.independent}
}
