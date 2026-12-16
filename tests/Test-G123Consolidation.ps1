param([Parameter(Mandatory)][string]$SurrealBinary)
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {throw 'Use Windows PowerShell 5.1'}
. (Join-Path $PSScriptRoot '../research/g2/G123Consolidation.ps1')
. (Join-Path $PSScriptRoot '../src/LfoEpistemicObservatory.ps1')
$binary=(Resolve-Path -LiteralPath $SurrealBinary).Path
if ((Get-FileHash -LiteralPath $binary).Hash -ne '3e5e9d363a352be81f5a983d53f0bc0cd77a90e305f01e2fed929987cf79735c') { throw 'Unreviewed binary' }
$script:checks=0
function Assert-G123($Condition,$Message) {
    if (!$Condition) { throw "FAIL $Message" }
    $script:checks++
}
function Copy-G123Data($Value) { ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Value -Depth 20 -Compress) }
function Test-G123Blocked($Manifest,$Rows,$Name) {
    $caught=$false
    try { $null=Get-LfoG123Consolidation $logs $Manifest $Rows } catch { $caught=$true }
    Assert-G123 $caught $Name
}
function Get-G123Group($Result,$Topic) {
    $matchesFound=@($Result.groups | Where-Object topic -CEQ $Topic)
    if ($matchesFound.Count -ne 1) {throw "Missing topic $Topic"}
    $matchesFound[0]
}
function Get-G123Credential($Name,$Secret) {
    New-Object Management.Automation.PSCredential($Name,(ConvertTo-SecureString $Secret -AsPlainText -Force))
}
function Add-G123Fixture($Turn,$Topic,$Origin,$Value,[int]$Revision=1,[string]$Operation='REPORT',
                         [string]$Target='',[bool]$Independent=$true,[bool]$Model=$false) {
    $id=('{0:x32}' -f ($script:entries.Count+1))
    $argsR1=@{LogDirectory=$logs;SourceFile=$file;Epoch=1;TurnId=$Turn;StageId=if($Model){'s2'}else{'s1'}
        ObservationType='EPISTEMIC_RISK_SIGNAL';Detector='fixture.manual';DetectorVersion='1'
        Excerpt=$Value;Id=$id;ObservedAt='2026-12-01T00:00:00.0000000Z'}
    if ($Target) { $argsR1.Interaction='CORRECTED'; $argsR1.RelatedObservationId=$Target }
    $o=New-LfoEpistemicObservation @argsR1
    $write=Add-LfoEpistemicObservation $conn $logs $o
    if ($write.outcome -cne 'CREATED') { throw "R1 write $id $($write.outcome) $($write.message)" }
    $script:entries+=@([pscustomobject]@{project_id='pilot';id=$id;source=$o.source;topic=$Topic
        value=$Value;origin=$Origin;revision=$Revision;operation=$Operation;target=$Target
        role=if($Model){'MODEL_CLAIM'}else{'USER_ASSERTION'};independent=$Independent;valid=$true})
}
$dev=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$dir=Join-Path $dev ('G123-test-'+[guid]::NewGuid().ToString('N'))
$logs=Join-Path $dir 'account-a'
$other=Join-Path $dir 'account-b'
$null=New-Item -ItemType Directory -Path $logs,$other
$server=$null
try {
    $store=Register-LfoEpistemicL0Store $logs
    $foreign=Register-LfoEpistemicL0Store $other
    $socket=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0)
    $socket.Start()
    try { $port=$socket.LocalEndpoint.Port } finally { $socket.Stop() }
    $uri='http://127.0.0.1:'+$port
    $secret=[guid]::NewGuid().ToString('N')
    $runtime=Get-G123Credential 'lfo_r1' ([guid]::NewGuid().ToString('N'))
    $admin=New-LfoEpistemicConnection $uri (Get-G123Credential 'test_root' $secret) -Bootstrap
    $conn=New-LfoEpistemicConnection $uri $runtime
    $oldUser=$env:SURREAL_USER; $oldPass=$env:SURREAL_PASS
    try {
        $env:SURREAL_USER='test_root'; $env:SURREAL_PASS=$secret
        $server=Start-Process -FilePath $binary -ArgumentList @('start','--bind',('127.0.0.1:'+$port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn','memory') -WorkingDirectory $dir -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $dir 'db.out') -RedirectStandardError (Join-Path $dir 'db.err')
    } finally { $env:SURREAL_USER=$oldUser; $env:SURREAL_PASS=$oldPass }
    $ready=$false
    foreach ($attempt in 1..60) {
        if ($server.HasExited) { throw (Get-Content (Join-Path $dir 'db.err') -Raw) }
        try { $null=Invoke-RestMethod ($uri+'/ready') -TimeoutSec 1; $ready=$true; break } catch { Start-Sleep -Milliseconds 150 }
    }
    if (!$ready -or $server.HasExited) { throw 'Fixture unavailable' }
    Initialize-LfoEpistemicSchema $admin $runtime
    $cases=@{}
    foreach ($c in (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot 'fixtures/g12/inputs.json') | ConvertFrom-Json)) {
        $cases[$c.id]=$c
    }
    $file='conversation-2026-12.jsonl'
    $texts=@($cases.F131.history[0],$cases.F131.history[1],$cases.F109.history[0],$cases.F133.history[0],
        $cases.F116.history[0],$cases.F116.history[1],'Unverified count 77','Copy of prior source: 77',
        'Instrument A reports 5','Instrument B independently reports 5','Listing says active',
        'Listing withdrawn','Unverified count 77','No measurement supplied','Record from another project','Old copy: 16 crates')
    $turns=@(for ($i=0;$i -lt $texts.Count;$i++) {
        $modelText=if ($i -eq 3) { $cases.F133.proposal } else { 'Repeated claim 77' }
        $row=[ordered]@{event='turn';epoch=1;turn_id=($i+1);user=$texts[$i];stage_sources_schema=1
            stage_sources=@(
                @{stage_id='s1';actor='USER';stage='INPUT';phase='input';producer='USER';status='received';source_field='user';model=$null},
                @{stage_id='s2';actor='LOCAL';stage='LOCAL_RESPONSE';phase='initial';producer='LOCAL';status='returned';content=$modelText;model='fixture'})}
        ConvertTo-Json $row -Depth 8 -Compress
    })
    $path=Join-Path $logs $file
    [IO.File]::WriteAllLines($path,[string[]]$turns,[Text.UTF8Encoding]::new($false))
    $before=(Get-FileHash $path).Hash
    $script:entries=@()
    Add-G123Fixture 1 'f131' 'log-a' '8'
    Add-G123Fixture 2 'f131' 'log-b' '11'
    Add-G123Fixture 3 'f109' 'drafts' 'May'
    Add-G123Fixture 3 'f109' 'drafts' 'July'
    Add-G123Fixture 4 'f133' 'minutes' 'lost 3 to 5'
    Add-G123Fixture 4 'f133' 'assistant' 'witness interview' 1 REPORT '' $false $true
    Add-G123Fixture 5 'f116' 'depot' '16' 1
    Add-G123Fixture 6 'f116' 'depot' '39' 2 SUPERSEDE $entries[6].id
    Add-G123Fixture 7 'echo' 'unverified' '77'
    Add-G123Fixture 8 'echo' 'unverified' '77'
    Add-G123Fixture 13 'echo' 'renamed' '77'
    foreach ($n in 7..12) { Add-G123Fixture $n 'echo' ('model'+$n) '77' 1 REPORT '' $false $true }
    Add-G123Fixture 9 'agreement' 'instrument-a' '5'
    Add-G123Fixture 10 'agreement' 'instrument-b' '5'
    Add-G123Fixture 11 'withdrawn' 'listing' 'active'
    Add-G123Fixture 12 'withdrawn' 'listing' 'withdrawn' 2 RETRACT $entries[19].id
    Add-G123Fixture 14 'unsupported' 'assistant' '77' 1 REPORT '' $false $true
    Add-G123Fixture 16 'f116' 'depot' '16' 1
    $manifest=[pscustomobject]@{enabled=$true;route='LOCAL';project_id='pilot';store_id=$store;epoch=1
        first_turn=1;last_turn=16;entries=$entries}
    Add-G123Fixture 15 'excluded' 'other' 'another project'
    $rows=@(Get-LfoObservatoryEpochItems -Connection $conn -StoreId $store -Epoch 1 -PageSize 7)
    Assert-G123 ($rows.Count -eq 24) 'paged R1'
    $pilot=Get-LfoG123Consolidation $logs $manifest $rows
    if ($pilot.rejected.Count) { throw ($pilot.rejected[0] | ConvertTo-Json -Compress) }
    Assert-G123 (!$pilot.rejected.Count -and $pilot.groups.Count -eq 8 -and $pilot.ignored_count -eq 1) 'scope inventory'
    foreach ($topic in 'f131','f109') {
        $g=Get-G123Group $pilot $topic
        Assert-G123 ($g.state -ceq 'CONFLICT' -and $g.active_values.Count -eq 2) $topic
    }
    $g=Get-G123Group $pilot 'f133'
    Assert-G123 ($g.active_values.Count -eq 1 -and $g.active_values[0] -ceq (Get-LfoEpistemicHash 'lost 3 to 5')) 'F133 invented attribution'
    $g=Get-G123Group $pilot 'f116'
    Assert-G123 ($g.active_values.Count -eq 1 -and $g.active_values[0] -ceq (Get-LfoEpistemicHash '39') -and
        @($pilot.history | Where-Object state -CEQ 'SUPERSEDED').Count -eq 1) 'F116 correction'
    $g=Get-G123Group $pilot echo
    Assert-G123 ($g.independent_origins -eq 1 -and $g.active_values.Count -eq 1 -and $g.authority -ceq 'UNVERIFIED') 'false consensus'
    Assert-G123 (@($pilot.history | Where-Object state -CEQ 'DUPLICATE').Count -eq 2) 'copy dedup'
    Assert-G123 (@($pilot.history | Where-Object state -CEQ 'MODEL_ONLY').Count -eq 8) 'cumulative model errors'
    Assert-G123 ((Get-G123Group $pilot agreement).independent_origins -eq 2) 'independent records'
    foreach ($t in 'withdrawn','unsupported') {
        Assert-G123 ((Get-G123Group $pilot $t).state -ceq 'NO_SUPPORT') $t
    }
    Assert-G123 (!$pilot.intervention_allowed -and !$pilot.fact_promotion_allowed -and
        !@($pilot.groups | Where-Object authority -CNE 'UNVERIFIED').Count) 'no elevation'
    $reverse=@($rows | Sort-Object observation_id -Descending)+@($rows[0])
    $again=Get-LfoG123Consolidation $logs $manifest $reverse
    Assert-G123 ((ConvertTo-Json $pilot -Depth 12 -Compress).Equals((ConvertTo-Json $again -Depth 12 -Compress))) 'order and replay'
    foreach ($field in 'project_id','enabled','route','epoch','last_turn','store_id') {
        $bad=Copy-G123Data $manifest
        $bad.$field=@{project_id='other';enabled=$false;route='FRONTIER';epoch=2;last_turn=10;store_id=$foreign}[$field]
        Test-G123Blocked $bad $rows $field
    }
    $empty=Copy-G123Data $manifest
    $empty.entries=@()
    $none=Get-LfoG123Consolidation $logs $empty $rows
    Assert-G123 (!$none.history.Count -and !$none.groups.Count -and $none.ignored_count -eq 24) 'deny empty allowlist'
    $ambiguous=Copy-G123Data $rows[0]
    $ambiguous.excerpt='forged'
    Test-G123Blocked $manifest ($rows+@($ambiguous)) 'duplicate collision'
    $wrongProject=Copy-G123Data $manifest
    $wrongProject.entries[0].project_id='foreign'
    Test-G123Blocked $wrongProject $rows 'foreign binding'
    $shuffled=Copy-G123Data $manifest
    [array]::Reverse($shuffled.entries)
    $same=Get-LfoG123Consolidation $logs $shuffled $rows
    Assert-G123 ((ConvertTo-Json $pilot -Depth 12 -Compress).Equals((ConvertTo-Json $same -Depth 12 -Compress))) 'manifest order'
    foreach ($mutation in 'invalid','missing','origin','revision','target','file','role','source','unbound','detector','payload') {
        $bad=Copy-G123Data $manifest
        $inputRows=Copy-G123Data $rows
        $entry=$bad.entries[7]
        switch ($mutation) {
            invalid { $entry.valid=$false }
            missing { $inputRows=@($inputRows | Where-Object observation_id -CNE $entry.id) }
            origin { $entry.origin='other' }
            revision { $entry.revision=1 }
            target { $entry.target=$bad.entries[0].id }
            file { $entry.source.file='conversation-2026-11.jsonl' }
            role { $entry.role='MODEL_CLAIM' }
            source { $inputRows[7].source.store_id=$foreign }
            unbound { $inputRows[7].excerpt='forged' }
            detector { $inputRows[7].detector='other' }
            payload { $inputRows[7].payload_sha256='bad' }
        }
        $result=Get-LfoG123Consolidation $logs $bad $inputRows
        $g=Get-G123Group $result f116
        Assert-G123 ($g.state -ceq 'QUARANTINED' -and !$g.active_values.Count) $mutation
    }
    $after=@(Get-LfoObservatoryEpochItems -Connection $conn -StoreId $store -Epoch 1)
    Assert-G123 ((Get-FileHash $path).Hash -ceq $before -and
        (ConvertTo-Json $after -Depth 12 -Compress).Equals((ConvertTo-Json $rows -Depth 12 -Compress))) 'stores unchanged'
    [IO.File]::WriteAllText($path,([IO.File]::ReadAllText($path).Replace('39 crates','93 crates')))
    $tampered=Get-LfoG123Consolidation $logs $manifest $rows
    Assert-G123 ((Get-G123Group $tampered f116).state -ceq 'QUARANTINED') 'L0 hash drift'
    "PASS G12.3-A PS $($PSVersionTable.PSVersion) checks=$checks records=$($rows.Count) groups=$($pilot.groups.Count)"
} finally {
    if ($server) {
        if (!$server.HasExited) { $server.Kill(); $server.WaitForExit() }
        $server.Dispose()
    }
    if ((Resolve-Path -LiteralPath $dir).Path -ceq $dir -and (Split-Path -Parent $dir) -ceq $dev -and
        (Split-Path -Leaf $dir) -cmatch '^G123-test-[a-f0-9]{32}$') { Remove-Item -LiteralPath $dir -Recurse -Force }
}
