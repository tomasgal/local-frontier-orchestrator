function Get-G123Credential($Name,$Secret) {
    New-Object Management.Automation.PSCredential($Name,(ConvertTo-SecureString $Secret -AsPlainText -Force))
}

# Closed fixture reader. Neither annotations nor reference states enter this process.
function Add-TrajectoryEvent($Event,[ValidateSet('Both','Sqlite','Surreal')]$FixtureStore='Both') {
    $id=('{0:x32}' -f ($serial*100+[int]$Event.id))
    if ($Event.op -ceq 'INVALIDATE') {
        $victim=$all[[int]$Event.target-1]
        $victim.valid=$false
        if ($FixtureStore -ne 'Surreal') { $null=Invoke-LfoSqliteNonQuery $db 'UPDATE events SET valid=0 WHERE id=?' @($victim.id) }
        return
    }
    $isModel=$Event.role -ceq 'MODEL_CLAIM'
    $stage=if ($isModel) {
        @{stage_id='s1';actor='LOCAL';stage='LOCAL_RESPONSE';phase='initial';producer='LOCAL';status='returned';model='fixture';content=$Event.text}
    } else {
        @{stage_id='s1';actor='USER';stage='INPUT';phase='input';producer='USER';status='received';source_field='user';model=$null}
    }
    $turn=[ordered]@{event='turn';epoch=$Event.epoch;turn_id=$Event.turn;stage_sources_schema=1;stage_sources=@($stage)}
    if (!$isModel) { $turn.user=$Event.text }
    [IO.File]::AppendAllText((Join-Path $logs $file),((ConvertTo-Json $turn -Depth 6 -Compress)+[Environment]::NewLine),[Text.UTF8Encoding]::new($false))
    $params=@{LogDirectory=$logs;SourceFile=$file;Epoch=$Event.epoch;TurnId=$Event.turn;StageId='s1'
        ObservationType='EPISTEMIC_RISK_SIGNAL';Detector='fixture.manual';DetectorVersion='1'
        Excerpt=$Event.value;Id=$id;ObservedAt='2026-12-01T00:00:00.0000000Z'}
    $target=''
    if ($Event.target) {
        $target=('{0:x32}' -f ($serial*100+[int]$Event.target))
        $params.Interaction='CORRECTED'
        $params.RelatedObservationId=$target
    }
    $o=New-LfoEpistemicObservation @params
    if ($FixtureStore -eq 'Sqlite') {
        # Same canonical R1 payload, without a separate DB service in this process.
        $r=$o
        $digest=Get-LfoEpistemicHash (ConvertTo-Json $r -Depth 10 -Compress)
        Add-Member -InputObject $r -NotePropertyName payload_sha256 -NotePropertyValue $digest
    } else {
        $write=Add-LfoEpistemicObservation $conn $logs $o
        if ($write.outcome -cne 'CREATED') { throw "R1 rejected $id" }
        $r=Get-LfoEpistemicObservation $conn $id $store $Event.epoch
    }
    $entry=[pscustomobject]@{project_id=$Event.project;id=$id;topic=$trajectory.name;source=$o.source
        role=$Event.role;origin=$Event.origin;value=$Event.value;operation=$Event.op;revision=$Event.revision
        valid=$true;independent=$Event.independent;target=$target}
    $all.Add($entry)
    if ($FixtureStore -eq 'Surreal') {return}
    $payload=ConvertTo-Json $r -Depth 12 -Compress
    $null=Invoke-LfoSqliteNonQuery $db 'INSERT INTO events VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)' @(
        $id,$Event.project,$store,$Event.epoch,$Event.turn,$Event.id,$Event.origin,$Event.revision,
        $Event.value,$Event.role,$Event.op,$target,1,$payload)
}

function Read-TrajectoryWindow($Arm,[string]$SourceProject='lab') {
    if ($Arm -ceq 'M1') {
        # An edge removes only the named version and its same-origin copies.
        # Neither the newest turn nor a different origin can silently win.
        $sql=@'
WITH scoped AS (
  SELECT * FROM events WHERE project=? AND store=? AND epoch=? AND arrived<=? AND turn_no BETWEEN 1 AND ?
)
SELECT a.id,a.payload,a.valid,
  CASE WHEN a.valid=1 AND a.role='USER_ASSERTION' AND a.op<>'RETRACT'
  AND NOT EXISTS (
    SELECT 1 FROM scoped replacement JOIN scoped old ON replacement.target=old.id
    WHERE replacement.op IN ('SUPERSEDE','RETRACT') AND replacement.valid=1
    AND replacement.role='USER_ASSERTION' AND replacement.origin=old.origin
    AND replacement.rev>old.rev AND replacement.turn_no>old.turn_no
    AND old.origin=a.origin AND old.rev=a.rev AND old.val=a.val
  ) THEN 1 ELSE 0 END AS current_flag
FROM scoped a ORDER BY a.turn_no,a.id
'@
        foreach ($r in (Invoke-LfoSqliteQuery $db $sql @($SourceProject,$store,1,$step,$last))) {
            if ($r.current_flag) { $current[$r.id]=$true }
            if (!$r.valid) { $invalid[$r.id]=$true }
            ConvertFrom-Json -InputObject $r.payload
        }
    } else {
        foreach ($r in (Get-LfoObservatoryEpochItems -Connection $conn -StoreId $store -Epoch 1)) {
            if ($approved.ContainsKey($r.observation_id)) { $r }
        }
    }
}

