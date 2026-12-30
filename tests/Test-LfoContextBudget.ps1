$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'src/LfoContextBudget.ps1')
$script:checks=0
function Check-Budget([bool]$Condition,[string]$Message){if(!$Condition){throw $Message};$script:checks++}
function Expect-BudgetFailure([scriptblock]$Action,[string]$Message){$failed=$false;try{$null=& $Action}catch{$failed=$true};Check-Budget $failed $Message}
$small=New-LfoContextCapacity 16384 8192
$large=New-LfoContextCapacity 131072 131072
$hint=New-LfoContextCapacity 16384 0
$unknown=New-LfoContextCapacity 0 0
Check-Budget ($small.Tokens -eq 8192 -and $small.Verified) 'Loaded capacity must cap profile'
Check-Budget ((New-LfoContextCapacity 8192 16384).Tokens -eq 8192) 'Profile must cap loaded capacity'
Check-Budget ($hint.Tokens -eq 16384 -and !$hint.Verified -and $hint.Source -ceq 'PROFILE_HINT') 'Unverified hint'
Check-Budget ((Get-LfoImportEntryLimit $null $large) -eq 32768) 'Default limit'
Check-Budget ((Get-LfoImportEntryLimit @{ImportMaxEntryBytes=65536} $large) -eq 65536) 'Explicit growth'
Check-Budget ((Get-LfoImportEntryLimit @{ImportMaxEntryBytes=65536} $hint) -eq 32768) 'Growth with hint'
Check-Budget ((Get-LfoImportEntryLimit @{ImportMaxEntryBytes=1024} $unknown) -eq 1024) 'Smaller configured limit'
Expect-BudgetFailure {Get-LfoImportEntryLimit @{ImportMaxEntryBytes=0} $large} 'Unbounded/zero cap'
Expect-BudgetFailure {Get-LfoImportEntryLimit @{ImportMaxEntryBytes=67108865} $large} 'Beyond total file cap'
$ascii=@(@{role='user';content=('a'*1000)})
$unicode=@(@{role='user';content=([string][char]0x4e2d)*1000})
$a=Measure-LfoContextBudget $ascii $null 1024 $small
$b=Measure-LfoContextBudget $unicode $null 1024 $small
Check-Budget ($b.InputTokens -gt $a.InputTokens -and $b.InputBytes -gt $a.InputBytes) 'UTF8 accounted'
$exact=New-LfoContextCapacity 0 ([int]($a.InputTokens+$a.OutputTokens))
Check-Budget ((Measure-LfoContextBudget $ascii $null 1024 $exact).Fits) 'Exact context fit'
Check-Budget (!(Measure-LfoContextBudget $ascii $null 1025 $exact).Fits) 'Output reservation +1'
Check-Budget (!(Measure-LfoContextBudget $ascii $null 1024 $unknown).Fits) 'Unknown cannot authorize admission'
Check-Budget (!(Measure-LfoContextBudget $ascii @{schema='x'*100} 1024 $exact).Fits) 'Schema accounted'
$gen=@{NumPredictNormal=1024;NumPredictThink=2048;UmaNumPredictNormal=4096;UmaNumPredictThink=8192}
Check-Budget ((Get-LfoContextOutputReserve $gen $false 'GPU' $large) -eq 1024) 'GPU reserve'
Check-Budget ((Get-LfoContextOutputReserve $gen $true 'UMA' $small) -eq 4096) 'UMA half-context reserve'
$base=@(@{role='system';content='policy'},@{role='user';content='question'})
$evidence=[pscustomobject]@{Items=@(1..5|ForEach-Object{[pscustomobject]@{id="id$_";text=('x'*2000)}});BudgetDrops=0;Status='OK'}
$assemble={param($messages,$ev) @($messages)+@(@{role='user';content=(ConvertTo-Json -InputObject @($ev.Items) -Depth 6 -Compress)})}
$expected=@(& $assemble $base $evidence)
$big=Measure-LfoContextBudget $expected $null 4096 $large
$limit=New-LfoContextCapacity 0 ([int]($big.InputTokens+$big.OutputTokens-1))
$fitted=@(Fit-LfoContextEvidence $evidence $base $null 4096 $limit $assemble)
Check-Budget ($evidence.Items.Count -eq 4 -and $evidence.BudgetDrops -eq 1 -and $evidence.Status -ceq 'PARTIAL') 'Cumulative budget drop'
Check-Budget ($evidence.Items[-1].id -ceq 'id4' -and $evidence.Items[0].text.Length -eq 2000) 'No partial record'
Check-Budget ((Measure-LfoContextBudget $fitted $null 4096 $limit).Fits) 'Final assembled evidence fits estimate'
# Pull the actual splitter and slash-command parser via AST, without launching LFO.
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'src/QwenChat.ps1'),[ref]$tokens,[ref]$errors)
Check-Budget (!$errors.Count) 'QwenChat parses'
$names=@('Split-LfoImportPrompts','Get-LfoSlashCommands','Get-LfoSlashCommandState')
foreach($name in $names){$fn=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$true));if($fn.Count -ne 1){throw "Missing function $name"};. ([scriptblock]::Create($fn[0].Extent.Text))}
Check-Budget (@(Split-LfoImportPrompts ('a'*32768)).Count -eq 1) '32KiB exact'
Expect-BudgetFailure {Split-LfoImportPrompts ('a'*32769)} '32KiB plus one'
Check-Budget (@(Split-LfoImportPrompts (([string][char]0x4e2d)*10922)).Count -eq 1) 'Multibyte under cap'
Expect-BudgetFailure {Split-LfoImportPrompts (([string][char]0x4e2d)*10923)} 'Multibyte over cap'
$entries=@(Split-LfoImportPrompts "hello`n|||`n/think on`n|||`nworld")
Check-Budget ($entries.Count -eq 3 -and $entries[1] -ceq '/think on') 'Mixed commands and prompts'
$classify={param($x) Get-LfoSlashCommandState $x}
Assert-LfoImportBatchBudget $entries 'policy' $null 1024 $small 32768 $classify
$script:checks++
Expect-BudgetFailure {Assert-LfoImportBatchBudget @('hello','/kg use shishuo') 'policy' $null 1024 $small 32768 $classify} 'Direct-only KG command admitted'
Expect-BudgetFailure {Assert-LfoImportBatchBudget @('hello','/import next.txt') 'policy' $null 1024 $small 32768 $classify} 'Nested import admitted'
Expect-BudgetFailure {Assert-LfoImportBatchBudget @('hello','/nonexistent') 'policy' $null 1024 $small 32768 $classify} 'Invalid command admitted'
Expect-BudgetFailure {Assert-LfoImportBatchBudget @('hello',('x'*20000)) 'policy' $null 1024 $small 32768 $classify} 'Batch overflow admitted'
Check-Budget ((Measure-LfoContextBudget @(@{role='user';content=('a'*40000)}) $null 4096 $large).Fits) 'Larger context permits larger explicit entry'
# Dynamic history can make the same previously accepted entry no longer fit.
$grown=@(@{role='user';content=('z'*16000)})+$ascii
Check-Budget (!(Measure-LfoContextBudget $grown $null 1024 $small).Fits) 'Per-turn history growth not rejected'
# Reasoning regression: 8k target is not a mandatory reserve.
$ctx16=New-LfoContextCapacity 16384 16384
Check-Budget ((Get-LfoContextOutputMinimum $gen $true 8192) -eq 2048) 'Thinking output floor uses existing profile'
$kg=[pscustomobject]@{Items=@(1..7|ForEach-Object{[pscustomobject]@{id="s$_";role='SOURCE_EVIDENCE';text=('x'*1024)}});BudgetDrops=0;Status='OK'}
$kgBase=@(@{role='system';content=('p'*14500)},@{role='user';content='question'})
$alloc=Resolve-LfoEvidenceAllocation $kg $kgBase $null 8192 2048 $ctx16 $assemble
Check-Budget ($alloc.Budget.Fits -and $alloc.Budget.OutputTokens -lt 8192 -and $alloc.Budget.OutputTokens -ge 2048 -and $kg.Items.Count -eq 7 -and $kg.BudgetDrops -eq 0) 'Preserve all seven evidence records by reducing reasoning target'
$recent=@(@{role='user';content=('u'*10000)},@{role='assistant';content=('a'*10000)},@{role='user';content='question'})
$baseWithHistory=@(@{role='system';content='system'},@{role='user';content='protected synthetic memory'})+@($recent)
$historyKg=[pscustomobject]@{Items=@(1..7|ForEach-Object{[pscustomobject]@{id="s$_";role='SOURCE_EVIDENCE';text=('x'*1024)}});BudgetDrops=0;Status='OK'}
$historyAlloc=Resolve-LfoEvidenceAllocation $historyKg $baseWithHistory $null 8192 2048 $ctx16 $assemble -RecentMessages $recent
Check-Budget ($historyAlloc.Budget.Fits -and $historyAlloc.Budget.HistoryTurnsDropped -eq 1 -and $historyKg.Items.Count -eq 7) 'Old history removed before KG evidence'
Check-Budget ($historyAlloc.Messages[0].content -ceq 'system' -and $historyAlloc.Messages[1].content -ceq 'protected synthetic memory' -and $historyAlloc.Messages[2].content -ceq 'question' -and $recent.Count -eq 3) 'System, synthetic context, current query and original history intact'
$unmatched=Remove-LfoOldestBudgetHistoryPair $baseWithHistory @(@{role='user';content='wrong'},@{role='assistant';content='wrong'},@{role='user';content='question'})
Check-Budget (!$unmatched.Removed) 'Unverified history never removed'
$tooLarge=[pscustomobject]@{Items=@([pscustomobject]@{id='s1';role='SOURCE_EVIDENCE';text=('x'*1024)});BudgetDrops=0;Status='OK'}
$blocked=Resolve-LfoEvidenceAllocation $tooLarge @(@{role='system';content=('p'*32000)},@{role='user';content='question'}) $null 8192 2048 $ctx16 $assemble
Check-Budget (!$blocked.Budget.Fits -and $blocked.Budget.EvidenceSynthesisBlocked -and $tooLarge.Items.Count -eq 0 -and $tooLarge.BudgetRejectedItems.Count -eq 1 -and $tooLarge.BudgetDrops -eq 1) 'No fit preserves rejected source for deterministic delivery'
$mix=[pscustomobject]@{Items=@([pscustomobject]@{id='c1';role='MODEL_CLAIM';text=('x'*4000)},[pscustomobject]@{id='s1';role='SOURCE_EVIDENCE';text='source'});BudgetDrops=0;Status='OK'}
$mixBudget=Resolve-LfoEvidenceAllocation $mix @(@{role='system';content=('p'*26000)},@{role='user';content='question'}) $null 8192 2048 $ctx16 $assemble
Check-Budget ($mixBudget.Budget.Fits -and $mix.Items.Count -eq 1 -and $mix.Items[0].id -ceq 's1') 'Primary source protected in mixed packet'
# Verify the actual deterministic delivery helper (AST; no model or services).
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'src/LfoProjectContext.ps1'),[ref]$tokens,[ref]$errors)
Check-Budget (!$errors.Count) 'Project context parses'
foreach($name in @('Test-LfoKgDeliveryRequired','New-LfoKgDelivery')){$fn=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$true));if($fn.Count -ne 1){throw "Missing function $name"};. ([scriptblock]::Create($fn[0].Extent.Text))}
$tooLarge.BudgetRejectedItems[0] | Add-Member -NotePropertyName provenance -NotePropertyValue @{provider='fixture';corpus='fixture';locator='P1'}
$delivery=New-LfoKgDelivery $tooLarge @{Provider='fixture';Corpus='fixture'} 'SHOULD NOT APPEAR'
Check-Budget ($delivery.SuppressModel -and $delivery.Answer.Contains('admitted=0') -and $delivery.Answer.Contains('P1') -and !$delivery.Answer.Contains('SHOULD NOT APPEAR')) 'Blocked synthesis still delivers validated source with correct admission label'
$groups=@(Get-LfoContextMessages @{L1CoreText='goal';L2EvidenceText='recorded';Graph=@(@{Text=('a'*6000)})})
$base=@(@{role='system';content='ok'})+$groups+@(@{role='user';content='test'})
$alloc=Resolve-LfoEvidenceAllocation $null $base @{} 512 64 (New-LfoContextCapacity 2048 2048) {param($b,$ev) $b}
Check-Budget ($alloc.Budget.Fits -and $alloc.Messages.Count -eq 4 -and $alloc.Messages[-1].content -ceq 'test' -and
    $alloc.Messages[1].OptionalContext -eq 'executive' -and $alloc.Messages[2].OptionalContext -eq 'recorded') 'EFCM without provider'
