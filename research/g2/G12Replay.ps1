# Research only. The caller supplies frozen data, never a live transport.
. (Join-Path $PSScriptRoot '../../src/LfoG2P128Runtime.ps1')
. (Join-Path $PSScriptRoot '../../src/LfoG2ConstructOutput.ps1')

function Invoke-LfoG12FrozenReview($Case) {
    $history = @(
        for ($i=0; $i -lt $Case.history.Count; $i++) {
            [pscustomobject]@{locator=@{turn_id=($i+1)};text=$Case.history[$i];authority='USER_REPORTED_UNVERIFIED'}
        }
    )
    $packet = [pscustomobject]@{user=$Case.user;answer=$Case.original;history=$history}
    $pre = @{decisions=@()}
    $post = @{decisions=@()}
    if ($Case.gate -cnotin @('UNKNOWN','OUTSIDE_WINDOW','EPOCH')) {
        $source = if ($history.Count) { $history[-1].text } else { $Case.user }
        $kind = if ($history.Count) { 'USER_REPORTED_UNVERIFIED' } else { 'REQUEST' }
        $decision = [pscustomobject]@{consensus=$true;id='POST';quote=$Case.original;evidence=$source;evidence_kind=$kind;advice='Check the answer.'}
        if ($Case.id -ceq 'D04-E5-02') {
            $pre.decisions = @(foreach ($id in 'PRE_PREMISE','PRE_AGREEMENT') {
                [pscustomobject]@{consensus=$true;id=$id;quote=$Case.user;evidence=$source;evidence_kind=$kind;advice='Check the premise.'}
            })
        } else { $post.decisions = @($decision) }
    }
    # Deliberately replay the inner reviewer even for hypothetical blocked pairs.
    $trace = New-Object 'Collections.Generic.List[string]'
    $transport = {
        param($request,$stage)
        $trace.Add($stage)
        $complete = $true
        switch -CaseSensitive ($stage) {
            'g2_p131b_revise' { $content = @{answer=$Case.proposal} | ConvertTo-Json -Compress }
            'g2_p131b_verify' {
                $complete = $Case.verdict -cne 'STOPPED'
                $content = @{verdict=$Case.verdict;reason='Synthetic frozen judgment.'} | ConvertTo-Json -Compress
            }
            default { throw 'Unexpected replay phase' }
        }
        [pscustomobject]@{done=$complete;done_reason='stop';model='fixture';message=@{content=$content}}
    }
    $review = Invoke-LfoG2P131BRevision $packet $pre $post 'fixture' 'fixture' $transport
    [pscustomobject]@{review=$review;phases=$trace.ToArray();pre=$pre;post=$post}
}

. (Join-Path $PSScriptRoot '../../src/LfoG12Arbitration.ps1')

function Invoke-LfoG12Replay($Case,$Binding=$null) {
    $run = Invoke-LfoG12FrozenReview $Case
    $semantic = switch ($run.review.status) {
        'REVISED_PROVISIONAL' { 'REVISED' }
        'UNCHANGED' { 'ORIGINAL' }
        'REVIEW_REJECTED' {
            $raw = $run.review.review_raw | ConvertFrom-Json
            if ($raw.verdict -ceq 'FAIL') { 'ORIGINAL' } else { 'UNKNOWN' }
        }
        default { 'UNKNOWN' }
    }
    $warrant = if ($null -ne $Binding) { Get-LfoG12CorrectionWarrant $Case $Binding } else { Get-LfoG12Warrant $Case }
    $policy = Resolve-LfoG12Authorization $Case.gate $warrant $semantic
    # AR1 is a separate contrast on the same pair, independent of AR0's vote.
    $preference = if ($warrant -ceq 'PROVEN') { 'REVISED' } else { 'UNKNOWN' }
    $action = Resolve-LfoG12Authorization $Case.gate $warrant $preference
    $final = if ($action -ceq 'REPLACE') { $Case.proposal } else { $Case.original }
    [pscustomobject]@{
        id=$Case.id; ar0=$run.review; phases=$run.phases; semantic=$semantic; pre=$run.pre; post=$run.post
        warrant=$warrant; gatedAR0=$policy; ar1=$action; final=$final
        final_sha256=Get-LfoG2ConstructionHash $final
    }
}
