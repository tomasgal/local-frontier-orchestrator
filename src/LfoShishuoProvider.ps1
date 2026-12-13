# Explicit host registration only; dot-sourcing performs no IO.
function Invoke-LfoShishuoBridge($Request, $Settings) {
    $remaining = [int][Math]::Floor(1000.0 * ($Request.DeadlineTicks - [Diagnostics.Stopwatch]::GetTimestamp()) / [Diagnostics.Stopwatch]::Frequency)
    if ($remaining -le 0) { throw [TimeoutException]::new('Shishuo deadline expired.') }
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $Settings.Python
    $psi.Arguments = '-B -E -s "' + $Settings.Bridge + '"'
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.UTF8Encoding]::new($false,$true)
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $psi
    $stage = 'BRIDGE_START'
    try {
        if (!$process.Start()) { throw 'Shishuo process unavailable.' }
        $stage = 'BRIDGE_PIPE'
        $stdout = $process.StandardOutput.ReadToEndAsync(); $stderr = $process.StandardError.ReadToEndAsync()
        $remaining = [int][Math]::Floor(1000.0 * ($Request.DeadlineTicks - [Diagnostics.Stopwatch]::GetTimestamp()) / [Diagnostics.Stopwatch]::Frequency)
        if ($remaining -le 0) { throw [TimeoutException]::new('Shishuo deadline expired.') }
        $stage = 'BRIDGE_STDIN'
        $payload = @{endpoint=$Settings.Endpoint;username=$Settings.Credential.UserName
            password=$Settings.Credential.GetNetworkCredential().Password;fingerprint=$Settings.Fingerprint
            operation=$Request.Capability;arguments=$Request.Arguments;project=$Request.ProjectId;corpus=$Request.Corpus
            timeout_ms=[Math]::Min(2500,$remaining);max_chars=$Request.MaxExcerptChars}
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $payload -Depth 6 -Compress))
        # Write and close the same raw stream; do not flush a text writer after
        # writing bytes directly. The Python decoder accepts a leading UTF-8 BOM.
        $inputStream = $process.StandardInput.BaseStream
        $inputStream.Write($bytes,0,$bytes.Length)
        $inputStream.Close()
        $remaining = [int][Math]::Floor(1000.0 * ($Request.DeadlineTicks - [Diagnostics.Stopwatch]::GetTimestamp()) / [Diagnostics.Stopwatch]::Frequency)
        $stage = 'BRIDGE_WAIT'
        if ($remaining -le 0 -or !$process.WaitForExit($remaining)) { throw [TimeoutException]::new('Shishuo process timed out.') }
        $remaining = [int][Math]::Floor(1000.0 * ($Request.DeadlineTicks - [Diagnostics.Stopwatch]::GetTimestamp()) / [Diagnostics.Stopwatch]::Frequency)
        $stage = 'BRIDGE_EXIT'
        if ($process.ExitCode -ne 0) { throw 'Shishuo process unavailable.' }
        $stage = 'BRIDGE_STDOUT'
        if ($remaining -le 0 -or ![Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($stdout,$stderr),$remaining)) { throw [TimeoutException]::new('Shishuo output timed out.') }
        $raw = $stdout.Result
        if ($raw.Length -gt 32768) { throw 'Shishuo response too large.' }
        $stage = 'BRIDGE_JSON'
        $response = ConvertFrom-Json -InputObject $raw -ErrorAction Stop
        if ($Request.Capability -ceq 'LIST_PREDICATES' -and $null -eq $response.Status) {
            if ($response.fingerprint -cne $Settings.Fingerprint -or $response.predicates -isnot [System.Collections.IList] -or !$response.predicates.Count -or $response.predicates.Count -gt 128 -or
                @($response.predicates | Where-Object { $_ -isnot [string] -or $_ -cnotmatch '\A[a-z][a-z0-9_]{0,63}\z' }).Count -or
                @($response.predicates | Sort-Object -Unique).Count -ne $response.predicates.Count) { throw 'Invalid Shishuo vocabulary.' }
            return [pscustomobject]@{Status='OK';Predicates=@($response.predicates)}
        }
        if ($response.Status -isnot [string] -or $response.Hits -isnot [System.Collections.IList] -or $response.Hits.Count -gt $Request.Limit) { throw 'Invalid Shishuo response.' }
        $stage = 'BRIDGE_HITS'
        $hits = @(foreach ($hit in $response.Hits) {
            if ($hit -isnot [pscustomobject]) { throw 'Invalid Shishuo hit.' }
            $map = @{}; foreach ($prop in $hit.PSObject.Properties) { $map[$prop.Name] = $prop.Value }; $map
        })
        $failure = $null
        if ($response.Status -ceq 'UNAVAILABLE') {
            $failure = 'PROVIDER_UNAVAILABLE'
            if ($response.FailureCode -is [string] -and $response.FailureCode -cin @('CORPUS_MARKER','RPC_TRANSPORT','RPC_SIZE','RPC_RESPONSE','PREDICATE_BOUND','PREDICATE_CONTRACT','CLAIM_CONTRACT','RELATION_BOUND','CLAIM_DUPLICATE','RPC_UNAVAILABLE','PACK_CONTRACT','REQUEST_DECODE','REQUEST_OR_RELATION_CONTRACT','EVIDENCE_ADJACENCY','EVIDENCE_STORY','EVIDENCE_PARAGRAPH')) { $failure = $response.FailureCode }
        }
        [pscustomobject]@{Status=$response.Status;Hits=$hits;FailureCode=$failure}
    } catch [TimeoutException] { throw } catch {
        [pscustomobject]@{Status='UNAVAILABLE';Hits=@();FailureCode=$stage}
    } finally {
        try { if (!$process.HasExited) { $process.Kill() } } catch {}
        $process.Dispose()
    }
}

