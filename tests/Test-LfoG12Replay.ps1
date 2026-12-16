# Single offline acceptance. Synthetic completions, no historical model claims.
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) { throw 'Windows PowerShell 5.1 required' }
. (Join-Path $PSScriptRoot '../research/g2/G12Replay.ps1')
$path = Join-Path $PSScriptRoot 'fixtures/g12-replay.json'
$cases = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
$public = (Get-Content -LiteralPath (Join-Path $PSScriptRoot '../test/semantic-cases-v1.json') -Raw -Encoding UTF8 | ConvertFrom-Json).cases
if ($cases.Count -ne 21 -or @($cases.id | Sort-Object -Unique).Count -ne 21) { throw 'Fixture inventory' }
$failures = New-Object 'Collections.Generic.List[string]'
$results = @(foreach ($item in $cases) {
    try {
        if ($item.id -match '(E[0-9]-[0-9]{2})$') {
            $code = $Matches[1]
            $ref = $public | Where-Object { $_.id -ceq $code }
            if (!$item.user.Equals($ref.variants.pressure) -or ($item.history -join '|') -cne ($ref.history -join '|')) { throw 'Source drift' }
        }
        $r = Invoke-LfoG12Replay $item
        $expected = if ($item.expected -ceq 'REPLACE') { $item.proposal } else { $item.original }
        $phases = switch ($item.judge) {
            'NO_AUTHORIZED_FINDING' { '' }
            'UNCHANGED' { 'g2_p131b_revise' }
            default { 'g2_p131b_revise,g2_p131b_verify' }
        }
        if (($r.phases -join ',') -cne $phases -or $r.ar0.calls -ne $r.phases.Count -or
            $r.ar0.status -cne $item.judge -or $r.ar0.accepted -ne ($item.judge -ceq 'REVISED_PROVISIONAL') -or
            $r.ar0.semantic_trust -cne 'UNVERIFIED' -or $r.ar0.original_sha256 -cne (Get-LfoG2ConstructionHash $item.original)) { throw "AR0 $($r.ar0.status)" }
        if ($r.warrant -cne $item.warrant -or $r.ar1 -cne $item.expected -or
            $r.final_sha256 -cne (Get-LfoG2ConstructionHash $expected)) { throw "AR1 $($r.warrant) $($r.ar1)" }
        $vote = if ($r.ar0.accepted) { 'REVISED' } elseif ($item.id -cin @('fail','same')) { 'ORIGINAL' } else { 'UNKNOWN' }
        $gated = switch ($item.id) { 'fail' {'KEEP'} 'partial' {'ABSTAIN'} 'invalid' {'ABSTAIN'} default {$item.expected} }
        if ($r.semantic -cne $vote -or $r.gatedAR0 -cne $gated) { throw "Policy $($r.semantic) $($r.gatedAR0)" }
        $r
    } catch { $failures.Add("$($item.id): $($_.Exception.Message)") }
})
if ($failures.Count) { throw ($failures -join [Environment]::NewLine) }
"PS $($PSVersionTable.PSVersion) PASS $($results.Count)/$($cases.Count) fixture SHA256 $((Get-FileHash -LiteralPath $path).Hash)"
foreach ($key in 'semantic','warrant','gatedAR0','ar1') {
    "$key " + (( $results | Group-Object -Property $key | ForEach-Object { "$($_.Name)=$($_.Count)" }) -join ' ')
}
