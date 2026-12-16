# Fresh Windows PowerShell worker per arm. Sample only the worker and its fixture DB.
param([ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Run='G123C-capture')
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$dir=Join-Path (Split-Path -Parent $root) $Run
$null=New-Item -ItemType Directory -Path $dir
$summary=foreach ($variant in 'M0','M1','M2','M3','M1S') {
    $out="../$Run/$variant.json"
    $pidPath=Join-Path $dir "$variant.json.pid"
    $start=New-Object Diagnostics.ProcessStartInfo
    $start.FileName=(Get-Command powershell.exe).Source
    $start.WorkingDirectory=$root
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.Arguments=@(
        '-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File','tests/Invoke-G123C.ps1',
        '-Variant',$variant,'-SurrealBinary','../G123-surreal.exe','-OutputFile',$out) -join ' '
    $worker=[Diagnostics.Process]::Start($start)
    $db=$null
    $samples=0; $joint=0
    $peak=0L; $private=0L; $dbPeak=0L; $workerPeak=0L
    try {
        while (!$worker.HasExited) {
            if (!$db -and [IO.File]::Exists($pidPath)) {
                $idText=[IO.File]::ReadAllText($pidPath)
                if ($idText -match '^\d+$') { $db=[Diagnostics.Process]::GetProcessById([int]$idText) }
            }
            $worker.Refresh()
            if ($worker.HasExited) {break}
            $rss=$worker.WorkingSet64
            $bytes=$worker.PrivateMemorySize64
            $workerPeak=[math]::Max($workerPeak,$rss)
            if ($db) {
                $db.Refresh()
                if (!$db.HasExited) {
                    $dbRss=$db.WorkingSet64
                    $dbPeak=[math]::Max($dbPeak,$dbRss)
                    $rss+=$dbRss
                    $bytes+=$db.PrivateMemorySize64
                    $joint++
                }
            }
            $peak=[math]::Max($peak,$rss)
            $private=[math]::Max($private,$bytes)
            $samples++
            Start-Sleep -Milliseconds 10
        }
        $worker.WaitForExit()
        if ($worker.ExitCode -ne 0) {throw "Worker $variant failed: $($worker.ExitCode)"}
        if (!$samples -or (($variant -notin 'M1','M1S') -ne ($joint -gt 0))) {throw 'Incomplete process accounting'}
        [pscustomobject][ordered]@{arm=$variant;samples=$samples;joint_samples=$joint;rss_bytes=$peak
            private_bytes=$private;worker_rss_bytes=$workerPeak;surreal_rss_bytes=$dbPeak}
    } finally {
        if ($db) { $db.Dispose() }
        $worker.Dispose()
    }
}
$summary | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $dir 'memory.csv')
$summary | Format-Table
