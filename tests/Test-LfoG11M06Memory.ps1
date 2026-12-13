param([string]$WorkRoot=[IO.Path]::GetTempPath(),[string]$Before)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$dir=Join-Path $WorkRoot ('m06e-'+[guid]::NewGuid().ToString('N'))
. "$root/src/LfoModelControl.ps1"
. "$root/src/LfoP143Routing.ps1"
. "$root/src/LfoStructuredMemory.ps1"
. "$root/src/LfoTurnTelemetry.ps1"
. "$root/src/QwenMemory.ps1"
function Check($ok,$msg){if(!$ok){throw "M06E $msg"}}
function Trim-Messages {}
function Expand-RuntimePolicy($p){$p}
function Invoke-QwenMemoryCall { $script:mock }
function Add-LfoTurnPhase($Phase,$Kind,$WallSeconds,$Success){if($Phase -eq 'l1_persistence'){$script:lastSuccess=$Success}}
$script:Config=Import-PowerShellDataFile "$root/config/QwenChat.config.psd1"
$Config.Memory.DataDirectory=$dir
$Config.Memory.Enabled=$true
$Config.Memory.StructuredEnabled=$false
$Config.Memory.L3IndexEnabled=$false
Initialize-QwenMemoryConfiguration
$script:RuntimeState=New-DefaultRuntimeState
$RuntimeState.epoch=3
$MemoryRecentTurns=3
$MemoryRetrievalScanMaxTurns=20
$MemoryRetrievalMaxChars=2400
$MemoryRetrievalMaxItems=3
$MemoryCompactionMaxPendingNotes=20
$MemoryCompactionMaxPendingChars=5000
$mock=@{done=$true;done_reason='stop';message=@{content='NONE'}}
$LfoTurnContext=@{Query='alpha beta';MemoryBlock='cached';RetrievedOldData=''}
$pendingLine='{"turn_id":7,"note":"žltá 中文"}'
Write-TextUtf8NoBom $WorkingMemoryPath 'pôvodný stav'
Write-TextUtf8NoBom $PendingNotesPath $pendingLine
function Original {
 Check ((Read-LfoUtf8Text $WorkingMemoryPath) -ceq 'pôvodný stav') 'state lost'
 Check ((Read-LfoUtf8Text $PendingNotesPath) -ceq $pendingLine) 'pending lost'
}
function FailCompact{
 $failed=$false
 try{$null=Invoke-MemoryCompaction}catch{$failed=$true}
 Check $failed 'expected failure'
 Original
}
foreach($v in @('','NONE','none','null','EMPTY','-','  ','{"state":"bad"}','STATE: invented',('a'*999),("one"+[char]10+"two"),42,$null)){
 $mock.message.content=$v
 FailCompact
}
$mock.message.content='valid state';$mock.done_reason='length';FailCompact
$mock.done_reason='stop';$mock.done=$false;FailCompact
$mock.done=$true
$lock=[IO.File]::Open($WorkingMemoryPath,'Open','Read','Read')
try{FailCompact}finally{$lock.Dispose()}
$readPending=(Get-Command Get-PendingNoteRecords).ScriptBlock
function Get-PendingNoteRecords { $script:reads++; & $readPending }
$readBlock=(Get-Command Get-MemoryContextBlock).ScriptBlock
function Get-MemoryContextBlock($Query){$script:snapshots++; & $readBlock $Query}
function Save-TestTurn {
 Persist-TurnAndMemory -Prompt 'alpha beta' -FinalContent 'answer' -Route LOCAL -InlineMemoryOps @{Valid=@();Rejected=@()} -MemoryNoteSource 'single-pass'
}
foreach($enabled in $false,$true){
 foreach($snap in $false,$true){
  $Config.ResearchLogging.Enabled=$enabled
  $Config.ResearchLogging.IncludeMemorySnapshots=$snap
  $script:reads=0;$script:snapshots=0
  Save-TestTurn
  $want=[int]($enabled -and $snap)
  Check ($script:snapshots -eq $want -and $script:reads -eq 1+$want) "logging $enabled/$snap reads $reads snapshots $snapshots"
  Check $script:lastSuccess 'persistence phase'
 }
}
$MemoryCompactionMaxPendingNotes=1
$mock.message.content='NONE'
Save-TestTurn
Original
$trace=Get-Content (Get-MonthlyLogPath trace) -Tail 1 -Encoding UTF8|ConvertFrom-Json
Check (!$lastSuccess -and !$trace.memory_compacted -and $trace.memory_error -like 'compaction failed*') 'trace failure'
$mock.message.content='nový stav 中文'
Save-TestTurn
Check ($lastSuccess -and (Read-LfoUtf8Text $WorkingMemoryPath) -ceq $mock.message.content -and !(Get-PendingNoteRecords)) 'success'
$trace=Get-Content (Get-MonthlyLogPath trace) -Tail 1 -Encoding UTF8|ConvertFrom-Json
Check ($trace.memory_compacted -and $trace.memory_pending_count_after -eq 0) 'pressure after clear'
$MemoryCompactionMaxPendingNotes=20
$receipt=[ordered]@{}
$rid=$RuntimeState.next_turn_id
$ops=@{Valid=@();Rejected=@()}
Persist-TurnAndMemory -Prompt 'Remember my notebook is blue.' -FinalContent 'Blue.' -Route LOCAL -InlineMemoryNote @{Text='notebook blue'} -InlineMemoryOps $ops -Receipt $receipt -ExplicitMemoryIntent $true
$row=Get-Content (Get-MonthlyLogPath conversation) -Tail 1 -Encoding UTF8|ConvertFrom-Json
Check ($row.turn_id -eq $rid -and $row.assistant -ceq $receipt.answer -and $receipt.l1_note_appended -and !$receipt.l1_error) 'receipt unchanged'
$beforeNotes=Read-LfoUtf8Text $PendingNotesPath
Persist-TurnAndMemory -Prompt 'What color?' -FinalContent 'Blue.' -Route LOCAL -InlineMemoryNote @{Text='overwrite'} -InlineMemoryOps $ops -SuppressWrites $true
Check ((Read-LfoUtf8Text $PendingNotesPath) -ceq $beforeNotes) 'suppressed'
Clear-PendingNotes
$LogDir=Join-Path $dir 'history'
$ids=@()
foreach($month in 1..6){
 $lines=foreach($i in 1..80){
  $n=($month*1000+$i)*3
  $epoch=if($i%4){3}else{2}
  $mode=if($i%7){'LIVE'}else{'DETERMINISTIC_REPLAY'}
  if($epoch -eq 3 -and $mode -eq 'LIVE'){$ids+=$n}
  if($i%10 -eq 0){'bad-json';' ';'{"event":"reset","epoch":3}'}
  @{event='turn';routing=@{provider_mode=$mode};turn_id=$n;epoch=$epoch;user="alpha beta $n";assistant="Čína $n";route='LOCAL'}|ConvertTo-Json -Compress
 }
 Write-TextUtf8NoBom (Join-Path $LogDir "conversation-2024-0$month.jsonl") ($lines -join [Environment]::NewLine)
}
foreach($limit in 0,1,20,68,300,800){
 $MemoryRetrievalScanMaxTurns=$limit
 $all=@(Get-ConversationRows)
 $expected=if($limit){@($ids|Select-Object -Last $limit)}else{$ids}
 Check (($all.turn_id -join ',') -ceq ($expected -join ',')) "history $limit"
 $Messages=@();Load-RecentConversationFromDisk
 Check ($Messages.Count -eq 2*[Math]::Min(3,@($expected).Count) -and $Messages[-2].content -eq "alpha beta $($ids[-1])") 'startup'
}
$MemoryRetrievalScanMaxTurns=20
$MemoryRecentTurns=0
$Messages=@()
Load-RecentConversationFromDisk
Check (!$Messages.Count) 'zero recent'
$MemoryRecentTurns=3
$lock=[IO.File]::Open((Join-Path $LogDir 'conversation-2024-01.jsonl'),'Open','Read','None')
try{Check (@(Get-ConversationRows).Count -eq 20) 'early stop'}finally{$lock.Dispose()}
$script:reads=0
$null=Get-MemoryContextBlock 'alpha'
Check ($script:reads -eq 1) 'short query reuse'
if($Before){
 $old=Read-LfoUtf8Text $Before
 $new=Read-LfoUtf8Text "$root/src/QwenMemory.ps1"
 $records=@()
 $history=$LogDir
 $MemoryCompactionMaxPendingNotes=20
 $Config.ResearchLogging.Enabled=$false
 $Config.ResearchLogging.IncludeMemorySnapshots=$false
 foreach($version in 'old','new','new','old','old','new'){
  $source=if($version -eq 'old'){$old}else{$new}
  $t=$null;$err=$null
  $tree=[Management.Automation.Language.Parser]::ParseInput($source,[ref]$t,[ref]$err)
  Check (!$err.Count) 'parse'
  foreach($node in $tree.EndBlock.Statements){
   if($node -is [Management.Automation.Language.FunctionDefinitionAst]){. ([scriptblock]::Create($node.Extent.Text))}
  }
  $readPending=(Get-Command Get-PendingNoteRecords).ScriptBlock
  function Get-PendingNoteRecords { $script:reads++; & $readPending }
  function Invoke-QwenMemoryCall {throw 'No inference allowed'}
  $LogDir=Join-Path $dir ('replica'+$records.Count)
  Copy-Item -LiteralPath $history -Destination $LogDir -Recurse
  $RuntimeState.next_turn_id=19000
  $Messages=@();$script:reads=0
  $sw=[Diagnostics.Stopwatch]::StartNew()
  Load-RecentConversationFromDisk
  $startup=$sw.Elapsed.TotalMilliseconds
  $data=Get-MemoryContextBlock 'alpha beta'
  $retrieved=$sw.Elapsed.TotalMilliseconds
  Save-TestTurn
  $sw.Stop()
  if(!$records.Count){$baseline=$data}
  Check ($data -ceq $baseline -and $data.Contains('Čína')) 'retrieval parity'
  Check ($Messages.Count -eq 6 -and $Messages[-2].content -eq "alpha beta $($ids[-1])") 'startup parity'
  $rows=@(Get-Content (Get-MonthlyLogPath conversation) -Encoding UTF8|ConvertFrom-Json)
  Check ($rows.Count -eq 1 -and $rows[0].turn_id -eq 19000 -and $rows[0].epoch -eq 3) 'L0 identity'
  $records+=@{version=$version;startup=$startup;retrieval=$retrieved-$startup;persist=$sw.Elapsed.TotalMilliseconds-$retrieved;ms=$sw.Elapsed.TotalMilliseconds;pendingReads=$reads}
 }
 $records|ConvertTo-Json|Set-Content "$dir/measure.json" -Encoding UTF8
}
"PASS M06.E $dir"
