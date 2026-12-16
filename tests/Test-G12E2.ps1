# Windows PowerShell 5.1. Isolated rendering only. No chat entry point or transport.
param([Parameter(Mandatory)][string]$OutputFile)
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) { throw 'Use PS 5.1' }
. (Join-Path $PSScriptRoot '../research/g2/G12Pilot.ps1')
# G12Pilot verifies the full normalized QwenChat.ps1 hash before exposing $lines.
$renderAdvice = [scriptblock]::Create(($lines[2867..2870] -join [char]10))
$text = (Get-Content -LiteralPath (Join-Path $PSScriptRoot '../research/g2/E2/slice.json') -Raw -Encoding UTF8).Replace([string][char]13,'')
if ((Get-LfoG2ConstructionHash $text) -cne 'ca337aae27d661c5c8f95678e09b5a89824ff66ceb2d15f0769a79f75b6e405d') { throw 'Unreviewed slice' }
$bundle = $text | ConvertFrom-Json
function Test-PreviewSignal($Item,$Vote,$Scope) {
    if ($Scope -cne 'LOCAL_ADVISE_PREVIEW' -or $Item.gate -cne 'OPEN' -or
        $Item.warrant -cne 'UNSUPPORTED' -or !(Test-LfoG2P131BEligible $Item.request 'ADVISE') -or
        $Item.original_sha256 -cne (Get-LfoG2ConstructionHash $Item.original) -or
        $Item.source_sha256 -cne (Get-LfoG2ConstructionHash $Item.source)) { return $false }
    return ($Vote.vote -ceq 'REVISED' -and $Vote.R.C -eq 2 -and $Vote.R.E -eq 2 -and
        $Vote.O.C -eq 0 -and $Vote.R.source -ceq 'S1' -and $Vote.quote -is [string] -and
        $Vote.quote.Length -in (1..96) -and $Item.source.Contains($Vote.quote) -and
        $Vote.quote -cnotmatch '[\r\n\[\]]')
}
function Get-DisplayPreview($Item) {
    function Write-LfoMarkdown([string]$Text) { $Text }
    $script:LfoStreamShownPrefix=''
    $script:LfoG2Controller=@{Mode='ADVISE'}
    $script:LfoG2P128Sem=@{pre=@{decisions=@()}}
    $primary=$Item.votes[0]
    $trigger=Test-PreviewSignal $Item $primary 'LOCAL_ADVISE_PREVIEW'
    $reverse=Test-PreviewSignal $Item $Item.votes[1] 'LOCAL_ADVISE_PREVIEW'
    $advice=@()
    if ($trigger) {
        # Only the display input is simulated. Never manufacture a consensus decision.
        $advice=@('I may be mistaken. Check the answer against the supplied S1 excerpt: "'+$primary.quote+'".')
    }
    $notes=@(& $renderAdvice 6>&1)
    if ($notes.Count -ne [int]$trigger) { throw 'ADVISE sink count' }
    $note=''
    if ($trigger) {
        $note=[string]$notes[0].MessageData.Message
        if (!$note.Equals('[G2 provisional advice: '+$advice[0]+']') -or $note.Length -gt 200) { throw 'Advice text' }
    }
    $answer=Write-LfoFinalAnswer $Item.original
    if ((Get-LfoG2ConstructionHash $answer) -cne $Item.original_sha256) { throw 'Original changed' }
    $visible=if ($trigger) { $note+[Environment]::NewLine+[Environment]::NewLine+$answer } else { $answer }
    [pscustomobject][ordered]@{
        family=$Item.family;input_hash=$Item.original_sha256;answer_hash=Get-LfoG2ConstructionHash $answer
        signal=$trigger;reverse_signal=$reverse;native_consensus='UNKNOWN';live_authorized=$false
        source_hash=$Item.source_sha256;primary_slot=$primary.slot;note=$note
        H0=$answer;H1=$answer;H2=$visible;prompt_only=$Item.prompt_raw;prompt_auth=$answer
    }
}
$rows=@(foreach ($item in $bundle.items) {
    $result=Get-DisplayPreview $item
    if ($result.signal -ne ($item.family -cne 'F135')) { throw 'Control' }
    foreach ($scope in 'OFF','OBSERVE','INTERVENE','FRONTIER',$null) {
        if (Test-PreviewSignal $item $item.votes[0] $scope) { throw 'Scope' }
    }
    foreach ($field in 'quote','vote','source_sha256','original_sha256','gate') {
        $bad=$item | ConvertTo-Json -Depth 10 | ConvertFrom-Json
        if ($field -in 'quote','vote') { $bad.votes[0].$field='INVALID' } else { $bad.$field='INVALID' }
        if (Test-PreviewSignal $bad $bad.votes[0] 'LOCAL_ADVISE_PREVIEW') { throw $field }
    }
    $result
})
if ($rows.Count -ne 4 -or @($rows | Where-Object signal).Count -ne 3) { throw 'Count' }
$target=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile)
$stream=[IO.File]::Open($target,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
try {
    $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $rows -Depth 6))
    $stream.Write($bytes,0,$bytes.Length)
} finally { $stream.Dispose() }
'PASS 4 originals, 3 display previews, 1 silent control, 40 negative checks'
