# Identify only the dedicated local Ollama listener and its own single runner.
param([int]$DevPort,[int]$Context)
$ErrorActionPreference='Stop'
if ($DevPort -lt 1024 -or $DevPort -gt 65535 -or $DevPort -eq 11434 -or $Context -notin 0,8192,16384) {throw 'DEV binding'}
$listener=@(Get-NetTCPConnection -LocalPort $DevPort -State Listen)
if ($listener.Count -ne 1 -or $listener[0].LocalAddress -ne '127.0.0.1') {throw 'Require an exclusive loopback DEV listener'}
$owner=[int]$listener[0].OwningProcess
$server=Get-CimInstance Win32_Process -Filter "ProcessId=$owner"
if ($server.Name -ine 'ollama.exe' -or $server.CommandLine -notmatch '\bserve\b') {throw 'Wrong parent'}
if ($Context -eq 0) { $owner; return }
$child=@(Get-CimInstance Win32_Process -Filter "ParentProcessId=$owner" | Where-Object {
    $_.CommandLine -match '--host\s+127\.0\.0\.1\b' -and $_.CommandLine -match '--port\s+\d+' -and
    $_.CommandLine -match "(?:^|\s)-c\s+$Context(?:\s|$)" -and $_.CommandLine -match '(?:^|\s)-np\s+1(?:\s|$)'
})
if ($child.Count -ne 1) {throw 'Expected one native llama-server child with the requested context and one parallel slot'}
$binding=[int]([regex]::Match($child[0].CommandLine,'--port\s+(\d+)').Groups[1].Value)
$local=@(Get-NetTCPConnection -LocalPort $binding -State Listen)
if ($local.Count -ne 1 -or $local[0].LocalAddress -ne '127.0.0.1' -or
    $local[0].OwningProcess -ne $child[0].ProcessId) {throw 'Tokenizer listener mismatch'}
$binding
