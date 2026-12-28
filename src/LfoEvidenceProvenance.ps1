# Turn-level runtime provenance. No inference, storage migration or tool calls.
# This describes external operations in one historical turn, not the truth
# of its assertions or the verification status of any individual L2 fact.
# Mixed turns have no single origin. Keep references relative to their turn.
function Get-LfoTurnLineage($Row) {
    foreach ($s in $Row.stage_sources) {
        if ($s.stage_id) { [ordered]@{ref=$s.stage_id;origin=$s.origin} }
    }
    foreach ($m in $Row.memory_sources) {
        if ($m.ref) { [ordered]@{ref=$m.ref;turn=$m.turn;origin=$m.origin} }
    }
    foreach ($e in $Row.routing.project_context.selected) {
        if ($e.id) { [ordered]@{ref=$e.id;origin=$e.origin} }
    }
}

function Get-LfoExternalEvidenceStatus($Row){
    $status=[string]$Row.external_evidence_status
    if($status -cin @('NONE','REQUESTED','OBSERVED','UNKNOWN')){return $status}
    return 'UNKNOWN'
}

function Get-LfoHistoricalTurnLabel($Row){
    $route=[string]$Row.route
    if($route -cnotin @('LOCAL','FRONTIER')){$route='UNKNOWN'}
    return ('[route={0}; external_evidence={1}]' -f $route,(Get-LfoExternalEvidenceStatus $Row))
}


function Test-LfoNoLookupNotice($Route,$Handoff,$External,$Blocked,$Evidence) {
    if ($External -cne 'NONE' -or ($Evidence.Status -and $Evidence.Status -notin @('DISABLED','NOT_REQUESTED'))) { return $false }
    if ($Route -ceq 'LOCAL') { return [bool]$Blocked }
    return ($Route -ceq 'FRONTIER' -and $Handoff.provider -ceq 'DEEPSEEK' -and
        $Handoff.web_state -cin @('NOT_ENABLED','NOT_USED'))
}

# Read-only projection. Only runtime fields, never model text or citations, establish access.
function Get-LfoTurnEvidenceStatus($Context,[string]$Provider,[object[]]$Phases,[string]$External,[string]$Outcome) {
    $events=New-Object 'System.Collections.Generic.List[string]'
    $stats=$Context.Stats
    $ev=$Context.ProjectEvidence
    $limited=$false
    $lookup=$false
    $web='none'
    if ($stats.l0_old_data_items -or $stats.l1_core_chars -or $stats.l2_read_items -or $stats.l3_selected) {
        $events.Add('local memory selected')
    }
    if ($stats.l2_read_error -or $stats.l3_error) {
        $events.Add('local memory read failed')
        $limited=$lookup=$true
    }
    $rounds=if ($ev.Adaptive) { $ev.Adaptive.rounds } elseif ($ev.Status -and $ev.Status -notin @('DISABLED','NOT_REQUESTED')) { $ev }
    $planners=@($Phases | Where-Object { $_.phase -eq 'knowledge_planning' })
    $index=0
    foreach ($r in $rounds) {
        if ($index -lt $planners.Count) {
            $events.Add($(if (!$planners[$index].success) {'local planner FAILED'} elseif ($r.status -in @('INVALID_PLAN','PLAN_UNAVAILABLE')) {"local planner $($r.status)"} else {'local planner OK'}))
            $index++
        }
        if ($r.failure_code -cin 'TIMEOUT','TRANSPORT','INVALID_PLAN','MODEL_ERROR','PLANNER_FAILURE') {
            $events.Add("planner cause $($r.failure_code)")
        }
        if ($ev.Adaptive -and !$r.dispatched) {
            if ($r.status -eq 'NOT_REQUESTED') {
                if ($Provider -eq 'kkm' -and !$ev.Adaptive.retrieval_rounds) { $events.Add('KKM not needed') }
            } elseif ($r.status -notin @('INVALID_PLAN','PLAN_UNAVAILABLE') -or !$index) { $events.Add("planner $($r.status)") }
            continue
        }
        $source=if ($Provider -eq 'kkm') { 'local KKM' } else { 'local KG' }
        if ('REMOTE_API' -in $r.Stores) { $source='KKM via LAN/VPN' }
        if ('LEGACY' -in $r.Stores) { $source+=' (trusted legacy, locality unverified)' }
        if ('NETWORK' -in $r.Stores) { $source+=' + network storage' }
        if ('HOST' -in $r.Stores) { $source+=' + service-host disk' }
        if ($r.status -in @('INVALID_PLAN','PLAN_UNAVAILABLE','NO_ELIGIBLE_OPERATION')) {
            $events.Add("planner $($r.status)")
            $limited=$true
            continue
        }
        $lookup=$true
        if ('K' -in $r.Stores) { $source+=' + K NAS (LAN)' }
        if ('DS' -in $r.Stores) { $source+=' + DS (LAN/VPN)' }
        if ('G17' -in $r.Stores) { $source+=' + G17' }
        if ($r.plan.capability -ceq 'KKM_EVIDENCE') { $source+=' wikipedia' }
        elseif ($r.plan.arguments.branch -cin @('kiwix','semantic','calibre','bibliotheca','wikipedia')) { $source+=' '+$r.plan.arguments.branch }
        if ($null -ne $r.added) { $source+=" accepted=$($r.added)" }
        $events.Add("$source $($r.status)")
    }
    if ($ev.Status -and $ev.Status -notin @('OK','NOT_REQUESTED','DISABLED')) { $limited=$true }
    if ($ev.ContextBudgetBlocked -or $ev.BudgetDrops -or $ev.ScopeDrops -or $ev.RoleDrops) {
        $events.Add('evidence admission partial')
        $limited=$true
    }
    foreach ($p in $Phases) {
        if ($p.kind -notin @('model','frontier')) { continue }
        $state=if ($p.success) { 'OK' } else { $limited=$true; 'FAILED' }
        if ($p.phase -eq 'knowledge_planning' -and $index -gt 0) { $index--; continue }
        if ($p.kind -eq 'model') {
            if ($p.phase -eq 'local_generation') { $events.Add("local synthesis $state") }
            else { $events.Add("local $($p.phase) $state") }
            continue
        }
        $meta=$p.frontier_provider
        if (!$meta) { $events.Add('FRONTIER dispatch unconfirmed'); $limited=$true; $web='UNKNOWN'; $lookup=$true; continue }
        if ($meta.provider -eq 'REPLAY') { $events.Add("replay $state"); continue }
        $events.Add("FRONTIER $($meta.provider) $state")
        $access=$meta.web.state
        if ($access -notin @('NOT_ENABLED','NOT_USED','OBSERVED','PARTIAL','FAILED','UNKNOWN')) {
            $access=if ($meta.web_tools_enabled) { 'UNKNOWN' } else { 'NOT_ENABLED' }
        }
        $events.Add("web $access")
        if ($access -in @('PARTIAL','FAILED','UNKNOWN')) { $limited=$true }
        if ($access -notin @('NOT_ENABLED','NOT_USED')) { $lookup=$true; $web=$access }
    }
    if ($External -eq 'OBSERVED' -and $web -ne 'PARTIAL') { $web='OBSERVED'; $lookup=$true }
    if ($External -in @('REQUESTED','UNKNOWN') -and $web -eq 'none') { $web=$External; $lookup=$limited=$true }
    if (!$lookup -and $web -eq 'none') {
        $events.Add($(if ($events -contains 'local memory selected') {'no corpus or web lookup'} else {'no lookup'}))
    }
    $summary=if ($Outcome -in @('FAILED','SUPPRESSED')) {$Outcome} elseif ($limited -or $Outcome -eq 'PARTIAL') {'PARTIAL'} elseif ($Outcome -eq 'RECOVERED') {'RECOVERED'} else {'OK'}
    if ($ev.Status -in @('INVALID_PLAN','PLAN_UNAVAILABLE','UNAVAILABLE','TIMEOUT','INVALID_RESULT','CANCELLED') -and !$ev.Items.Count) { $summary='FAILED' }
    [pscustomobject]@{Status=$summary;Phases=$events.ToArray();Web=$web;Verification='not established'}
}

