# Windows PowerShell 5.1. Transfer roots are host-owned configuration.
# Reject reparse points along the complete existing path. This is not a
# handle-relative sandbox against concurrent hostile directory replacement.
function Assert-LfoTransferDirectory([string]$Path) {
    if ($Path -notmatch '^[A-Za-z]:[\\/]') { throw 'Transfer root must be a local absolute drive path.' }
    $full=[IO.Path]::GetFullPath($Path)
    $dir=New-Object IO.DirectoryInfo($full)
    while ($null -ne $dir) {
        $attr=[IO.File]::GetAttributes($dir.FullName)
        if (($attr -band [IO.FileAttributes]::ReparsePoint) -or -not ($attr -band [IO.FileAttributes]::Directory)) { throw 'Transfer directory must be ordinary and contain no reparse points.' }
        $dir=$dir.Parent
    }
    return $full
}
function Get-LfoTransferRelativeParts([string]$Name) {
    $name=$Name.Trim()
    if ($name.StartsWith('"') -and $name.EndsWith('"') -and $name.Length -ge 2) { $name=$name.Substring(1,$name.Length-2) }
    if (!$name -or $name.Length -gt 1024) { throw 'Specify a bounded relative transfer path.' }
    foreach ($part in ($name -split '[\\/]')) {
        if (!$part -or $part -in @('.','..') -or $part -match '[<>:"|?*\x00-\x1F]' -or $part -match '[ .]$' -or $part -match '^\s' -or $part -match '^(CON|PRN|AUX|NUL|CONIN\$|CONOUT\$|COM[1-9\u00b9\u00b2\u00b3]|LPT[1-9\u00b9\u00b2\u00b3])(?:\s*\.|$)') { throw 'Invalid relative transfer path segment.' }
        $part
    }
}
function Get-LfoTransferFile([string]$Directory,[string]$Name) {
    $parts=@(Get-LfoTransferRelativeParts $Name)
    $root=Assert-LfoTransferDirectory $Directory
    $parent=$root
    for ($i=0;$i -lt $parts.Count-1;$i++) { $parent=Assert-LfoTransferDirectory (Join-Path $parent $parts[$i]) }
    $path=[IO.Path]::GetFullPath((Join-Path $parent $parts[-1]))
    if (!$path.StartsWith($root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Transfer path escapes its root.' }
    # GetAttributes is intentionally used even for a dangling reparse point.
    try { $attr=[IO.File]::GetAttributes($path) } catch [IO.FileNotFoundException] { return $path }
    if (($attr -band [IO.FileAttributes]::ReparsePoint) -or ($attr -band [IO.FileAttributes]::Directory)) { throw 'Transfer target must be an ordinary file.' }
    return $path
}
function Get-LfoTransferListing([string]$Directory,[string]$RelativeDirectory) {
    $root=Assert-LfoTransferDirectory $Directory
    $path=$root
    if ($RelativeDirectory) {
        foreach ($part in @(Get-LfoTransferRelativeParts $RelativeDirectory)) { $path=Assert-LfoTransferDirectory (Join-Path $path $part) }
    }
    Get-ChildItem -LiteralPath $path -ErrorAction Stop | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | Select-Object Name,@{Name='Type';Expression={if ($_.PSIsContainer) {'Directory'} else {'File'}}},Length
}
function Read-LfoTransferImport([string]$Path) {
    $cap=67108864
    $attr=[IO.File]::GetAttributes($Path)
    if (($attr -band [IO.FileAttributes]::ReparsePoint) -or ($attr -band [IO.FileAttributes]::Directory) -or [IO.Path]::GetExtension($Path) -notin @('.txt','.md','.json','.csv','.ps1','.py','.log','.xml','.yaml','.yml')) { throw 'Import requires an ordinary UTF-8 text file.' }
    $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        if ($stream.Length -gt $cap) { throw 'Import file exceeds 64 MiB.' }
        $length=[int]$stream.Length
        $bytes=New-Object byte[] $length
        $offset=0
        while ($offset -lt $length) { $n=$stream.Read($bytes,$offset,$length-$offset); if (!$n) { throw 'Import changed during read.' }; $offset+=$n }
        if ($stream.ReadByte() -ne -1) { throw 'Import changed during read.' }
        $skip=0
        if ($length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) { $skip=3 }
        $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes,$skip,$length-$skip)
        if ($text.IndexOf([char]0) -ge 0) { throw 'NUL is not allowed in an import text file.' }
        return $text
    } finally { $stream.Dispose() }
}
function Write-LfoTransferExport([string]$Path,[string]$Content) {
    $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes($Content)
    $stream=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
}
function Copy-LfoTransferLog([string]$Source,[string]$Destination) {
    if (!(Test-Path -LiteralPath $Source -PathType Leaf)) { throw 'Current monthly conversation log not found at its configured path.' }
    $attr=[IO.File]::GetAttributes($Source)
    if($attr -band [IO.FileAttributes]::ReparsePoint){throw 'Conversation log must be an ordinary file.'}
    [IO.File]::Copy($Source,$Destination,$false)
}
