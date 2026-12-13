# G11 M02.3a. Deterministic host-registered operation acceptance; no DB or model.
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'src/LfoKnowledgeProvider.ps1')
$script:checks = 0
$script:dispatches = 0
function Check([bool]$Condition, [string]$Label) {
    if (!$Condition) { throw $Label }
    $script:checks++
}
$registry = New-LfoKnowledgeRegistry
$search = { param($request) [pscustomobject]@{Status='OK';Hits=@()} }
$validate = {
    param($a)
    ($a.Count -eq 3 -and @($a.Keys | Where-Object { $_ -cnotin @('person','direction','limit') }).Count -eq 0 -and
        $a.person -is [string] -and $a.person.Length -le 128 -and $a.direction -is [string] -and
        $a.direction -cin @('incoming','outgoing','both'))
}
$execute = {
    param($request)
    $script:dispatches++
    if ($request.Capability -cne 'FIND_VISITS' -or $request.ProjectId -cne 'alpha' -or $request.Corpus -cne 'fixture' -or
        $request.Arguments.person -cne 'Synthetic Person' -or $request.Arguments.direction -cne 'both' -or
        $request.Limit -ne 2 -or $request.TimeoutMs -ne 1500 -or $request.MaxExcerptChars -ne 1024 -or
        $request.DeadlineTicks -le [Diagnostics.Stopwatch]::GetTimestamp()) { throw 'Wrong request contract.' }
    $hit = @{project_id='alpha';corpus='fixture';text='Synthetic source paragraph.';attribution='fixture';source_id='story-1';
        locator='1.1:p1';revision='v1';scope='story-1';polarity='UNSPECIFIED';modality='REPORTED'}
    [pscustomobject]@{Status='OK';Hits=@($hit)}
}
$badRegistration = $false
try { Register-LfoKnowledgeProvider $registry 'invalid' @{alpha=@('fixture')} $search @{SEARCH_TEXT=@{ValidateArguments=$validate;Execute=$execute}} }
catch { $badRegistration = $true }
Check ($badRegistration -and !$registry.ContainsKey('invalid')) 'reserved operation registration accepted'
Register-LfoKnowledgeProvider $registry 'test' @{alpha=@('fixture')} $search @{
    FIND_VISITS=@{ValidateArguments=$validate;Execute=$execute}
    BAD_VALIDATOR=@{ValidateArguments={ 'true' };Execute=$execute}
    THROW_VALIDATOR=@{ValidateArguments={ throw 'fixture' };Execute=$execute}
}
Check ($registry.test.Capabilities -ccontains 'SEARCH_TEXT' -and $registry.test.Capabilities -ccontains 'FIND_VISITS') 'operation allowlist missing'
$turn = New-LfoKnowledgeTurn $registry 'alpha' 'test' 'fixture'
$plan = @{provider='test';corpus='fixture';capability='FIND_VISITS';arguments=@{person='Synthetic Person';direction='both';limit=2}}
foreach ($bad in @(
    @{person='Synthetic Person';direction='both';limit='2'},
    @{person='Synthetic Person';direction='both';limit=9},
    @{person='Synthetic Person';direction='both';limit=$true},
    @{person='Synthetic Person';direction='any';limit=2},
    @{person='Synthetic Person';direction='BOTH';limit=2},
    @{person='Synthetic Person';direction='both';limit=2;sql='SELECT'},
    @{person='Synthetic Person';limit=2},
    @{person=@('Synthetic Person');direction='both';limit=2},
    @{person={throw 'must not run'};direction='both';limit=2},
    @{person=('x'*1025);direction='both';limit=2},
    @{Person='Synthetic Person';direction='both';limit=2}
)) {
    $plan.arguments = $bad
    Check ((Invoke-LfoKnowledgeRetrieval $turn $plan).Status -ceq 'INVALID_PLAN' -and !$turn.Dispatched) 'invalid arguments accepted'
}
$plan.arguments = @{person='Synthetic Person';direction='both';limit=2}
foreach ($bad in @('EXECUTE','find_visits','BAD_VALIDATOR','THROW_VALIDATOR')) {
    $plan.capability = $bad
    Check ((Invoke-LfoKnowledgeRetrieval $turn $plan).Status -ceq 'INVALID_PLAN' -and !$turn.Dispatched) 'invalid operation or validator accepted'
}
Check ($script:dispatches -eq 0) 'invalid operation dispatched'
$plan.capability = 'FIND_VISITS'
$plan.corpus = 'foreign'
Check ((Invoke-LfoKnowledgeRetrieval $turn $plan).Status -ceq 'INVALID_PLAN') 'foreign corpus accepted'
$plan.corpus = 'fixture'
$r = Invoke-LfoKnowledgeRetrieval $turn $plan
Check ($r.Status -ceq 'OK' -and $r.Items.Count -eq 1 -and $r.Items[0].role -ceq 'SOURCE_EVIDENCE' -and
    $r.Items[0].provenance.locator -ceq '1.1:p1' -and $script:dispatches -eq 1) 'valid typed operation failed'
Check ((Invoke-LfoKnowledgeRetrieval $turn $plan).Status -ceq 'TURN_LIMIT' -and $script:dispatches -eq 1) 'second operation dispatched'
$plan.capability='SEARCH_TEXT'; $plan.arguments=@{query='fixture';limit=1}
Check ((Invoke-LfoKnowledgeRetrieval $turn $plan).Status -ceq 'TURN_LIMIT') 'mixed operation bypassed shared turn limit'
Check ((Invoke-LfoKnowledgeRetrieval (New-LfoKnowledgeTurn $registry 'alpha' 'test' 'fixture') $plan).Status -ceq 'NO_MATCHES') 'legacy SEARCH_TEXT regression'
Write-Host "G11 M02.3a PASS ($script:checks checks)"
