# M03: admission is deliberately independent of the legacy generation heuristic.
# Byte weighting plus framing is an estimate, NOT a tokenizer or a
# guaranteed upper bound. Never infer permission to grow from a profile hint.
function New-LfoContextCapacity([int]$Hint,[int]$Observed) {
    $n=if($Observed -gt 0){if($Hint -gt 0){[Math]::Min($Hint,$Observed)}else{$Observed}}else{[Math]::Max(0,$Hint)}
    [pscustomobject]@{ Tokens=[int]$n; Verified=($Observed -gt 0); Source=$(if($Observed -gt 0){'LOADED_MODEL'}elseif($Hint -gt 0){'PROFILE_HINT'}else{'UNKNOWN'}) }
}
function Measure-LfoContextBudget([object[]]$Messages,$Format,[int]$OutputTokens,$Capacity) {
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    [long]$bytes=0
    [long]$ordinary=0
    $parts=@(foreach($message in $Messages){[string]$message.content;[string]$message.role})
    if($null -ne $Format){$parts+=ConvertTo-Json -InputObject $Format -Depth 20 -Compress}
    foreach($part in $parts){
        $bytes+=$utf8.GetByteCount($part)
        # Keep the original byte allowance for multibyte text and dense runs.
        $ordinary+=[regex]::Replace($part,'[!-~]{64,}|[^\x00-\x7f]+','').Length
    }
    [long]$inputTokens=[Math]::Ceiling($ordinary/3.5+($bytes-$ordinary)/2.0)+512+64*@($Messages).Count
    $reserve=[Math]::Max(0,$OutputTokens)
    $known=($Capacity -and $Capacity.Tokens -gt 0)
    [pscustomobject]@{ Fits=($known -and ($inputTokens+$reserve -le $Capacity.Tokens)); Known=[bool]$known; InputTokens=$inputTokens; OutputTokens=$reserve; Remaining=$(if($known){$Capacity.Tokens-$inputTokens-$reserve}else{0}); ContextTokens=[int]$Capacity.Tokens; Source=[string]$Capacity.Source; InputBytes=$bytes; Method='UTF8_WEIGHTED_PLUS_FRAMING' }
}
function Get-LfoRequestedOutput($Generation,[bool]$Thinking,[string]$Device) {
    $base=[int]$Generation.NumPredictNormal
    if ($Device -ceq 'UMA' -and $Generation.UmaNumPredictNormal -gt 0) { $base=[int]$Generation.UmaNumPredictNormal }
    if ($Generation.ThinkingMultiplier -and $script:LfoUserSettings -and $script:LfoUserSettings['Knowledge.Enabled']) {
        $base=if ($Generation.Ctx1MaxTokens -gt 0) { [int]$Generation.Ctx1MaxTokens } else { 32768 }
    }
    $factor=if ($Thinking) { @{'1x'=1;'1.5x'=1.5;'2x'=2;'4x'=4;'8x'=8}[$Generation.ThinkingMultiplier] } else { 1 }
    if (!$factor -or $base -le 0) { throw 'Invalid generation budget' }
    [int][Math]::Floor($base*$factor)
}
function Get-LfoContextOutputReserve($Generation,[bool]$Thinking,[string]$Device,$Capacity) {
    if ($Generation.ThinkingMultiplier) {
        $n=Get-LfoRequestedOutput $Generation $Thinking $Device
        if ($Generation.Ctx1MaxTokens -gt 0) { $n=[Math]::Min($n,[int]$Generation.Ctx1MaxTokens) }
        return $n
    }
    if ([int]$Generation.Ctx1MaxTokens -gt 0) { return [int]$Generation.Ctx1MaxTokens }
    $target=if($Thinking){[int]$Generation.NumPredictThink}else{[int]$Generation.NumPredictNormal}
    if($Device -ceq 'UMA'){
        $uma=if($Thinking){[int]$Generation.UmaNumPredictThink}else{[int]$Generation.UmaNumPredictNormal}
        if($uma -gt 0){$target=$uma}
        if($Capacity.Tokens -gt 0){$target=[Math]::Min($target,[Math]::Max(128,[Math]::Floor($Capacity.Tokens/2)))}
    }
    return [int]$target
}
# The configured non-UMA generation budget is a floor (not extra tokens).
# UMA maxima are targets, not mandatory reservations.
function Get-LfoContextOutputMinimum($Generation,[bool]$Thinking,[int]$Target) {
    if ($Generation.ThinkingMultiplier) { return [Math]::Min($Target,128) }
    $configured=if($Thinking){[int]$Generation.NumPredictThink}else{[int]$Generation.NumPredictNormal}
    return [int][Math]::Min([Math]::Max(1,$Target),[Math]::Max(1,$configured))
}
function Resolve-LfoContextOutput([object[]]$Messages,$Format,[int]$Target,[int]$Minimum,$Capacity) {
    $target=[Math]::Max(1,$Target)
    $minimum=[Math]::Min($target,[Math]::Max(1,$Minimum))
    $inputBudget=Measure-LfoContextBudget $Messages $Format 0 $Capacity
    $reserve=$target
    if($inputBudget.Known){$reserve=[int][Math]::Max($minimum,[Math]::Min($target,$inputBudget.Remaining))}
    # The visible input is unchanged. Reuse its measured serialization.
    $budget=$inputBudget
    $budget.OutputTokens=$reserve
    if ($budget.Known) {
        $budget.Remaining-=$reserve
        $budget.Fits=$budget.Remaining -ge 0
    }
    $budget | Add-Member -NotePropertyName TargetOutputTokens -NotePropertyValue $target
    $budget | Add-Member -NotePropertyName MinimumOutputTokens -NotePropertyValue $minimum
    return $budget
}
# Only remove a whole older user/assistant pair that is demonstrably part of
# the recent conversation suffix. Never remove the latest question, system
# policy or a synthetic memory/evidence message. Persistent memory is untouched.
function Remove-LfoOldestBudgetHistoryPair([object[]]$Messages,[object[]]$RecentMessages) {
    $unchanged=[pscustomobject]@{Removed=$false;Messages=@($Messages)}
    if($Messages.Count -lt 4 -or $RecentMessages.Count -lt 3){return $unchanged}
    $m=$Messages.Count-1; $r=$RecentMessages.Count-1
    if($Messages[$m].role -cne 'user' -or $RecentMessages[$r].role -cne 'user' -or [string]$Messages[$m].content -cne [string]$RecentMessages[$r].content){return $unchanged}
    $first=-1
    while($m -ge 3 -and $r -ge 2){
        if($Messages[$m-2].role -cne 'user' -or $Messages[$m-1].role -cne 'assistant' -or
            $RecentMessages[$r-2].role -cne 'user' -or $RecentMessages[$r-1].role -cne 'assistant' -or
            [string]$Messages[$m-2].content -cne [string]$RecentMessages[$r-2].content -or
            [string]$Messages[$m-1].content -cne [string]$RecentMessages[$r-1].content){break}
        $first=$m-2; $m-=2; $r-=2
    }
    if($first -lt 1){return $unchanged}
    [pscustomobject]@{Removed=$true;Messages=@($Messages[0..($first-1)])+@($Messages[($first+2)..($Messages.Count-1)])}
}
function Set-LfoBudgetBlockedEvidence($Evidence,[object[]]$Retrieved,[int]$PriorDrops) {
    # Keep validated records for deterministic delivery, but do not claim that
    # they were admitted to a model request that was never sent.
    if(!$Evidence -or !$Retrieved.Count){return}
    $Evidence.Items=@()
    $Evidence.BudgetDrops=$PriorDrops+$Retrieved.Count
    $Evidence.Status='PARTIAL'
    $Evidence | Add-Member -NotePropertyName ContextBudgetBlocked -NotePropertyValue $true -Force
    $Evidence | Add-Member -NotePropertyName BudgetRejectedItems -NotePropertyValue @($Retrieved) -Force
}
# Allocation order: relax output target to floor, trim older complete history
# turns, then reduce whole evidence records. Preserve causal order. If a mixed
# packet would lose its last source, try sources alone before giving up.
function Resolve-LfoEvidenceAllocation($Evidence,[object[]]$BaseMessages,$Format,[int]$Target,[int]$Minimum,$Capacity,[scriptblock]$Assemble,[object[]]$RecentMessages=@()) {
    $base=@($BaseMessages)
    $initial=if($Evidence){,@($Evidence.Items)}else{,@()}
    $priorDrops=if($Evidence){[int]$Evidence.BudgetDrops}else{0}
    $historyDrops=0
    $messages=@(& $Assemble $base $Evidence)
    $budget=Resolve-LfoContextOutput $messages $Format $Target $Minimum $Capacity
    if($budget.Known -and !$budget.Fits){
        while(!$budget.Fits){
            $trim=Remove-LfoOldestBudgetHistoryPair $base $RecentMessages
            if(!$trim.Removed){break}
            $base=@($trim.Messages);$historyDrops++
            $messages=@(& $Assemble $base $Evidence)
            $budget=Resolve-LfoContextOutput $messages $Format $Target $Minimum $Capacity
        }
        while(!$budget.Fits -and $Evidence -and @($Evidence.Items).Count -gt 1){
            $items=@($Evidence.Items)
            # Independent KKM passages can disagree even without typed fields.
            # Do not let budget trimming silently choose a side.
            if ($Evidence.Query -and $items[-1].origin -eq 2 -and
                @($items | Where-Object { $_.origin -eq 2 -and $_.role -ceq 'SOURCE_EVIDENCE' }).Count -gt 1) { break }
            $next=@($items[0..($items.Count-2)])
            $sources=@($items | Where-Object {$_.role -ceq 'SOURCE_EVIDENCE'})
            if($sources.Count -and !@($next | Where-Object {$_.role -ceq 'SOURCE_EVIDENCE'}).Count){$next=$sources}
            $Evidence.Items=@($next)
            $Evidence.BudgetDrops=$priorDrops+$initial.Count-$next.Count
            $Evidence.Status='PARTIAL'
            $messages=@(& $Assemble $base $Evidence)
            $budget=Resolve-LfoContextOutput $messages $Format $Target $Minimum $Capacity
        }
        if(!$budget.Fits){Set-LfoBudgetBlockedEvidence $Evidence $initial $priorDrops}
    }
    $budget | Add-Member -NotePropertyName HistoryTurnsDropped -NotePropertyValue $historyDrops
    $budget | Add-Member -NotePropertyName EvidenceItemsDropped -NotePropertyValue $(if($Evidence){[int]$Evidence.BudgetDrops-$priorDrops}else{0})
    $budget | Add-Member -NotePropertyName EvidenceSynthesisBlocked -NotePropertyValue ([bool]($Evidence -and $Evidence.ContextBudgetBlocked))
    [pscustomobject]@{Messages=@($messages);Budget=$budget}
}
function Get-LfoImportEntryLimit($Transfer,$Capacity) {
    $limit=32768
    if($Transfer -and $Transfer.ContainsKey('ImportMaxEntryBytes')){
        $v=$Transfer.ImportMaxEntryBytes
        if(($v -isnot [int] -and $v -isnot [long]) -or $v -lt 1 -or $v -gt 67108864){throw 'Transfer.ImportMaxEntryBytes must be an integer from 1 to 67108864.'}
        $limit=[int]$v
    }
    if(!$Capacity.Verified){$limit=[Math]::Min($limit,32768)}
    return [int]$limit
}
function Get-LfoContextBudgetMessage($Budget,[int]$Index=0,[int]$EntryBytes=0,[int]$EntryLimit=0) {
    $prefix=if($Index -gt 0){'Import entry '+$Index+'; bytes='+$EntryBytes+'; entry_limit='+$EntryLimit+'; '}else{''}
    return ($prefix+'context budget rejected; estimated_input_tokens='+$Budget.InputTokens+'; output_reserve='+$Budget.OutputTokens+'; context_tokens='+$Budget.ContextTokens+'; capacity_source='+$Budget.Source+'. No automatic truncation or FRONTIER fallback.')
}
# Fit complete records in their existing admission order. Removing a suffix
# also preserves the selector's causal dependency order for computed results.
function Fit-LfoContextEvidence($Evidence,[object[]]$BaseMessages,$Format,[int]$OutputTokens,$Capacity,[scriptblock]$Assemble) {
    $messages=@(& $Assemble $BaseMessages $Evidence)
    if(!$Capacity -or $Capacity.Tokens -le 0){return $messages}
    while(@($Evidence.Items).Count -gt 0){
        $budget=Measure-LfoContextBudget $messages $Format $OutputTokens $Capacity
        if($budget.Fits){break}
        $items=@($Evidence.Items)
        $Evidence.Items=if($items.Count -gt 1){,@($items[0..($items.Count-2)])}else{,@()}
        $Evidence.BudgetDrops=[int]$Evidence.BudgetDrops+1
        if($Evidence.Status -ceq 'OK'){$Evidence.Status='PARTIAL'}
        $messages=@(& $Assemble $BaseMessages $Evidence)
    }
    return $messages
}
function Assert-LfoImportBatchBudget([string[]]$Entries,[string]$SystemPrompt,$Format,[int]$OutputTokens,$Capacity,[int]$EntryLimit,[scriptblock]$Classify) {
    for($i=0;$i -lt $Entries.Count;$i++){
        $entry=$Entries[$i]
        $bytes=[Text.UTF8Encoding]::new($false,$true).GetByteCount($entry)
        if($bytes -gt $EntryLimit){throw ('Import entry '+($i+1)+'; bytes='+$bytes+'; entry_limit='+$EntryLimit+'.')}
        $state=& $Classify $entry
        if($state -cnotin @('PROMPT','VALID') -or $entry.Trim() -match '^/(?:import|kg)(?:\s|$)'){throw ('Import entry '+($i+1)+': invalid or direct-console-only command.')}
        if($state -ceq 'PROMPT'){
            $messages=@(@{role='system';content=$SystemPrompt},@{role='user';content=$entry})
            $budget=Measure-LfoContextBudget $messages $Format $OutputTokens $Capacity
            if($budget.Known -and !$budget.Fits){throw (Get-LfoContextBudgetMessage $budget ($i+1) $bytes $EntryLimit)}
        }
    }
}

