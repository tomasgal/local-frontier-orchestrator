# Explicit host registration only; dot-sourcing performs no IO.
function Invoke-LfoIkhwanBridge($Request, $Settings) {
    $remaining = [int][Math]::Floor(1000.0 * ($Request.DeadlineTicks - [Diagnostics.Stopwatch]::GetTimestamp()) / [Diagnostics.Stopwatch]::Frequency)
    if ($remaining -le 0) { throw [TimeoutException]::new('Ikhwan deadline expired.') }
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
        if (!$process.Start()) { throw 'Ikhwan process unavailable.' }
        $stage = 'BRIDGE_PIPE'
        $stdout = $process.StandardOutput.ReadToEndAsync(); $stderr = $process.StandardError.ReadToEndAsync()
        $remaining = [int][Math]::Floor(1000.0 * ($Request.DeadlineTicks - [Diagnostics.Stopwatch]::GetTimestamp()) / [Diagnostics.Stopwatch]::Frequency)
        if ($remaining -le 0) { throw [TimeoutException]::new('Ikhwan deadline expired.') }
        $stage = 'BRIDGE_STDIN'
        $payload = @{endpoint=$Settings.Endpoint;username=$Settings.Credential.UserName
            password=$Settings.Credential.GetNetworkCredential().Password;fingerprint=$Settings.Fingerprint
            operation=$Request.Capability;arguments=$Request.Arguments;project=$Request.ProjectId;corpus=$Request.Corpus
            timeout_ms=[Math]::Min($(if ($Request.Capability -cin @('READ_COMPARISON','READ_GRAPH','READ_GRAPH_NODE','READ_GRAPH_RELATIONS','READ_GRAPH_SOURCES','SEARCH_SOURCES','SEARCH_GRAPH')) {4500} else {2500}),$remaining);max_chars=$Request.MaxExcerptChars}
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $payload -Depth 6 -Compress))
        $process.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)
        $process.StandardInput.Close()
        $remaining = [int][Math]::Floor(1000.0 * ($Request.DeadlineTicks - [Diagnostics.Stopwatch]::GetTimestamp()) / [Diagnostics.Stopwatch]::Frequency)
        $stage = 'BRIDGE_WAIT'
        if ($remaining -le 0 -or !$process.WaitForExit($remaining)) { throw [TimeoutException]::new('Ikhwan process timed out.') }
        $remaining = [int][Math]::Floor(1000.0 * ($Request.DeadlineTicks - [Diagnostics.Stopwatch]::GetTimestamp()) / [Diagnostics.Stopwatch]::Frequency)
        $stage = 'BRIDGE_EXIT'
        if ($process.ExitCode -ne 0) { throw 'Ikhwan process unavailable.' }
        $stage = 'BRIDGE_STDOUT'
        if ($remaining -le 0 -or ![Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($stdout,$stderr),$remaining)) { throw [TimeoutException]::new('Ikhwan output timed out.') }
        $raw = $stdout.Result
        if ($raw.Length -gt 32768) { throw 'Ikhwan response too large.' }
        $stage = 'BRIDGE_JSON'
        $response = ConvertFrom-Json -InputObject $raw -ErrorAction Stop
        if ($response.Status -isnot [string] -or $response.Hits -isnot [System.Collections.IList] -or $response.Hits.Count -gt $Request.Limit) { throw 'Invalid Ikhwan response.' }
        $stage = 'BRIDGE_HITS'
        $hits = @(foreach ($hit in $response.Hits) {
            if ($hit -isnot [pscustomobject]) { throw 'Invalid Ikhwan hit.' }
            $map = @{}; foreach ($prop in $hit.PSObject.Properties) { $map[$prop.Name] = $prop.Value }; $map
        })
        $failure = $null
        if ($response.Status -ceq 'UNAVAILABLE') {
            $failure = 'PROVIDER_UNAVAILABLE'
            if ($response.FailureCode -is [string] -and $response.FailureCode -cin @('IKHWAN_READ_OR_CONTRACT')) { $failure = $response.FailureCode }
        }
        [pscustomobject]@{Status=$response.Status;Hits=$hits;FailureCode=$failure}
    } catch [TimeoutException] { throw } catch {
        [pscustomobject]@{Status='UNAVAILABLE';Hits=@();FailureCode=$stage}
    } finally {
        try { if (!$process.HasExited) { $process.Kill() } } catch {}
        $process.Dispose()
    }
}

