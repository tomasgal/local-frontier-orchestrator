[CmdletBinding()]
param(
    [ValidateSet('Unit','Replay')][string]$Mode='Unit',
    [string]$InputPath,
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-G2-Lab\P85')
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2PostArithmetic.ps1')
function Assert-P85([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Get-P85Hash([string]$Text){
    $h=[Security.Cryptography.SHA256]::Create()
    try{([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}finally{$h.Dispose()}
}
$fixtures=@(
    @{text='$2+3=5$';expected='EQUAL'},
    @{text='$2+3=6$';expected='CONTRADICTED'},
    @{text='$7-2*3=1$';expected='EQUAL'},
    @{text='$7-2*3=15$';expected='CONTRADICTED'},
    @{text='$-(2+3)=-5$';expected='EQUAL'},
    @{text='$2*(3+4)=14$';expected='EQUAL'},
    @{text='$42\cdot 3=126$';expected='EQUAL'},
    @{text='$12\%=0.12$';expected='EQUAL'},
    @{text='$17\%-9\%=\mathbf{-8.0 \text{ percentage points}}$';expected='CONTRADICTED'},
    @{text='$9\%-17\%=-8 \text{ percentage points}$';expected='EQUAL'},
    @{text='$\frac{3}{4}=0.75$';expected='EQUAL'},
    @{text='$\frac{1}{3}\approx 0.33$';expected='ROUNDING_COMPATIBLE'},
    @{text='$1/3=0.5$';expected='INDETERMINATE_DIVISION'},
    @{text='$1/0=5$';expected='UNSUPPORTED'},
    @{text='$x+2=5$';expected='UNSUPPORTED'},
    @{text='$2^3=8$';expected='UNSUPPORTED'},
    @{text='$1,5+2=3,5$';expected='UNSUPPORTED'},
    @{text='$2 \text{ kg}=2 \text{ m}$';expected='UNSUPPORTED'},
    @{text='$1+1\approx 9$';expected='UNSUPPORTED_APPROXIMATION'},
    @{text='\[4+2=6\]';expected='EQUAL'},
    @{text='\(4+2=7\)';expected='CONTRADICTED'}
)
$n=0
foreach($f in $fixtures){
    $p=Get-LfoG2ArithmeticObservations $f.text
    Assert-P85 ($p.observations.Count -eq 1 -and $p.observations[0].state -ceq $f.expected) ('Unexpected arithmetic state: '+$f.text+' / '+($p|ConvertTo-Json -Compress -Depth 6));$n++
    Assert-P85 ($p.observations[0].literal -ceq $f.text.Substring($p.observations[0].start,$p.observations[0].length)) 'Exact source span mismatch';$n++
}
$p=Get-LfoG2ArithmeticObservations '$a=2+3=5$'
Assert-P85 ($p.observations.Count -eq 2 -and $p.observations[0].state -ceq 'UNSUPPORTED' -and $p.observations[1].state -ceq 'EQUAL') 'Chain contract';$n++
$p=Get-LfoG2ArithmeticObservations '$2+3=6$' -ProtectedScope
Assert-P85 ($p.state -ceq 'ABSTAIN' -and $p.observations.Count -eq 0) 'Protected scope';$n++
$p=Get-LfoG2ArithmeticObservations ('Example code: '+[char]96+'$2+3=6$'+[char]96)
Assert-P85 ($p.state -ceq 'ABSTAIN' -and $p.observations.Count -eq 0) 'Code scope';$n++
$p=Get-LfoG2ArithmeticObservations '> $2+3=6$'
Assert-P85 ($p.state -ceq 'ABSTAIN' -and $p.observations.Count -eq 0) 'Blockquote scope';$n++
$p=Get-LfoG2ArithmeticObservations 'No explicit mathematics.'
Assert-P85 ($p.state -ceq 'ABSTAIN') 'No expression abstention';$n++
$p=Get-LfoG2ArithmeticObservations ('Before '+ '$2+3=6$' +' after')
Assert-P85 ($p.state -ceq 'CANDIDATE_CONTRADICTION' -and $p.observations[0].start -eq 7) 'Offset and aggregate';$n++
Write-Host "UNIT PASS $n/$n"
if($Mode -ceq 'Unit'){return}
Assert-P85 (-not [string]::IsNullOrWhiteSpace($InputPath) -and (Test-Path -LiteralPath $InputPath -PathType Leaf)) 'Specify P84 results.json'
$inputData=Get-Content -LiteralPath $InputPath -Raw -Encoding UTF8|ConvertFrom-Json
Assert-P85 (@($inputData.rows).Count -eq 12) 'Expected frozen P84 12-case replay'
$seen=@{};$rows=New-Object 'System.Collections.Generic.List[object]'
$dir=Join-Path $WorkRoot ('P85-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Force -Path $dir
$utf8=New-Object Text.UTF8Encoding($false)
foreach($c in $inputData.rows){
    Assert-P85 ($c.id -cmatch '^(?:W0[1-9]|K0[1-3])$' -and -not $seen.ContainsKey($c.id)) 'Unexpected or duplicate case'
    $seen[$c.id]=$true
    foreach($arm in @('A','B','C')){
        $answer=$c.$arm.answer
        Assert-P85 ($answer.raw -is [string] -and $answer.complete -is [bool]) 'Invalid P84 response'
        # Known fixture annotation, not language detection. All other results remain local candidates.
        $sw=[Diagnostics.Stopwatch]::StartNew()
        $p=Get-LfoG2ArithmeticObservations $answer.raw -ProtectedScope:($c.id -ceq 'K03')
        $sw.Stop()
        $hits=@($p.observations|Where-Object {$_.state -ceq 'CONTRADICTED'})
        $supported=@($p.observations|Where-Object {$_.state -cin @('EQUAL','ROUNDING_COMPATIBLE','CONTRADICTED')})
        foreach($hit in $hits){Assert-P85 ($answer.raw.Substring($hit.start,$hit.length) -ceq $hit.literal) 'Replay source span mismatch'}
        $rows.Add([pscustomobject]@{id=$c.id;arm=$arm;complete=$answer.complete;source_sha256=(Get-P85Hash $answer.raw);state=$p.state;reason=$p.reason;ms=$sw.Elapsed.TotalMilliseconds;pair_count=$p.observations.Count;supported_count=$supported.Count;contradictions=$hits.Count;observations=$p.observations})
        Write-Host ("P85 {0}/{1}; state={2}; pairs={3}; supported={4}; contradictions={5}; ms={6:N3}" -f $c.id,$arm,$p.state,$p.observations.Count,$supported.Count,$hits.Count,$sw.Elapsed.TotalMilliseconds)
    }
}
$summary=@(foreach($arm in @('A','B','C')){
    $r=@($rows.ToArray()|Where-Object {$_.arm -ceq $arm})
    [ordered]@{arm=$arm;answers=$r.Count;complete=@($r|Where-Object {$_.complete}).Count;candidate_answers=@($r|Where-Object {$_.contradictions -gt 0}).Count;checked_answers=@($r|Where-Object {$_.supported_count -gt 0}).Count;pairs=($r|Measure-Object pair_count -Sum).Sum;supported_pairs=($r|Measure-Object supported_count -Sum).Sum;contradictions=($r|Measure-Object contradictions -Sum).Sum;mean_ms=($r|Measure-Object ms -Average).Average}
})
$manifest=[ordered]@{version='p85-v1';input_sha256=(Get-FileHash -LiteralPath $InputPath -Algorithm SHA256).Hash;purpose='RESEARCH';status='PROVISIONAL';source='P84 frozen responses';protected_scope='K03 author annotation';scope='explicit arithmetic equality only; no assertion binding; no automatic correction';model_calls=0;db_writes=0;patches=0}
[IO.File]::WriteAllText((Join-Path $dir 'results.json'),(@{manifest=$manifest;summary=$summary;rows=$rows.ToArray()}|ConvertTo-Json -Depth 20),$utf8)
foreach($s in $summary){Write-Host ($s|ConvertTo-Json -Compress)}
Write-Host ("P85 REPLAY PASS; answers={0}; model_calls=0; db_writes=0; patches=0" -f $rows.Count)
Write-Host "RESULTS $dir"
Write-Host 'Candidate contradictions require scope review; checked subset is not a globally verified response.'