# CTX1: metadata is a model limit, not a hardware allocation guarantee.
function Get-LfoCtx1SupportedContext($ModelInfo) {
    if (!$ModelInfo) { return 0 }
    $arch=[string]$ModelInfo.'general.architecture'
    if ($arch -cnotmatch '\A[a-zA-Z0-9_-]+\z') { return 0 }
    $property=$ModelInfo.PSObject.Properties[($arch+'.context_length')]
    if (!$property) { return 0 }
    $n=0
    if (![int]::TryParse([string]$property.Value,[ref]$n) -or $n -lt 1) { return 0 }
    return $n
}
function New-LfoCtx1Capacity([int]$Requested,[int]$Supported,[int]$Observed) {
    if ($Requested -lt 256 -or $Requested -gt 131072 -or $Supported -lt $Requested) { throw 'CTX1: requested context exceeds verified model metadata or supported settings range.' }
    [pscustomobject]@{Tokens=$Requested;Verified=($Observed -eq $Requested);Source=$(if($Observed -eq $Requested){'LOADED_MODEL'}else{'REQUESTED_MODEL_LIMIT'});Requested=$Requested;Supported=$Supported;Observed=$Observed}
}
function Set-LfoCtx1Request($Request,$Selection,$Capacity,[string]$Phase) {
    # Only ordinary main-model paths. Fixed auxiliary/research contracts are independent.
    if (!$Selection -or $Phase -cnotin @('knowledge_planning','local_generation','answer_recovery','frontier_synthesis','g2_revision_1','g2_revision_2')) { return }
    if ([int]$Request.options.num_predict -lt 1) { throw 'CTX1: positive output budget required.' }
    if ($Selection.Context -gt 0) {
        if (!$Capacity -or $Capacity.Tokens -ne $Selection.Context) { throw 'CTX1: requested context and admission budget differ.' }
        $Request.options | Add-Member -NotePropertyName num_ctx -NotePropertyValue ([int]$Selection.Context) -Force
    }
    if ($Selection.Output -gt 0 -and $Phase -cne 'knowledge_planning') {
        $Request.options.num_predict=[int][Math]::Min([int]$Request.options.num_predict,[int]$Selection.Output)
    }
    $budget=Measure-LfoContextBudget $Request.messages $Request.format ([int]$Request.options.num_predict) $Capacity
    if (!$budget.Known -or !$budget.Fits) { throw [InvalidOperationException]::new((Get-LfoContextBudgetMessage $budget)) }
    return $budget
}
