# P95: reversible local token anchoring; no inferred identity or new classifier.
. (Join-Path $PSScriptRoot 'LfoG2Applicability.ps1')
function New-LfoG2AnchoredEvidence {
    param([string[]]$Evidence)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $tokens=@(Get-LfoG2ApplicabilityTokens $Evidence)
    $lines=@(for($i=0;$i -lt $Evidence.Count;$i++){
        $src=$Evidence[$i]
        # Use reserved delimiters; fail closed if supplied text already contains them.
        if($src.Contains('[[') -or $src.Contains(']]')){throw 'RESERVED_ANCHOR_COLLISION'}
        $builder=[Text.StringBuilder]::new();$pos=0
        foreach($t in ($tokens|Where-Object source_index -eq $i)){
            $null=$builder.Append($src.Substring($pos,$t.start-$pos))
            $null=$builder.Append(('[['+$t.id+':'+$t.literal+']]'))
            $pos=$t.start+$t.length
        }
        $null=$builder.Append($src.Substring($pos))
        $line=$builder.ToString()
        if([regex]::Replace($line,'\[\[t[0-9]+:([+-]?[0-9]+(?:\.[0-9]+)?)\]\]','$1') -cne $src){throw 'ANCHOR_ROUNDTRIP_FAILED'}
        $line
    })
    $sw.Stop()
    [pscustomobject]@{lines=$lines;tokens=$tokens;ms=$sw.Elapsed.TotalMilliseconds}
}
