param([switch]$Live,[string]$Python=(Get-Command python.exe).Source)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoKnowledgeHost.ps1')
. (Join-Path $root 'src/LfoEvidenceEnvelope.ps1')
function Assert-Kkm($Condition,$Label) { if (!$Condition) { throw $Label } }
$project=Read-LfoProjectContext (Join-Path $root 'config/knowledge-workspace.psd1')
$uid='c22094d0-6ad1-6360-36b7-dab953595143'
$cfg=Join-Path $PSScriptRoot ('kkm-'+[guid]::NewGuid().ToString('N')+'.psd1')
try {
    $data="@{SchemaVersion=1;Providers=@(@{Adapter='kkm';Project='knowledge';Corpus='kkm';Settings=@{Python='"+$Python.Replace("'","''")+"';FederatedRead=&grant;Branches=@('wikipedia','kiwix','semantic','calibre','bibliotheca');ReadEditions=@('$uid')}})}"
    foreach ($grant in @('$false','$true')) {
        [IO.File]::WriteAllText($cfg,$data.Replace('&grant',$grant),[Text.UTF8Encoding]::new($true))
        try { $hostConfig=Get-LfoKnowledgeHost $project $cfg }
        catch { if ($grant -eq '$false' -and $_.Exception.Message -eq 'Invalid KKM host settings.') { continue }; throw }
        Assert-Kkm ($grant -eq '$true') 'Federation consent bypass'
    }
} finally { if (Test-Path -LiteralPath $cfg) { Remove-Item -LiteralPath $cfg } }
$reg=$hostConfig.Registry
Assert-Kkm (!$project.Provider) 'Implicit activation'
Set-LfoInitialKnowledgeSelection $hostConfig $project kkm
function New-KkmTurn { New-LfoKnowledgeTurn $reg knowledge kkm kkm }
function Invoke-KkmTest($Name,$Fields) {
    Invoke-LfoKnowledgeRetrieval (New-KkmTurn) @{provider='kkm';corpus='kkm';capability=$Name;arguments=$Fields}
}
$advertised=Get-LfoKnowledgePlanningOperations (New-KkmTurn)
Assert-Kkm (($advertised.Keys -join ',') -ceq 'KKM_EVIDENCE,KKM_SEARCH') 'Host operations advertised'
Assert-Kkm ((Invoke-KkmTest KKM_EVIDENCE @{entity='Mars';need='orbit';limit=2;scope='HOST_LAN_VPN'}).Status -eq 'INVALID_PLAN') 'Evidence scope override'
Assert-Kkm ((Invoke-KkmTest KKM_SEARCH @{branch='web';query='x';limit=1}).Status -eq 'INVALID_PLAN') 'External branch'
Assert-Kkm ((Invoke-KkmTest KKM_SEARCH @{branch='calibre';query='x';limit=1;endpoint='x'}).Status -eq 'INVALID_PLAN') 'Plan override'
$loc=@{limit=1;source_id='3e10a79dbf3db58a19dcd133a01f65f856623aa51c445bb6e4b6ce13059e0d90'
    edition_id='other';representation_id="zim:$uid";entry_path='Aristotle'}
