# P123: deterministic segmentation of a narrow, ordinary question + bullet-list form.
# OBSERVE only; no automatic role or factual authority, no historical evidence.
. (Join-Path $PSScriptRoot 'LfoG2P122BRuntime.ps1')

function Get-LfoG2P123Input([string]$Prompt,[string]$Mode){
    if($Mode -cne 'OBSERVE' -or [string]::IsNullOrWhiteSpace($Prompt) -or $Prompt.Length -gt 8192){return $null}
    if($Prompt -match '[\x60\x22\x27\u2018\u2019\u201C\u201D]' -or $Prompt -match '(?im)^\s*(?:>|/|G2-)' ){return $null}
    $head=[regex]::Match($Prompt,'\A(?<request>[^\r\n]{3,1024}\?)[ \t]*\r?\n')
    if(!$head.Success){return $null}
    $rest=$Prompt.Substring($head.Length)
    # Accept only contiguous single-line bullet records, no prose continuation,
    # code blocks, trailing instructions or empty rows.
    if($rest -cnotmatch '\A- [^\r\n]{1,2048}(?:\r?\n- [^\r\n]{1,2048}){1,7}\z'){return $null}
    $matches=[regex]::Matches($rest,'(?m)^- (?<record>[^\r\n]+)')
    $evidence=@();$spans=@()
    foreach($match in $matches){
        $g=$match.Groups['record']
        if([string]::IsNullOrWhiteSpace($g.Value)){return $null}
        $evidence+=@($g.Value)
        $spans+=@([ordered]@{start=($head.Length+$g.Index);length=$g.Length;sha256=(Get-LfoG2ConstructionHash $g.Value)})
    }
    if($evidence.Count -lt 2 -or @(Get-LfoG2ApplicabilityTokens $evidence).Count -lt 2){return $null}
    $h=Get-LfoG2ConstructionHash $Prompt
    $rq=$head.Groups['request']
    [pscustomobject]@{request=$rq.Value;evidence=[string[]]$evidence;protected_scope=$false;user_sha256=$h;segmentation=[ordered]@{schema='g2-current-user-list-v1';mode='OBSERVE';source_sha256=$h;request=[ordered]@{start=$rq.Index;length=$rq.Length;sha256=(Get-LfoG2ConstructionHash $rq.Value)};records=$spans;semantic_trust='UNVERIFIED'}}
}
function Confirm-LfoG2P123Segmentation($InputEnvelope,[string]$Original,[string]$Mode){
    $v=Get-LfoG2P123Input $Original $Mode
    if(!$v -or $v.user_sha256 -cne $InputEnvelope.user_sha256 -or $v.request -cne $InputEnvelope.request -or $v.evidence.Count -ne $InputEnvelope.evidence.Count){throw 'P123_SEGMENTATION_RECHECK'}
    for($i=0;$i -lt $v.evidence.Count;$i++){if($v.evidence[$i] -cne $InputEnvelope.evidence[$i]){throw 'P123_SEGMENT_EVIDENCE'}}
    if(($v.segmentation|ConvertTo-Json -Depth 10 -Compress) -cne ($InputEnvelope.segmentation|ConvertTo-Json -Depth 10 -Compress)){throw 'P123_SEGMENT_SPAN_MISMATCH'}
    $v.segmentation
}