function Register-LfoIkhwanProvider {
    param($Registry,[string]$Endpoint,[pscredential]$Credential,[string]$Python,
        [string]$ProjectId='ikhwan',[string]$Corpus='ikhwan',
        [string]$Fingerprint='8097de7f84e77914e1b01d568f4ae0b917691674274b99c994f26f86ea2c49fc')
    if (!(Test-LfoKnowledgeId $ProjectId) -or $Corpus -cne 'ikhwan' -or $Fingerprint -cne '8097de7f84e77914e1b01d568f4ae0b917691674274b99c994f26f86ea2c49fc') { throw 'Invalid Ikhwan corpus binding.' }
    if ($Credential.UserName -cne 'lfo_ikhwan_ro' -or !$Python -or !(Test-Path -LiteralPath $Python -PathType Leaf)) { throw 'Invalid Ikhwan configuration.' }
    $uri=[uri]$Endpoint
    if (!$uri.IsAbsoluteUri -or $uri.Scheme -cne 'http' -or $uri.Host -cne '127.0.0.1' -or $uri.AbsolutePath -cne '/' -or $uri.UserInfo -or $uri.Query -or $uri.Fragment) { throw 'Invalid Ikhwan endpoint.' }
    $settings=[pscustomobject]@{Endpoint=$Endpoint;Credential=$Credential;Fingerprint=$Fingerprint;Python=(Resolve-Path -LiteralPath $Python).Path;Bridge=(Join-Path $PSScriptRoot 'ikhwan/provider_bridge.py')}
    $bridge=${function:Invoke-LfoIkhwanBridge}
    $execute={param($request) & $bridge $request $settings}.GetNewClosure()
    $passage={param($a) ($a.Count -eq 6 -and @($a.Keys|Where-Object {$_ -cnotin @('segment','language','before','after','offset','limit')}).Count -eq 0 -and $a.segment -is [string] -and $a.segment -cmatch '\AR22-[0-9]{3}-[0-9]{2,3}\z' -and $a.language -cin @('ar','sk','both') -and $a.before -is [int] -and $a.before -ge 0 -and $a.before -le 4 -and $a.after -is [int] -and $a.after -ge 0 -and $a.after -le 4 -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $search={param($a) ($a.Count -eq 4 -and @($a.Keys|Where-Object {$_ -cnotin @('query','language','offset','limit')}).Count -eq 0 -and $a.query -is [string] -and $a.query.Trim().Length -ge 1 -and $a.query.Length -le 128 -and $a.language -cin @('ar','sk','both') -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $editorial={param($a) ($a.Count -eq 4 -and @($a.Keys|Where-Object {$_ -cnotin @('segment','layer','offset','limit')}).Count -eq 0 -and $a.segment -is [string] -and $a.segment -cmatch '\AR22-[0-9]{3}-[0-9]{2,3}\z' -and $a.layer -cin @('commentary','term','variant','audit') -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $scholarFind={param($a) ($a.Count -eq 4 -and @($a.Keys|Where-Object {$_ -cnotin @('query','source','offset','limit')}).Count -eq 0 -and $a.query -is [string] -and $a.query.Trim().Length -ge 1 -and $a.query.Length -le 128 -and $a.source -cin @('all','callatay2022','mattila2025','gm2009','griffel2025','adamsonsomma2024') -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $scholarRead={param($a) ($a.Count -eq 4 -and @($a.Keys|Where-Object {$_ -cnotin @('source','page','offset','limit')}).Count -eq 0 -and $a.source -cin @('callatay2022','mattila2025','gm2009','griffel2025','adamsonsomma2024') -and $a.page -is [int] -and $a.page -ge 1 -and $a.page -le 10000 -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $rasailFind={param($a) ($a.Count -eq 4 -and @($a.Keys|Where-Object {$_ -cnotin @('query','epistle','offset','limit')}).Count -eq 0 -and $a.query -is [string] -and $a.query.Trim().Length -ge 1 -and $a.query.Length -le 128 -and $a.epistle -is [int] -and $a.epistle -ge 0 -and $a.epistle -le 52 -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $rasailRead={param($a) ($a.Count -eq 4 -and @($a.Keys|Where-Object {$_ -cnotin @('epistle','block','offset','limit')}).Count -eq 0 -and $a.epistle -is [int] -and $a.epistle -ge 1 -and $a.epistle -le 52 -and $a.block -is [int] -and $a.block -ge 1 -and $a.block -le 10000 -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $scholarPrinted={param($a) ($a.Count -eq 4 -and @($a.Keys|Where-Object {$_ -cnotin @('source','printed_page','offset','limit')}).Count -eq 0 -and $a.source -cin @('callatay2022','mattila2025','gm2009','griffel2025','adamsonsomma2024') -and $a.printed_page -is [int] -and $a.printed_page -ge 1 -and $a.printed_page -le 10000 -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $comparison={param($a)
        if ($a.Count -ne 5 -or @($a.Keys|Where-Object {$_ -cnotin @('first','second','third','fourth','limit')}).Count) {return $false}
        $seen=@{}; $n=0
        foreach ($k in @('first','second','third','fourth')) {
            $v=$a[$k]; if ($v -isnot [string] -or $v.Length -gt 100) {return $false}; if ($v -ceq 'none') {continue}
            if ($v -cnotmatch '\A(?:segment:R22-[0-9]{3}-[0-9]{2,3}:(?:ar|sk|both)|rasail:(?:[1-9]|[1-4][0-9]|5[0-2]):(?:[1-9][0-9]{0,3}|10000)|scholar:(?:callatay2022|mattila2025|gm2009|griffel2025|adamsonsomma2024):(?:pdf|printed):(?:[1-9][0-9]{0,3}|10000)):(?:all|0|[1-9][0-9]{0,2}|1000)\z' -or $seen.ContainsKey($v)) {return $false}
            $seen[$v]=$true; $n++
        }
        return ($n -ge 2 -and $n -le $a.limit)
    }
    $graph={param($a) ($a.Count -eq 3 -and @($a.Keys|Where-Object {$_ -cnotin @('topic','offset','limit')}).Count -eq 0 -and $a.topic -is [string] -and $a.topic -cmatch '\A[a-z][a-z0-9_]{0,63}\z' -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $graphNode={param($a) ($a.Count -eq 3 -and @($a.Keys|Where-Object {$_ -cnotin @('node','offset','limit')}).Count -eq 0 -and $a.node -is [string] -and $a.node -cmatch '\A[a-z][a-z0-9_]{0,63}\z' -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $graphRelations={param($a) ($a.Count -eq 6 -and @($a.Keys|Where-Object {$_ -cnotin @('node','direction','predicate','depth','offset','limit')}).Count -eq 0 -and $a.node -is [string] -and $a.node -cmatch '\A[a-z][a-z0-9_]{0,63}\z' -and $a.direction -cin @('in','out','both') -and $a.predicate -cin @('all','ABOUT','GROUNDED_IN','ALTERNATIVE_READING_AT_E22','TEXTUAL_PARALLEL','QUALIFIES','ELABORATES') -and $a.depth -is [int] -and $a.depth -ge 1 -and $a.depth -le 2 -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $graphSources={param($a) ($a.Count -eq 4 -and @($a.Keys|Where-Object {$_ -cnotin @('node','depth','offset','limit')}).Count -eq 0 -and $a.node -is [string] -and $a.node -cmatch '\A[a-z][a-z0-9_]{0,63}\z' -and $a.depth -is [int] -and $a.depth -ge 1 -and $a.depth -le 2 -and $a.offset -is [int] -and $a.offset -ge 0 -and $a.offset -le 1000)}
    $indexSources={param($a) ($a.Count -eq 5 -and @($a.Keys|Where-Object {$_ -cnotin @('query','mode','scope','offset','limit')}).Count -eq 0 -and $a.query -is [string] -and $a.query.Trim().Length -ge 1 -and $a.query.Length -le 128 -and $a.mode -cin @('lexical','vector','hybrid') -and $a.scope -cin @('all','ar','sk','scholarship','rasail') -and $a.offset -is [int] -and $a.offset -ge 0 -and ($a.offset+$a.limit) -le 64)}
    $indexGraph={param($a) ($a.Count -eq 5 -and @($a.Keys|Where-Object {$_ -cnotin @('query','mode','enrich','offset','limit')}).Count -eq 0 -and $a.query -is [string] -and $a.query.Trim().Length -ge 1 -and $a.query.Length -le 128 -and $a.mode -cin @('lexical','vector','hybrid') -and $a.enrich -is [bool] -and $a.offset -is [int] -and $a.offset -ge 0 -and ($a.offset+$a.limit) -le 64)}
    $l=@{type='integer';minimum=1;maximum=8}; $o=@{type='integer';minimum=0;maximum=1000}
    $lang=@{type='string';enum=@('ar','sk','both')}; $sources=@('callatay2022','mattila2025','gm2009','griffel2025','adamsonsomma2024')
    $src=@{type='string';enum=$sources}; $srcAll=@{type='string';enum=(@('all')+$sources)}
    $q=@{type='string';minLength=1;maxLength=128}; $sid=@{type='string';description='Exact R22-PPP-NN segment ID'}
    $page=@{type='integer';minimum=1;maximum=10000}; $around=@{type='integer';minimum=0;maximum=4}
    $ep=@{type='integer';minimum=1;maximum=52}; $epAll=@{type='integer';minimum=0;maximum=52}
    $slot=@{type='string';description='Exact selector: segment:R22-PPP-NN:ar|sk|both:all|chunk; rasail:epistle:block:all|chunk; scholar:source:pdf|printed:page:all|chunk; or none. Use one literal choice for each field; chunk is zero-based.';maxLength=100}
    $bindings=@{}; $bindings[$ProjectId]=@($Corpus)
    Register-LfoKnowledgeProvider $Registry 'ikhwan' $bindings {param($r) [pscustomobject]@{Status='UNAVAILABLE';Hits=@()}} @{
        READ_GRAPH_NODE=@{ValidateArguments=$graphNode;Execute=$execute;EvidenceRole='MODEL_CLAIM';TimeoutMs=5000;PlanArguments=@{node=@{type='string';description='Known exact graph node ID';maxLength=64};offset=$o;limit=$l};PlanDescription='Read exact known graph node by ID, including concept, claim, hypothesis, question or source-anchor metadata. offset=0, limit=1. These records are MODEL_CLAIM, not source evidence. Use READ_GRAPH_RELATIONS for links and READ_GRAPH_SOURCES for actual source text.'}
        READ_GRAPH_RELATIONS=@{ValidateArguments=$graphRelations;Execute=$execute;EvidenceRole='MODEL_CLAIM';TimeoutMs=5000;PlanArguments=@{node=@{type='string';description='Known exact graph node ID';maxLength=64};direction=@{type='string';enum=@('in','out','both')};predicate=@{type='string';enum=@('all','ABOUT','GROUNDED_IN','ALTERNATIVE_READING_AT_E22','TEXTUAL_PARALLEL','QUALIFIES','ELABORATES')};depth=@{type='integer';minimum=1;maximum=2};offset=$o;limit=$l};PlanDescription='Read bounded typed relations and linked node records, not original source text. For competing hypotheses of a known question, use direction=in, predicate=ELABORATES, depth=1. For general neighborhood use both/all. offset counts edges, limit 1..8. Preserve provisional status and use exact node IDs.'}
        READ_GRAPH_SOURCES=@{ValidateArguments=$graphSources;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=5000;PlanArguments=@{node=@{type='string';description='Known exact graph node ID or source-anchor ID';maxLength=64};depth=@{type='integer';minimum=1;maximum=2};offset=$o;limit=$l};PlanDescription='Read actual source excerpts linked to a known graph node, with revision, codepoint ranges and SHA256 verified. depth=1 for direct anchors, depth=2 for linked hypotheses or concept claims. offset counts anchors (not chunks); read exact passages for surrounding text. Separate Arabic original, working translation and scholarly sources; graph linking is not proof.'}
        SEARCH_SOURCES=@{ValidateArguments=$indexSources;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=5000;PlanArguments=@{query=$q;mode=@{type='string';enum=@('lexical','vector','hybrid')};scope=@{type='string';enum=@('all','ar','sk','scholarship','rasail')};offset=@{type='integer';minimum=0;maximum=63};limit=$l};PlanDescription='Search indexed source spans with local lexical terms, exact cosine similarity, or hybrid reciprocal rank fusion. Use short meaningful query, scope all/ar/sk/scholarship; rasail only if separately indexed. Default hybrid, offset 0, limit 1..8. Rereads and verifies original excerpts; similarity is not evidence of truth. If index unavailable, use established FIND/READ operations.'}
        SEARCH_GRAPH=@{ValidateArguments=$indexGraph;Execute=$execute;EvidenceRole='MODEL_CLAIM';TimeoutMs=5000;PlanArguments=@{query=$q;mode=@{type='string';enum=@('lexical','vector','hybrid')};enrich=@{type='boolean'};offset=@{type='integer';minimum=0;maximum=63};limit=$l};PlanDescription='Discover graph concepts, questions, claims and hypotheses by local lexical/vector/hybrid search. enrich=true adds bounded one-hop typed relation metadata. Use actual returned IDs with READ_GRAPH_SOURCES to read source material. Graph proposals remain MODEL_CLAIM. If index unavailable, use READ_GRAPH and exact graph operations.'}
        READ_GRAPH=@{ValidateArguments=$graph;Execute=$execute;EvidenceRole='MODEL_CLAIM';TimeoutMs=5000;PlanArguments=@{topic=@{type='string';description='Graph topic ID or all';maxLength=64};offset=$o;limit=$l};PlanDescription='Read provisional AI-assisted G22 graph claims and open questions linked to a topic by ABOUT edges, with source locators. topic=all or known ID: human_rank, angelic_form, universal_soul, hierarchy, hell, paradise, generation_corruption, moral_choice, variant_hell, variant_interweaving. offset counts claims; limit 1..8. These are MODEL_CLAIM, not source text or verified truth. Use source operations to verify. Do not invent topics. No graph writes.'}
        READ_COMPARISON=@{ValidateArguments=$comparison;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=5000;PlanArguments=@{first=$slot;second=$slot;third=$slot;fourth=$slot;limit=$l};PlanDescription='Use for comparison of 2-4 KNOWN exact source locators across layers in one turn. Slots first/second/third/fourth are scalar selectors; unused slots none. Syntax segment:R22-PPP-NN:both:all, rasail:EP:BLOCK:all, scholar:SOURCE:printed:PAGE:CHUNK. Use actual known values, not placeholders. Suffix all reads chunks subject to shared limit; integer suffix reads only that zero-based chunk. Select only known locators; do not invent. Use printed for printed pages, pdf for PDF pages. limit 2..8 total excerpts, at least number of selected slots. No editorial MODEL_CLAIM in this operation. PARTIAL may mean missing slot or omitted chunks; disclose incompleteness.'}
        READ_SCHOLARSHIP_PRINTED=@{ValidateArguments=$scholarPrinted;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=4000;PlanArguments=@{source=$src;printed_page=$page;offset=$o;limit=$l};PlanDescription='Read exact scholarly printed page (not physical PDF page). source known publication ID, printed_page positive integer, offset zero-based chunk, limit 1..8. Use for explicit printed page; duplicate printed labels fail closed. Cite both printed and PDF locator.'}
        FIND_RASAIL=@{ValidateArguments=$rasailFind;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=4000;PlanArguments=@{query=$q;epistle=$epAll;offset=$o;limit=$l};PlanDescription='Search Arabic text of Hindawi 2018 Rasail, all 52 epistles or one global epistle. Args: query (short Arabic literal phrase, max 128 chars; Arabic diacritics, alef and final ya variants normalized), epistle (int 0=all, 1..52=global number), offset (int 0..1000, matching blocks), limit (int 1..8). Lexical, not exhaustive; phrases spanning block boundaries may be missed. Source includes headings and marked editorial footnotes. Read known block with READ_RASAIL.'}
        READ_RASAIL=@{ValidateArguments=$rasailRead;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=4000;PlanArguments=@{epistle=$ep;block=$page;offset=$o;limit=$l};PlanDescription='Read exact Arabic reference text block, Hindawi 2018. Args: epistle (global int 1..52), block (int 1..10000, from RA-H2018-E##-B#### locator), offset (int 0..1000, chunks), limit (int 1..8). For nearby context read adjacent block numbers in later turns. Not a critical edition; use READ_PASSAGE for existing bilingual epistle 22.'}
        FIND_SCHOLARSHIP=@{ValidateArguments=$scholarFind;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=4000;PlanArguments=@{query=$q;source=$srcAll;offset=$o;limit=$l};PlanDescription='Search uploaded scholarly publications or the annotated English reference translation. Args: query (English literal word/phrase, or known R22 segment ID for manually linked pages), source (all/callatay2022/mattila2025/gm2009/griffel2025/adamsonsomma2024), offset (int 0..1000, matching pages), limit (int 1..8). One excerpt per page; segment-ID results are page-level leads, not exact alignment. Read full page via READ_SCHOLARSHIP. Cite printed and PDF page; distinguish author or translator notes from Arabic original.'}
        READ_SCHOLARSHIP=@{ValidateArguments=$scholarRead;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=4000;PlanArguments=@{source=$src;page=$page;offset=$o;limit=$l};PlanDescription='Read exact extracted page of a scholarly PDF. Args: source (callatay2022/mattila2025/gm2009/griffel2025/adamsonsomma2024), page (int 1..10000, physical PDF page number; use READ_SCHOLARSHIP_PRINTED for printed number), offset (int 0..1000, chunks, normally 0), limit (int 1..8). Cite page and attribution; PARTIAL means additional chunks. gm2009 includes English translation AND translator notes on same page, not Arabic critical text. Mattila PDF uses reprint pagination.'}
        READ_PASSAGE=@{ValidateArguments=$passage;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=4000;PlanArguments=@{segment=$sid;language=$lang;before=$around;after=$around;offset=$o;limit=$l};PlanDescription='Read exact known segment (R22-PPP-NN), original Arabic and/or working Slovak translation, with nearby segments. Args: segment (string known ID), language (ar/sk/both), before (int 0..4), after (int 0..4), offset (int 0..1000, normally 0, counts chunks), limit (int 1..8). Target first, then nearest neighbours. PARTIAL means additional chunks; request next offset in later turn. Do not invent IDs.'}
        FIND_PASSAGES=@{ValidateArguments=$search;Execute=$execute;EvidenceRole='SOURCE_EVIDENCE';TimeoutMs=4000;PlanArguments=@{query=$q;language=$lang;offset=$o;limit=$l};PlanDescription='Literal text search in the Arabic original or Slovak working translation. Args: query (short exact word or phrase, max 128 chars), language (ar/sk/both), offset (int 0..1000, normally 0, counts matching records), limit (int 1..8). Returns exact excerpts with segment IDs; search is lexical, not semantic or exhaustive. Use a known ID with READ_PASSAGE for more context.'}
        READ_EDITORIAL=@{ValidateArguments=$editorial;Execute=$execute;EvidenceRole='MODEL_CLAIM';TimeoutMs=4000;PlanArguments=@{segment=$sid;layer=@{type='string';enum=@('commentary','term','variant','audit')};offset=$o;limit=$l};PlanDescription='Read existing editorial notes for a known segment. Args: segment (string known R22-PPP-NN), layer (commentary/term/variant/audit), offset (int 0..1000, normally 0, counts fields/chunks), limit (int 1..8). Work B AI-assisted editorial interpretations and proposed readings are not primary text or certified corrections.'}
    }
}