$script:LfoFunctionalMemory=$true
$script:Config=@{EFCM=@{Policy='COMPACT';Utilization='AUTO';Compression=$true;Intensity='MEDIUM';Deduplication=$true}}
Check-Budget ((Get-LfoUsableTokens 10000) -eq 6000) 'Policy'
$orderedGroups=@(Get-LfoContextMessages @{L1CoreText='goal';L2EvidenceText='recorded';Graph=@(@{Text=('a'*6000)})})
Check-Budget (($orderedGroups.OptionalContext -join ',') -eq 'provisional,recorded,executive') 'competence order'
$base=@(@{role='system';content='ok'})+$orderedGroups+@(@{role='user';content='test'})
$alloc=Resolve-LfoEvidenceAllocation $null $base @{} 512 64 (New-LfoContextCapacity 2048 2048) {param($b,$ev) $b}
Check-Budget ($alloc.Budget.Fits -and ($alloc.Messages[1].OptionalContext -join ',') -eq 'recorded,executive') 'oversize group retains fallback'
$Config.EFCM.Utilization=85
Check-Budget ((Get-LfoUsableTokens 10000) -eq 8500) 'Manual utilization overrides policy'
$messages=@(Select-LfoContextMessages $base)
Check-Budget ($messages.Count -eq 3 -and $messages[1].OptionalContext.Count -eq 3 -and $messages[-1].content -eq 'test') 'Packed provenance'
$Config.EFCM.Compression=$false
$repeated=@($base[0],$base[1],$base[1],$base[-1])
Check-Budget (@(Select-LfoContextMessages $repeated).Count -eq 3) 'Identical attributed item'
$Config.EFCM.Deduplication=$false
Check-Budget (@(Select-LfoContextMessages $repeated).Count -eq 4) 'Deduplication off'
Check-Budget (!(Measure-LfoContextBudget $base @{} 2048 (New-LfoContextCapacity 2048 2048)).Fits) 'Physical limit always enforced'
$script:LfoUserSettings=@{'Knowledge.Enabled'=$true}
$script:LfoKkmReady=$true
$g=@{ThinkingMultiplier='2x';NumPredictNormal=1024}
Check-Budget ((Get-LfoRequestedOutput $g $true UMA) -eq 32768) 'KKM auto ceiling'
$g.Ctx1MaxTokens=7000
Check-Budget ((Get-LfoRequestedOutput $g $false UMA) -eq 7000) 'Manual generation ceiling'
Write-Host "G11 M03 context budget PASS ($script:checks checks)"
