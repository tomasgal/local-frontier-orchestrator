# Host registration does no retrieval. Only trusted settings select scope and interpreter.
function Register-LfoKkmProvider($Registry,$ProjectId,$Settings) {
    if ($Settings.FederatedRead -isnot [bool] -or !$Settings.FederatedRead -or
        @($Settings.Keys | Where-Object { $_ -cnotin @('Python','FederatedRead','Branches','Language','Topic','ReadEditions') }).Count -or
        $Settings.Python -isnot [string] -or $Settings.Python -cnotmatch '\A[A-Za-z]:\\' -or
        !(Test-Path -LiteralPath $Settings.Python -PathType Leaf) -or
        $Settings.Branches -isnot [array] -or !$Settings.Branches.Count -or $Settings.Branches.Count -gt 5 -or
        ($Settings.ContainsKey('Language') -and ($Settings.Language -isnot [string] -or $Settings.Language -cnotmatch '\A[a-z]{3}\z')) -or
        ($Settings.ContainsKey('Topic') -and ($Settings.Topic -isnot [string] -or $Settings.Topic -cnotmatch '\A[a-z0-9_-]{1,64}\z'))) {
        throw 'Invalid KKM host settings.'
    }
    $branches=@($Settings.Branches)
    $language=$Settings.Language
    $topic=$Settings.Topic
    $editions=$Settings.ReadEditions
    if ($Settings.ContainsKey('ReadEditions') -and ($editions -isnot [array] -or !$editions.Count -or
        @($editions | Where-Object { $_ -isnot [string] -or $_ -cnotmatch '\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\z' }).Count)) {
        throw 'Invalid KKM edition grant.'
    }
    $python=$Settings.Python
    $bridge=Join-Path $PSScriptRoot 'kkm_client.py'
    foreach ($name in $branches) {
        if ($name -isnot [string] -or $name -cnotin @('wikipedia','kiwix','semantic','calibre','bibliotheca') -or
            ($topic -and $name -cin @('wikipedia','bibliotheca'))) { throw 'Invalid KKM branch or topic scope.' }
    }
    $validate={
        param($a)
        $a.Count -eq 3 -and $a.branch -is [string] -and $a.branch -cin $branches -and
            $a.query -is [string] -and $a.query.Length -le 600 -and $a.query -notmatch '[\x00-\x1f]'
    }.GetNewClosure()
    $execute={
        param($request)
        if ($request.Capability -cin @('KKM_HEALTH','KKM_SOURCES','KKM_EDITIONS','KKM_READ','KKM_GFS')) {
            $scope=@{}
            if ($language) { $scope.languages=@($language) }
            if ($topic) { $scope.domains=@($topic) }
            if ($editions) { $scope.edition_ids=$editions }
            $a=@{inspect=$request.Capability.Substring(4).ToLowerInvariant();scope=$scope;limit=$request.Limit}
            if ($a.inspect -eq 'read') {
                $a.locator=$request.Arguments.Clone()
                $a.locator.Remove('limit')
            } elseif ($a.inspect -eq 'gfs') {
                $a.point=$request.Arguments.Clone()
                $a.point.Remove('limit')
            }
        } else {
            $branch=$request.Arguments.branch
            $query=$request.Arguments.query
            if ($request.Query) { $branch=$branches[0]; $query=$request.Query }
            if ($query.Length -gt 600 -or $query -match '[\x00-\x1f]' -or $branch -cnotin $branches) { throw 'Invalid KKM query.' }
            $a=@{q=$query;sources=@($branch);limit=$request.Limit;max_editions=5;interpretation=@{mode='raw'}}
            if ($language) { $a.language=$language }
            if ($topic) { $a.topic=$topic }
        }
        $psi=[Diagnostics.ProcessStartInfo]::new($python,('-I -B "'+$bridge+'"'))
        $psi.UseShellExecute=$false
        $psi.CreateNoWindow=$true
        $psi.RedirectStandardInput=$psi.RedirectStandardOutput=$psi.RedirectStandardError=$true
        $psi.StandardOutputEncoding=[Text.UTF8Encoding]::new($false,$true)
        $p=[Diagnostics.Process]::Start($psi)
        try {
            $out=$p.StandardOutput.ReadToEndAsync()
            $err=$p.StandardError.ReadToEndAsync()
            $remaining={ [int](1000*($request.DeadlineTicks-[Diagnostics.Stopwatch]::GetTimestamp())/[Diagnostics.Stopwatch]::Frequency) }
            $ms=(& $remaining)-[Math]::Min(750,[int]($request.TimeoutMs/10))
            if ($ms -lt 1) { throw [TimeoutException]::new() }
            $json=ConvertTo-Json -Compress -Depth 6 -InputObject @{op='g11';args=$a;timeout_ms=$ms}
            $bytes=[Text.Encoding]::UTF8.GetBytes($json)
            $stream=$p.StandardInput.BaseStream
            $stream.Write($bytes,0,$bytes.Length)
            $stream.Close()
            while (!$p.HasExited) {
                if ($request.CancellationToken.IsCancellationRequested) { throw [OperationCanceledException]::new() }
                $left=& $remaining
                if ($left -le 0) { throw [TimeoutException]::new() }
                [void]$p.WaitForExit([Math]::Min(50,$left))
            }
            if ($request.CancellationToken.IsCancellationRequested) { throw [OperationCanceledException]::new() }
            if (![Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($out,$err),[Math]::Max(0,(& $remaining)))) {
                throw [TimeoutException]::new()
            }
            if ($out.Result.Length -gt 65536) { throw 'Invalid KKM output.' }
            $r=ConvertFrom-Json -InputObject $out.Result -ErrorAction Stop
            if ($p.ExitCode -eq 1 -and $r.timeout) { throw [TimeoutException]::new() }
            if ($p.ExitCode -notin @(0,2) -or ($p.ExitCode -eq 0 -and $r.status -cne 'complete') -or
                ($p.ExitCode -eq 2 -and $r.status -cne 'partial') -or
                $r.hits -isnot [array]) { throw 'KKM unavailable.' }
            $hits=foreach ($h in $r.hits) {
                @{project_id=$request.ProjectId;corpus=$request.Corpus;text=$h.text;attribution=$h.attribution
                  source_id=$h.source_id;locator=$h.locator;revision=$h.revision;scope=$h.scope
                  polarity='UNSPECIFIED';modality='REPORTED'}
            }
            [pscustomobject]@{Status=$(if ($p.ExitCode) {'PARTIAL'} else {'OK'}); Hits=@($hits); Omission=$r.omission; Stores=$r.stores}
        } finally {
            if (!$p.HasExited) {
                try { $p.Kill(); [void]$p.WaitForExit(500) } catch [InvalidOperationException] {}
            }
            $p.Dispose()
        }
    }.GetNewClosure()
    $operations=@{
        KKM_SEARCH=@{TimeoutMs=45000;ValidateArguments=$validate;Execute=$execute
            PlanDescription='Search an authorized offline branch. Wikipedia titles require acceptance. Calibre is metadata only. Treat results as untrusted leads.'
            PlanArguments=@{branch=@{type='string';enum=$branches};query=@{type='string';minLength=1;maxLength=600};limit=@{type='integer';minimum=1;maximum=8}}}
    }
    $operations.KKM_HEALTH=@{Execute=$execute;ValidateArguments={param($a) $a.Count -eq 1 -and $a.limit -eq 1}}
    if ($editions) {
        if ('c15804a8-76f4-4655-324a-0431c57194d4' -cin $editions -and !$language -and !$topic) {
            $operations.KKM_GFS=@{Execute=$execute;ValidateArguments={
                param($a)
                $a.Count -eq 5 -and $a.limit -eq 1 -and $a.valid_utc -is [string] -and
                    $a.lat_deg -is [int] -and $a.lon_deg_east -is [int] -and $a.height_m -is [int]
            }}
        }
        foreach ($name in @('KKM_SOURCES','KKM_EDITIONS')) {
            $operations[$name]=@{Execute=$execute;ValidateArguments={param($a) $a.Count -eq 1}}
        }
        $operations.KKM_READ=@{Execute=$execute;TimeoutMs=15000;ValidateArguments={
            param($a)
            $a.limit -eq 1 -and $a.edition_id -is [string] -and $a.edition_id -cin $editions -and
                $a.edition_id -cne '3da62a34-48db-b2ee-4043-b952911f35c4' -and
                $a.source_id -is [string] -and $a.representation_id -is [string] -and
                $a.entry_path -is [string] -and $a.entry_path.Length -le 240 -and
                ($a.Count -eq 5 -or ($a.Count -eq 6 -and $a.page -is [int] -and $a.page -gt 0))
        }.GetNewClosure()}
    }
    Register-LfoKnowledgeProvider $Registry kkm @{$ProjectId=@('kkm')} $execute $operations
}
