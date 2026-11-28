# P106: bounded independent binding cross-check inside the existing D2b interpretation call.
. (Join-Path $PSScriptRoot 'LfoG2DeferredOutput.ps1')

function Convert-LfoG2ReviewJson {
    param([string]$Raw,[string[]]$Names)
    # Audit raw property names before ConvertFrom-Json can collapse duplicate keys.
    # Schema permits only a root object and one nested object, no arrays.
    $lex=[regex]::Matches($Raw,'"(?:\\.|[^"\\])*"|[{}\[\]:,]')
    $stack=New-Object 'System.Collections.Generic.List[object]'
    $roots=New-Object 'System.Collections.Generic.List[string]'
    $normalized=$false
    for($i=0;$i -lt $lex.Count;$i++){
        $v=$lex[$i].Value
        if($v -ceq '{'){
            if($stack.Count -ge 2){throw 'JSON_DEPTH'}
            $stack.Add([Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase))
        }elseif($v -ceq '}'){
            if($stack.Count -lt 1){throw 'JSON_STRUCTURE'}
            $stack.RemoveAt($stack.Count-1)
        }elseif($v -cin @('[',']')){throw 'JSON_ARRAY_NOT_ALLOWED'}
        elseif($v.StartsWith('"') -and $i+1 -lt $lex.Count -and $lex[$i+1].Value -ceq ':'){
            if($stack.Count -lt 1){throw 'JSON_STRUCTURE'}
            $key=(ConvertFrom-Json -InputObject ('{"v":'+$v+'}') -ErrorAction Stop).v
            if($key -isnot [string]){throw 'JSON_KEY_TYPE'}
            $canonical=$key
            if($stack.Count -eq 1){
                $canonical=$key.Trim([char[]]@([char]32,[char]9))
                if($key -cne $canonical){$normalized=$true}
                if($canonical -cnotin $Names){throw 'UNKNOWN_ROOT_KEY'}
                $roots.Add($canonical)
            }
            if(!$stack[$stack.Count-1].Add($canonical)){throw 'DUPLICATE_OR_COLLIDING_KEY'}
        }
    }
    if($stack.Count -ne 0 -or $roots.Count -ne $Names.Count){throw 'INVALID_SCHEMA'}
    $p=ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
    if($null -eq $p -or $p -isnot [pscustomobject] -or @($p.PSObject.Properties).Count -ne $Names.Count){throw 'INVALID_SCHEMA'}
    $out=[ordered]@{}
    foreach($prop in $p.PSObject.Properties){
        $k=$prop.Name.Trim([char[]]@([char]32,[char]9))
        if($k -cnotin $Names -or $out.Contains($k)){throw 'INVALID_SCHEMA'}
        $out[$k]=$prop.Value
    }
    [pscustomobject]@{value=[pscustomobject]$out;normalized=$normalized}
}

function New-LfoG2DeferredReviewPacket {
    param($Base,[string[]]$Evidence)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $tokens=@(Get-LfoG2ApplicabilityTokens $Evidence)
    $records=@(for($i=0;$i -lt $Evidence.Count;$i++){
        $values=[ordered]@{}
        foreach($t in ($tokens|Where-Object source_index -eq $i)){$values[$t.id]=$t.literal}
        [ordered]@{id=('e'+$i);text=$Evidence[$i];values=$values}
    })
    # Hide upstream operation and binding map. Conditional outcome stays visible for interpretation.
    # This is not a blind independent reasoner: the model can infer the operation from the outcome.
    $payload=[ordered]@{request=$Base.request;records=$records;computed=$Base.payload.candidate.computed;note='Conditional arithmetic; rate/mass/bound values are proportions. Independently identify the requested operation and evidence references.'}
    $sw.Stop()
    [pscustomobject]@{payload=$payload;ms=$sw.Elapsed.TotalMilliseconds}
}

function Complete-LfoG2ReviewedOutput {
    param($Base,[string[]]$Evidence,$Original,[string]$Raw,[bool]$Complete)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';reason='INVALID_REVIEW';release=$false;status=$null;source=$null;quote=$null;objection=$null;reference_valid=$false;data=$null;data_sha256=$null;interpretation=$null;output=$null;semantic_trust='UNVERIFIED';production_enabled=$false;allowed_route='D3';normalized_keys=$false;binding_conflict=$false;review_decision=$null;mismatches=@();ms=0}
    try{
        if(!(Test-LfoG2DeferredDraft $Raw $Complete)){throw 'INCOMPLETE_OR_INVALID_DRAFT'}
        $a=Convert-LfoG2ReviewJson $Raw @('status','source','quote','reason','interpretation','review_operation','review_bindings')
        $r.normalized_keys=$a.normalized;$p=$a.value
        if($p.review_operation -isnot [string] -or $p.review_bindings -isnot [pscustomobject]){throw 'INVALID_REVIEW_BINDINGS'}
        $core=[ordered]@{}
        foreach($k in @('status','source','quote','reason','interpretation')){$core[$k]=$p.PSObject.Properties[$k].Value}
        $d=Complete-LfoG2DeferredOutput $Base ($core|ConvertTo-Json -Depth 8 -Compress) $true 'DEFERRED'
        if($d.state -ceq 'INVALID'){throw $d.reason}
        foreach($k in @('state','reason','release','status','source','quote','objection','reference_valid','data','data_sha256','interpretation','output')){$r[$k]=$d.PSObject.Properties[$k].Value}
        if($p.status -cne 'ACCEPT'){
            if($p.review_operation -cne '' -or @($p.review_bindings.PSObject.Properties).Count -ne 0){throw 'OBJECTION_WITH_BINDINGS'}
        }else{
            $roles=Get-LfoG2ObserveRoles
            if($p.review_operation -cnotin @($roles.Keys)){throw 'UNKNOWN_REVIEW_OPERATION'}
            $intent=if($p.review_operation -cin @('SUM','DIFFERENCE','RATE_CHANGE')){'EXACT'}else{'MIXED'}
            $rawReview=[ordered]@{intent=$intent;op=$p.review_operation;bind=$p.review_bindings}|ConvertTo-Json -Depth 8 -Compress
            $review=New-LfoG2ApplicabilityDecision -Request $Base.request -Evidence $Evidence -ScopeId 'p106:review' -Raw $rawReview -Complete $true
            $r.review_decision=$review
            if($review.candidate -cnotin @('D1','D2B')){throw ('INVALID_REVIEW_CONTRACT: '+$review.reason)}
            $m=@()
            if($review.operation -cne $Original.operation){$m+=@('OPERATION')}
            else{
                $m=@(foreach($b in $Original.bindings){
                    # Exact equivalent duplicate records may corroborate; require same hash, span and literal.
                    $hits=@($review.bindings|Where-Object {$_.role -ceq $b.role -and $_.source_sha256 -ceq $b.source_sha256 -and $_.start -eq $b.start -and $_.length -eq $b.length -and $_.literal -ceq $b.literal})
                    if($hits.Count -ne 1){$b.role}
                })
            }
            $r.mismatches=$m
            if($m.Count -gt 0){
                $r.binding_conflict=$true;$r.state='INHIBITED';$r.reason='INDEPENDENT_BINDING_DISAGREEMENT';$r.release=$false
                $r.data=$null;$r.data_sha256=$null;$r.output=$r.interpretation
            }
        }
    }catch{
        $r.state='INVALID';$r.reason=$_.Exception.Message;$r.release=$false
        $r.data=$null;$r.data_sha256=$null;$r.interpretation=$null;$r.output=$null
    }finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
