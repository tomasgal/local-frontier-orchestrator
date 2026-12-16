# Research only. A trusted, complete project manifest describes literal spans in
# specific observations. The function owns no database, clock, model or ranking.
. (Join-Path $PSScriptRoot '../../src/LfoEpistemicStore.ps1')
. (Join-Path $PSScriptRoot '../../src/LfoKnowledgeProvider.ps1')

function Get-LfoG123LocatorKey($Source) {
    if ($Source.store_id -isnot [string] -or $Source.store_id -cnotmatch '\A[a-f0-9]{32}\z' -or
        $Source.file -isnot [string] -or $Source.file -cnotmatch '\Aconversation-\d{4}-\d{2}\.jsonl\z' -or
        $Source.stage_id -isnot [string] -or $Source.stage_id -cnotmatch '\As[1-9][0-9]*\z' -or
        $Source.content_sha256 -isnot [string] -or $Source.content_sha256 -cnotmatch '\A[a-f0-9]{64}\z') {
        throw 'INVALID_LOCATOR'
    }
    foreach ($n in @($Source.epoch,$Source.turn_id)) {
        if (($n -isnot [int] -and $n -isnot [long]) -or $n -lt 1 -or $n -gt [int]::MaxValue) { throw 'INVALID_LOCATOR' }
    }
    @($Source.store_id,$Source.file,$Source.epoch,$Source.turn_id,$Source.stage_id,$Source.content_sha256) -join '/'
}

