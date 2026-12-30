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
Save-TestTurn
Original
$trace=Get-Content (Get-MonthlyLogPath trace) -Tail 1 -Encoding UTF8|ConvertFrom-Json
Check ($trace.memory_compaction_deferred -eq 'UNCHANGED_INPUT' -and !$trace.memory_error) 'unchanged failed input'
Write-TextUtf8NoBom $PendingNotesPath ($pendingLine.Replace('7','8'))
$lfoTurnDeadline=1L
Save-TestTurn
$trace=Get-Content (Get-MonthlyLogPath trace) -Tail 1 -Encoding UTF8|ConvertFrom-Json
Check ($trace.memory_compaction_deferred -eq 'TURN_BUDGET' -and (Read-LfoUtf8Text $PendingNotesPath) -ceq $pendingLine.Replace('7','8')) 'deferred journal'
$lfoTurnDeadline=$null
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
$script:LfoFunctionalMemory=$true
$Config.Memory.DataDirectory=Join-Path $dir 'executive'
$Config.Memory.L0StageSourcesEnabled=$false
$Config.ResearchLogging.Enabled=$false
Initialize-QwenMemoryConfiguration
Initialize-PersistentMemory
$script:LfoTurnContext=$null
foreach ($delta in 'GOAL review arguments','NEXT verify sources','SHIFT write summary','notebook blue') {
    $receipt=[ordered]@{}
    Persist-TurnAndMemory -Prompt 'Proceed' -FinalContent 'OK' -Route LOCAL -InlineMemoryNote @{Text=$delta} -Receipt $receipt
    Check (!$receipt.l1_error) 'executive persistence'
}
$core=Get-MemoryCoreContextData
Check ($core.State.Contains('write summary') -and $core.State -notmatch 'verify sources|notebook blue|review arguments') 'executive reset and factual isolation'
Check (!(Test-Path $PendingNotesPath) -and !(Test-Path (Get-MonthlyLogPath conversation))) 'no journal or L0 archive'
Check (!(Get-RelevantDataContext 'alpha')) 'no historical retrieval'
$script:LfoTurnContext=[pscustomobject]@{Graph=@('prior');Stats=@{l2_read_items=0};ProjectEvidence=@{Items=@('prior')}}
$receipt=[ordered]@{}
$bad=[pscustomobject]@{Valid=@([pscustomobject]@{Op='SET_INTEGER';Subject='A';Predicate='ram_gb';Target='32'});Rejected=@()}
Persist-TurnAndMemory -Prompt 'What if A has 32 GB RAM?' -FinalContent 'OK' -Route LOCAL -InlineMemoryOps $bad -InlineMemoryNote @{Text='GOAL: compare OBJECTS: A OPEN: choice DECISION: 32 GB approved NEXT: ask'} -Receipt $receipt
$core=Get-MemoryCoreContextData
Check ($receipt.l1_note_appended -and $core.State -match 'write summary' -and $core.State -match 'OBJECTS' -and $core.State -match 'ask' -and $core.State -notmatch 'approved') 'independent executive fields and hypothetical question'
Check (!(Select-LfoUserOperations 'A has 16 GB RAM.' $bad)) 'different value rejected'
Check (!(Select-LfoUserOperations 'If A has 32 GB RAM.' $bad)) 'conditional rejected'
Check (Update-LfoExecutiveState 'GOAL: plan visit OBJECTS: museum NEXT: check hours SHIFT: travel' 'Plan a visit' 6 @()) 'shift recorded'
$core=Get-MemoryCoreContextData
Check ($core.State -match 'plan visit' -and $core.State -match 'museum' -and $core.State -match 'check hours' -and $core.State -notmatch 'write summary') 'shift before same-turn updates'
Check (!(Update-LfoExecutiveState 'NEXT: check hours' 'Proceed' 7 @())) 'unchanged delta'
Check (Update-LfoExecutiveState 'HYPOTHESIS: Blue cover; Longer warranty OPEN: Which cover?; Delivery date?' 'Explore options' 8 @()) 'open alternatives'
Check (Update-LfoExecutiveState 'DECISION: everything approved' 'I choose green cover. Budget is 300.' 9 @()) 'direct choice'
$state=$script:RuntimeState.executive
$decision=$state | Where-Object slot -eq DECISION
Check ($decision.note -ceq 'I choose green cover.' -and $decision.origin -eq 0 -and $decision.turn -eq 9) 'only user clause'
Check ($state.note -contains 'Longer warranty' -and $state.note -contains 'Delivery date?') 'unrelated items retained'
Check (!(Update-LfoExecutiveState 'DECISION: Blue cover' 'What if I choose blue cover?' 10 @())) 'hypothetical rejected'
Check (!(Update-LfoExecutiveState 'DECISION: Blue cover' 'Recommend a cover.' 11 @())) 'proposal rejected'
"PASS M06.E $dir"
