[CmdletBinding()]
param(
    [ValidateSet('Unit','Replay')][string]$Mode='Unit',
    [string]$P76Path,
    [string]$P83Path,
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-G2-Lab\P87')
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2FormalOutput.ps1')
function Assert-P87([bool]$Condition,[string]$Message='Assertion failed'){if(-not $Condition){throw $Message}}
function New-P87Table([int]$Count,[Nullable[int]]$Columns=$null,[Nullable[int]]$Rows=$null,$CellWords=$null,$Trailing=$null,$Alignment=$null){
    @{kind='PIPE_TABLE';table_count=$Count;columns=$Columns;rows=$Rows;cell_words=$CellWords;header_trailing_pipe=$Trailing;alignment=$Alignment}
}
function Test-P87{
    $nl=[Environment]::NewLine
    $t=@('| a | b | c |','| :--- | ---: | :---: |','| x | 1 | one two |','| y | 2 | three four |')-join $nl
    $good=New-P87Table 1 3 2 @{column=3;count=2} $true @('LEFT','RIGHT','CENTER')
    $r=Test-LfoG2FormalContract $t $good -TrustedContract
    Assert-P87 ($r.state -ceq 'PASS' -and $r.findings.Count -eq 8) 'Full contract';$n=1
    $r=Test-LfoG2FormalContract $t (New-P87Table 1 3 2 @{column=3;count=3}) -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION' -and @($r.findings|Where-Object {$_.check -ceq 'CELL_WORDS' -and $_.actual -eq 2 -and $_.state -ceq 'VIOLATION'}).Count -eq 2) 'Count violations';$n++
    $r=Test-LfoG2FormalContract $t (New-P87Table 1 4 2) -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION' -and @($r.findings|Where-Object {$_.check -ceq 'COLUMNS' -and $_.actual -eq 3}).Count -eq 1) 'Width';$n++
    $r=Test-LfoG2FormalContract $t (New-P87Table 1 3 3) -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION') 'Data rows';$n++
    $r=Test-LfoG2FormalContract ($t+$nl+$nl+'Heading'+$nl+$nl+$t) (New-P87Table 2 3 2) -TrustedContract
    Assert-P87 ($r.state -ceq 'PASS') 'Two tables';$n++
    $r=Test-LfoG2FormalContract ($t+$nl+$nl+$t) $good -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION' -and $r.findings[0].actual -eq 2) 'Extra table';$n++
    $missing=$t.Replace('| a | b | c |','| a | b | c')
    $r=Test-LfoG2FormalContract $missing (New-P87Table 1 3 2 $null $false) -TrustedContract
    Assert-P87 ($r.state -ceq 'PASS') 'Optional trailing delimiter';$n++
    $r=Test-LfoG2FormalContract $missing $good -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION') 'Required trailing delimiter';$n++
    $r=Test-LfoG2FormalContract $t (New-P87Table 1 3 2 $null $null @('RIGHT','LEFT','CENTER')) -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION') 'Alignment';$n++
    $bad=$t.Replace('| y | 2 | three four |','| y | 2 |')
    $r=Test-LfoG2FormalContract $bad $good -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION' -and @($r.findings|Where-Object {$_.check -ceq 'ROW_WIDTH' -and $_.state -ceq 'VIOLATION'}).Count -eq 1) 'Ragged rows';$n++
    $mark=$t.Replace('one two','**one two**')
    $r=Test-LfoG2FormalContract $mark $good -TrustedContract
    Assert-P87 ($r.state -ceq 'PARTIAL') 'Formatted cell abstention';$n++
    $esc=$t.Replace('one two','one \| two')
    $r=Test-LfoG2FormalContract $esc $good -TrustedContract
    Assert-P87 ($r.state -ceq 'ABSTAIN') 'Escaped delimiter abstention';$n++
    $fence=([string][char]96)*3
    $r=Test-LfoG2FormalContract ($fence+$nl+$t+$nl+$fence) $good -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION' -and $r.findings[0].actual -eq 0) 'Fenced table not rendered';$n++
    $r=Test-LfoG2FormalContract ($fence+$nl+$t) $good -TrustedContract
    Assert-P87 ($r.state -ceq 'ABSTAIN') 'Unclosed fence';$n++
    $r=Test-LfoG2FormalContract $t $good
    Assert-P87 ($r.state -ceq 'ABSTAIN') 'Untrusted';$n++
    $r=Test-LfoG2FormalContract $t $good -TrustedContract -ProtectedScope
    Assert-P87 ($r.state -ceq 'ABSTAIN' -and $r.reason -ceq 'PROTECTED_SCOPE') 'Protected';$n++
    $r=Test-LfoG2FormalContract 'One two three.' @{kind='PLAIN_WORD_COUNT';count=3} -TrustedContract
    Assert-P87 ($r.state -ceq 'PASS') 'Plain words';$n++
    $r=Test-LfoG2FormalContract 'One two three.' @{kind='PLAIN_WORD_COUNT';count=4} -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION') 'Plain mismatch';$n++
    $r=Test-LfoG2FormalContract '**One** two' @{kind='PLAIN_WORD_COUNT';count=2} -TrustedContract
    Assert-P87 ($r.state -ceq 'ABSTAIN') 'Plain markup';$n++
    $r=Test-LfoG2FormalContract '{"b":1,"a":2}' @{kind='JSON_OBJECT_KEYS';keys=@('a','b')} -TrustedContract
    Assert-P87 ($r.state -ceq 'PASS') 'JSON keys';$n++
    $r=Test-LfoG2FormalContract '{"a":1,"c":2}' @{kind='JSON_OBJECT_KEYS';keys=@('a','b')} -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION') 'JSON wrong keys';$n++
    $r=Test-LfoG2FormalContract '[1,2]' @{kind='JSON_OBJECT_KEYS';keys=@('a','b')} -TrustedContract
    Assert-P87 ($r.state -ceq 'VIOLATION') 'JSON envelope';$n++
    Write-Host "UNIT PASS $n/$n"
}
Test-P87
if($Mode -ceq 'Unit'){return}
Assert-P87 ((Test-Path -LiteralPath $P76Path -PathType Leaf) -and (Test-Path -LiteralPath $P83Path -PathType Leaf)) 'Specify both frozen results paths'
$p76=Get-Content -LiteralPath $P76Path -Raw -Encoding UTF8|ConvertFrom-Json
$p83=Get-Content -LiteralPath $P83Path -Raw -Encoding UTF8|ConvertFrom-Json
Assert-P87 (@($p76.rows).Count -eq 16 -and @($p83.rows).Count -eq 12) 'Unexpected frozen corpus size'
# Explicit researcher bindings, based on the original user tasks, not inferred from outputs.
# Five bias explanations: the comparative table is checked for five data rows only;
# this is NOT proof that there are five distinct, correct explanations.
$c76=@{
    '19aa3c15dcc34a12'=(New-P87Table 2)
    '2081adb0ef926360'=(New-P87Table 1 3)
    '49345e7b6d1b2e26'=(New-P87Table 1 3 $null $null $null @('LEFT','RIGHT','CENTER'))
    '4a2a8cb95fbe794f'=(New-P87Table 1 3 2 @{column=3;count=60} $false)
}
$c83=@{
    '2b8ccb7043097074'=(New-P87Table 1 3 2 @{column=3;count=60})
    '392e91d5c779abce'=(New-P87Table 1 8 3)
    '472ea5e65a913bcb'=(New-P87Table 1 $null 5)
}
$rows=New-Object 'System.Collections.Generic.List[object]'
foreach($spec in @(
    @{name='P76';data=$p76;contracts=$c76;arms=@('base','shaped')},
    @{name='P83';data=$p83;contracts=$c83;arms=@('A','B','C','D')}
)){
    $seen=@{}
    foreach($c in $spec.data.rows){
        Assert-P87 (-not $seen.ContainsKey($c.id)) 'Duplicate case'
        $seen[$c.id]=$true
        $contract=$spec.contracts[$c.id]
        foreach($arm in $spec.arms){
            $a=if($spec.name -ceq 'P76'){$c.$arm}else{$c.$arm.answer}
            Assert-P87 ($a.raw -is [string]) 'Missing raw response'
            $sw=[Diagnostics.Stopwatch]::StartNew()
            $r=Test-LfoG2FormalContract $a.raw $contract -TrustedContract:($null -ne $contract)
            $sw.Stop()
            $rows.Add([pscustomobject]@{corpus=$spec.name;id=$c.id;arm=$arm;bound=($null -ne $contract);complete=$a.complete;state=$r.state;reason=$r.reason;ms=$sw.Elapsed.TotalMilliseconds;findings=$r.findings})
            if($null -ne $contract){
                Write-Host ("P87 {0}/{1}/{2}; {3}; ms={4:N3}" -f $spec.name,$c.id,$arm,$r.state,$sw.Elapsed.TotalMilliseconds)
                foreach($f in $r.findings){if($f.state -cne 'PASS'){Write-Host ('  '+($f|ConvertTo-Json -Compress -Depth 5))}}
            }
        }
    }
    foreach($id in $spec.contracts.Keys){Assert-P87 ($seen.ContainsKey($id)) ('Missing bound case '+$id)}
}
$bound=@($rows.ToArray()|Where-Object {$_.bound})
$unbound=@($rows.ToArray()|Where-Object {-not $_.bound})
Assert-P87 ($rows.Count -eq 80 -and $bound.Count -eq 20 -and $unbound.Count -eq 60) 'Replay distribution'
Assert-P87 (@($unbound|Where-Object {$_.state -cne 'ABSTAIN'}).Count -eq 0) 'Unbound intervention'
$dir=Join-Path $WorkRoot ('P87-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Force -Path $dir
$summary=[ordered]@{answers=$rows.Count;bound=$bound.Count;unbound=$unbound.Count;pass=@($bound|Where-Object {$_.state -ceq 'PASS'}).Count;violation=@($bound|Where-Object {$_.state -ceq 'VIOLATION'}).Count;partial=@($bound|Where-Object {$_.state -ceq 'PARTIAL'}).Count;abstain=@($bound|Where-Object {$_.state -ceq 'ABSTAIN'}).Count;bound_mean_ms=($bound|Measure-Object ms -Average).Average;model_calls=0;db_writes=0;patches=0}
$manifest=[ordered]@{version='p87-v1';purpose='RESEARCH';status='PROVISIONAL';p76_sha256=(Get-FileHash -LiteralPath $P76Path -Algorithm SHA256).Hash;p83_sha256=(Get-FileHash -LiteralPath $P83Path -Algorithm SHA256).Hash;binding='researcher-attested subset';word_policy='whitespace-delimited plain cell tokens';scope='restricted rendered pipe-table structures; JSON shape and plain words unit only; no automatic semantic extraction or patch';contracts_p76=$c76;contracts_p83=$c83}
[IO.File]::WriteAllText((Join-Path $dir 'results.json'),(@{manifest=$manifest;summary=$summary;rows=$rows.ToArray()}|ConvertTo-Json -Depth 20),[Text.UTF8Encoding]::new($false))
Write-Host ('P87 REPLAY PASS '+($summary|ConvertTo-Json -Compress))
Write-Host "RESULTS $dir"