# Reserved wrapper annotation. Keep the delivered text intact for audit/export.
function Get-LfoNoLookupAnnotation {
    return '[LFO: No external lookup was performed in this turn. Current facts and cited sources have not been independently reverified.]'
}

# Strip only exact, terminal, standalone annotation paragraphs outside fenced
# code. Older logs do not distinguish model-generated and wrapper text.
function Remove-LfoNoLookupAnnotation([AllowEmptyString()][string]$Text){
    $pattern='(?:\A|\r?\n[ \t]*\r?\n)'+[regex]::Escape((Get-LfoNoLookupAnnotation))+'[ \t]*(?:\r?\n[ \t]*)*\z'
    while($Text){
        $m=[regex]::Match($Text,$pattern)
        if(-not $m.Success){break}
        $prefix=$Text.Substring(0,$m.Index)
        $fence='';$fenceLength=0
        foreach($line in ($prefix -split '\r?\n')){
            if($line -match '^\s*(\x60{3,}|~{3,})(.*)$'){
                $marker=$Matches[1];$rest=$Matches[2].Trim()
                if(-not $fence){$fence=$marker.Substring(0,1);$fenceLength=$marker.Length}
                elseif($marker.Substring(0,1) -eq $fence -and $marker.Length -ge $fenceLength -and -not $rest){$fence='';$fenceLength=0}
            }
        }
        if($fence){break}
        $Text=$prefix
    }
    return $Text
}

function Get-LfoHistoricalAssistantText($Row){
    $answer=[string]$Row.assistant
    $hasMetadata=if($Row -is [System.Collections.IDictionary]){$Row.Contains('runtime_annotation')}else{$null -ne $Row.PSObject.Properties['runtime_annotation']}
    if($hasMetadata){
        if([string]$Row.runtime_annotation -ceq (Get-LfoNoLookupAnnotation)){
            # Remove exactly the wrapper-owned suffix, even if a model left
            # an unclosed code fence in the delivered answer.
            $suffix=[Environment]::NewLine+[Environment]::NewLine+(Get-LfoNoLookupAnnotation)
            $pattern='\r?\n\r?\n'+[regex]::Escape((Get-LfoNoLookupAnnotation))+'\z'
            return [regex]::Replace($answer,$pattern,'')
        }
        return $answer
    }
    if([string]$Row.route -eq 'LOCAL'){
        return Remove-LfoNoLookupAnnotation $answer
    }
    return $answer
}

# Hold the reserved standalone line for the definitive render. This avoids
# displaying a model imitation before the wrapper adds its own annotation.
# Literal uses elsewhere remain available at final render.
function Get-LfoAnnotationPreviewLimit([AllowEmptyString()][string]$Text){
    $m=[regex]::Match($Text,('(?m)^'+[regex]::Escape((Get-LfoNoLookupAnnotation))+'[ \t]*\r?$'))
    if($m.Success){return $m.Index}
    return $Text.Length
}
