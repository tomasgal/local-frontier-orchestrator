function New-G125View($feed,$mode,[string]$SourceProject='lab') {
    $retrieval=[Diagnostics.Stopwatch]::StartNew()
    $selected=$entries
    if ($feed -ceq 'native' -and $mode -ceq 'recent') {
        $selected=@($entries | Sort-Object {$_.source.turn_id} | Select-Object -Last 1)
    }
    $index=$null
    $projectionMs=0
    if ($entries.Count -and $feed -cne 'native') {
        $adapter=if ($feed -ceq 'l4') {'M2'} else {'M1'}
        $invalid=@{}; $current=@{}
        $rows=@(Read-TrajectoryWindow $adapter $SourceProject)
        if ($rows.Count -ne $entries.Count) {throw 'retrieval scope'}
        $selected=@(foreach ($o in $rows) {
            $e=$approved[$o.observation_id]
            if (!$e -or (Get-LfoG123LocatorKey $e.source) -cne (Get-LfoG123LocatorKey $o.source)) {throw 'locator'}
            $e
        })
        if ($feed -ne 'raw') {
            $retrieval.Stop()
            $projection=[Diagnostics.Stopwatch]::StartNew()
            $base=Get-TrajectoryResult $adapter $rows
            if ($base.invalid.Count -or $base.promoted -or $base.authority -cne 'UNVERIFIED') {throw 'quarantine'}
            $index=[ordered]@{trust='UNVERIFIED';state=$base.state;independent=$base.independent}
            if (@($entries | Where-Object { $_.operation -cne 'REPORT' -or $_.role -cne 'USER_ASSERTION' }).Count -eq 0 -and
                @($rows | Where-Object { (Resolve-LfoEpistemicSource $logs $_.source).Content.Contains('SOURCE/1|') }).Count -eq $rows.Count) {
                $m3=Get-G123SourceProjection $base $manifest $logs $true
                $index.state=$m3.state
                $index.pairs=$m3.pairs
            }
            $projection.Stop()
            $projectionMs=$projection.Elapsed.TotalMilliseconds
            $retrieval.Start()
        }
    }
    $docs=@(foreach ($entry in ($selected | Sort-Object {$_.source.turn_id})) {
        $s=$entry.source
        if (!$entry.valid -or $s.store_id -cne $store -or $s.epoch -ne 1 -or $entry.project_id -cne $SourceProject) {throw 'scope'}
        $bound=Resolve-LfoEpistemicSource $logs $s
        if ($bound.ContentSHA256 -cne $s.content_sha256) {throw 'hash'}
        [ordered]@{turn=$s.turn_id;stage=$s.stage_id;epoch=$s.epoch;actor=$bound.Stage.actor
            role=$entry.role;origin=$entry.origin;revision=$entry.revision;content=$bound.Content;sha=$s.content_sha256}
    })
    $retrieval.Stop()
    [pscustomobject]@{docs=$docs;index=$index;retrieval=$retrieval.Elapsed.TotalMilliseconds;projection=$projectionMs}
}
