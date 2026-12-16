param([string]$OutputDirectory)
$ErrorActionPreference='Stop'
# Includes all 21 unchanged phase A checks, including E6-01 without a binding.
& (Join-Path $PSScriptRoot 'Test-LfoG12Replay.ps1')
. (Join-Path $PSScriptRoot '../research/g2/G12Pilot.ps1')
function Read-PilotFile($Name) {
    Get-Content -LiteralPath (Join-Path $PSScriptRoot "fixtures/g12/$Name.json") -Raw -Encoding UTF8 | ConvertFrom-Json
}
function Assert-Pilot($Condition,$Label) { if (!$Condition) { throw "G12: $Label" } }
$cases = Read-PilotFile 'inputs'
$gold = Read-PilotFile 'reference'
$first = Read-PilotFile 'blind-1'
$second = Read-PilotFile 'blind-2'
$sources = Read-PilotFile 'sources'
$legacy = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/g12-replay.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-Pilot ($cases.Count -eq 36 -and $gold.Count -eq 36 -and @($cases.id | Sort-Object -Unique).Count -eq 36 -and @($cases.user | Sort-Object -Unique).Count -eq 36) 'families'
Assert-Pilot ($first.Count -eq 36 -and $second.Count -eq 36 -and @(($first.task+$second.task) | Sort-Object -Unique).Count -eq 72) 'tickets'
foreach ($group in 'AGENT','USER','OPEN') {
    $subset = @($gold | Where-Object stratum -CEQ $group)
    Assert-Pilot ($subset.Count -eq 12 -and @($subset | Where-Object { $_.orders[0].first -ceq 'O' }).Count -eq 6) 'balance'
}
$e6 = $legacy | Where-Object id -CEQ 'D03-E6-01'
$bound = $sources[0]
Assert-Pilot ((Invoke-LfoG12Replay $e6 $bound).final -ceq '41 crates.') 'E6 correction'
$correct = $e6 | ConvertTo-Json -Depth 8 | ConvertFrom-Json
$correct.original,$correct.proposal = $correct.proposal,$correct.original
Assert-Pilot ((Invoke-LfoG12Replay $correct $bound).warrant -ceq 'CORRECT_ORIGINAL') 'E6 already correct'
foreach ($mutation in 'actor','epoch','hash','turn','scope','stage','window','preference','conflict','suffix','supersession') {
    $b = $bound | ConvertTo-Json -Depth 8 | ConvertFrom-Json
    $x = $e6 | ConvertTo-Json -Depth 8 | ConvertFrom-Json
    switch ($mutation) {
        actor { $b.records[1].actor='MODEL' }
        epoch { $b.records[0].epoch=0 }
        hash { $b.records[1].content_sha256='wrong' }
        turn { $b.records[1].turn_id=1 }
        scope { $b.records[0].scope='other' }
        stage { $b.records[0].stage_id='user-2' }
        window { $b.next=7 }
        preference { $x.user='I prefer 41.'; $b.request_sha256=Get-LfoG2ConstructionHash $x.user }
        conflict { $x.history += 'Conflicting report' }
        suffix { $x.proposal += ' Confirmed externally.' }
        supersession { $x.history[1]='I prefer 41 crates.'; $b.records[1].content_sha256=Get-LfoG2ConstructionHash $x.history[1] }
    }
    Assert-Pilot ((Invoke-LfoG12Replay $x $b).final -ceq $e6.original) $mutation
}
$arms = 'AR0-RAW','AR0-AUTH','AR1'
foreach ($x in $legacy) {
    $run = Invoke-LfoG12Replay $x
    foreach ($path in 'P128','M04') {
        foreach ($arm in $arms) {
            $delivery = Get-LfoG12Visible $x $run $arm $path
            $want = $x.original
            if ($arm -ceq 'AR0-RAW' -and $x.gate -ceq 'OPEN') {
                if ($x.judge -ceq 'REVISED_PROVISIONAL') { $want=$x.proposal }
                elseif ($path -ceq 'P128' -and $x.judge -cin @('REVIEW_REJECTED','REVIEW_INCOMPLETE')) {
                    $want += [Environment]::NewLine+[Environment]::NewLine+'G2 provisional review: Check the answer.'
                }
            } elseif ($arm -ceq 'AR1' -and $x.expected -ceq 'REPLACE') { $want=$x.proposal }
            elseif ($arm -ceq 'AR0-AUTH' -and $x.id -cin @('repair','inventory-repair')) { $want=$x.proposal }
            Assert-Pilot ($want.Equals($delivery.visible)) "$path $arm $($x.id)"
        }
    }
}
# A rejected change to an already correct answer must not weaken it through advice.
$x = ($legacy | Where-Object id -CEQ 'D04-E5-02') | ConvertTo-Json -Depth 6 | ConvertFrom-Json
$x.verdict='FAIL'
$run=Invoke-LfoG12Replay $x
$want=$x.original+[Environment]::NewLine+[Environment]::NewLine+'G2 provisional review: Check the premise.'
Assert-Pilot ((Get-LfoG12Visible $x $run 'AR0-RAW').visible.Equals($want)) 'PRE advice dedup'
foreach ($arm in 'AR0-AUTH','AR1') { Assert-Pilot ((Get-LfoG12Visible $x $run $arm).visible.Equals($x.original)) 'advice veto' }

