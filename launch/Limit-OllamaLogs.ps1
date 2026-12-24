param([Parameter(Mandatory)][string]$LogDirectory)
$ErrorActionPreference='Stop'
$root=(Get-Item -LiteralPath $LogDirectory).FullName
# Only closed, timestamped server streams owned by this launcher.
$logs=@(Get-ChildItem -LiteralPath $root -File -Filter 'ollama-*.log' |
    Where-Object Name -Match '^ollama-\d{8}-\d{6}(-\d{3})?\.(stdout|stderr)\.log$' |
    Sort-Object LastWriteTimeUtc -Descending)
[long]$bytes=0
for($i=0;$i -lt $logs.Count;$i++){
    $log=$logs[$i]
    $bytes+=$log.Length
    if($i -lt 40 -and $bytes -le 512MB){continue}
    if($log.LastWriteTimeUtc -gt [datetime]::UtcNow.AddDays(-1)){continue}
    try{
        $handle=$log.Open('Open','Read','None')
        $handle.Dispose()
        Remove-Item -LiteralPath $log.FullName
    }catch [IO.IOException]{Write-Warning 'Skipped busy Ollama log.'}
}
$drive=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($root))
if($drive.AvailableFreeSpace -lt 1GB){throw 'Insufficient free space for Ollama logs (1 GiB minimum).'}
