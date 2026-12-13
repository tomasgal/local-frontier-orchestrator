$ErrorActionPreference='Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'src/LfoTransfer.ps1')
$root=Join-Path ([IO.Path]::GetTempPath()) ('lfo-transfer-'+[guid]::NewGuid().ToString('N'))
$checks=0
function Check-Transfer([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message }; $script:checks++ }
function Expect-TransferFailure([scriptblock]$Action,[string]$Message) { $failed=$false; try { $null=& $Action } catch { $failed=$true }; Check-Transfer $failed $Message }
try {
    [void][IO.Directory]::CreateDirectory((Join-Path $root 'sub'))
    $p=Get-LfoTransferFile $root 'sub/a.txt'
    $text='line '+[char]0x010d+[char]0x4e2d+[char]0x0639
    Write-LfoTransferExport $p $text
    Check-Transfer ((Read-LfoTransferImport $p) -ceq $text) 'UTF8 round trip'
    Check-Transfer ((Get-LfoTransferFile $root '"sub\a.txt"') -ceq $p) 'Quoted path'
    Expect-TransferFailure {Write-LfoTransferExport $p 'overwrite'} 'Overwrite accepted'
    Check-Transfer ((Read-LfoTransferImport $p) -ceq $text) 'Overwrite changed data'
    foreach ($n in @('../outside.txt','sub/../../outside.txt','C:\outside.txt','\outside.txt','\\server\share\file.txt','sub//a.txt','sub/./a.txt','sub/NUL.txt','sub/COM1.txt','sub/a.txt:stream','sub/a.txt.','"sub/a.txt "','missing/a.txt','sub')) { Expect-TransferFailure {Get-LfoTransferFile $root $n} ('Unsafe path accepted: '+$n) }
    # Unquoted trailing shell whitespace is normalized; quoted trailing space is forbidden.
    $bad=Get-LfoTransferFile $root 'sub/bad.txt'
    [IO.File]::WriteAllBytes($bad,[byte[]]@(255,254,97,0))
    Expect-TransferFailure {Read-LfoTransferImport $bad} 'UTF16 accepted'
    [IO.File]::WriteAllBytes($bad,[byte[]]@(195,40))
    Expect-TransferFailure {Read-LfoTransferImport $bad} 'Invalid UTF8 accepted'
    [IO.File]::WriteAllBytes($bad,[byte[]]@(239,187,191,97))
    Check-Transfer ((Read-LfoTransferImport $bad) -ceq 'a') 'UTF8 BOM rejected'
    $st=[IO.File]::Open($bad,[IO.FileMode]::Open,[IO.FileAccess]::Write);try{$st.SetLength(67108865)}finally{$st.Dispose()}
    Expect-TransferFailure {Read-LfoTransferImport $bad} 'Oversize file accepted'
    $listing=@(Get-LfoTransferListing $root 'sub')
    Check-Transfer ($listing.Count -eq 2) 'Subdirectory listing wrong'
    $copy=Get-LfoTransferFile $root 'sub/log.jsonl'
    Copy-LfoTransferLog $p $copy
    Check-Transfer ([IO.File]::ReadAllText($copy) -ceq $text) 'Log copy differs'
    Expect-TransferFailure {Copy-LfoTransferLog $p $copy} 'Log overwrite accepted'
    Expect-TransferFailure {Copy-LfoTransferLog (Join-Path $root 'absent.jsonl') $copy} 'Missing log accepted'
    # Junction does not require developer mode/symlink privilege.
    $target=Join-Path $root 'sub';$junction=Join-Path $root 'junction'
    New-Item -ItemType Junction -Path $junction -Target $target -ErrorAction Stop | Out-Null
    try { Expect-TransferFailure {Get-LfoTransferFile $root 'junction/a.txt'} 'Junction followed'; Expect-TransferFailure {Get-LfoTransferListing $root 'junction'} 'Junction listing allowed' }
    finally { [IO.Directory]::Delete($junction) }
    Write-Host "G11 M03 transfer PASS ($checks checks)"
} finally { if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force } }