function Get-LfoG123Consolidation {
    param([Parameter(Mandatory)][string]$LogDirectory,
          [Parameter(Mandatory)]$Manifest,
          [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Observations)
    $ErrorActionPreference='Stop'
    $project=$Manifest.project_id
    $limits=@($Manifest.epoch,$Manifest.first_turn,$Manifest.last_turn)
    foreach ($n in $limits) {
        if (($n -isnot [int] -and $n -isnot [long]) -or $n -lt 1 -or $n -gt [int]::MaxValue) { throw 'INVALID_WINDOW' }
    }
    if ($Manifest.enabled -isnot [bool] -or !$Manifest.enabled -or $Manifest.route -isnot [string] -or
        $Manifest.route -cne 'LOCAL' -or !(Test-LfoKnowledgeId $project) -or
        $Manifest.first_turn -gt $Manifest.last_turn -or $Manifest.entries -isnot [array] -or
        $Manifest.entries.Count -gt 200 -or $Observations.Count -gt 200 -or
        $Manifest.store_id -isnot [string] -or
        ((Get-Item -LiteralPath $LogDirectory).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $Manifest.store_id -cne (Get-LfoEpistemicL0Identity $LogDirectory)) { throw 'INACTIVE_OR_INVALID_SCOPE' }

    # R1 guarantees unique observation IDs. Reject ambiguous input instead of last-write-wins.
    $index=@{}
    foreach ($o in $Observations) {
        if ($o.observation_id -isnot [string] -or $o.observation_id -cnotmatch '\A[a-f0-9]{32}\z') { throw 'INVALID_ID' }
        $id=$o.observation_id
        if ($index.ContainsKey($id) -and
            !(ConvertTo-Json $o -Depth 12 -Compress).Equals((ConvertTo-Json $index[$id] -Depth 12 -Compress))) {
            throw 'AMBIGUOUS_ID'
        }
        $index[$id]=$o
    }

    $records=@{}
    $blocked=@{}
    $rejected=@()
    $allowed=@{}
    foreach ($entry in $Manifest.entries) {
        if ($entry.project_id -isnot [string] -or !$project.Equals($entry.project_id) -or
            !(Test-LfoKnowledgeId $entry.topic) -or !(Test-LfoKnowledgeId $entry.origin) -or
            $entry.id -isnot [string] -or $entry.id -cnotmatch '\A[a-f0-9]{32}\z' -or
            $allowed.ContainsKey($entry.id) -or $entry.valid -isnot [bool] -or
            $entry.independent -isnot [bool] -or $entry.operation -isnot [string] -or
            $entry.operation -cnotin @('REPORT','SUPERSEDE','RETRACT') -or
            $entry.role -isnot [string] -or $entry.role -cnotin @('USER_ASSERTION','MODEL_CLAIM') -or
            $entry.value -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.value) -or
            $entry.value.Length -gt 512 -or ($entry.revision -isnot [int] -and $entry.revision -isnot [long]) -or
            $entry.revision -lt 1) { throw 'INVALID_PROJECT_BINDING' }
        $null=Get-LfoG123LocatorKey $entry.source
        if ($entry.source.store_id -cne $Manifest.store_id -or $entry.source.epoch -ne $Manifest.epoch -or
            $entry.source.turn_id -lt $Manifest.first_turn -or $entry.source.turn_id -gt $Manifest.last_turn) {
            throw 'OUT_OF_SCOPE'
        }
        $allowed[$entry.id]=$entry
    }
    foreach ($id in @($allowed.Keys | Sort-Object)) {
        $e=$allowed[$id]
        $o=$index[$id]
        $topic=$e.topic
        try {
            if (!$o) { throw 'MISSING_OBSERVATION' }
            $loc=Get-LfoG123LocatorKey $o.source
            if ($loc -cne (Get-LfoG123LocatorKey $e.source)) { throw 'SOURCE_SCOPE' }
            if ($o.schema_version -ne 1 -or $o.taxonomy_version -ne 1 -or $o.status -cne 'REPORTED' -or
                $o.observation_type -cne 'EPISTEMIC_RISK_SIGNAL' -or $o.excerpt -isnot [string] -or
                !$e.value.Equals($o.excerpt)) { throw 'UNBOUND_OBSERVATION' }
            if (!$e.valid) { throw 'INVALIDATED' }
            try { $bound=Resolve-LfoEpistemicSource $LogDirectory $o.source }
            catch { throw 'UNRESOLVED_L0' }
            $s=$bound.Stage
            if (!$bound.Content.Contains($e.value) -or $bound.ContentSHA256 -cne $e.source.content_sha256 -or
                $s.actor -cne $o.actor -or $s.stage -cne $o.stage -or $s.producer -cne $o.producer -or
                $s.phase -cne $o.phase -or $s.status -cne $o.source_status -or $s.model -cne $o.model) {
                throw 'PROVENANCE_MISMATCH'
            }
            # Rebuild the same immutable R1 payload as Add-LfoEpistemicObservation.
            $fields=@{LogDirectory=$LogDirectory;SourceFile=$o.source.file;Epoch=$o.source.epoch
                TurnId=$o.source.turn_id;StageId=$o.source.stage_id;ObservationType=$o.observation_type
                Detector=$o.detector;DetectorVersion=$o.detector_version;Confidence=$o.confidence
                Excerpt=$o.excerpt;Interaction=$o.interaction;RelatedObservationId=$o.related_observation_id
                Id=$o.observation_id;ObservedAt=$o.observed_at}
            try { $canonical=New-LfoEpistemicObservation @fields }
            catch { throw 'INVALID_R1_RECORD' }
            $fingerprint=Get-LfoEpistemicHash (ConvertTo-Json $canonical -Depth 10 -Compress)
            if ($o.payload_sha256 -isnot [string] -or !$fingerprint.Equals($o.payload_sha256)) { throw 'PAYLOAD_MISMATCH' }
            $user=($s.actor -ceq 'USER' -and $s.stage -ceq 'INPUT' -and $s.producer -ceq 'USER' -and
                   $s.status -ceq 'received' -and $s.source_field -ceq 'user')
            $model=($s.actor -ceq 'LOCAL' -and $s.stage -ceq 'LOCAL_RESPONSE' -and
                    $s.producer -ceq 'LOCAL' -and $s.status -ceq 'returned')
            if (!(($user -and $e.role -ceq 'USER_ASSERTION') -or
                  ($model -and $e.role -ceq 'MODEL_CLAIM' -and !$e.independent))) { throw 'ROLE_MISMATCH' }
            if ($e.operation -ceq 'REPORT') {
                if ($e.target -or $o.related_observation_id -or $o.interaction) { throw 'UNDECLARED_EDGE' }
            } elseif (!$user -or $e.target -isnot [string] -or !$allowed.ContainsKey($e.target) -or
                      $o.related_observation_id -cne $e.target -or $o.interaction -cne 'CORRECTED') {
                throw 'INVALID_EDGE'
            }
            $ev=New-LfoEvidenceRecord -Role $e.role -Text $e.value -Attribution $s.actor -SourceId $e.origin -Locator $loc -Revision ([string]$e.revision) -ProjectId $project -Scope $topic -Modality REPORTED
            $records[$id]=[pscustomobject][ordered]@{
                observation_id=$id;topic=$topic;turn=$o.source.turn_id;operation=$e.operation;target=$e.target
                role=$ev.role;origin=$e.origin;revision=$e.revision;locator=$loc;source_hash=$bound.ContentSHA256
                evidence_id=$ev.id;value_hash=$ev.provenance.content_sha256;independent=$e.independent
                detector=$o.detector;detector_version=$o.detector_version;actor=$s.actor;producer=$s.producer
                payload_sha256=$fingerprint;observed_at=$o.observed_at;stage=$s.stage;source_status=$s.status
                phase=$s.phase;model=$s.model;state=if ($model) {'MODEL_ONLY'} else {'REPORTED'}
            }
        } catch {
            $reason=$_.Exception.Message
            if ($reason -cnotmatch '\A[A-Z0-9_]+\z') { throw }
            $rejected+=@([pscustomobject]@{observation_id=$id;topic=$topic;reason=$reason})
            # An incomplete snapshot cannot silently revive a stale claim.
            $blocked[$topic]=$true
        }
    }

    $history=@($records.Values | Sort-Object turn,observation_id)
    $groups=@(foreach ($topic in @($allowed.Values.topic | Sort-Object -Unique)) {
        $items=@($history | Where-Object topic -CEQ $topic)
        $seen=@{}
        $copies=@{}
        foreach ($row in $items) {
            if ($row.state -ceq 'MODEL_ONLY') { continue }
            $fingerprint=@($row.origin,$row.revision,$row.value_hash,$row.operation,$row.target) -join '/'
            if ($seen.ContainsKey($fingerprint)) {
                if ($seen[$fingerprint].independent -ne $row.independent) { $blocked[$topic]=$true }
                $copies[$row.observation_id]=$seen[$fingerprint]
                $row.state='DUPLICATE'
                continue
            }
            $seen[$fingerprint]=$row
            if ($row.operation -cne 'REPORT') {
                $prior=$records[$row.target]
                if ($prior -and $prior.state -ceq 'DUPLICATE') { $prior=$copies[$prior.observation_id] }
                if (!$prior -or $prior.topic -cne $topic -or $prior.origin -cne $row.origin -or
                    $prior.turn -ge $row.turn -or $prior.revision -ge $row.revision -or
                    $prior.state -cne 'REPORTED') { $blocked[$topic]=$true; continue }
                if ($row.operation -ceq 'RETRACT') {
                    $prior.state='RETRACTED'; $row.state='RETRACTION'
                    continue
                }
                $prior.state='SUPERSEDED'
            }

        }
        $active=@($items | Where-Object state -CEQ 'REPORTED')
        $values=@($active | ForEach-Object value_hash | Sort-Object -Unique)
        $distinct=@{}
        $hashes=@{}
        foreach ($row in $active) {
            if ($row.independent -and !$hashes.ContainsKey($row.source_hash) -and !$distinct.ContainsKey($row.origin)) {
                $hashes[$row.source_hash]=$true
                $distinct[$row.origin]=$true
            }
        }
        $state=if ($blocked[$topic]) {'QUARANTINED'} elseif ($values.Count -gt 1) {'CONFLICT'} elseif ($active.Count) {'REPORTED'} else {'NO_SUPPORT'}
        [pscustomobject][ordered]@{
            topic=$topic;state=$state;authority='UNVERIFIED';active_values=@(if (!$blocked[$topic]) { $values })
            independent_origins=if ($blocked[$topic]) {0} else {$distinct.Count}
            observation_ids=@($items | ForEach-Object observation_id)
        }
    })
    [pscustomobject][ordered]@{schema='g12-consolidation-preview-v1';project_id=$project;store_id=$Manifest.store_id
        epoch=$Manifest.epoch;first_turn=$Manifest.first_turn;last_turn=$Manifest.last_turn
        groups=$groups;history=$history;rejected=$rejected;ignored_count=@($index.Keys | Where-Object { !$allowed.ContainsKey($_) }).Count
        intervention_allowed=$false;fact_promotion_allowed=$false}
}
