# Research-only output-contract checker, CPU only. No semantic contract extraction or edits.
# Restricted pipe-table grammar; unsupported Markdown syntax is not silently normalized.
function Get-LfoG2FormalWords([string]$Text){
    @([regex]::Matches($Text.Trim(),'\S+')).Count
}
function Get-LfoG2PipeRow([string]$Line){
    $s=$Line.Trim()
    if(-not $s.Contains('|')){return $null}
    if($s -match '\\\||\x60|<[^>]*>'){return [pscustomobject]@{state='UNSUPPORTED';cells=@();trailing=$false}}
    $trailing=$s.EndsWith('|',[StringComparison]::Ordinal)
    if($s.StartsWith('|',[StringComparison]::Ordinal)){$s=$s.Substring(1)}
    if($trailing -and $s.Length -gt 0){$s=$s.Substring(0,$s.Length-1)}
    $cells=@($s.Split([char]'|')|ForEach-Object {$_.Trim()})
    if($cells.Count -lt 2){return $null}
    [pscustomobject]@{state='PARSED';cells=$cells;trailing=$trailing}
}
function Get-LfoG2FormalTables([string]$Text){
    $lines=@($Text -split '\r?\n')
    $tables=New-Object 'System.Collections.Generic.List[object]'
    $fence=$null;$uncertain=$false
    for($i=0;$i -lt $lines.Count;$i++){
        $line=$lines[$i]
        if($line -match '^\s{0,3}(?<f>\x60{3,}|~{3,})(?<tail>.*)$'){
            $mark=$Matches.f;$tail=$Matches.tail
            if($null -eq $fence){$fence=$mark}
            elseif($mark[0] -eq $fence[0] -and $mark.Length -ge $fence.Length -and [string]::IsNullOrWhiteSpace($tail)){$fence=$null}
            continue
        }
        if($null -ne $fence -or $line -match '^\s*>'){continue}
        if($i+1 -ge $lines.Count){continue}
        $h=Get-LfoG2PipeRow $line
        $sep=Get-LfoG2PipeRow $lines[$i+1]
        if($null -eq $h -or $null -eq $sep){continue}
        if($sep.state -cne 'PARSED'){continue}
        $bad=@($sep.cells|Where-Object {$_ -cnotmatch '^:?-{3,}:?$'})
        if($bad.Count -gt 0){continue}
        if($h.state -cne 'PARSED'){$uncertain=$true;continue}
        $align=@(foreach($cell in $sep.cells){
            if($cell.StartsWith(':') -and $cell.EndsWith(':')){'CENTER'}
            elseif($cell.EndsWith(':')){'RIGHT'}
            elseif($cell.StartsWith(':')){'LEFT'}
            else{'DEFAULT'}
        })
        $data=New-Object 'System.Collections.Generic.List[object]'
        $first=$i;$j=$i+2;$valid=($h.cells.Count -eq $sep.cells.Count)
        while($j -lt $lines.Count){
            $r=Get-LfoG2PipeRow $lines[$j]
            if($null -eq $r -or $lines[$j] -match '^\s*>'){break}
            if($r.state -cne 'PARSED'){$uncertain=$true;break}
            # Adjacent recognized table headers require a separating non-table line.
            if(@($r.cells|Where-Object {$_ -cnotmatch '^:?-{3,}:?$'}).Count -eq 0){$uncertain=$true;break}
            if($r.cells.Count -ne $h.cells.Count){$valid=$false}
            $data.Add([pscustomobject]@{line=$j+1;cells=$r.cells})
            $j++
        }
        $tables.Add([pscustomobject]@{line=$first+1;end_line=$j;columns=$h.cells.Count;header_trailing_pipe=$h.trailing;alignment=$align;valid_width=$valid;rows=$data.ToArray()})
        $i=$j-1
    }
    if($null -ne $fence){$uncertain=$true}
    [pscustomobject]@{tables=$tables.ToArray();uncertain=$uncertain}
}
function New-LfoG2FormalFinding([string]$Name,[string]$State,$Expected,$Actual,[string]$Ref){
    [pscustomobject]@{check=$Name;state=$State;expected=$Expected;actual=$Actual;source_ref=$Ref}
}
function Test-LfoG2FormalContract {
    param([string]$Text,$Contract,[switch]$TrustedContract,[switch]$ProtectedScope)
    $find=New-Object 'System.Collections.Generic.List[object]'
    $result=[ordered]@{contract='g2-formal-output-v1';state='ABSTAIN';reason='NO_TRUSTED_CONTRACT';findings=@();scope='Only explicit caller-attested structural requirements; not semantic completeness or factual truth.'}
    if($ProtectedScope){$result.reason='PROTECTED_SCOPE';return [pscustomobject]$result}
    if(-not $TrustedContract -or $null -eq $Contract){return [pscustomobject]$result}
    if($Text.Length -gt 100000){$result.reason='TEXT_LIMIT';return [pscustomobject]$result}
    if($Contract.kind -ceq 'PIPE_TABLE'){
        if($Contract.table_count -isnot [int] -or $Contract.table_count -lt 1 -or $Contract.table_count -gt 20){$result.reason='INVALID_CONTRACT';return [pscustomobject]$result}
        $p=Get-LfoG2FormalTables $Text
        if($p.uncertain){$result.reason='UNSUPPORTED_TABLE_SYNTAX';return [pscustomobject]$result}
        $n=$p.tables.Count
        $find.Add((New-LfoG2FormalFinding 'TABLE_COUNT' $(if($n -eq $Contract.table_count){'PASS'}else{'VIOLATION'}) $Contract.table_count $n 'output'))
        if($n -eq $Contract.table_count){
            foreach($t in $p.tables){
                $ref='line:'+$t.line
                $find.Add((New-LfoG2FormalFinding 'ROW_WIDTH' $(if($t.valid_width){'PASS'}else{'VIOLATION'}) $true $t.valid_width $ref))
                if($null -ne $Contract.columns){
                    $find.Add((New-LfoG2FormalFinding 'COLUMNS' $(if($t.columns -eq $Contract.columns){'PASS'}else{'VIOLATION'}) $Contract.columns $t.columns $ref))
                }
                if($null -ne $Contract.rows){
                    $find.Add((New-LfoG2FormalFinding 'DATA_ROWS' $(if($t.rows.Count -eq $Contract.rows){'PASS'}else{'VIOLATION'}) $Contract.rows $t.rows.Count $ref))
                }
                if($null -ne $Contract.header_trailing_pipe){
                    $find.Add((New-LfoG2FormalFinding 'HEADER_TRAILING_PIPE' $(if($t.header_trailing_pipe -eq $Contract.header_trailing_pipe){'PASS'}else{'VIOLATION'}) $Contract.header_trailing_pipe $t.header_trailing_pipe $ref))
                }
                if($null -ne $Contract.alignment){
                    $want=@($Contract.alignment)-join ','
                    $got=@($t.alignment)-join ','
                    $find.Add((New-LfoG2FormalFinding 'ALIGNMENT' $(if($want -ceq $got){'PASS'}else{'VIOLATION'}) $want $got $ref))
                }
                if($null -ne $Contract.cell_words){
                    $cw=$Contract.cell_words
                    if($cw.column -isnot [int] -or $cw.column -lt 1 -or $cw.count -isnot [int] -or $cw.count -lt 0){$result.reason='INVALID_CONTRACT';return [pscustomobject]$result}
                    if($t.valid_width -and $cw.column -le $t.columns){
                        foreach($row in $t.rows){
                            $cell=$row.cells[$cw.column-1]
                            # Whitespace count is defined only for plain text (no Markdown markup).
                            if($cell -match '[\x60*_<>\[\]\\|]'){
                                $find.Add((New-LfoG2FormalFinding 'CELL_WORDS' 'ABSTAIN' $cw.count $null ('line:'+$row.line+';column:'+$cw.column)))
                            }else{
                                $count=Get-LfoG2FormalWords $cell
                                $find.Add((New-LfoG2FormalFinding 'CELL_WORDS' $(if($count -eq $cw.count){'PASS'}else{'VIOLATION'}) $cw.count $count ('line:'+$row.line+';column:'+$cw.column)))
                            }
                        }
                    }else{$find.Add((New-LfoG2FormalFinding 'CELL_WORDS' 'ABSTAIN' $cw.count $null $ref))}
                }
            }
        }
    }elseif($Contract.kind -ceq 'PLAIN_WORD_COUNT'){
        if($Contract.count -isnot [int] -or $Contract.count -lt 0){$result.reason='INVALID_CONTRACT';return [pscustomobject]$result}
        if($Text -match '[\x60*_<>\[\]\\|#]'){$result.reason='UNSUPPORTED_MARKUP';return [pscustomobject]$result}
        $n=Get-LfoG2FormalWords $Text
        $find.Add((New-LfoG2FormalFinding 'WORDS' $(if($n -eq $Contract.count){'PASS'}else{'VIOLATION'}) $Contract.count $n 'output'))
    }elseif($Contract.kind -ceq 'JSON_OBJECT_KEYS'){
        # Deliberately use native parser only as a shape check. It is not a strict RFC validator.
        if(@($Contract.keys).Count -lt 1){$result.reason='INVALID_CONTRACT';return [pscustomobject]$result}
        if($Text.Trim() -cnotmatch '^\{[\s\S]*\}$'){$find.Add((New-LfoG2FormalFinding 'JSON_OBJECT_ENVELOPE' 'VIOLATION' 'object' 'other' 'output'))}
        else{
            try{$obj=ConvertFrom-Json -InputObject $Text -ErrorAction Stop}catch{$obj=$null}
            if($null -eq $obj){$result.reason='NATIVE_JSON_PARSE_FAILED';return [pscustomobject]$result}
            $actual=@($obj.PSObject.Properties|ForEach-Object {$_.Name}|Sort-Object -CaseSensitive)-join ','
            $expected=@($Contract.keys|Sort-Object -CaseSensitive)-join ','
            $find.Add((New-LfoG2FormalFinding 'JSON_TOP_LEVEL_KEYS' $(if($actual -ceq $expected){'PASS'}else{'VIOLATION'}) $expected $actual 'output'))
        }
    }else{$result.reason='UNSUPPORTED_CONTRACT';return [pscustomobject]$result}
    $result.findings=$find.ToArray()
    if(@($result.findings|Where-Object {$_.state -ceq 'VIOLATION'}).Count -gt 0){$result.state='VIOLATION'}
    elseif(@($result.findings|Where-Object {$_.state -ceq 'ABSTAIN'}).Count -gt 0){$result.state='PARTIAL'}
    elseif($result.findings.Count -gt 0){$result.state='PASS'}
    $result.reason='EXPLICIT_CONTRACT_ONLY'
    [pscustomobject]$result
}
