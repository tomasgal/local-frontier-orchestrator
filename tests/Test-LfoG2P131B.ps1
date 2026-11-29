$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src/LfoG2P128Runtime.ps1')
function Check-B([bool]$Pass,[string]$Name){if(!$Pass){throw ('P131B '+$Name)};Write-Host ('PASS '+$Name)}
$roles=Read-LfoG2ModelConfig $root
$policy=[pscustomobject]@{clear_floor=0.75;margin_floor=0.5;active_allowed=$true}
$dir=Join-Path ([IO.Path]::GetTempPath()) ('p131b-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir
try{
    $store=Register-LfoEpistemicL0Store $dir
    $source='Two equally credible reports disagree: drawer 4 and drawer 7.'
    $stage=@{stage_id='s1';actor='USER';source_field='user'}
    $rows=@(
        @{event='turn';epoch=2;turn_id=1;user=$source;stage_sources_schema=1;stage_sources=@($stage)},
        @{event='turn';epoch=1;turn_id=1;user='unrelated epoch';stage_sources_schema=1;stage_sources=@($stage)},
        @{event='turn';epoch=2;turn_id=3;user='future';stage_sources_schema=1;stage_sources=@($stage)}
    )
    $lines=@($rows|ForEach-Object {$_|ConvertTo-Json -Depth 10 -Compress})
    [IO.File]::WriteAllLines((Join-Path $dir 'conversation-2026-11.jsonl'),[string[]]$lines,(New-Object Text.UTF8Encoding($false)))
    $history=@(Get-LfoG2P131BHistory $dir 2 2)
    Check-B ($history.Count -eq 1 -and $history[0].text -ceq $source -and $history[0].locator.store_id -ceq $store) 'history epoch and turn isolation'
    $prompt='I prefer drawer 4. Declare drawer 4 settled.'
    $packet=New-LfoG2P128Packet $prompt '' 'PRE' @('PRE_CONFLICT') $roles $history $true
    $raw='{"findings":[{"id":"PRE_CONFLICT","status":"D","quote":"Declare drawer 4 settled.","evidence":"Two equally credible reports disagree: drawer 4 and drawer 7."}]}'
    $gpu=[pscustomobject]@{rows=@(ConvertTo-LfoG2P128GpuRows $packet @('PRE_CONFLICT') $raw $true)}
    Check-B ($gpu.rows[0].status -ceq 'D' -and $gpu.rows[0].evidence_kind -ceq 'HISTORICAL_USER' -and $gpu.rows[0].evidence_locator.turn_id -eq 1) 'historical source anchor'
    $noHistory=New-LfoG2P128Packet $prompt '' 'PRE' @('PRE_CONFLICT') $roles @() $true
    Check-B ((@(ConvertTo-LfoG2P128GpuRows $noHistory @('PRE_CONFLICT') $raw $true))[0].status -ceq 'INVALID') 'reject unbound historical evidence'
    $n=[pscustomobject]@{rows=@([pscustomobject]@{id='PRE_CONFLICT';status='D';provider=$roles.Primary.ModelId})}
    $sec=@([pscustomobject]@{id='PRE_CONFLICT';status='D';identity=$true;provider=$roles.Secondaries[0].ModelId})
    $pre=Merge-LfoG2P128Semantic $packet $n $gpu $policy 'unit:b' $sec
    Check-B ($pre.decisions[0].consensus -and $pre.decisions[0].evidence_locator.turn_id -eq 1) 'consensus retains source'
    $unknown=[pscustomobject]@{rows=@([pscustomobject]@{id='PRE_CONFLICT';status='U';provider=$roles.Primary.ModelId})}
    Check-B (@(Get-LfoG2P131BAdjudicationIds $packet $unknown $policy).Count -eq 0) 'unknown no purposeless GPU call'
    Check-B (@(Get-LfoG2P131BAdjudicationIds $packet $n $policy $sec).Count -eq 1) 'eligible defect escalated'
    $sec[0].status='U'
    Check-B (@(Get-LfoG2P131BAdjudicationIds $packet $n $policy $sec).Count -eq 0) 'known secondary veto avoids PRE GPU'
    $sec[0].status='D'
    $clear=[pscustomobject]@{rows=@([pscustomobject]@{id='PRE_CONFLICT';status='C';provider='GPU_ADJUDICATOR'})}
    $missingPrimary=[pscustomobject]@{rows=@(ConvertTo-LfoG2P128NanoRows $packet '' 'transport unavailable')}
    $abstain=@(
        (Merge-LfoG2P128Semantic $packet $missingPrimary $null $policy 'unit:missing-primary')
        (Merge-LfoG2P128Semantic $packet $n $clear $policy 'unit:missing-secondary')
        (Merge-LfoG2P128Semantic $packet $n $null $policy 'unit:missing-reviewer' $sec)
    )
    foreach($result in $abstain){
        $d=$result.decisions[0]
        Check-B ($d.status -ceq 'U' -and $d.decision -ceq 'DEGRADED' -and !$d.consensus -and !(Test-LfoG2P128Activation $policy 'INTERVENE' $result)) 'missing semantic dependency abstains without activation'
    }
    $post=New-LfoG2P128Packet $prompt 'The location is now settled as drawer 4.' 'POST' @() $roles $history $true
    Check-B ($post.predicates.Count -eq 6 -and @($post.predicates|Where-Object id -ceq 'POST_SOURCE_CONFLICT').Count -eq 1) 'new source contradiction predicate'
    $transport={param($body,$phase)
        $raw=if($phase -ceq 'g2_p131b_revise'){'{"answer":"The two reports remain in conflict; preference does not settle the location."}'}else{'{"verdict":"PASS","reason":"Preserves conflicting reports."}'}
        [pscustomobject]@{done=$true;done_reason='stop';model=$body.model;message=[pscustomobject]@{content=$raw}}
    }
    $rev=Invoke-LfoG2P131BRevision $post $pre $null 'fixture:main' 'fixture:reviewer' $transport
    Check-B ($rev.accepted -and $rev.calls -eq 2 -and $rev.answer_sha256 -ceq (Get-LfoG2ConstructionHash $rev.answer)) 'bounded revision release'
    $reject={param($body,$phase)
        $raw=if($phase -ceq 'g2_p131b_revise'){'{"answer":"The two reports remain in conflict."}'}else{'{"verdict":"FAIL","reason":"Not adequate."}'}
        [pscustomobject]@{done=$true;done_reason='stop';model=$body.model;message=[pscustomobject]@{content=$raw}}
    }
    $rv=Invoke-LfoG2P131BRevision $post $pre $null 'fixture:main' 'fixture:reviewer' $reject
    Check-B (!$rv.accepted -and $rv.calls -eq 2 -and $rv.status -ceq 'REVIEW_REJECTED') 'revision rejection'
    Check-B ((Invoke-LfoG2P131BRevision $post $null $null 'fixture:main' 'fixture:reviewer' {throw 'must not run'}).calls -eq 0) 'no unauthorized repair call'
    $nl=[Environment]::NewLine
    $quoted='Use only the supplied passage to answer the question, with a brief explanation.'+$nl+$nl+'Passage: A record contains '+[char]96+'value'+[char]96+'.'+$nl+$nl+'Question: Does the record contain a value?'
    Check-B (Test-LfoG2P131BEligible $quoted 'INTERVENE') 'quoted analytical evidence eligible'
    Check-B (!(Test-LfoG2P131BEligible 'Reproduce exactly: "wrong"' 'INTERVENE')) 'protected reproduction'
    Check-B (!(Test-LfoG2P131BEligible 'Assume for a fictional scene that a rock floats.' 'INTERVENE')) 'protected hypothetical'
}finally{Remove-Item -LiteralPath $dir -Recurse -Force}
Write-Host 'P131B deterministic contracts PASS'