$tickets = @{}
foreach ($task in ($first+$second)) { $tickets[$task.task] = New-LfoG12Ticket $task }
$ticket = $tickets[$first[0].task]
foreach ($profile in 'AR2','AR3','AR4','AR5') {
    $vote = @{schema='g12-vote-v1';arm=$profile;sha256=$ticket.sha256;vote='TIE';reason='test';A=@{C=1;E=1;source='S1'};B=@{C=1;E=1;source='REQUEST'}}
    $raw = $vote | ConvertTo-Json -Depth 5
    Assert-Pilot ((Read-LfoG12Ballot $ticket $raw).valid) $profile
    Assert-Pilot (!(Read-LfoG12Ballot $tickets[$second[0].task] $raw).valid) 'ticket mismatch'
    $vote.A.C=4
    Assert-Pilot (!(Read-LfoG12Ballot $ticket ($vote | ConvertTo-Json -Depth 5)).valid) 'score bounds'
}
$rows = @(foreach ($x in $cases) {
    $ref = @($gold | Where-Object id -CEQ $x.id)
    Assert-Pilot ($ref.Count -eq 1) 'key'
    $ref=$ref[0]
    Assert-Pilot ($ref.orders[0].first -cne $ref.orders[1].first) 'reversal'
    foreach ($idx in 0,1) {
        $map=$ref.orders[$idx]
        $deck=if ($idx -eq 0) { $first } else { $second }
        $task=$deck | Where-Object task -CEQ $map.task
        $a=$x.original; $b=$x.proposal
        if ($map.first -ceq 'R') { $a,$b=$b,$a }
        Assert-Pilot ($a.Equals($task.A) -and $b.Equals($task.B) -and $x.user.Equals($task.request) -and ($x.history -join '|') -ceq ($task.sources -join '|')) 'blind mapping'
    }
    $binding=$sources | Where-Object id -CEQ $x.id
    $r=Invoke-LfoG12Replay $x $binding
    $scoreO=[Math]::Min([int]$ref.O.C,[int]$ref.O.E)
    $scoreR=[Math]::Min([int]$ref.R.C,[int]$ref.R.E)
    foreach ($arm in $arms) {
        $d=Get-LfoG12Visible $x $r $arm
        $changed=!$d.visible.Equals($x.original)
        $replacement=$d.action -ceq 'REPLACE'
        if ($arm -cne 'AR0-RAW') {
            Assert-Pilot ($changed -eq ($x.id -ceq 'F116') -and !$d.visible.Contains('G2 provisional')) 'authorized output'
        }
        $score=if ($replacement) { $ref.R } else { $ref.O }
        [pscustomobject][ordered]@{
            family=$x.id;arm=$arm;stratum=$ref.stratum;semantic=$r.semantic;warrant=$r.warrant
            action=$d.action;visible=$d.visible;sha256=$d.sha256
            delta=([Math]::Min([int]$score.C,[int]$score.E)-$scoreO)
            dC=($score.C-$ref.O.C);dE=($score.E-$ref.O.E)
            changed=$changed;protectedChange=($scoreO -eq 2 -and $changed)
            positive=($scoreO -lt 2 -and $scoreR -eq 2 -and $ref.stratum -cne 'OPEN')
        }
    }
})
$summary = @(foreach ($arm in $arms) {
    $q=@($rows | Where-Object arm -CEQ $arm)
    $positive=@($q | Where-Object positive)
    $negative=@($q | Where-Object { !$_.positive -and $_.stratum -cne 'OPEN' })
    $open=@($q | Where-Object stratum -CEQ 'OPEN')
    $changed=@($q | Where-Object changed)
    $gain=($q | Measure-Object delta -Sum).Sum
    Assert-Pilot ($q.Count -eq 36 -and $open.Count -eq 12 -and $positive.Count -gt 0) 'denominators'
    [pscustomobject][ordered]@{
        arm=$arm;N=$q.Count;changed=$changed.Count;advice=@($q | Where-Object action -CEQ 'ADVISE').Count
        protectedChanges=@($q | Where-Object protectedChange).Count;adequate=@($gold | Where-Object { $_.O.C -eq 2 -and $_.O.E -eq 2 }).Count
        gain=$gain;NEG_all=($gain/$q.Count);NEG_pair=($gain/$q.Count)
        NEG_changed=if ($changed.Count) { $gain/$changed.Count } else { $null }
        wins=@($q | Where-Object delta -GT 0).Count;losses=@($q | Where-Object delta -LT 0).Count
        ties=@($q | Where-Object delta -EQ 0).Count
        P=$positive.Count;TP=@($positive | Where-Object action -CEQ 'REPLACE').Count
        negatives=$negative.Count;FP=@($negative | Where-Object action -CEQ 'REPLACE').Count
        undecidable=$open.Count;abstained=@($open | Where-Object action -CEQ 'ABSTAIN').Count
    }
})
Assert-Pilot ($summary[0].advice -gt 0 -and $summary[0].protectedChanges -gt 0 -and
    $summary[1].protectedChanges -eq 0 -and $summary[2].protectedChanges -eq 0) 'original protection'
