# P110: isolated processing ledger and typed same-turn handoff. Not L2 facts.
. (Join-Path $PSScriptRoot 'LfoG2IntegratedOrchestrator.ps1')
. (Join-Path $PSScriptRoot 'LfoMemoryStore.ps1')
. (Join-Path $PSScriptRoot 'LfoEpistemicStore.ps1')

function Open-LfoG2ProcessingStore([string]$Path){
    if([IO.Path]::GetFileName($Path) -cne 'g2-processing.db'){throw 'ISOLATED_PROCESSING_DB_REQUIRED'}
    $db=Open-LfoSqliteDatabase $Path
    try{
        Invoke-LfoSqliteExec $db @'
PRAGMA foreign_keys=ON;
PRAGMA synchronous=FULL;
CREATE TABLE IF NOT EXISTS g2_processing_v1(
 id TEXT PRIMARY KEY, scope_id TEXT NOT NULL, payload_sha256 TEXT NOT NULL,
 payload_json TEXT NOT NULL, purpose TEXT NOT NULL CHECK(purpose='PROCESSING'),
 status TEXT NOT NULL CHECK(status='UNVERIFIED')
);
CREATE TABLE IF NOT EXISTS g2_l4_outbox_v1(
 id TEXT PRIMARY KEY, processing_id TEXT NOT NULL REFERENCES g2_processing_v1(id),
 payload_sha256 TEXT NOT NULL, payload_json TEXT NOT NULL,
 state TEXT NOT NULL CHECK(state IN ('PENDING','ACKNOWLEDGED')),
 receipt TEXT
);
'@
        return $db
    }catch{Close-LfoSqliteDatabase $db;throw}
}
function New-LfoG2ProcessingContext {
    param([string]$ArchiveHash,[string]$CaseId,$Plan,$Final,[string]$ProposalRaw,[string]$MainRaw)
    if($ArchiveHash -cnotmatch '^[a-f0-9]{64}$' -or [string]::IsNullOrWhiteSpace($CaseId)){throw 'INVALID_REPLAY_ID'}
    if($Plan.scope_id -cne $Final.scope_id -or $Plan.seal -cne (Get-LfoG2IntegratedSeal $Plan) -or $Plan.allowed_route -cne 'D3' -or $Final.allowed_route -cne 'D3' -or $Plan.production_enabled -or $Final.production_enabled -or $Plan.semantic_trust -cne 'UNVERIFIED' -or $Final.semantic_trust -cne 'UNVERIFIED'){throw 'UNBOUND_OR_UNAUTHORIZED_CONTEXT'}
    if($Plan.request_sha256 -cne (Get-LfoG2ConstructionHash $Plan.request) -or $Plan.proposal_sha256 -cne (Get-LfoG2ConstructionHash $ProposalRaw)){throw 'REQUEST_OR_PROPOSAL_HASH'}
    if($null -eq $Final.shadow_output -or $Final.output_sha256 -cne (Get-LfoG2ConstructionHash $Final.shadow_output) -or $Final.post.source_sha256 -cne $Final.output_sha256){throw 'OUTPUT_OR_POST_HASH'}
    $sources=@(for($i=0;$i -lt $Plan.evidence.Count;$i++){
        $h=Get-LfoG2ConstructionHash $Plan.evidence[$i]
        if($h -cne $Plan.evidence_sha256[$i]){throw 'EVIDENCE_HASH'}
        [ordered]@{id=('e'+$i);sha256=$h;origin='REPLAY_ARCHIVE';layer='UNATTESTED';text=$Plan.evidence[$i]}
    })
    $bindings=@(foreach($b in $Plan.decision.bindings){
        if($b.source_index -lt 0 -or $b.source_index -ge $sources.Count -or $sources[$b.source_index].sha256 -cne $b.source_sha256 -or $sources[$b.source_index].text.Substring($b.start,$b.length) -cne $b.literal){throw 'BINDING_HASH_OR_SPAN'}
        [ordered]@{role=$b.role;source_id=('e'+$b.source_index);sha256=$b.source_sha256;start=$b.start;length=$b.length;literal=$b.literal}
    })
    foreach($b in $Plan.trusted_construction.bindings){
        $src=@($sources|Where-Object id -ceq $b.source_id)
        if($src.Count -ne 1 -or $src[0].sha256 -cne $b.sha256 -or $b.start -lt 0 -or $b.length -lt 1 -or $b.start+$b.length -gt $src[0].text.Length){throw 'TYPED_BINDING_HASH_OR_SPAN'}
        $literal=$src[0].text.Substring($b.start,$b.length)
        if([decimal]::Parse($literal,[Globalization.CultureInfo]::InvariantCulture) -ne [decimal]$b.value){throw 'TYPED_BINDING_VALUE'}
        $bindings+=@([ordered]@{role=$b.role;source_id=$b.source_id;sha256=$b.sha256;start=$b.start;length=$b.length;literal=$literal})
    }
    $pre=@($Plan.findings)
    foreach($x in $pre){
        if($x.scope_id -cne $Plan.scope_id -or $x.status -cne 'PROVISIONAL' -or $x.source_ref -cne ('sha256:'+$Plan.proposal_sha256)){throw 'PRE_PROVENANCE'}
    }
    $post=@($Final.post.findings)
    foreach($x in $post){
        if($x.scope_id -cne $Plan.scope_id -or $x.source_ref -cne ('sha256:'+$Final.output_sha256)){throw 'POST_PROVENANCE'}
    }
    $risk=@()
    if(!$Plan.protected_scope -and $Plan.route -ceq 'D3' -and $null -ne $Plan.decision -and $Plan.decision.disposition -ceq 'BLOCKED'){
        $risk+=@([ordered]@{kind='SPECIALIST_BLOCKED';stage='s2';reason=$Plan.decision.reason;status='PROVISIONAL';source_sha256=$Plan.proposal_sha256})
    }
    if($Final.state -ceq 'SHADOW_INHIBITED'){
        $risk+=@([ordered]@{kind='DEFERRED_OBJECTION';stage='s3';reason=$Final.finalization.reason;status='PROVISIONAL';source_sha256=(Get-LfoG2ConstructionHash $MainRaw)})
    }
    $w=$null
    if($Plan.route -ceq 'D2B'){
        if($Plan.packet.data_sha256 -cne (Get-LfoG2ConstructionHash $Plan.packet.data)){throw 'WITNESS_HASH'}
        $w=[ordered]@{operation=$Plan.decision.operation;computed=$Plan.packet.payload.candidate.computed;data=$Plan.packet.data;data_sha256=$Plan.packet.data_sha256;status='PROVISIONAL';released=($Final.state -ceq 'SHADOW_COMPOSED')}
    }elseif($Plan.route -ceq 'D1'){
        $w=[ordered]@{operation='CONSTRUCT_OUTPUT';data=$Plan.trusted_construction.output;data_sha256=(Get-LfoG2ConstructionHash $Plan.trusted_construction.output);status='PROVISIONAL';released=$true}
    }
    # Transfer only same-turn structured evidence; no fact promotion, no prompt injection.
    $handoff=[ordered]@{schema='g2-handoff-v1';scope_id=$Plan.scope_id;request_sha256=$Plan.request_sha256;status='UNVERIFIED';route=$Plan.route;disposition=$Plan.decision.disposition;reason=$Plan.reason;coverage=$Plan.translation.coverage;bindings=$bindings;pre_findings=$pre;alternatives=@($Plan.dcv.alternatives|Where-Object {$null -ne $_});risk=$risk;active_prompt=$false}
    $id=Get-LfoG2ConstructionHash ($ArchiveHash+':'+$CaseId)
    [pscustomobject][ordered]@{schema='g2-processing-v1';id=$id;archive_sha256=$ArchiveHash;case_id=$CaseId;scope_id=$Plan.scope_id;purpose='PROCESSING';status='UNVERIFIED';production_enabled=$false;request_sha256=$Plan.request_sha256;sources=$sources;proposal_sha256=$Plan.proposal_sha256;main_sha256=(Get-LfoG2ConstructionHash $MainRaw);output_sha256=$Final.output_sha256;final_state=$Final.state;handoff=$handoff;witness=$w;post_findings=$post}
}
function Save-LfoG2ProcessingRecord {
    param($Connection,$Record,[object[]]$Observations=@())
    if($Record.purpose -cne 'PROCESSING' -or $Record.status -cne 'UNVERIFIED' -or $Record.production_enabled -or $Record.id -cne (Get-LfoG2ConstructionHash ($Record.archive_sha256+':'+$Record.case_id))){throw 'INVALID_PROCESSING_RECORD'}
    $json=$Record|ConvertTo-Json -Depth 40 -Compress
    $hash=Get-LfoG2ConstructionHash $json
    Start-LfoMemoryTransaction $Connection
    try{
        Invoke-LfoSqliteNonQuery $Connection 'INSERT OR IGNORE INTO g2_processing_v1(id,scope_id,payload_sha256,payload_json,purpose,status) VALUES(?,?,?,?,?,?);' @($Record.id,$Record.scope_id,$hash,$json,'PROCESSING','UNVERIFIED')
        $r=@(Invoke-LfoSqliteQuery $Connection 'SELECT payload_sha256,payload_json FROM g2_processing_v1 WHERE id=?;' @($Record.id))
        if($r.Count -ne 1 -or $r[0].payload_sha256 -cne $hash -or $r[0].payload_json -cne $json){throw 'PROCESSING_ID_CONFLICT'}
        foreach($o in $Observations){
            if($o.status -cne 'REPORTED' -or $null -ne $o.confidence -or $o.observation_id -cnotmatch '^[a-f0-9]{32}$'){throw 'INVALID_OBSERVATION'}
            $j=$o|ConvertTo-Json -Depth 20 -Compress;$h=Get-LfoG2ConstructionHash $j
            Invoke-LfoSqliteNonQuery $Connection 'INSERT OR IGNORE INTO g2_l4_outbox_v1(id,processing_id,payload_sha256,payload_json,state) VALUES(?,?,?,?,?);' @($o.observation_id,$Record.id,$h,$j,'PENDING')
            $q=@(Invoke-LfoSqliteQuery $Connection 'SELECT processing_id,payload_sha256,payload_json FROM g2_l4_outbox_v1 WHERE id=?;' @($o.observation_id))
            if($q.Count -ne 1 -or $q[0].processing_id -cne $Record.id -or $q[0].payload_sha256 -cne $h -or $q[0].payload_json -cne $j){throw 'OUTBOX_ID_CONFLICT'}
        }
        Complete-LfoMemoryTransaction $Connection
    }catch{Undo-LfoMemoryTransaction $Connection;throw}
    $hash
}
function Read-LfoG2ProcessingRecord($Connection,[string]$Id,[string]$ScopeId){
    $r=@(Invoke-LfoSqliteQuery $Connection 'SELECT * FROM g2_processing_v1 WHERE id=? AND scope_id=?;' @($Id,$ScopeId))
    if($r.Count -ne 1){throw 'PROCESSING_SCOPE_NOT_FOUND'}
    if($r[0].payload_sha256 -cne (Get-LfoG2ConstructionHash $r[0].payload_json)){throw 'PROCESSING_HASH_MISMATCH'}
    $v=ConvertFrom-Json -InputObject $r[0].payload_json
    if($v.id -cne $Id -or $v.scope_id -cne $ScopeId -or $v.status -cne 'UNVERIFIED' -or $v.production_enabled){throw 'PROCESSING_PAYLOAD_MISMATCH'}
    [pscustomobject]@{payload=$v;json=$r[0].payload_json;sha256=$r[0].payload_sha256}
}
function Send-LfoG2OutboxItem($Connection,$L4,[string]$Logs,[string]$Id){
    $r=@(Invoke-LfoSqliteQuery $Connection 'SELECT * FROM g2_l4_outbox_v1 WHERE id=?;' @($Id))
    if($r.Count -ne 1 -or $r[0].payload_sha256 -cne (Get-LfoG2ConstructionHash $r[0].payload_json)){throw 'OUTBOX_HASH_MISMATCH'}
    $o=ConvertFrom-Json -InputObject $r[0].payload_json
    if($o.observation_id -cne $Id -or $o.status -cne 'REPORTED' -or $null -ne $o.confidence){throw 'OUTBOX_PAYLOAD_MISMATCH'}
    $receipt=Add-LfoEpistemicObservation $L4 $Logs $o
    if($receipt.outcome -cin @('CREATED','ALREADY_EXISTS')){
        Invoke-LfoSqliteNonQuery $Connection 'UPDATE g2_l4_outbox_v1 SET state=?,receipt=? WHERE id=?;' @('ACKNOWLEDGED',$receipt.outcome,$Id)
    }
    # UNKNOWN/REJECTED/CONFLICT stays pending. Explicit recovery only.
    $receipt
}
