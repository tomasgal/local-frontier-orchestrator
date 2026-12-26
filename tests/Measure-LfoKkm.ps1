# Opt-in MS1 only. One synthetic local generation, no LFO session or memory.
param([Parameter(Mandatory)][string]$OutputPath,[string]$Model='qwen3.5:4b')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/src/LfoKnowledgeProvider.ps1"
. "$root/src/LfoKkmProvider.ps1"
. "$root/src/LfoContextBudget.ps1"
$reg=@{}
$origin='http://127.0.0.1:8097'
Register-LfoKkmProvider $reg bench @{Python=(Get-Command python.exe).Source;FederatedRead=$true;Branches=@('kiwix')
    Endpoint=$origin;TrustedLegacyEndpoint=$origin;KnowledgeScope='HOST_LAN_VPN'}
$server=(Get-NetTCPConnection -LocalPort 8097 -State Listen | Select-Object -First 1).OwningProcess
$share=(Get-PSDrive K).DisplayRoot.Split('\')[-1]
$instance=([Diagnostics.PerformanceCounterCategory]::new('SMB Client Shares')).GetInstanceNames() | Where-Object { $_.EndsWith('\'+$share) }
if (@($instance).Count -ne 1) { throw 'Ambiguous SMB share' }
$smb=[Diagnostics.PerformanceCounter]::new('SMB Client Shares','Read Bytes/sec',$instance)
$disk=[Diagnostics.PerformanceCounter]::new('PhysicalDisk','Disk Read Bytes/sec','_Total')
function Get-KkmRam {
    $ids=@($server)+@(Get-CimInstance Win32_Process -Filter "ParentProcessId=$server" | Select-Object -ExpandProperty ProcessId)
    $processes=Get-Process -Id $ids -ErrorAction SilentlyContinue
    [ordered]@{processes=$processes.Count;working_set_bytes=($processes | Measure-Object WorkingSet64 -Sum).Sum
        private_bytes=($processes | Measure-Object PrivateMemorySize64 -Sum).Sum}
}
function Measure-KkmTurn($label) {
    $before=Get-KkmRam
    $read=$smb.RawValue
    $io=$disk.RawValue
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $turn=New-LfoKnowledgeTurn $reg bench kkm kkm
    $r=Invoke-LfoKnowledgeRetrieval $turn @{provider='kkm';corpus='kkm';capability='KKM_SEARCH'
        arguments=@{branch='kiwix';query='thermodynamics';limit=5}}
    $sw.Stop()
    $bytes=$smb.RawValue-$read
    $diskBytes=$disk.RawValue-$io
    if (!$r.Items.Count) { throw "No usable passage ($($r.Status))" }
    $selection=Select-LfoEvidenceContext SCOPED bench $r.Items
    $messages=@(@{role='user';content=(ConvertTo-Json -Compress -Depth 8 -InputObject $selection.Items)})
    $budget=Measure-LfoContextBudget $messages $null 1024 (New-LfoContextCapacity 8192 0)
    $small=Measure-LfoContextBudget $messages $null 1024 (New-LfoContextCapacity 1024 0)
    if (!$budget.Fits -or $small.Fits) { throw 'Context budget contract' }
    [ordered]@{run=$label;ms=[Math]::Round($sw.Elapsed.TotalMilliseconds,1);status=$r.Status;stores=$r.Stores
        hits=$r.Items.Count;selected=$selection.Items.Count;context_chars=$selection.Chars;estimate=$budget
        smb_read_bytes=$bytes;host_disk_read_bytes=$diskBytes;before=$before;after=(Get-KkmRam)}
}
$base='http://127.0.0.1:11434'
if (@((Invoke-RestMethod "$base/api/ps").models | Where-Object {$_.name -eq $Model}).Count) { throw 'Benchmark model already in use' }
$rows=@()
try {
    $rows+=Measure-KkmTurn first
    1..3 | ForEach-Object { $rows+=Measure-KkmTurn warm }
    $body=@{model=$Model;prompt='Write a numbered list of eighty short examples of heat exchange.';think=$false
        stream=$true;keep_alive=0;options=@{num_predict=384;temperature=0;num_ctx=8192}} | ConvertTo-Json -Compress
    $req=[Net.HttpWebRequest]::Create("$base/api/generate")
    $req.Proxy=$null
    $req.Method='POST'
    $req.Timeout=120000
    $req.ContentType='application/json'
    $buf=[Text.Encoding]::UTF8.GetBytes($body)
    $stream=$req.GetRequestStream()
    try { $stream.Write($buf,0,$buf.Length) } finally { $stream.Dispose() }
    $response=$req.GetResponse()
    $reader=[IO.StreamReader]::new($response.GetResponseStream())
    do { $item=$reader.ReadLine() | ConvertFrom-Json } until ($item.response -or $item.done -or !$item)
    if (!$item -or $item.done) { throw 'No streaming generation' }
    $start=[DateTimeOffset]::UtcNow
    $rows+=Measure-KkmTurn concurrent
    $end=[DateTimeOffset]::UtcNow
    do { $item=$reader.ReadLine() | ConvertFrom-Json } until ($item.done -or !$item)
    if (!$item.done -or !$item.eval_count) { throw 'Incomplete generation' }
    $overlap=([DateTimeOffset]::Parse($item.created_at)-$start).TotalMilliseconds
    if ($overlap -le $rows[-1].ms) { throw 'Insufficient overlap, increase generation sample' }
    $metrics=[ordered]@{utc=$end.ToString('o');runs=$rows;ollama=@{model=$Model;generated=$item.eval_count
        prompt_tokens=$item.prompt_eval_count;decode_ms=$item.eval_duration/1e6;load_ms=$item.load_duration/1e6
        generation_remaining_ms=[Math]::Round($overlap,1);finished_after_sample=($overlap -gt ($end-$start).TotalMilliseconds)}}
    [IO.File]::WriteAllText($OutputPath,($metrics | ConvertTo-Json -Depth 8),[Text.UTF8Encoding]::new($false))
    $rows | ForEach-Object { "$($_.run) $($_.ms) ms $($_.status) hits=$($_.hits) SMB=$($_.smb_read_bytes) RAM=$($_.after.working_set_bytes)" }
} finally {
    if ($reader) { $reader.Dispose() }
    if ($response) { $response.Dispose() }
    $smb.Dispose()
    $disk.Dispose()
}
