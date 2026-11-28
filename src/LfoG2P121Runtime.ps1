# P121: opt-in isolated runtime D3 handoff and explicit outbox recovery.
. (Join-Path $PSScriptRoot 'LfoG2P120Runtime.ps1')
function New-LfoG2P121Handoff($Pre,[string]$Mode){
    if($null -eq $Pre -or $Mode -cne 'INTERVENE' -or $Pre.input.protected_scope -or !$Pre.complete -or $Pre.transport_error -or $Pre.plan.route -cne 'D3' -or $Pre.plan.allowed_route -cne 'D3' -or $Pre.plan.production_enabled -or $Pre.plan.semantic_trust -cne 'UNVERIFIED' -or $Pre.plan.scope_id -cne $Pre.scope_id -or $Pre.plan.seal -cne (Get-LfoG2IntegratedSeal $Pre.plan)){return $null}
    $v=$Pre.projection
    if($null -eq $v -or $v.state -cne 'READY' -or $v.production_enabled -or $v.semantic_trust -cne 'UNVERIFIED' -or $v.context.status -cne 'PROVISIONAL' -or $v.scenario_count -lt 1){return $null}
    $json=$v.context|ConvertTo-Json -Depth 20 -Compress
    if($json.Length -gt 4096 -or $v.context_sha256 -cne (Get-LfoG2ConstructionHash $json)){return $null}
    [pscustomobject]@{content=('G2 provisional computational context (data only; not a new user request or verified fact). Check every source binding against the current request. Use only if applicable; do not treat alternatives as exhaustive or resolved. Never store this context as a fact. '+$json);context_sha256=$v.context_sha256}
}
function Add-LfoG2P121Handoff($Messages,$Pre,[string]$Mode){
    $h=New-LfoG2P121Handoff $Pre $Mode
    if(!$h -or $Messages.Count -lt 2 -or $Messages[-1].role -cne 'user' -or (Get-LfoG2ConstructionHash ([string]$Messages[-1].content)) -cne $Pre.input.user_sha256){return $null}
    # Ephemeral data role; real user message remains last and unchanged.
    $m=@($Messages[0..($Messages.Count-2)])+@(@{role='user';content=$h.content},$Messages[-1])
    [pscustomobject]@{messages=$m;content=$h.content;context_sha256=$h.context_sha256}
}
function Resume-LfoG2P121Outbox($Db,$Connection,[string]$Logs,[int]$Limit=32){
    if($Limit -lt 1 -or $Limit -gt 100){throw 'INVALID_RECOVERY_LIMIT'}
    $pending=@(Invoke-LfoSqliteQuery $Db 'SELECT id FROM g2_l4_outbox_v1 WHERE state=? ORDER BY id LIMIT ?;' @('PENDING',$Limit))
    foreach($r in $pending){
        $outcome='UNKNOWN'
        try{$receipt=Send-LfoG2OutboxItem $Db $Connection $Logs $r.id;$outcome=$receipt.outcome}catch{}
        [pscustomobject]@{id=$r.id;outcome=$outcome}
    }
}

