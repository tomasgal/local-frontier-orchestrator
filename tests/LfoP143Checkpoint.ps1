function Read-P143BJson([string]$Path) {
    Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
}
function Get-P143BHash([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-P143BTextHash([string]$Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($Text))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Write-P143BJson([string]$Path, $Value, [switch]$New) {
    $bytes = $utf8.GetBytes((ConvertTo-Json -InputObject $Value -Depth 85 -Compress))
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    $file = [IO.FileStream]::new($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $file.Write($bytes,0,$bytes.Length); $file.Flush($true) } finally { $file.Dispose() }
    if (!$New -and [IO.File]::Exists($Path)) { [IO.File]::Replace($temporary,$Path,[NullString]::Value) }
    else { [IO.File]::Move($temporary,$Path) }
}
function New-P143BMemoryRoot($Previous) {
    $root = Join-Path $runRoot ('memory/' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $root)
    if ($Previous) {
        if (!(Test-Path -LiteralPath $Previous.memory_root -PathType Container)) { throw 'Completed continuity snapshot is missing.' }
        Get-ChildItem -LiteralPath $Previous.memory_root -Force | Copy-Item -Destination $root -Recurse
    } else {
        [void](New-Item -ItemType File -Path (Join-Path $root 'p143-isolated.marker'))
    }
    $root
}
function New-P143BRuntimeConfig([string]$MemoryRoot) {
    $path = "$MemoryRoot.psd1"
    $config = $configTemplate.Replace('http://127.0.0.1:11434', $base)
    $config = $config.Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator', $MemoryRoot.Replace("'","''"))
    $config = $config.Replace('L4 = @{ Enabled = $true;', 'L4 = @{ Enabled = $false;')
    $config = $config.Replace('StructuredReadEnabled = $false','StructuredReadEnabled = $true')
    [IO.File]::WriteAllText($path,$config,[Text.UTF8Encoding]::new($true))
    $path
}
function Get-P143BCasePath([string]$Block, [string]$CaseId, [string]$Variant) {
    Join-Path $runRoot ('cases/{0}__{1}__{2}.json' -f $Block,$CaseId,$Variant)
}
function Get-P143BCompleted([string]$Path, [string]$CaseId, [string]$Block, [string]$Variant, [string]$FixtureHash, [string]$CaseHash) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {
        if ($completedLegacyReplay) { throw 'Original-run replay requires every case file to exist.' }
        return
    }
    $row = Read-P143BJson $Path
    if ($row.source_revision -cne $manifest.source_revision -or $row.configuration_sha256 -cne $manifest.configuration_sha256 -or
        $row.fixture_sha256 -cne $FixtureHash -or $row.fixture_case_sha256 -cne $CaseHash -or
        $row.model_digest -cne $manifest.model_digest -or $row.session_id -cne $manifest.session_id -or
        $row.case_id -cne $CaseId -or $row.block -cne $Block -or $row.variant -cne $Variant -or
        $row.calibration_sha256 -cne $calibrationHash) {
        throw "Incompatible completed result $Path."
    }
    $row
}
function New-P143BCaseRecord($Fixture, [string]$Block, [string]$Variant, [string]$FixtureHash, [string]$CaseHash) {
    [ordered]@{
        session_id=$manifest.session_id; case_id=$Fixture.id; block=$Block; variant=$Variant
        model=$manifest.model; model_digest=$manifest.model_digest; configuration_sha256=$manifest.configuration_sha256
        source_revision=$manifest.source_revision; fixture_sha256=$FixtureHash; fixture_case_sha256=$CaseHash
        calibration_sha256=$calibrationHash; completed_utc=[DateTime]::UtcNow.ToString('o')
        fixture=$Fixture; memory_root=$null; prior_case_id=$null; counterfactual=$false
        comparison=$null; turn=$null; raw_responses=@(); gpu=$null; l0_verified=$null
    }
}
