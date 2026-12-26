# Trusted local configuration. Data files never supply executable callbacks.
. (Join-Path $PSScriptRoot 'LfoProjectContext.ps1')

function Get-LfoKnowledgeHost($Project, [string]$Path) {
    $registry = New-LfoKnowledgeRegistry
    $services = @{}
    if (!$Path) { return [pscustomobject]@{Registry=$registry;Services=$services} }
    if (!$Project -or !(Test-Path -LiteralPath $Path -PathType Leaf)) { throw 'Knowledge configuration requires an explicit project and existing file.' }
    $data = Import-PowerShellDataFile -LiteralPath $Path
    if ($data.SchemaVersion -isnot [int] -or $data.SchemaVersion -ne 1 -or
        @($data.Keys | Where-Object { $_ -cnotin @('SchemaVersion','Providers') }).Count -or
        $data.Providers -isnot [System.Collections.IList] -or $data.Providers.Count -gt 32) { throw 'Invalid knowledge host configuration.' }
    # Adapter implementation and service ownership are trusted code. Adding a
    # new adapter extends this factory, not the launcher or model contract.
    foreach ($entry in $data.Providers) {
        if ($entry -isnot [hashtable] -or $entry.Count -ne 4 -or
            @($entry.Keys | Where-Object { $_ -cnotin @('Adapter','Project','Corpus','Settings') }).Count -or
            !(Test-LfoKnowledgeId $entry.Adapter) -or !(Test-LfoKnowledgeId $entry.Project) -or
            !(Test-LfoKnowledgeId $entry.Corpus) -or $entry.Settings -isnot [hashtable]) { throw 'Invalid knowledge provider entry.' }
        if ($entry.Project -cne $Project.Id) { continue }
        switch -CaseSensitive ($entry.Adapter) {
            'kkm' {
                if ($entry.Corpus -cne 'kkm') { throw 'Invalid KKM corpus.' }
                . (Join-Path $PSScriptRoot 'LfoKkmProvider.ps1')
                Register-LfoKkmProvider $registry $Project.Id $entry.Settings
                $services['kkm'] = [pscustomobject]@{Kind='KKM_REST';Endpoint=$entry.Settings.Endpoint}
            }
            'shishuo' {
                $s = $entry.Settings
                if ($s.Count -ne 4 -or @($s.Keys | Where-Object { $_ -cnotin @('Endpoint','CredentialPath','Fingerprint','Python') }).Count -or
                    @($s.Values | Where-Object { $_ -isnot [string] -or [string]::IsNullOrWhiteSpace($_) }).Count -or
                    ![IO.Path]::IsPathRooted($s.CredentialPath) -or ![IO.Path]::IsPathRooted($s.Python)) { throw 'Invalid Shishuo host settings.' }
                . (Join-Path $PSScriptRoot 'LfoShishuoProvider.ps1')
                $credential = Import-Clixml -LiteralPath $s.CredentialPath
                if ($credential -isnot [pscredential]) { throw 'Invalid Shishuo reader credential.' }
                Register-LfoShishuoProvider $registry $Project.Id $entry.Corpus $s.Endpoint $credential $s.Fingerprint $s.Python
                $services['shishuo'] = [pscustomobject]@{Kind='INSTALLED_SURREAL';Endpoint=([uri]$s.Endpoint).GetLeftPart([UriPartial]::Authority)}
            }
            'ikhwan' {
                $s = $entry.Settings
                if ($entry.Corpus -cne 'ikhwan' -or $s.Count -ne 4 -or @($s.Keys | Where-Object { $_ -cnotin @('Endpoint','CredentialPath','Fingerprint','Python') }).Count -or
                    @($s.Values | Where-Object { $_ -isnot [string] -or [string]::IsNullOrWhiteSpace($_) }).Count -or
                    ![IO.Path]::IsPathRooted($s.CredentialPath) -or ![IO.Path]::IsPathRooted($s.Python)) { throw 'Invalid Ikhwan host settings.' }
                . (Join-Path $PSScriptRoot 'LfoIkhwanProvider.ps1')
                $credential = Import-Clixml -LiteralPath $s.CredentialPath
                if ($credential -isnot [pscredential]) { throw 'Invalid Ikhwan reader credential.' }
                Register-LfoIkhwanProvider $registry $s.Endpoint $credential $s.Python -ProjectId $Project.Id -Corpus $entry.Corpus -Fingerprint $s.Fingerprint
                $services['ikhwan'] = [pscustomobject]@{Kind='INSTALLED_SURREAL';Endpoint=([uri]$s.Endpoint).GetLeftPart([UriPartial]::Authority)}
            }
            default { throw 'Unsupported knowledge adapter in local host configuration.' }
        }
    }
    [pscustomobject]@{Registry=$registry;Services=$services}
}

function Set-LfoInitialKnowledgeSelection($HostConfig,$Project,[string]$Corpus) {
    if ($Corpus) {
        if (!(Test-LfoKnowledgeId $Corpus) -or !$Project) { throw 'Invalid initial knowledge corpus.' }
        $result = Invoke-LfoKgCommand $HostConfig.Registry $Project ('/kg use '+$Corpus)
        if ($result.Status -cne 'ACTIVE') { throw ('Initial knowledge corpus selection failed: '+$result.Status) }
    } elseif ($Project.Provider) {
        $null = New-LfoKnowledgeTurn $HostConfig.Registry $Project.Id $Project.Provider $Project.Corpus
    }
}
