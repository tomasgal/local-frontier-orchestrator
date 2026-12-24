param([Parameter(Mandatory)][string]$Corpus)
# Bounded synthetic smoke only. A surviving literal proves a miss.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoPrivacy.ps1')
$rows=Get-Content -LiteralPath $Corpus -Encoding UTF8 | ConvertFrom-Json
if($rows.Count -ne 48){throw 'Expected 48 calibration rows'}
try {
    foreach($mode in 'LOW','MEDIUM','HIGH'){
        $policy=Get-LfoPrivacyPolicy @{'Privacy.Mode'=$mode}
        $total=$left=$changed=$negative=0
        $elapsed=@()
        foreach($row in $rows){
            $timer=[Diagnostics.Stopwatch]::StartNew()
            $result=Invoke-LfoPrivacyWorker $row.text $policy
            $elapsed+=$timer.ElapsedMilliseconds
            if(!$row.spans.Count){
                $negative++
                if($result.payload -cne $row.text){$changed++}
            }
            foreach($span in $row.spans){
                $total++
                if($result.payload.Contains($span.text)){$left++}
            }
        }
        Write-Host "$mode residual exact literals $left/$total negative changes $changed/$negative first $($elapsed[0]) ms warm median $(($elapsed[1..47]|Sort-Object)[23]) ms"
    }
} finally {Stop-LfoPrivacyWorker}
