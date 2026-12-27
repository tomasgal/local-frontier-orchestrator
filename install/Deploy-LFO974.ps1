# Run only after release and deployment approval. This script publishes nothing.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('CPU','GPU','UMA')][string]$Profile)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$api='https://api.github.com/repos/tomasgal/local-frontier-orchestrator'
$tag='v9.7.4'
$wrapper=Join-Path $PSScriptRoot 'Install-LFO974.ps1'
$pins=@{'Install-LFO974.ps1'='829da8e092b19089f0093e4cda873aa32942c66582936c19ef21963ed3aa73bf'
        'LFO-9.7.4.zip'='348717d8650ca84372c00b627226fc5db07f8ac51ab8c6061848a4d4a1ae7f6b'}
foreach($name in $pins.Keys){
    if((Get-FileHash -LiteralPath (Join-Path $PSScriptRoot $name) -Algorithm SHA256).Hash -ine $pins[$name]){
        throw "Local checksum mismatch for $name"
    }
}
$release=Invoke-RestMethod "$api/releases/tags/$tag" -TimeoutSec 20
if($release.tag_name -cne $tag -or $release.immutable -ne $true -or $release.draft -or $release.prerelease -or !$release.published_at){
    throw 'An immutable published release is required.'
}
foreach($name in $pins.Keys){
    $asset=@($release.assets | Where-Object name -ceq $name)
    if($asset.Count -ne 1 -or $asset[0].digest -cne ('sha256:'+$pins[$name])){throw "Release asset mismatch for $name"}
}
$commit=Invoke-RestMethod "$api/commits/$tag" -TimeoutSec 20
if($commit.sha -cnotmatch '^[0-9a-f]{40}$' -or $commit.parents[0].sha -cne 'a2539c9cf468992ba28361bc245216031c8c722c'){
    throw 'Unexpected distribution lineage.'
}
$published=([DateTimeOffset]$release.published_at).UtcDateTime.ToString('o')
& $wrapper -Profile $Profile -PublishedUtc $published -DistributionCommit $commit.sha -SkipLaunch