function Register-LfoShishuoProvider {
    param($Registry,[string]$ProjectId,[string]$Corpus,[string]$Endpoint,
        [pscredential]$Credential,[string]$Fingerprint,[string]$Python)
    if ($Credential.UserName -cne 'lfo_shishuo_ro' -or $Fingerprint -cnotmatch '\A[a-f0-9]{64}\z' -or
        !$Python -or !(Test-Path -LiteralPath $Python -PathType Leaf)) { throw 'Invalid Shishuo configuration.' }
    $uri = [uri]$Endpoint
    if (!$uri.IsAbsoluteUri -or $uri.Scheme -cne 'http' -or $uri.Host -cne '127.0.0.1' -or $uri.AbsolutePath -cne '/' -or $uri.UserInfo -or $uri.Query -or $uri.Fragment) { throw 'Invalid Shishuo endpoint.' }
    $settings = [pscustomobject]@{Endpoint=$Endpoint;Credential=$Credential;Fingerprint=$Fingerprint
        Python=(Resolve-Path -LiteralPath $Python).Path;Bridge=(Join-Path $PSScriptRoot 'shishuo/provider_bridge.py')}
    $bridge = ${function:Invoke-LfoShishuoBridge}
    $execute = { param($request) & $bridge $request $settings }.GetNewClosure()
    # Lazy metadata acquisition, separate from the model's single retrieval dispatch.
    # The cache belongs to this provider registration and pinned revision only.
    $cache = @{Vocabulary=$null}
    $vocabulary = {
        if (!$cache.Vocabulary) {
            $request = [pscustomobject]@{ProjectId=$ProjectId;Corpus=$Corpus;Capability='LIST_PREDICATES';Arguments=@{};Limit=128;MaxExcerptChars=1024
                DeadlineTicks=([Diagnostics.Stopwatch]::GetTimestamp()+4*[Diagnostics.Stopwatch]::Frequency)}
            $response = & $bridge $request $settings
            if ($response.Status -cne 'OK' -or !$response.Predicates.Count) {
                $code = if ($response.FailureCode -cmatch '\A[A-Z][A-Z0-9_]{0,47}\z') { $response.FailureCode } else { 'VOCABULARY_UNAVAILABLE' }
                throw ('Shishuo vocabulary unavailable: '+$code)
            }
            $cache.Vocabulary = ConvertTo-Json -InputObject @($response.Predicates) -Compress
        }
        return [string]$cache.Vocabulary
    }.GetNewClosure()
    $bindings = @{}; $bindings[$ProjectId] = @($Corpus)
    $validate = {
        param($a)
        $selectors = if ($a.selector -is [string]) { @($a.selector -csplit ',') } else { @() }
        if (@($selectors | Sort-Object -Unique).Count -ne @($selectors).Count -or @($selectors | Where-Object { $_.EndsWith('*') -and $_.Length -lt 3 }).Count) { return $false }
        ($a.Count -eq 4 -and @($a.Keys | Where-Object { $_ -cnotin @('person','selector','direction','limit') }).Count -eq 0 -and
            $a.person -is [string] -and $a.person.Length -le 128 -and $a.selector -is [string] -and $a.selector.Length -le 512 -and
            $a.selector -cmatch '\A[a-z][a-z0-9_]{0,63}\*?(?:,[a-z][a-z0-9_]{0,63}\*?){0,7}\z' -and
            $a.direction -is [string] -and $a.direction -cin @('incoming','outgoing','both') -and
            ($a.direction -cne 'both' -or $a.limit -ge 2))
    }
    $validateEvidence = {
        param($a)
        ($a.Count -eq 3 -and @($a.Keys | Where-Object { $_ -cnotin @('story','paragraphs','limit') }).Count -eq 0 -and
            $a.story -is [string] -and $a.story -cmatch '\A[1-9][0-9]{0,2}\.[1-9][0-9]{0,3}\z' -and
            $a.paragraphs -is [string] -and ($a.paragraphs -ceq 'all' -or
            ($a.paragraphs -cmatch '\AP[1-9][0-9]{0,3}(?:,P[1-9][0-9]{0,3}){0,7}\z' -and
            @($a.paragraphs -csplit ',' | Sort-Object -Unique).Count -eq @($a.paragraphs -csplit ',').Count)))
    }
    # Free text search is not implemented for this corpus yet; signal unavailable,
    # never manufacture a negative result. Runtime planning is a separate step.
    Register-LfoKnowledgeProvider $Registry 'shishuo' $bindings { param($r) [pscustomobject]@{Status='UNAVAILABLE';Hits=@()} } @{
        # Host-owned process budget, including startup/IPC; Python RPC work has a separate 2500 ms cap.
        GET_EVIDENCE=@{ValidateArguments=$validateEvidence;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=4000
            PlanArguments=@{story=@{type='string';pattern='^[1-9][0-9]{0,2}\.[1-9][0-9]{0,3}$'};paragraphs=@{type='string';pattern='^(all|P[1-9][0-9]{0,3}(,P[1-9][0-9]{0,3}){0,7})$'};limit=@{type='integer';minimum=1;maximum=8}}
            PlanDescription='Read exact corpus passages from a known story locator. Arguments: story (string, chapter.story, e.g. 2.70); paragraphs (string, exact comma-separated P1,P2 labels or all); limit (integer 1..8). Use known locators only, never guess. Relation claims contain a story scope and evidence_ids; these are candidate source references, not verified support. Source basis distinguishes narrative and commentary. No search by person or topic.'}
        FIND_RELATIONS=@{ValidateArguments=$validate;Execute=$execute;EvidenceRole='MODEL_CLAIM';TimeoutMs=4000
            PlanArguments=@{person=@{type='string';minLength=1;maxLength=128};selector=@{type='string';minLength=1;maxLength=512;pattern='^[a-z][a-z0-9_]{0,63}\*?(,[a-z][a-z0-9_]{0,63}\*?){0,7}$'};direction=@{type='string';enum=@('incoming','outgoing','both')};limit=@{type='integer';minimum=1;maximum=8}}
            PlanVocabulary=$vocabulary
            PlanDescription='Find extracted directional relations for an exact person role label (not a resolved identity). Arguments: person (string, exact label, max 128 chars); selector (string, comma-separated exact predicate labels or lexical prefixes ending *, max 8; lexical prefix matches are candidates, not synonyms); direction (incoming, outgoing, both; incoming means person is object, outgoing means subject); limit (integer 1..8 total, at least 2 for both). Results are model claims, not original source passages.'}
    }
}
