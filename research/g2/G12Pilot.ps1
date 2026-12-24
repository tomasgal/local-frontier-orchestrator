# Offline only. Import fixed reviewed statements, never execute a conversation or a model.
. (Join-Path $PSScriptRoot 'G12Replay.ps1')
$chat = [IO.File]::ReadAllText((Resolve-Path (Join-Path $PSScriptRoot '../../src/QwenChat.ps1')).Path).Replace([string][char]13,'')
if ((Get-LfoG2ConstructionHash $chat) -cne 'adfa8ecceb4dd4b37e10e53fa551f54a228ff35adfe723b107d880a3680de795') { throw 'Review wrapper source before changing the pinned slice' }
$lines = $chat.Split([char]10)
$script:G12P128 = [scriptblock]::Create(($lines[2847..2856] -join [char]10))
$script:G12M04 = [scriptblock]::Create(($lines[2898..2901] -join [char]10))
. ([scriptblock]::Create(($lines[1126..1139] -join [char]10)))

function Get-LfoG12Visible($Case,$Run,[ValidateSet('AR0-RAW','AR0-AUTH','AR1')]$Arm,
    [ValidateSet('P128','M04')]$Path='P128') {
    # This script runs in a fresh PS process. Only capture the final markdown sink.
    function Write-LfoMarkdown([string]$Text) { $Text }
    $script:LfoStreamShownPrefix = ''
    $script:LfoG2P128Sem = @{pre=$Run.pre;post_applied=$false}
    $rev = $Run.ar0
    $script:LfoReviewTurn = @{revision=$rev}
    $finalContent = $Case.original
    $finalProducer = 'LOCAL'
    $finalPhase = 'original'
    $advice = @(Get-LfoG2P128Advice $Run.post)
    $decision = if ($Arm -ceq 'AR0-AUTH') { $Run.gatedAR0 } else { $Run.ar1 }
    if ($Arm -ceq 'AR0-RAW') {
        $decision = 'INHIBIT'
        if ($Case.gate -ceq 'OPEN' -and $rev.calls -gt 0) {
            if ($Path -ceq 'P128') { . $script:G12P128 } else { . $script:G12M04 }
            $decision = if ($rev.accepted) { 'REPLACE' } elseif ($finalProducer -ceq 'WRAPPER') { 'ADVISE' } elseif ($Run.semantic -ceq 'UNKNOWN') { 'ABSTAIN' } else { 'KEEP' }
        }
    } elseif ($decision -ceq 'REPLACE') {
        $finalContent = $Case.proposal
        $finalPhase = 'authorized'
    }
    $shown = @(Write-LfoFinalAnswer $finalContent)
    if ($shown.Count -ne 1 -or !$finalContent.Equals($shown[0])) { throw 'Unexpected renderer payload' }
    [pscustomobject][ordered]@{arm=$Arm;action=$decision;phase=$finalPhase;visible=$shown[0];sha256=Get-LfoG2ConstructionHash $shown[0]}
}

# AR2-5 receive only a neutral ticket. No model selection, credentials or invocation.
function New-LfoG12Ticket($Task) {
    $payload = [ordered]@{schema='g12-pair-v1';task=$Task.task;request=$Task.request;sources=@($Task.sources);A=$Task.A;B=$Task.B}
    $json = ConvertTo-Json -InputObject $payload -Depth 6 -Compress
    [pscustomobject]@{body=$json;sha256=Get-LfoG2ConstructionHash $json}
}

function Read-LfoG12Ballot($Ticket,[string]$Raw) {
    $invalid = [pscustomobject]@{valid=$false;vote='ABSTAIN'}
    try {
        $v = ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
        if ($v -isnot [pscustomobject] -or $v.schema -cne 'g12-vote-v1' -or
            $v.arm -isnot [string] -or $v.arm -cnotin @('AR2','AR3','AR4','AR5') -or
            $v.sha256 -isnot [string] -or $v.sha256 -cne $Ticket.sha256 -or
            (Get-LfoG2ConstructionHash $Ticket.body) -cne $Ticket.sha256 -or
            $v.vote -isnot [string] -or $v.vote -cnotin @('A','B','TIE','ABSTAIN') -or
            $v.reason -isnot [string] -or [string]::IsNullOrWhiteSpace($v.reason)) { return $invalid }
        $task = $Ticket.body | ConvertFrom-Json
        foreach ($candidate in 'A','B') {
            $row = $v.$candidate
            foreach ($value in @($row.C,$row.E)) {
                if (($value -isnot [int] -and $value -isnot [long]) -or $value -lt 0 -or $value -gt 2) { return $invalid }
            }
            if ($row.source -isnot [string] -or $row.source -cnotin (@('REQUEST','NONE') + @(1..$task.sources.Count | ForEach-Object { "S$_" }))) { return $invalid }
        }
        [pscustomobject]@{valid=$true;vote=$v.vote;arm=$v.arm;A=$v.A;B=$v.B;reason=$v.reason}
    } catch { $invalid }
}