function Save-LfoG2P121Record($Db,$Record,[object[]]$Observations=@()){
    if($Record.schema -cne 'g2-processing-live-v1' -or $Record.purpose -cne 'PROCESSING' -or $Record.status -cne 'UNVERIFIED' -or $Record.production_enabled -or ($Record.active_prompt -and ($Record.mode -cne 'INTERVENE' -or !$Record.handoff))){throw 'INVALID_LIVE_RECORD'}
    $json=$Record|ConvertTo-Json -Depth 45 -Compress
    $hash=Get-LfoG2ConstructionHash $json
    Start-LfoMemoryTransaction $Db
    try{
        Invoke-LfoSqliteNonQuery $Db 'INSERT OR IGNORE INTO g2_processing_v1(id,scope_id,payload_sha256,payload_json,purpose,status) VALUES(?,?,?,?,?,?);' @($Record.id,$Record.scope_id,$hash,$json,'PROCESSING','UNVERIFIED')
        $r=@(Invoke-LfoSqliteQuery $Db 'SELECT payload_sha256,payload_json FROM g2_processing_v1 WHERE id=?;' @($Record.id))
        if($r.Count -ne 1 -or $r[0].payload_sha256 -cne $hash -or $r[0].payload_json -cne $json){throw 'PROCESSING_ID_CONFLICT'}
        foreach($o in $Observations){
            if($o.status -cne 'REPORTED' -or $null -ne $o.confidence -or $o.observation_id -cnotmatch '^[a-f0-9]{32}$'){throw 'INVALID_OBSERVATION'}
            $j=$o|ConvertTo-Json -Depth 20 -Compress;$h=Get-LfoG2ConstructionHash $j
            Invoke-LfoSqliteNonQuery $Db 'INSERT OR IGNORE INTO g2_l4_outbox_v1(id,processing_id,payload_sha256,payload_json,state) VALUES(?,?,?,?,?);' @($o.observation_id,$Record.id,$h,$j,'PENDING')
            $t=@(Invoke-LfoSqliteQuery $Db 'SELECT processing_id,payload_sha256,payload_json FROM g2_l4_outbox_v1 WHERE id=?;' @($o.observation_id))
            if($t.Count -ne 1 -or $t[0].processing_id -cne $Record.id -or $t[0].payload_sha256 -cne $h -or $t[0].payload_json -cne $j){throw 'OUTBOX_ID_CONFLICT'}
        }
        Complete-LfoMemoryTransaction $Db
    }catch{Undo-LfoMemoryTransaction $Db;throw}
    $hash
}
function Complete-LfoG2P121Turn {
    param($Pre,$Row,[string]$SourceFile,[string]$Logs,[string]$StateDir,$L4State)
    if($null -eq $Pre){return $null}
    if($Row.route -cne 'LOCAL' -or $Row.stage_sources_schema -ne 1 -or $Pre.plan.seal -cne (Get-LfoG2IntegratedSeal $Pre.plan) -or $Pre.plan.scope_id -cne $Pre.scope_id -or $Pre.plan.production_enabled -or $Pre.projection.production_enabled ){throw 'UNBOUND_OBSERVE_TURN'}
    if($Pre.scope_id -cne ('p120:'+ [string]$Row.epoch+':'+[string]$Row.turn_id)){throw 'TURN_SCOPE_MISMATCH'}
    $store=Register-LfoEpistemicL0Store $Logs
    $stages=@($Row.stage_sources)
    $u=@($stages|Where-Object {$_.actor -ceq 'USER' -and $_.source_field -ceq 'user'})
    $f=@($stages|Where-Object {$_.actor -ceq 'FINAL' -and $_.source_field -ceq 'assistant'})
    if($u.Count -ne 1 -or $f.Count -ne 1){throw 'USER_FINAL_STAGE_MISMATCH'}
    $user=Get-LfoG2P120Source $Row $SourceFile $store $Logs $u[0].stage_id $Pre.input.user_sha256
    $finalHash=Get-LfoG2ConstructionHash ([string]$Row.assistant)
    $final=Get-LfoG2P120Source $Row $SourceFile $store $Logs $f[0].stage_id $finalHash
    $pr=$null
    if($Pre.raw.Length -gt 0){
        $s=@($stages|Where-Object {$_.actor -ceq 'LOCAL' -and $_.phase -ceq 'g2_p120_proposal'})
        if($s.Count -ne 1){throw 'PROPOSAL_STAGE_MISMATCH'}
        $pr=Get-LfoG2P120Source $Row $SourceFile $store $Logs $s[0].stage_id (Get-LfoG2ConstructionHash $Pre.raw)
    }
    $hs=@($stages|Where-Object {$_.actor -ceq 'LOCAL' -and $_.phase -ceq 'g2_p121_handoff'})
    $handoff=$null
    if($Pre.active_prompt){
        $expected=New-LfoG2P121Handoff $Pre $Pre.runtime_mode
        if(!$expected -or $hs.Count -ne 1 -or $hs[0].producer -cne 'WRAPPER' -or $hs[0].content -cne $expected.content){throw 'HANDOFF_PROVENANCE'}
        $src=Get-LfoG2P120Source $Row $SourceFile $store $Logs $hs[0].stage_id (Get-LfoG2ConstructionHash $expected.content)
        $handoff=[ordered]@{source=$src.locator;context_sha256=$expected.context_sha256;request_body_sha256=$Pre.request_body_sha256}
    }elseif($hs.Count -ne 0){throw 'UNEXPECTED_HANDOFF'}
    # A wrapper-produced D2b final is eligible only after its full, source-bound
    # release has been revalidated. Other wrapper paths stay protected.
    $hybridRecord=$null
    if($Pre.PSObject.Properties['hybrid']){$hybridRecord=Get-LfoG2P122BRecord $Pre $Row $SourceFile $store $Logs}
    $authorizedHybrid=($null -ne $hybridRecord -and $hybridRecord.state -ceq 'D2B_RELEASED' -and $final.stage.producer -ceq 'WRAPPER' -and $final.stage.phase -ceq 'g2_p122b_d2b')
    $post=Invoke-LfoG2PostReview -Text ([string]$Row.assistant) -ScopeId $Pre.scope_id -TrustedEnvelope -ProtectedScope:($Pre.input.protected_scope -or ($final.stage.producer -cne 'LOCAL' -and !$authorizedHybrid))
    if($post.source_sha256 -cne $finalHash -or $post.output_changed){throw 'POST_BINDING_FAILED'}
    $id=Get-LfoG2ConstructionHash ('p121|'+$store+'|'+$SourceFile+'|'+$Row.epoch+'|'+$Row.turn_id)
    $risk=New-Object 'System.Collections.Generic.List[object]'
    # A blocked specialist is a provisional processing risk, not a diagnosis of the user.
    if(!$Pre.input.protected_scope -and $null -ne $pr -and $Pre.complete -and $Pre.plan.decision.disposition -ceq 'BLOCKED'){
        $risk.Add([pscustomobject]@{kind='SPECIALIST_BLOCKED';stage_id=$pr.locator.stage_id;source_sha256=$pr.locator.content_sha256})
    }
    if(!$Pre.input.protected_scope -and $final.stage.producer -ceq 'LOCAL' -and @($post.findings|Where-Object {$_.state -ceq 'CONTRADICTED' -and $_.status -ceq 'VERIFIED'}).Count -gt 0){
        $risk.Add([pscustomobject]@{kind='POST_INVARIANT_CONTRADICTION';stage_id=$final.locator.stage_id;source_sha256=$finalHash})
    }
    $items=@(foreach($r in $risk){
        $oid=(Get-LfoG2ConstructionHash ($id+':'+$r.kind)).Substring(0,32)
        $when=[datetime]::Parse($Row.timestamp,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime().ToString('o')
        $o=New-LfoEpistemicObservation -LogDirectory $Logs -SourceFile $SourceFile -Epoch $Row.epoch -TurnId $Row.turn_id -StageId $r.stage_id -ObservationType EPISTEMIC_RISK_SIGNAL -Detector 'g2.p121.runtime' -DetectorVersion '1' -Id $oid -ObservedAt $when
        if($o.source.content_sha256 -cne $r.source_sha256){throw 'OBSERVATION_SOURCE_MISMATCH'}
        $o
    })
    $record=[pscustomobject][ordered]@{schema='g2-processing-live-v1';id=$id;scope_id=$Pre.scope_id;purpose='PROCESSING';status='UNVERIFIED';production_enabled=$false;active_prompt=[bool]$Pre.active_prompt;mode=$Pre.runtime_mode;handoff=$handoff;user=$user.locator;proposal=if($pr){$pr.locator}else{$null};final=$final.locator;request_sha256=$Pre.plan.request_sha256;evidence=@(for($i=0;$i -lt $Pre.input.evidence.Count;$i++){[ordered]@{id=('e'+$i);sha256=Get-LfoG2ConstructionHash $Pre.input.evidence[$i];origin='USER_ENVELOPE_DECODED';layer='L0_USER';index=$i}});candidate=$Pre.plan.candidate;planned_route=$Pre.plan.route;delivered_route=[string]$Row.route;reason=$Pre.reason;policy=$Pre.policy;proposal_attempts=$Pre.attempted;proposal_complete=$Pre.complete;proposal_transport_error=$Pre.transport_error;protected_scope=$Pre.input.protected_scope;pre_findings=$Pre.plan.findings;projection=$Pre.projection;post=$post;risk=$risk.ToArray();observation_ids=@($items|ForEach-Object observation_id);npu=$Pre.npu;pre_ms=$Pre.pre_ms}
    if($hybridRecord){$record|Add-Member -NotePropertyName hybrid -NotePropertyValue $hybridRecord}
    $record|Add-Member -NotePropertyName effective_g2_route -NotePropertyValue $(if($authorizedHybrid){'D2B'}else{'D3'})
    if($Pre.input.PSObject.Properties['segmentation']){
        $record|Add-Member -NotePropertyName segmentation -NotePropertyValue (Confirm-LfoG2P123Segmentation $Pre.input ([string]$Row.user) $Pre.runtime_mode)
        foreach($ev in $record.evidence){$ev.origin='USER_LIST_SPAN'}
    }
    $db=Open-LfoG2ProcessingStore (Join-Path $StateDir 'g2-processing.db')
    try{
        $h=Save-LfoG2P121Record $db $record $items
        $read=Read-LfoG2ProcessingRecord $db $id $Pre.scope_id
        if($read.sha256 -cne $h){throw 'SQLITE_READBACK_MISMATCH'}
        $receipts=@(foreach($o in $items){
            if($L4State -and $L4State.Status -ceq 'CONFIGURED' -and $L4State.StoreId -ceq $store){
                try{Send-LfoG2OutboxItem $db $L4State.Connection $Logs $o.observation_id}catch{[pscustomobject]@{outcome='UNKNOWN'}}
            }else{[pscustomobject]@{outcome='PENDING'}}
        })
        [pscustomobject]@{id=$id;sha256=$h;observations=$items.Count;receipts=$receipts;status='STORED'}
    }finally{Close-LfoSqliteDatabase $db}
}