Assert-Kkm ((Invoke-KkmTest KKM_READ $loc).Status -eq 'INVALID_PLAN') 'Unbound edition'
$loc.edition_id=$uid
Write-Host 'PASS host, scope, explicit authorization and plan isolation'
if (!$Live) { return }
. (Join-Path $root 'src/LfoKkmProvider.ps1')
$origin='http://127.0.0.1:8097'
. (Join-Path $root 'src/LfoConfiguration.ps1')
$registry=Get-LfoConfigurationRegistry (Import-PowerShellDataFile "$root/config/QwenChat.config.psd1") $null $root
$values=@{'Knowledge.Endpoint'=$origin;'Knowledge.Enabled'=$true}
Assert-Kkm ((Test-LfoKkmConnection $registry $values) -like '*Retrieval blocked*') 'Legacy HOST_ONLY'
$values['Knowledge.Scope']='HOST_LAN_VPN'
Assert-Kkm ((Test-LfoKkmConnection $registry $values) -like '*Retrieval blocked*') 'Automatic legacy trust'
$values['Knowledge.TrustedLegacyEndpoint']=$origin
Assert-Kkm ((Test-LfoKkmConnection $registry $values) -like '*Deployment trusted*') 'Trusted legacy connection'
function Register-LiveKkm($settings) {
    $settings.Endpoint=$origin
    $settings.TrustedLegacyEndpoint=$origin
    $settings.KnowledgeScope='HOST_LAN_VPN'
    Register-LfoKkmProvider $reg knowledge $settings
}
$settings=$reg.kkm.HostSettings.Clone()
$reg=@{}
Register-LiveKkm $settings
foreach ($branch in @('wikipedia','kiwix','semantic','calibre','bibliotheca')) {
    $q=if ($branch -eq 'bibliotheca') {'ratio'} else {'Aristotle'}
    $generate={ [pscustomobject]@{done_reason='stop';message=@{content=(ConvertTo-Json -Compress -InputObject @{
        capability='KKM_SEARCH';arguments=@{branch=$branch;query=$q;limit=2}})}} }
    $r=Invoke-LfoKnowledgePlanning (New-KkmTurn) $q SCOPED $generate
    Write-Host "$branch $($r.Status) $($r.Omission) hits=$($r.Items.Count)"
    Assert-Kkm ($r.Status -in @('OK','PARTIAL')) $branch
    Assert-Kkm ('LEGACY' -in $r.Stores) 'Lost deployment trust provenance'
    if ($branch -eq 'semantic') { Assert-Kkm ($r.Omission -eq 'KKM_NO_FULLTEXT') 'Lost degradation'; continue }
    $item=$r.Items[0]
    Assert-Kkm ($item.role -eq 'SOURCE_EVIDENCE' -and $item.scope -eq "kkm/$branch" -and $item.polarity -eq 'UNSPECIFIED') 'Evidence scope'
    Assert-Kkm (!(Select-LfoEvidenceContext SCOPED other $r.Items).Items.Count) 'Cross-project leak'
    if ($branch -eq 'calibre') { Assert-Kkm ($item.attribution -match 'metadata only') 'Book claim' }
    if ($branch -eq 'wikipedia') { Assert-Kkm ($r.Omission -eq 'KKM_CANDIDATE') 'Implicit acceptance' }
    if ($branch -eq 'bibliotheca') { Assert-Kkm ($item.attribution -match 'EDITORIAL_WORKING_GLOSS') 'Graph status' }
}
foreach ($op in @('KKM_HEALTH','KKM_SOURCES','KKM_EDITIONS','KKM_READ')) {
    $fields=if ($op -eq 'KKM_READ') {$loc} else {@{limit=1}}
    $r=Invoke-KkmTest $op $fields
    Write-Host "$op $($r.Status) $($r.Omission)"
    Assert-Kkm ($r.Items.Count -eq 1) $op
}
$i=$r.Items[0]
$e=New-LfoEvidenceEnvelope $i.role $i.provenance.source_id $i.provenance.locator $i.scope $r.Status $i.text $i.attribution $i.polarity $i.modality
Assert-Kkm ($e.source -eq $uid -and $e.content -match 'Stagira' -and $r.Omission -eq 'KKM_TRUNCATED') 'Exact evidence'
Write-Host 'PASS live G11 planning, branches, metadata and evidence'
$ocr='5c854de2-a8bc-0b9d-0cfb-5c0e2a3fef3a'
$reg=@{}
Register-LiveKkm @{Python=$Python;FederatedRead=$true;Branches=@('kiwix')
    ReadEditions=@($ocr,'c15804a8-76f4-4655-324a-0431c57194d4')}
$page=@{limit=1;source_id='9c1d57c629071ed6152ef38a6984fa1503e57dcdc1eb05c895e0cfe78792bb51'
    edition_id=$ocr;representation_id="zim:$ocr";entry_path='doc-0621';page=10}
$r=Invoke-KkmTest KKM_READ $page
Assert-Kkm ($r.Status -eq 'PARTIAL' -and $r.Items[0].attribution -match 'unverified_ocr' -and
    $r.Items[0].provenance.locator -match 'pdf#page=10$') 'Lost OCR provenance'
$page.entry_path='doc-0250'
$page.page=267
$r=Invoke-KkmTest KKM_READ $page
Assert-Kkm (!$r.Items.Count -and $r.Omission -eq 'KKM_IMAGE_NO_TRANSCRIPT') 'Image promoted to text'
$r=Invoke-KkmTest KKM_GFS @{limit=1;valid_utc='2026-08-16T20:00Z';lat_deg=48;lon_deg_east=17;height_m=10}
Assert-Kkm ($r.Status -eq 'OK' -and $r.Items[0].provenance.locator -match 'epak#' -and
    $r.Items[0].text -match 'speed_m_s' -and $r.Items[0].attribution -match 'Historical') 'GFS provenance'
Write-Host 'PASS G17 OCR, image without transcript and historical GFS'
$reg=@{}
Register-LiveKkm @{Python=$Python;FederatedRead=$true;Branches=@('calibre')
    Language='eng';Topic='philosophy'}
Assert-Kkm ((Invoke-KkmTest KKM_SEARCH @{branch='kiwix';query='x';limit=1}).Status -eq 'INVALID_PLAN') 'Disallowed branch'
$r=Invoke-KkmTest KKM_SEARCH @{branch='calibre';query='Aristotle';limit=2}
Assert-Kkm ($r.Status -eq 'OK' -and $r.Items.Count -eq 2) 'Filtered metadata'
$reg=@{}
Register-LiveKkm @{Python=$Python;FederatedRead=$true;Branches=@('bibliotheca')}
$r=Invoke-KkmTest SEARCH_TEXT @{query='zzzzqklmmnop999';limit=1}
Assert-Kkm ($r.Status -eq 'NO_MATCHES') 'Genuine empty result'
Write-Host 'PASS filters, restricted branch and explicit no-match'