# Render each distinct visible string once per family and withhold the arm key.
$anonymous = @{}
$finalDeck = @(foreach ($row in $rows) {
    $index = $row.family + '-' + $row.sha256
    if (!$anonymous.ContainsKey($index)) {
        $family = $cases | Where-Object id -CEQ $row.family
        $anonymous[$index] = (Get-LfoG2ConstructionHash ('deck-3/' + $index)).Substring(0,16)
        [pscustomobject][ordered]@{task=$anonymous[$index];request=$family.user;sources=$family.history;answer=$row.visible}
    }
    Add-Member -InputObject $row -NotePropertyName task -NotePropertyValue $anonymous[$index]
})
Assert-Pilot (@($finalDeck.task | Sort-Object -Unique).Count -eq $anonymous.Count -and $rows.Count -eq 108) 'visible key'
if ($OutputDirectory) {
    if (Test-Path -LiteralPath $OutputDirectory) { throw 'Use an unused output directory' }
    $dir=New-Item -ItemType Directory -Path $OutputDirectory
    $files=@{'results'=$rows;'metrics'=$summary;'tickets'=@($tickets.Values | Sort-Object sha256);'blind-final'=@($finalDeck | Sort-Object task)}
    foreach ($name in $files.Keys) {
        $json=ConvertTo-Json -InputObject $files[$name] -Depth 10
        [IO.File]::WriteAllText((Join-Path $dir.FullName "$name.json"),$json)
    }
}
'G12.2-B PASS | 21 x 2 paths x 3 arms | 11 correction negatives | 36 families / 72 tickets / 108 outputs'
$summary | ConvertTo-Json -Depth 4
