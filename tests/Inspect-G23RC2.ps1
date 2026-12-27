# Local diagnostic only. This never changes the original verdict.
param([Parameter(Mandatory)][string]$SyntheticRoot)
$ErrorActionPreference='Stop'
$rows=Get-Content -LiteralPath (Join-Path $SyntheticRoot 'results.json') -Raw -Encoding UTF8|ConvertFrom-Json
$found=0
foreach ($dir in Get-ChildItem -LiteralPath $SyntheticRoot -Directory){
    if ($dir.Name -notmatch '^(?:\d+-)?([01])([01])$'){continue}
    $think=$Matches[1] -eq '1'
    $stream=$Matches[2] -eq '1'
    $log=Get-Content -LiteralPath "$($dir.FullName)/turn.txt" -Raw -Encoding UTF8
    $trace=Get-ChildItem -LiteralPath "$($dir.FullName)/data" -Filter trace-*.jsonl -Recurse|Get-Content -Encoding UTF8|ConvertFrom-Json|Select-Object -Last 1
    if ($trace.user -cne 'What is the maximum speed of Concorde?'){continue}
    $answer=''
    try{$answer=[string]($trace.local_raw|ConvertFrom-Json).answer}catch{}
    $parts=$log -split '\*\*Model synthesis \(interpretation; not source evidence\)\*\*'
    $speed='\b(?:2,?179\s*km/h|1,?354\s*mph|1,?177\s*(?:kn|knots))\b'
    $old=[ordered]@{
        timing=$log -match '\[(\d+(?:\.\d+)?)s; prompt (\d+) tok; generated (\d+) tok;'
        heading=$parts.Count -eq 2
        version=$log.Contains('v9.7.4.1 RC')
        mode=$log.Contains("Streaming: $stream") -and $log.Contains("Thinking is now: $think")
        status=$log -match 'route=LOCAL' -and $log -match 'Web none' -and $log -match 'Independent verification not established'
        phases=$log -match 'knowledge_planning=' -and $log -match 'local_generation='
        source=$parts[0] -match 'SOURCE_EVIDENCE \| kkm/kkm \| .+#p\d+:\d+' -and $parts[0] -match $speed
        selection=$parts[0] -match '\[KKM \d+ \| (wikipedia|kiwix) \| reason='
        speed=$parts[1] -match $speed
        lan=$rows[0].profile -ne 'GPU' -or $log -match 'KKM via LAN/VPN'
    }
    $project=$trace.routing.project_context
    [pscustomobject]@{pair=$dir.Name;failed_display_checks=@($old.Keys|Where-Object {!$old[$_]}) -join ','
        actual_seconds=$trace.answer_seconds;execution=$trace.routing.execution.outcome;speed_in_model_answer=$answer -match $speed
        exact_source=@($project.selected|Where-Object {$_.origin -eq 2 -and $_.provenance.locator -ceq 'Concorde#p144:0' -and $_.provenance.content_sha256 -ceq 'ae35a521cdf2ceb5155b3fea45d0bbdb3885702aa1a2feb4ba0a082ed7b7b1af'}).Count -eq 1
        remote='REMOTE_API' -in $project.adaptive.rounds.stores}
    $found++
}
if (!$found){'HOLD no matching synthetic turns';exit 2}
