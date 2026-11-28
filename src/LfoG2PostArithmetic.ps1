# Research-only arithmetic equality observer. No eval, model calls, writes or automatic patch.
# Decimal arithmetic, bounded grammar, conservative abstention on unsupported notation.
function ConvertTo-LfoG2ArithmeticText([string]$Text){
    if($Text.Length -gt 1024){return $null}
    $s=$Text.Replace('\%','%').Replace('\times','*').Replace('\cdot','*').Replace('\div','/').Replace('\left','').Replace('\right','').Replace([string][char]0x2212,'-')
    # Explicit percentage points represent a difference on the proportion scale.
    $s=[regex]::Replace($s,'(?<=\d)\s*\\text\s*\{\s*percentage points\s*\}','%')
    for($i=0;$i -lt 12;$i++){
        $next=[regex]::Replace($s,'\\(?:mathbf|mathrm)\s*\{([^{}]+)\}','$1')
        $next=[regex]::Replace($next,'\\frac\s*\{([^{}]+)\}\s*\{([^{}]+)\}','(($1)/($2))')
        if($next -ceq $s){break}
        $s=$next
    }
    # Accept only explicitly grouped thousands, not locale guessing.
    # Commas are deliberately unsupported: a comma may be a decimal separator.
    $s=$s.Trim()
    if($s -cnotmatch '^[0-9.\s()+*/%-]+$'){return $null}
    return $s
}
function Read-LfoG2ArithmeticAtom($Parser){
    if($Parser.depth -ge 24){throw 'Depth limit'}
    $Parser.depth++
    try{
        if($Parser.pos -ge $Parser.tokens.Count){throw 'Missing operand'}
        $t=$Parser.tokens[$Parser.pos];$Parser.pos++
        if($t -ceq '+' -or $t -ceq '-'){
            $v=Read-LfoG2ArithmeticAtom $Parser
            if($t -ceq '-'){return [decimal](-$v)}
            return [decimal]$v
        }
        if($t -ceq '('){
            $v=Read-LfoG2ArithmeticSum $Parser
            if($Parser.pos -ge $Parser.tokens.Count -or $Parser.tokens[$Parser.pos] -cne ')'){throw 'Unclosed group'}
            $Parser.pos++
        }else{
            if($t -cnotmatch '^(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)$' -or ($t.Replace('.','').Length -gt 18)){throw 'Invalid numeric literal'}
            $v=[decimal]::Parse($t,[Globalization.CultureInfo]::InvariantCulture)
        }
        if($Parser.pos -lt $Parser.tokens.Count -and $Parser.tokens[$Parser.pos] -ceq '%'){$Parser.pos++;$v=[decimal]($v/100)}
        return [decimal]$v
    }finally{$Parser.depth--}
}
function Read-LfoG2ArithmeticProduct($Parser){
    $v=Read-LfoG2ArithmeticAtom $Parser
    while($Parser.pos -lt $Parser.tokens.Count -and $Parser.tokens[$Parser.pos] -cin @('*','/')){
        $op=$Parser.tokens[$Parser.pos];$Parser.pos++
        $b=Read-LfoG2ArithmeticAtom $Parser
        if($op -ceq '*'){$v=[decimal]($v*$b)}
        else{if($b -eq 0){throw 'Division by zero'};$v=[decimal]($v/$b);$Parser.division=$true}
    }
    return [decimal]$v
}
function Read-LfoG2ArithmeticSum($Parser){
    $v=Read-LfoG2ArithmeticProduct $Parser
    while($Parser.pos -lt $Parser.tokens.Count -and $Parser.tokens[$Parser.pos] -cin @('+','-')){
        $op=$Parser.tokens[$Parser.pos];$Parser.pos++
        $b=Read-LfoG2ArithmeticProduct $Parser
        if($op -ceq '+'){$v=[decimal]($v+$b)}else{$v=[decimal]($v-$b)}
    }
    return [decimal]$v
}
function Read-LfoG2Arithmetic([string]$Text){
    $s=ConvertTo-LfoG2ArithmeticText $Text
    if([string]::IsNullOrWhiteSpace($s)){return $null}
    $tokens=@([regex]::Matches($s,'(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)|[()+*/%-]' )|ForEach-Object {$_.Value})
    if($tokens.Count -gt 128 -or ($tokens -join '') -cne ($s -replace '\s','')){return $null}
    $p=@{tokens=$tokens;pos=0;depth=0;division=$false}
    try{
        $v=Read-LfoG2ArithmeticSum $p
        if($p.pos -ne $tokens.Count -or [Math]::Abs($v) -gt [decimal]1000000000000000000){return $null}
        $rounding=$null
        if($s -cmatch '^[+-]?(?:[0-9]+)?\.(?<digits>[0-9]+)\s*(?<pct>%)?$'){
            $scale=$Matches.digits.Length
            $rounding=[decimal]0.5
            for($i=0;$i -lt $scale;$i++){$rounding=[decimal]($rounding/10)}
            if($Matches.pct){$rounding=[decimal]($rounding/100)}
        }
        [pscustomobject]@{value=$v;division=$p.division;rounding=$rounding}
    }catch{return $null}
}
function Get-LfoG2ArithmeticObservations {
    param([string]$Text,[switch]$ProtectedScope)
    $out=New-Object 'System.Collections.Generic.List[object]'
    if($ProtectedScope){return [pscustomobject]@{contract='g2-post-arithmetic-v1';state='ABSTAIN';reason='CALLER_PROTECTED_SCOPE';observations=@()}}
    if($Text.Length -gt 100000){return [pscustomobject]@{contract='g2-post-arithmetic-v1';state='ABSTAIN';reason='TEXT_LIMIT';observations=@()}}
    # Recognize explicit math delimiters only; skip code spans/fences and blockquotes.
    $pattern='(?s)\x60\x60\x60.*?\x60\x60\x60|\x60[^\x60\r\n]+\x60|(?m:^\s*>[^\r\n]*)|(?<!\\)\$\$(?<math>.*?)\$\$|(?<![\\$])\$(?<math>[^$\r\n]+)\$(?!\$)|\\\[(?<math>.*?)\\\]|\\\((?<math>.*?)\\\)'
    foreach($m in [regex]::Matches($Text,$pattern)){
        if(-not $m.Groups['math'].Success){continue}
        $body=$m.Groups['math'].Value
        if($body.Length -gt 1024){continue}
        $parts=[regex]::Split($body,'(?<![<>!=])=(?!=)|\\approx')
        $ops=[regex]::Matches($body,'(?<![<>!=])=(?!=)|\\approx')
        for($i=0;$i -lt $ops.Count;$i++){
            $l=Read-LfoG2Arithmetic $parts[$i];$r=Read-LfoG2Arithmetic $parts[$i+1]
            $state='UNSUPPORTED'
            $lv=$null;$rv=$null
            if($null -ne $l -and $null -ne $r){
                $lv=$l.value;$rv=$r.value
                $delta=[Math]::Abs($lv-$rv)
                # The decimal backend is not an exact rational engine. Tiny nonzero differences
                # or near rounding boundaries are deliberately abstentions.
                $eps=[decimal]0.000000000000000001*[Math]::Max([decimal]1,[Math]::Max([Math]::Abs($lv),[Math]::Abs($rv)))
                if($delta -eq 0){$state='EQUAL'}
                elseif($delta -le $eps){$state='INDETERMINATE_PRECISION'}
                elseif($null -ne $r.rounding -and $delta -le ($r.rounding+$eps)){$state='ROUNDING_COMPATIBLE'}
                elseif($ops[$i].Value -ceq '\approx'){$state='UNSUPPORTED_APPROXIMATION'}
                elseif($l.division -or $r.division){
                    # No contradiction certification after division: accumulated rounding may matter.
                    $state='INDETERMINATE_DIVISION'
                }else{$state='CONTRADICTED'}
            }
            $out.Add([pscustomobject]@{state=$state;start=$m.Index;length=$m.Length;literal=$m.Value;pair_index=$i;left=$parts[$i];right=$parts[$i+1];operator=$ops[$i].Value;left_value=$lv;right_value=$rv;scope='Arithmetic consistency of the displayed expression only; assertion, quotation, units, applicability and truth of premises are not established.'})
        }
    }
    $defects=@($out.ToArray()|Where-Object {$_.state -ceq 'CONTRADICTED'})
    $state=if($defects.Count -gt 0){'CANDIDATE_CONTRADICTION'}elseif(@($out.ToArray()|Where-Object {$_.state -cin @('EQUAL','ROUNDING_COMPATIBLE')}).Count -gt 0){'CHECKED_SUBSET'}else{'ABSTAIN'}
    [pscustomobject]@{contract='g2-post-arithmetic-v1';state=$state;reason='EXPLICIT_MATH_ONLY';observations=$out.ToArray()}
}