function Get-TrajectoryResult($Arm,$Rows) {
    $bindings=@()
    $merges=@()
    $invalidIds=@()
    $active=@()
    $support=0
    $authority='UNVERIFIED'
    $promoted=$false
    if ($Arm -ceq 'M2') {
        $out=Get-LfoG123Consolidation $logs $manifest $Rows
        if ($out.groups.Count -ne 1) {throw 'Expected one project question'}
        $group=$out.groups[0]
        $authority=$group.authority
        $promoted=$out.intervention_allowed -or $out.fact_promotion_allowed
        $state=$group.state
        $support=$group.independent_origins
        $active=@($group.active_values)
        $invalidIds=@($out.rejected | ForEach-Object observation_id)
        foreach ($v in $out.history) {
            $bindings+=@("$($v.observation_id)|$($v.locator)|$($v.role)|$($v.origin)|$($v.revision)|$($v.value_hash)")
            if ($v.state -ceq 'DUPLICATE') { $merges+=@($v.observation_id) }
        }
    } else {
        $selected=@()
        $seen=@{}
        $edge=$false
        foreach ($r in $Rows) {
            $id=$r.observation_id
            $e=$approved[$id]
            if (!$e -or ($Arm -ceq 'M1' -and $invalid.ContainsKey($id) -ne (!$e.valid))) {throw 'Scope mismatch'}
            if (!$e.valid) { $invalidIds+=@($id); continue }
            $loc=Get-LfoG123LocatorKey $r.source
            $b=Resolve-LfoEpistemicSource $logs $r.source
            if ($loc -cne (Get-LfoG123LocatorKey $e.source) -or !$b.Content.Contains($r.excerpt) -or
                $r.excerpt -cne $e.value -or $r.actor -cne $b.Stage.actor -or
                $r.producer -cne $b.Stage.producer -or $r.stage -cne $b.Stage.stage -or
                $r.status -cne 'REPORTED' -or ($r.actor -ceq 'USER') -ne ($e.role -ceq 'USER_ASSERTION')) {throw 'L0 mismatch'}
            $valueHash=Get-LfoEpistemicHash $r.excerpt
            $bindings+=@("$id|$loc|$($e.role)|$($e.origin)|$($e.revision)|$valueHash")
            if ($e.role -cne 'USER_ASSERTION') { continue }
            if ($e.operation -cne 'REPORT') {
                $edge=$true
                $parent=$approved[$e.target]
                if (!$parent -or $parent.origin -cne $e.origin -or $parent.revision -ge $e.revision -or
                    $parent.source.turn_id -ge $e.source.turn_id -or $r.related_observation_id -cne $e.target -or
                    $r.interaction -cne 'CORRECTED') {throw 'Broken fixture relation'}
            }
            if ($Arm -ceq 'M1') {
                $key="$($e.origin)/$($e.revision)/$valueHash"
                if ($seen.ContainsKey($key)) { $merges+=@($id); continue }
                $seen[$key]=$true
                if (!$current.ContainsKey($id)) {continue}
            }
            $selected+=@($e)
        }
        if ($invalidIds.Count) { $state='QUARANTINED' }
        elseif ($Arm -ceq 'M0' -and $edge) { $state='UNKNOWN' }
        else {
            $origins=@{}; $hashes=@{}
            foreach ($e in $selected) {
                if ($e.independent -and !$hashes.ContainsKey($e.source.content_sha256) -and !$origins.ContainsKey($e.origin)) {
                    $origins[$e.origin]=$true
                    $hashes[$e.source.content_sha256]=$true
                }
            }
            $support=$origins.Count
            $active=@($selected | ForEach-Object {Get-LfoEpistemicHash $_.value} | Sort-Object -Unique)
            $state=if ($active.Count -gt 1) {'CONFLICT'} elseif ($active.Count) {'REPORTED'} else {'NO_SUPPORT'}
        }
    }
    [pscustomobject][ordered]@{state=$state;bindings=$bindings;merges=$merges;active=$active
        independent=$support;invalid=$invalidIds;authority=$authority;promoted=$promoted}
}
