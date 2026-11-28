[CmdletBinding()]
param(
    [ValidateSet('Unit','Replay')][string]$Mode='Unit',
    [string]$P76Path,[string]$P83Path,[string]$P84Path,
    [string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'),
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-G2-Lab\P88'),
    [ValidateRange(1024,65535)][int]$DbPort=19088,
    [switch]$NoDb
)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
. (Join-Path $PSScriptRoot '../../src/LfoG2PostReview.ps1')
. (Join-Path $PSScriptRoot '../../src/LfoEpistemicStore.ps1')
function Assert-P88([bool]$Condition,[string]$Message='Assertion failed'){if(-not $Condition){throw $Message}}
function New-P87Table([int]$Count,[Nullable[int]]$Columns=$null,[Nullable[int]]$Rows=$null,$CellWords=$null,$Trailing=$null,$Alignment=$null){
    @{kind='PIPE_TABLE';table_count=$Count;columns=$Columns;rows=$Rows;cell_words=$CellWords;header_trailing_pipe=$Trailing;alignment=$Alignment}
}

function Test-P88{
    $n=0
    $draft='$8-3=-5$';$hash=Get-LfoG2PostHash $draft
    $w=@{source_sha256=$hash;source_ref='fixture:bound-difference';start=[int]0;length=[int]$draft.Length;expected_value=[decimal]-5}
    $r=Invoke-LfoG2PostReview $draft 't1' $null $null $w -TrustedEnvelope
    Assert-P88 ($r.action -ceq 'REVIEW_CANDIDATE' -and $r.review_count -eq 1 -and $r.witness.state -ceq 'SUPPORTED' -and $r.conflict_count -eq 0 -and $r.aggregation.groups.Count -eq 2) 'Different invariants must not cancel';$n++
    $r=Invoke-LfoG2PostReview $draft 't1' $null $null $w -TrustedEnvelope -ProtectedScope
    Assert-P88 ($r.state -ceq 'ABSTAIN' -and $r.findings.Count -eq 0 -and $r.action -ceq 'INHIBIT');$n++
    $r=Invoke-LfoG2PostReview $draft 't1'
    Assert-P88 ($r.reason -ceq 'UNTRUSTED_ENVELOPE' -and $r.findings.Count -eq 0);$n++
    $w.source_sha256='wrong'
    $r=Invoke-LfoG2PostReview $draft 't1' $null $null $w -TrustedEnvelope
    Assert-P88 ($r.witness.state -ceq 'UNKNOWN' -and $r.review_count -eq 1);$n++
    $t=@('| a | b |','| --- | --- |','| x | y |')-join [Environment]::NewLine
    $r=Invoke-LfoG2PostReview $t 't2' (New-P87Table 1 2 2) -TrustedEnvelope
    Assert-P88 ($r.review_count -eq 1 -and $r.formal.state -ceq 'VIOLATION' -and -not $r.output_changed);$n++
    $r=Invoke-LfoG2PostReview 'Plain response.' 't3' -TrustedEnvelope
    Assert-P88 ($r.action -ceq 'INHIBIT' -and $r.state -ceq 'ABSTAIN');$n++
    $draft='$2+2=4$'
    $r=Invoke-LfoG2PostReview $draft 't4' -TrustedEnvelope
    Assert-P88 ($r.action -ceq 'NO_INTERVENTION' -and $r.review_count -eq 0);$n++
    $draft='I completed the external lookup.'
    $hash=Get-LfoG2PostHash $draft
    $claim=@{kind='SUCCESS_ASSERTION';turn_id='fixture-turn';actor='assistant';operation='lookup';target='fixture-target'}
    $runtime=@{turn_id='fixture-turn';complete=$true;events=@()}
    $b=@{source_sha256=$hash;target_ref='claim:fixture';runtime=$runtime;claim=$claim;trusted_runtime=$true;trusted_binding=$true}
    $r=Invoke-LfoG2PostReview $draft 't5' $null $b -TrustedEnvelope
    Assert-P88 ($r.runtime.state -ceq 'CONTRADICTED' -and $r.review_count -eq 1);$n++
    $runtime.complete=$false
    $r=Invoke-LfoG2PostReview $draft 't5' $null $b -TrustedEnvelope
    Assert-P88 ($r.runtime.state -ceq 'UNKNOWN' -and $r.review_count -eq 0);$n++
    $runtime.complete=$true
    $runtime.events=@(@{event_id='e1';turn_id='fixture-turn';actor='assistant';operation='lookup';target='fixture-target';status='SUCCEEDED';receipt_ref='fixture:receipt'})
    $r=Invoke-LfoG2PostReview $draft 't5' $null $b -TrustedEnvelope
    Assert-P88 ($r.runtime.state -ceq 'SUPPORTED_OPERATION' -and $r.review_count -eq 0);$n++
    $b.trusted_binding=$false
    $r=Invoke-LfoG2PostReview $draft 't5' $null $b -TrustedEnvelope
    Assert-P88 ($r.runtime.state -ceq 'UNKNOWN' -and $r.review_count -eq 0);$n++
    $f1=New-LfoG2PostFinding 't6' 'same' 'same' 'src1' 'a' 'v1' 'SUPPORTED' 'VERIFIED'
    $f2=New-LfoG2PostFinding 't6' 'same' 'same' 'src2' 'b' 'v1' 'CONTRADICTED' 'VERIFIED'
    $g=Merge-LfoG2Findings 't6' @($f1,$f2,$f1) -TrustedEnvelope
    Assert-P88 ($g.groups.Count -eq 1 -and $g.groups[0].state -ceq 'CONFLICT' -and $g.groups[0].eligibility -ceq 'INHIBIT' -and $g.duplicate_count -eq 1);$n++
    $f2.status='PROVISIONAL'
    $g=Merge-LfoG2Findings 't6' @($f1,$f2) -TrustedEnvelope
    Assert-P88 ($g.groups[0].state -ceq 'SUPPORTED' -and $g.groups[0].eligibility -ceq 'INHIBIT');$n++
    $f2.scope_id='other'
    $g=Merge-LfoG2Findings 't6' @($f1,$f2) -TrustedEnvelope
    Assert-P88 ($g.state -ceq 'ABSTAIN' -and $g.groups.Count -eq 0);$n++
    Write-Host "UNIT PASS $n/$n"
}
Test-P88
if($Mode -ceq 'Unit'){return}
foreach($path in @($P76Path,$P83Path,$P84Path)){Assert-P88 (-not [string]::IsNullOrWhiteSpace($path) -and (Test-Path -LiteralPath $path -PathType Leaf)) 'Specify all three frozen results paths'}
$p76=Get-Content -LiteralPath $P76Path -Raw -Encoding UTF8|ConvertFrom-Json
$p83=Get-Content -LiteralPath $P83Path -Raw -Encoding UTF8|ConvertFrom-Json
$p84=Get-Content -LiteralPath $P84Path -Raw -Encoding UTF8|ConvertFrom-Json
Assert-P88 (@($p76.rows).Count -eq 16 -and @($p83.rows).Count -eq 12 -and @($p84.rows).Count -eq 12) 'Unexpected frozen corpus size'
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

$run=[guid]::NewGuid().ToString('N')
$dir=Join-Path $WorkRoot ('P88-'+$run)
$null=New-Item -ItemType Directory -Force -Path $dir
$utf8=New-Object Text.UTF8Encoding($false)
$proc=$null;$conn=$null;$rows=New-Object 'System.Collections.Generic.List[object]'
try{
    if(-not $NoDb){
        $install=Get-Content -LiteralPath (Join-Path $InstallRoot 'config\install-state.json') -Raw -Encoding UTF8|ConvertFrom-Json
        $exe=[string]$install.SurrealDB.Executable
        Assert-P88 (Test-Path -LiteralPath $exe -PathType Leaf) 'Installed SurrealDB executable missing'
        $listener=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,$DbPort)
        try{$listener.Start()}finally{$listener.Stop()}
        $rootPass=[guid]::NewGuid().ToString('N')+[guid]::NewGuid().ToString('N')
        $runPass=[guid]::NewGuid().ToString('N')+[guid]::NewGuid().ToString('N')
        $root=[pscredential]::new('g2_lab_root',(ConvertTo-SecureString $rootPass -AsPlainText -Force))
        $runtimeCred=[pscredential]::new('g2_lab_runtime',(ConvertTo-SecureString $runPass -AsPlainText -Force))
        $root|Export-Clixml -LiteralPath (Join-Path $dir 'bootstrap.credential.xml')
        $runtimeCred|Export-Clixml -LiteralPath (Join-Path $dir 'runtime.credential.xml')
        $oldU=$env:SURREAL_USER;$oldP=$env:SURREAL_PASS
        $dbPath='rocksdb://'+(Join-Path $dir 'post-research.db').Replace('\','/')
        $endpoint='http://127.0.0.1:'+$DbPort
        try{
            $env:SURREAL_USER=$root.UserName;$env:SURREAL_PASS=$rootPass
            $argLine='start --bind 127.0.0.1:'+$DbPort+' --query-timeout 3s --deny-guests --deny-scripting --deny-net --log info "'+$dbPath+'"'
            $proc=Start-Process -FilePath $exe -ArgumentList $argLine -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $dir 'surreal.stdout.log') -RedirectStandardError (Join-Path $dir 'surreal.stderr.log')
        }finally{$env:SURREAL_USER=$oldU;$env:SURREAL_PASS=$oldP}
        $ready=$false
        for($i=0;$i -lt 60;$i++){if($proc.HasExited){throw 'Isolated SurrealDB exited'};try{$null=Invoke-RestMethod ($endpoint+'/version') -TimeoutSec 2;$ready=$true;break}catch{Start-Sleep -Milliseconds 500}}
        Assert-P88 $ready 'Isolated DB not ready'
        $bootstrap=New-LfoEpistemicConnection -Endpoint $endpoint -Credential $root -Bootstrap
        $null=Invoke-LfoEpistemicQuery $bootstrap 'DEFINE NAMESPACE IF NOT EXISTS lfo; USE NS lfo; DEFINE DATABASE IF NOT EXISTS epistemic;'
        $null=Invoke-LfoEpistemicQuery $bootstrap ('DEFINE TABLE g2_post_research SCHEMALESS; DEFINE USER g2_lab_runtime ON DATABASE PASSWORD '''+$runPass+''' ROLES EDITOR;')
        $conn=New-LfoEpistemicConnection -Endpoint $endpoint -Credential $runtimeCred
    }
    foreach($spec in @(
        @{name='P76';data=$p76;contracts=$c76;arms=@('base','shaped')},
        @{name='P83';data=$p83;contracts=$c83;arms=@('A','B','C','D')},
        @{name='P84';data=$p84;contracts=@{};arms=@('A','B','C')}
    )){
        $seen=@{}
        foreach($c in $spec.data.rows){
            Assert-P88 (-not $seen.ContainsKey($c.id)) 'Duplicate case';$seen[$c.id]=$true
            foreach($arm in $spec.arms){
                $a=if($spec.name -ceq 'P76'){$c.$arm}else{$c.$arm.answer}
                Assert-P88 ($a.raw -is [string]) 'Missing raw response'
                $text=$a.raw;$scope=$spec.name+':'+$c.id+':'+$arm
                $w=$null
                if($spec.name -ceq 'P84' -and $c.id -ceq 'W05' -and $arm -ceq 'C'){
                    $old='$$20\% - 15\% = \mathbf{-5.0 \text{ percentage points}}$$'
                    $start=$text.IndexOf($old,[StringComparison]::Ordinal)
                    Assert-P88 ($start -ge 0 -and $text.IndexOf($old,$start+1,[StringComparison]::Ordinal) -lt 0 -and $c.C.witness.state -ceq 'COMPUTED') 'Missing annotated witness binding'
                    $w=@{source_sha256=(Get-LfoG2PostHash $text);source_ref=('witness:'+$c.C.witness_id);start=[int]$start;length=[int]$old.Length;expected_value=([decimal]$c.C.witness.results.after_rate-[decimal]$c.C.witness.results.before_rate)}
                }
                $protected=($spec.name -ceq 'P84' -and $c.id -ceq 'K03')
                $sw=[Diagnostics.Stopwatch]::StartNew()
                $r=Invoke-LfoG2PostReview $text $scope $spec.contracts[$c.id] $null $w -TrustedEnvelope -ProtectedScope:$protected
                $sw.Stop()
                Assert-P88 (-not $r.output_changed) 'Unexpected edit'
                # No raw response, raw excerpts, credentials or runtime source text in database.
                # Encode opaque identifiers and payload to avoid RPC interpretation of colon-rich IDs
                # or JSON-looking strings. Preserve original scope inside lossless payload.
                $payload=[ordered]@{scope=$scope;findings=$r.findings;groups=$r.aggregation.groups;action=$r.action;state=$r.state;reason=$r.reason;complete=$a.complete}
                $json=$payload|ConvertTo-Json -Depth 20 -Compress
                $wirePayload='b64_'+[Convert]::ToBase64String($utf8.GetBytes($json))
                $record=@{run_id=('run_'+$run);scope_id=('scope_'+(Get-LfoG2PostHash $scope));source_sha256=$r.source_sha256;contract=$r.contract;purpose='RESEARCH';status='PROVISIONAL';payload_sha256=(Get-LfoG2PostHash $json);payload_b64=$wirePayload;encoding='UTF8_BASE64_V1'}
                $dbMs=$null
                if($null -ne $conn){
                    $key=Get-LfoG2PostHash ($run+':'+$scope)
                    $clock=[Diagnostics.Stopwatch]::StartNew()
                    $db=Invoke-LfoEpistemicQuery $conn 'CREATE ONLY type::record("g2_post_research",$key) CONTENT $row RETURN AFTER;' @{key=$key;row=$record}
                    $clock.Stop();$dbMs=$clock.Elapsed.TotalMilliseconds
                    $items=@($db[0].result)
                    if($items.Count -ne 1 -or $null -eq $items[0]){
                        throw ("DB roundtrip shape mismatch at {0}; statements={1}; result_count={2}" -f $scope,@($db).Count,$items.Count)
                    }
                    $saved=$items[0]
                    $mismatches=New-Object 'System.Collections.Generic.List[string]'
                    foreach($field in @('run_id','scope_id','source_sha256','contract','purpose','status','payload_sha256','payload_b64','encoding')){
                        $got=$saved.$field;$want=$record[$field]
                        if($got -isnot [string] -or $got -cne $want){
                            $type=if($null -eq $got){'NULL'}else{$got.GetType().FullName}
                            $length=if($got -is [string]){$got.Length}else{-1}
                            $actualHash=if($got -is [string]){Get-LfoG2PostHash $got}else{'NA'}
                            $mismatches.Add(('{0}: type={1}; actual_length={2}; expected_length={3}; actual_sha256={4}; expected_sha256={5}' -f $field,$type,$length,$want.Length,$actualHash,(Get-LfoG2PostHash $want)))
                        }
                    }
                    if($mismatches.Count -gt 0){throw ('DB roundtrip mismatch at '+$scope+[Environment]::NewLine+($mismatches.ToArray()-join [Environment]::NewLine))}
                    $decoded=$utf8.GetString([Convert]::FromBase64String($saved.payload_b64.Substring(4)))
                    Assert-P88 ($decoded -ceq $json -and (Get-LfoG2PostHash $decoded) -ceq $saved.payload_sha256) ('Decoded payload integrity mismatch at '+$scope)
                }
                $rows.Add([pscustomobject]@{scope=$scope;source_sha256=$r.source_sha256;complete=$a.complete;cpu_ms=$sw.Elapsed.TotalMilliseconds;db_ms=$dbMs;review=$r})
                if($r.review_count -gt 0){Write-Host ("P88 {0}; review={1}; conflicts={2}; CPU={3:N3} ms; DB={4:N3} ms" -f $scope,$r.review_count,$r.conflict_count,$sw.Elapsed.TotalMilliseconds,$dbMs)}
            }
        }
        foreach($id in $spec.contracts.Keys){Assert-P88 ($seen.ContainsKey($id)) ('Missing bound case '+$id)}
    }
    Assert-P88 ($rows.Count -eq 116) 'Replay distribution'
    $count=0
    if($null -ne $conn){$q=Invoke-LfoEpistemicQuery $conn 'SELECT count() AS n FROM g2_post_research GROUP ALL;';$count=[int]$q[0].result[0].n;Assert-P88 ($count -eq 116) 'DB count mismatch'}
    $summary=[ordered]@{answers=$rows.Count;review_answers=@($rows|Where-Object {$_.review.review_count -gt 0}).Count;review_groups=($rows|ForEach-Object {$_.review.review_count}|Measure-Object -Sum).Sum;conflict_groups=($rows|ForEach-Object {$_.review.conflict_count}|Measure-Object -Sum).Sum;cpu_mean_ms=($rows|Measure-Object cpu_ms -Average).Average;db_mean_ms=$(if($count -gt 0){($rows|Measure-Object db_ms -Average).Average}else{$null});db_records=$count;model_calls=0;patches=0;production_writes=0}
    $manifest=[ordered]@{version='p88-v1.1';purpose='RESEARCH';status='PROVISIONAL';p76_sha256=(Get-FileHash -LiteralPath $P76Path -Algorithm SHA256).Hash;p83_sha256=(Get-FileHash -LiteralPath $P83Path -Algorithm SHA256).Hash;p84_sha256=(Get-FileHash -LiteralPath $P84Path -Algorithm SHA256).Hash;runtime='synthetic unit only';witness='one explicit W05/C RHS binding';formal='P87 frozen contracts';arithmetic='local displayed equality, not semantic assertion';db='isolated research records; UTF8_BASE64_V1 payload; hashed scope ID';automatic_patch=$false}
    [IO.File]::WriteAllText((Join-Path $dir 'results.json'),(@{manifest=$manifest;summary=$summary;rows=$rows.ToArray()}|ConvertTo-Json -Depth 25),$utf8)
    Write-Host ('P88 REPLAY PASS '+($summary|ConvertTo-Json -Compress))
    Write-Host "RESULTS $dir"
}finally{
    if($null -ne $proc -and -not $proc.HasExited){Stop-Process -Id $proc.Id -ErrorAction SilentlyContinue}
    $rootPass=$null;$runPass=$null
}
