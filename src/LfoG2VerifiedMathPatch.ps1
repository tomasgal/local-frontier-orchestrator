# Research-only local patch; arithmetic validation does not establish semantic intent.
. (Join-Path $PSScriptRoot 'LfoG2PostArithmetic.ps1')
function Get-LfoG2PatchHash([string]$Text){
    $h=[Security.Cryptography.SHA256]::Create()
    try{([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}finally{$h.Dispose()}
}
function Invoke-LfoG2VerifiedMathPatch {
    param([string]$Text,$Binding,[switch]$TrustedIntent,[switch]$ProtectedScope)
    $hash=Get-LfoG2PatchHash $Text
    $result=[ordered]@{contract='g2-math-patch-v1';state='ABSTAIN';reason='NO_BINDING';original_sha256=$hash;output_sha256=$hash;output=$Text;patch=$null;scope='Caller-attested intended arithmetic expression only; not a certification of surrounding prose or world facts.'}
    if($ProtectedScope){$result.reason='PROTECTED_SCOPE';return [pscustomobject]$result}
    if($null -eq $Binding){return [pscustomobject]$result}
    if(-not $TrustedIntent){$result.reason='UNVERIFIED_INTENT';return [pscustomobject]$result}
    if($Binding.source_sha256 -cne $hash){$result.reason='STALE_SOURCE';return [pscustomobject]$result}
    if($Binding.source_ref -isnot [string] -or [string]::IsNullOrWhiteSpace($Binding.source_ref) -or $Binding.original -isnot [string] -or $Binding.replacement -isnot [string] -or $Binding.expected_value -isnot [string] -or $Binding.expected_value -cnotmatch '^[+-]?[0-9]+(?:\.[0-9]+)?$' -or $Binding.expected_value.Length -gt 24 -or $Binding.start -isnot [int] -or $Binding.length -isnot [int]){
        $result.reason='INVALID_BINDING';return [pscustomobject]$result
    }
    $start=$Binding.start;$length=$Binding.length
    if($start -lt 0 -or $length -le 0 -or ([long]$start+$length) -gt $Text.Length -or $length -ne $Binding.original.Length -or $Text.Substring($start,$length) -cne $Binding.original){
        $result.reason='SPAN_MISMATCH';return [pscustomobject]$result
    }
    $before=Get-LfoG2ArithmeticObservations $Text
    $target=@($before.observations|Where-Object {$_.start -eq $start -and $_.length -eq $length})
    if($target.Count -ne 1 -or $target[0].state -cne 'CONTRADICTED'){$result.reason='NO_UNIQUE_CONTRADICTION';return [pscustomobject]$result}
    $replacement=$Binding.replacement
    $new=Get-LfoG2ArithmeticObservations $replacement
    $q=@($new.observations)
    if($q.Count -ne 1 -or $q[0].state -cne 'EQUAL' -or $q[0].start -ne 0 -or $q[0].length -ne $replacement.Length){
        $result.reason='REPLACEMENT_NOT_EXACT_EQUALITY';return [pscustomobject]$result
    }
    $expected=[decimal]0
    if(-not [decimal]::TryParse($Binding.expected_value,([Globalization.NumberStyles]::AllowLeadingSign -bor [Globalization.NumberStyles]::AllowDecimalPoint),[Globalization.CultureInfo]::InvariantCulture,[ref]$expected) -or $q[0].left_value -ne $expected -or $q[0].right_value -ne $expected){
        $result.reason='REPLACEMENT_VALUE_MISMATCH';return [pscustomobject]$result
    }
    $candidate=$Text.Substring(0,$start)+$replacement+$Text.Substring($start+$length)
    $after=Get-LfoG2ArithmeticObservations $candidate
    if($before.observations.Count -ne $after.observations.Count){$result.reason='OBSERVATION_COUNT_CHANGED';return [pscustomobject]$result}
    $shift=$replacement.Length-$length
    $changed=0
    for($i=0;$i -lt $before.observations.Count;$i++){
        $b=$before.observations[$i];$a=$after.observations[$i]
        if($b.start -eq $start -and $b.length -eq $length){
            if($a.start -ne $start -or $a.literal -cne $replacement -or $a.state -cne 'EQUAL'){$result.reason='POSTCHECK_FAILED';return [pscustomobject]$result}
            $changed++
        }else{
            $expectedStart=$b.start
            if($b.start -gt $start){$expectedStart+=$shift}
            if($a.start -ne $expectedStart -or $a.literal -cne $b.literal -or $a.state -cne $b.state -or $a.pair_index -ne $b.pair_index){$result.reason='OTHER_OBSERVATION_CHANGED';return [pscustomobject]$result}
        }
    }
    if($changed -ne 1){$result.reason='POSTCHECK_TARGET_COUNT';return [pscustomobject]$result}
    $result.state='PATCHED';$result.reason='BOUND_LOCAL_REPAIR';$result.output=$candidate;$result.output_sha256=Get-LfoG2PatchHash $candidate
    $result.patch=[ordered]@{start=$start;original=$Binding.original;replacement=$replacement;expected_value=$Binding.expected_value;source_ref=$Binding.source_ref;original_state='CONTRADICTED';replacement_state='EQUAL'}
    return [pscustomobject]$result
}
