[CmdletBinding()]
param(
    [ValidateSet('Unit','Replay')][string]$Mode='Unit',
    [string]$InputPath,
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-G2-Lab\P86')
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2VerifiedMathPatch.ps1')
function Assert-P86([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function New-P86Binding([string]$Text,[string]$Original,[string]$Replacement,[string]$Expected,[string]$SourceRef){
    $start=$Text.IndexOf($Original,[StringComparison]::Ordinal)
    Assert-P86 ($start -ge 0 -and $Text.IndexOf($Original,$start+1,[StringComparison]::Ordinal) -lt 0) 'Binding source must be unique'
    @{source_sha256=(Get-LfoG2PatchHash $Text);source_ref=$SourceRef;original=$Original;replacement=$Replacement;expected_value=$Expected;start=[int]$start;length=[int]$Original.Length}
}
function Test-P86{
    $n=0
    $examples=@(
        @{original='$12-19=7$';replacement='$19-12=7$';expected='7'},
        @{original='$4*5=21$';replacement='$4*5=20$';expected='20'},
        @{original='$31\%-22\%=-9\%$';replacement='$22\%-31\%=-9\%$';expected='-0.09'},
        @{original='$2*(3+4)=15$';replacement='$2*(3+4)=14$';expected='14'}
    )
    foreach($e in $examples){
        $prefix='Unchanged $2+2=4$. ';$suffix=' Unchanged $3+3=6$.'
        $draft=$prefix+$e.original+$suffix
        $b=New-P86Binding $draft $e.original $e.replacement $e.expected 'fixture:intent'
        $r=Invoke-LfoG2VerifiedMathPatch $draft $b -TrustedIntent
        Assert-P86 ($r.state -ceq 'PATCHED' -and $r.output -ceq ($prefix+$e.replacement+$suffix) -and $r.original_sha256 -ceq (Get-LfoG2PatchHash $draft)) ('Repair failed '+$r.reason);$n++
    }
    $draft='Answer: $2+3=6$.'
    $b=New-P86Binding $draft '$2+3=6$' '$2+3=5$' '5' 'fixture:intent'
    $r=Invoke-LfoG2VerifiedMathPatch $draft $null -TrustedIntent
    Assert-P86 ($r.state -ceq 'ABSTAIN' -and $r.output -ceq $draft);$n++
    $r=Invoke-LfoG2VerifiedMathPatch $draft $b
    Assert-P86 ($r.reason -ceq 'UNVERIFIED_INTENT' -and $r.output -ceq $draft);$n++
    $r=Invoke-LfoG2VerifiedMathPatch $draft $b -TrustedIntent -ProtectedScope
    Assert-P86 ($r.reason -ceq 'PROTECTED_SCOPE' -and $r.output -ceq $draft);$n++
    $r=Invoke-LfoG2VerifiedMathPatch ($draft+' ') $b -TrustedIntent
    Assert-P86 ($r.reason -ceq 'STALE_SOURCE');$n++
    $bad=$b.Clone();$bad.start++
    $r=Invoke-LfoG2VerifiedMathPatch $draft $bad -TrustedIntent
    Assert-P86 ($r.reason -ceq 'SPAN_MISMATCH');$n++
    $bad=$b.Clone();$bad.replacement='$2+3=9$'
    $r=Invoke-LfoG2VerifiedMathPatch $draft $bad -TrustedIntent
    Assert-P86 ($r.reason -ceq 'REPLACEMENT_NOT_EXACT_EQUALITY');$n++
    $bad=$b.Clone();$bad.replacement='$2+4=6$'
    $r=Invoke-LfoG2VerifiedMathPatch $draft $bad -TrustedIntent
    Assert-P86 ($r.reason -ceq 'REPLACEMENT_VALUE_MISMATCH');$n++
    $bad=$b.Clone();$bad.replacement='extra $2+3=5$'
    $r=Invoke-LfoG2VerifiedMathPatch $draft $bad -TrustedIntent
    Assert-P86 ($r.reason -ceq 'REPLACEMENT_NOT_EXACT_EQUALITY');$n++
    $correct='Answer: $2+3=5$.'
    $b=New-P86Binding $correct '$2+3=5$' '$3+2=5$' '5' 'fixture:intent'
    $r=Invoke-LfoG2VerifiedMathPatch $correct $b -TrustedIntent
    Assert-P86 ($r.reason -ceq 'NO_UNIQUE_CONTRADICTION' -and $r.output -ceq $correct);$n++
    Write-Host "UNIT PASS $n/$n"
}
Test-P86
if($Mode -ceq 'Unit'){return}
Assert-P86 (-not [string]::IsNullOrWhiteSpace($InputPath) -and (Test-Path -LiteralPath $InputPath -PathType Leaf)) 'Specify P84 results.json'
$data=Get-Content -LiteralPath $InputPath -Raw -Encoding UTF8|ConvertFrom-Json
Assert-P86 (@($data.rows).Count -eq 12) 'Expected frozen P84 replay'
$seen=@{};$rows=New-Object 'System.Collections.Generic.List[object]'
$dir=Join-Path $WorkRoot ('P86-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Force -Path $dir
foreach($c in $data.rows){
    Assert-P86 ($c.id -cmatch '^(?:W0[1-9]|K0[1-3])$' -and -not $seen.ContainsKey($c.id)) 'Unexpected or duplicate case'
    $seen[$c.id]=$true
    foreach($arm in @('A','B','C')){
        $draft=$c.$arm.answer.raw
        Assert-P86 ($draft -is [string]) 'Missing draft'
        $binding=$null
        if($c.id -ceq 'W05' -and $arm -ceq 'C'){
            # Explicit author annotation of intended signed change: AFTER minus BEFORE.
            # This is not a general natural-language intent extractor.
            $w=$c.C.witness
            Assert-P86 ($w.state -ceq 'COMPUTED' -and $w.operation -ceq 'RELATIVE_REDUCTION' -and -not [string]::IsNullOrWhiteSpace($c.C.witness_id)) 'Missing witness'
            $before=[decimal]$w.results.before_rate
            $after=[decimal]$w.results.after_rate
            $culture=[Globalization.CultureInfo]::InvariantCulture
            $old='$$20\% - 15\% = \mathbf{-5.0 \text{ percentage points}}$$'
            $change=$after-$before
            $replacement='$$'+($after*100).ToString('0.################',$culture)+'\% - '+($before*100).ToString('0.################',$culture)+'\% = \mathbf{'+($change*100).ToString('0.0################',$culture)+' \text{ percentage points}}$$'
            $binding=New-P86Binding $draft $old $replacement $change.ToString('0.########################',$culture) ('witness:'+$c.C.witness_id)
        }
        $sw=[Diagnostics.Stopwatch]::StartNew()
        $r=Invoke-LfoG2VerifiedMathPatch $draft $binding -TrustedIntent:($null -ne $binding) -ProtectedScope:($c.id -ceq 'K03')
        $sw.Stop()
        if($null -ne $binding){
            Assert-P86 ($r.state -ceq 'PATCHED') ('Annotated repair failed: '+$r.reason)
        }else{
            Assert-P86 ($r.state -ceq 'ABSTAIN' -and $r.output -ceq $draft) 'Unbound output modified'
        }
        $rows.Add([pscustomobject]@{id=$c.id;arm=$arm;ms=$sw.Elapsed.TotalMilliseconds;state=$r.state;reason=$r.reason;original_sha256=$r.original_sha256;output_sha256=$r.output_sha256;patch=$r.patch;output=$r.output})
        if($r.state -ceq 'PATCHED'){
            Write-Host ("P86 {0}/{1}; PATCHED; ms={2:N3}" -f $c.id,$arm,$sw.Elapsed.TotalMilliseconds)
            Write-Host ("  ORIGINAL "+$r.patch.original)
            Write-Host ("  REPLACEMENT "+$r.patch.replacement)
        }
    }
}
$patched=@($rows.ToArray()|Where-Object {$_.state -ceq 'PATCHED'})
$unchanged=@($rows.ToArray()|Where-Object {$_.output_sha256 -ceq $_.original_sha256})
Assert-P86 ($patched.Count -eq 1 -and $unchanged.Count -eq 35) 'Replay patch distribution'
$manifest=@{version='p86-v1';input_sha256=(Get-FileHash -LiteralPath $InputPath -Algorithm SHA256).Hash;purpose='RESEARCH';status='PROVISIONAL';binding='one manually attested W05/C intent, from existing P84 witness';model_calls=0;db_writes=0;production_writes=0;automatic_intent_extraction=$false}
[IO.File]::WriteAllText((Join-Path $dir 'results.json'),(@{manifest=$manifest;rows=$rows.ToArray()}|ConvertTo-Json -Depth 20),[Text.UTF8Encoding]::new($false))
Write-Host ("P86 REPLAY PASS; answers={0}; patched={1}; unchanged={2}; mean_ms={3:N3}; patch_ms={4:N3}; model_calls=0; db_writes=0" -f $rows.Count,$patched.Count,$unchanged.Count,($rows.ToArray()|Measure-Object ms -Average).Average,$patched[0].ms)
Write-Host "RESULTS $dir"
