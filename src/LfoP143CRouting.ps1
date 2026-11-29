# P143C applies its decisions only inside the isolated P143 adapter.
function Get-LfoP143CScope([string]$Text) {
    $scope = Get-LfoP143TextScope $Text
    $transition = '(?i)(?:\b(?:then|potom|nasledne|next|separately|additionally|samostatne|navyse)\s+(?=(?:find|verify|check|cite|tell|calculate|compare|explain|identify|give|show|read|report|assess|recommend|who|what|whether|use|najdi|over|zisti|cituj|spocitaj|povedz|precitaj|vysvetli|uved|kto|kolko|ci|pouzi)\b)|\b(?:and|a)\s+(?!(?:give|report)\s+its\b|explain\s+a\s+recovery\s+invariant\b|uved\s+podmienku\s+rovnosti\b)(?=(?:find|verify|check|cite|tell|calculate|compare|explain|identify|give|show|read|report|who|what|whether|use|najdi|over|zisti|cituj|spocitaj|povedz|precitaj|vysvetli|uved|kto|kolko|ci|pouzi)\b))'
    $extra = @([regex]::Matches($scope.folded,$transition) | Where-Object {
        $at = $_.Index
        !($scope.quotes | Where-Object { $at -ge $_.Index -and $at -lt ($_.Index + $_.Length) })
    })
    # A sequencing cue after quoted input introduces a task even if its verb is new.
    $afterQuote = [regex]'(?i)\G\s*[,;]?\s*(?:and\s+|a\s+)?(?:then|next|potom|nasledne|samostatne|separately)\b\s+'
    $quotedTransitions = @(
        foreach ($quote in $scope.quotes) {
            $boundary = $afterQuote.Match($scope.folded,$quote.Index + $quote.Length)
            if ($boundary.Success) { $boundary }
        }
    )
    $scope.breaks = @($scope.breaks + $extra + $quotedTransitions | Sort-Object Index,Length -Unique)
    $scope
}

function Get-LfoP143CHits($Registry, [string]$Text, [string]$Phase, [string]$SourceRef) {
    Get-LfoP143BHits $Registry $Text $Phase $SourceRef (Get-LfoP143CScope $Text)
}

function Get-LfoP143CAuthorization($Scope, [string]$SessionMode, [bool]$Protected, [switch]$Integrated) {
    $command = '(?:do not|don''t|never|must not)\s+(?:browse(?:\s+(?:the\s+)?(?:web|internet))?|(?:search|check|look it up)(?:\s+(?:online|on the web|the web))|(?:use|consult|access|call|ask)\s+(?:(?:the|any)\s+)?(?:frontier|codex|external sources?|online sources?|the internet|the web))|(?:without\s+(?:(?:using|consulting)\s+)?(?:the\s+)?(?:browsing|web search|external sources?|frontier)|no\s+(?:browsing|web lookup|external sources?))|(?:nevyhladavaj|nevyhladaj|nehladaj|nesurfuj|neprezeraj|nepozeraj)\b(?:\s+(?:(?:nic|to)\s+)?(?:(?:na|cez)\s+)?(?:web\w*|internet\w*|online))?|(?:nepouzivaj|nepouzi|nevolaj)\s+(?:frontier|codex|web\w*|internet\w*|extern\w*\s+zdroj\w*)|bez\s+(?:pouzitia\s+)?(?:frontier|extern\w*\s+zdroj\w*|vyhladavania(?:\s+na\s+webe)?|webu|internetu)'
    $directives = @(
        foreach ($match in [regex]::Matches($Scope.folded, '(?i)(?<![\p{L}\p{N}])(?:' + $command + ')(?![\p{L}\p{N}])')) {
            $context = Get-LfoP143MatchContext $Scope $match 'PRE' 'authorization'
            if ($context.context -cne 'ACTIVE') { continue }
            $prefix = $Scope.folded.Substring($context.clause_start, $match.Index - $context.clause_start)
            if ($prefix -match '(?i)\b(?:if|suppose|hypothetically|imagine|whether|said|says|mentions?|unless|ak|keby|predstav|spomina|pokyn)\b') { continue }
            $tail = $Scope.folded.Substring($match.Index + $match.Length)
            $ordinal = [regex]::Match($prefix + ' ' + ($tail -split '[;.!?\r\n]',2)[0], '(?i)\b(?:for (?:the )?|pri |pre )(?<ordinal>first|second|third|(?:prv|druh|tret)\w*)\b')
            $part = switch -Regex ($ordinal.Groups['ordinal'].Value) {
                '^(first|prv)' { 1 }
                '^(second|druh)' { 2 }
                '^(third|tret)' { 3 }
            }
            $where = if ($part) { 'ORDINAL' }
                elseif ($Integrated -and $tail -match '(?i)^\s+(?:for this (?:request|turn)|pre tuto (?:ulohu|poziadavku))\b') { 'TURN' }
                elseif ($prefix -match '(?i)^\s*(?:(?:please|prosim)[,\s]+)?$' -and
                    $tail -match '(?i)^\s*(?:(?:for this (?:request|turn)|pre tuto (?:ulohu|poziadavku))\s*)?(?:[.!?;\r\n]|$|,\s*(?:please|prosim)\b)') { 'TURN' }
                elseif ($prefix -match '(?i)^\s*(?:please\s+|prosim[,\s]+)?$' -and
                    $match.Value -match '(?i)^(?:without|bez)\b' -and $tail -match '^\s*,?\s*\S') { 'CLAUSE' }
                elseif ($tail -match '(?i)^\s+(?:for|pri|pre)\b' -or $match.Value -match '(?i)^(?:without|bez)\b') { 'CLAUSE' }
            if ($where) {
                [pscustomobject]@{scope=$where; ordinal=$part; source_ref='user'; start=$match.Index; length=$match.Length
                    text=$Scope.text.Substring($match.Index,$match.Length); clause_start=$context.clause_start }
            }
        }
    )
    $kind = if ($SessionMode -ceq 'LOCAL') { 'DENIED_EXPLICIT_LOCAL' }
        elseif ($Integrated -and $directives.scope -ccontains 'TURN') { 'DENIED_PROMPT_PROHIBITION' }
        elseif ($Integrated -and $directives.Count) { 'SCOPED_PROHIBITION' }
        elseif ($SessionMode -ceq 'FRONTIER') { 'EXPLICIT_FRONTIER' }
        elseif ($directives.scope -ccontains 'TURN') { 'DENIED_PROMPT_PROHIBITION' }
        elseif ($Protected) { 'DENIED_PROTECTED_SCOPE' }
        elseif ($directives.Count) { 'SCOPED_PROHIBITION' }
        else { 'AUTO_POLICY' }
    [pscustomobject]@{kind=$kind; directives=$directives}
}

function Get-LfoP143CPre($Registry, [string]$Prompt, $Original, $Gates, [string]$SessionMode, [bool]$Protected, $Scope, $Authority, [switch]$Integrated) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    if (!$Scope) { $Scope = Get-LfoP143CScope $Prompt }
    if (!$Authority) { $Authority = Get-LfoP143CAuthorization $Scope $SessionMode $Protected }
    if ($Integrated) { $scope | Add-Member -NotePropertyName p144b -NotePropertyValue $true -Force }
    $hits = @(Get-LfoP143BHits $Registry $Prompt 'PRE' 'user' $scope)
    $hard = @(Get-LfoP143PolicyEvidence $scope $Gates $Original.lookup_policy_reason)
    $start = 0
    $clauses = @(
        foreach ($boundary in @($scope.breaks) + @([pscustomobject]@{Index=$scope.text.Length;Length=0})) {
            if ($boundary.Index -lt $start) { continue }
            $end = $boundary.Index
            $at = $start
            $start = $end + $boundary.Length
            $clause = $scope.folded.Substring($at,$end - $at)
            if ($clause -notmatch '[\p{L}\p{N}]') { continue }
            $directives = @($authority.directives | Where-Object { $_.start -ge $at -and $_.start -lt $end })
            if ($directives | Where-Object scope -CIn @('TURN','ORDINAL')) { continue }
            $active = @($hits | Where-Object { $_.context -ceq 'ACTIVE' -and $_.start -ge $at -and ($_.start + $_.length) -le $end })
            $flags = @($active.external_need | Where-Object { $_ -and $_ -cne 'U' } | Sort-Object -Unique)
            $gate = @($hard | Where-Object { $_.context -ceq 'ACTIVE' -and $_.start -ge $at -and ($_.start + $_.length) -le $end })
            $reference = $clause -match '(?ix)^\s*(?:[,:\s]+)?(?:(?:then|potom|please|prosim)\s+)?(?:what\s+about\s+(?:it|that|there)|(?:is|are|was|will|has)\s+(?:it|that|this|the\s+(?:venue|service|organization|company|product|station))\b|(?:which|what)\s+(?:one|venue|location|version)\s+(?:is\s+it|did\s+they)|(?:je|su|bude|bol)\s+(?:to|tam|tato|ta)\b|ako\s+je\s+to\s+s\s+tym|co\s+s\s+tym)\b'
            $publicHint = $clause -match '(?i)\b(?:published|bulletin|filing|register|registry|official|public record|opening|open|operat(?:ing|es)|closure|suspend\w*|still|this coming|available|in effect|in force|standing|departs?|departure|admission|fee|accept(?:s|ing)|vyhlas\w*|verejn\w*|oficialn\w*|registr\w*|oznam\w*|otvor\w*|premav\w*|stale|uzaver\w*|odchod\w*|poplat\w*|plati)\b'
            $gateWarrant = !$flags.Count -and (
                ($Original.lookup_policy_reason -ceq 'named-product-specification' -and
                    $gate.pattern_part -contains 1 -and $gate.pattern_part -contains 2) -or
                ($Original.lookup_policy_reason -ceq 'url-needs-fetch' -and $gate.Count -and
                    $clause -match '(?i)^\s*(?:please\s+|prosim\s+)?(?:open|read|fetch|visit|precitaj|otvor|nacitaj)\b') -or
                ($Original.lookup_policy_reason -ceq 'explicit-frontier-or-web' -and $gate.Count -and
                    $clause -match '(?i)^\s*(?:(?:please|prosim|then|potom)\s+)?(?:ask|use|search|browse|look|check|find|verify|consult|pouzi|opytaj|najdi|vyhladaj|zisti|over)\b')
            )
            $suppliedTransform = $Integrated -and $clause -match '(?i)^\s*(?:translate|summari[sz]e|preloz|zhrn)\b' -and
                @($scope.quotes | Where-Object { $_.Index -ge $at -and ($_.Index + $_.Length) -le $end }).Count
            $state = if ($reference) { 'UNRESOLVED_REFERENCE' }
                elseif (($flags -ccontains 'C') -and ($flags -ccontains 'B')) { 'UNKNOWN' }
                elseif (($flags -ccontains 'C') -or $gateWarrant) { 'PUBLIC_EVIDENCE' }
                elseif ($flags -ccontains 'B') { 'UNRESOLVED_REFERENCE' }
                elseif ($flags -ccontains 'A' -or $suppliedTransform) { 'LOCAL_SUFFICIENT' }
                else { 'UNKNOWN' }
            $binding = $null
            if ($reference) { $binding = 'UNBOUND' }
            elseif ($flags -ccontains 'B') { $binding = 'USER_SOURCE' }
            [pscustomobject]@{start=$at; length=($end-$at); text=$scope.text.Substring($at,$end-$at)
                state=$state; binding=$binding
                public_hint=$publicHint; scope_denied=[bool]$directives.Count; evidence=$active; hard_gate_evidence=$gate }
        }
    )
    for ($i = 0; $i -lt $clauses.Count; $i++) {
        if ($authority.directives | Where-Object { $_.ordinal -eq ($i+1) }) { $clauses[$i].scope_denied = $true }
    }
    $public = @($clauses | Where-Object state -CEQ 'PUBLIC_EVIDENCE')
    $allowed = @($public | Where-Object { !$_.scope_denied -or $authority.kind -ceq 'EXPLICIT_FRONTIER' })
    $unresolved = @($clauses | Where-Object state -CEQ 'UNRESOLVED_REFERENCE')
    $unknown = @($clauses | Where-Object state -CEQ 'UNKNOWN')
    $need = if ($public.Count) { 'C' }
        elseif ($scope.truncated -or $unknown.Count -or !$clauses.Count) { 'U' }
        elseif ($unresolved.Count) { 'B' }
        else { 'A' }
    $complexity = Get-LfoP143Dimension $hits 'complexity' $null
    if ($complexity.signal_flags.Count) {
        $complexity.flag = $complexity.signal_flags[-1]
        $complexity.strength = ($complexity.evidence | Where-Object complexity -CEQ $complexity.flag |
            Measure-Object -Property complexity_prior -Maximum).Maximum
    }
    $preAction = 'ABSTAIN'
    $unboundOrdinal = @($authority.directives | Where-Object { $_.ordinal -gt $clauses.Count })
    $dispatchAuthorized = $authority.kind -cnotlike 'DENIED*' -and
        ($authority.kind -cne 'SCOPED_PROHIBITION' -or ($allowed.Count -gt 0 -and
            (!$Integrated -or (!$scope.truncated -and !$unboundOrdinal.Count))))
    if ($authority.kind -ceq 'EXPLICIT_FRONTIER') { $preAction = 'RETAIN_FRONTIER' }
    elseif (!$dispatchAuthorized -and $Original.decision.selected_route -ceq 'FRONTIER') { $preAction = 'BLOCK_BY_AUTHORITY' }
    elseif (!$scope.truncated -and $dispatchAuthorized -and $allowed.Count -gt 0) {
        $preAction = if ($Original.decision.selected_route -ceq 'FRONTIER') { 'RETAIN_FRONTIER' } else { 'PROMOTE_FRONTIER' }
    } elseif (!$scope.truncated -and $Integrated -and $need -ceq 'B' -and $Original.decision.selected_route -ceq 'FRONTIER') {
        $preAction = 'RETURN_AUTO'
    } elseif (!$scope.truncated -and $Original.decision.cause_category -ceq 'POLICY' -and $hard.Count) {
        $material = @($clauses | Where-Object { $_.state -ceq 'UNKNOWN' -and $_.hard_gate_evidence.Count -and
            ($Original.lookup_policy_reason -cne 'named-product-specification' -or
                ($_.hard_gate_evidence.pattern_part -contains 1 -and $_.hard_gate_evidence.pattern_part -contains 2)) })
        # A URL/current cue in a demonstrably supplied/quoted/local clause cannot authorize an unrelated task.
        if (!$material.Count) { $preAction = 'RETURN_AUTO' }
    }
    $watch.Stop()
    [pscustomobject]@{action=$preAction; external_need=$need; complexity=$complexity; authorization=$authority
        dispatch_authorized=$dispatchAuthorized; clauses=$clauses; hits=$hits; hard_gate_evidence=$hard
        scan_truncated=$scope.truncated; matcher_ms=$watch.Elapsed.TotalMilliseconds }
}

function Get-LfoP143CPost($Registry, $Turn, [string]$Route, [string]$Answer, [string]$SourceRef, [bool]$Complete) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $integrated = $null -ne $Turn.pre_mode
    $pre = if ($integrated -and $Turn.post_context) { $Turn.post_context } elseif ($integrated) { $Turn.pre } else { $Turn.p143c.pre }
    $proposal = 'ABSTAIN'
    $reason = 'insufficient-bound-evidence'
    $ref = $SourceRef
    $postScope = if ($integrated -and $Complete -and $SourceRef) { Get-LfoP143CScope $Answer }
    $post = Get-LfoP143BPost $Registry $Turn $Answer $SourceRef $null $Complete $postScope
    $usable = $post.usable_bound_answer -and !$post.scan_truncated
    if ($Complete -and $Route -ceq 'FRONTIER') {
        if (!$pre.dispatch_authorized) {
            $reason = 'user-prohibition'; $ref = 'user'
            $proposal = if ($pre.external_need -ceq 'B') { 'USER_CLARIFICATION' } else { 'LOCAL_RECOVERY' }
        } elseif (!$pre.scan_truncated -and $pre.external_need -ceq 'B') {
            $proposal = 'USER_CLARIFICATION'; $reason = 'unresolved-user-source'; $ref = 'user'
        } elseif ($usable -and $post.proposal -ceq 'USER_CLARIFICATION' -and
            $pre.external_need -ceq 'U' -and $pre.clauses.Count -eq 1 -and !$pre.clauses[0].public_hint) {
            $proposal = 'USER_CLARIFICATION'; $reason = 'bound-model-clarification'
        } elseif (!$pre.scan_truncated -and $pre.external_need -ceq 'A' -and
            (!$integrated -or !$pre.complexity -or $pre.complexity.flag -cne 'C')) {
            $proposal = 'LOCAL_RECOVERY'; $reason = 'all-requested-clauses-locally-sufficient'; $ref = 'user'
        } else { $proposal = 'RETAIN_FRONTIER' }
    } elseif ($Complete -and $Route -ceq 'LOCAL' -and $usable -and !$pre.scan_truncated) {
        $possible = @($pre.clauses | Where-Object {
            $_.state -ceq 'UNKNOWN' -and $_.public_hint -and !$_.scope_denied
        })
        if ($pre.dispatch_authorized -and $possible.Count -eq 1 -and $post.status -ceq 'NEW_PUBLIC_GAP') {
            $proposal = 'PROMOTE_FRONTIER'; $reason = 'new-bound-public-gap'
        } elseif ($pre.external_need -ceq 'B' -and $post.proposal -ceq 'USER_CLARIFICATION') {
            $proposal = 'USER_CLARIFICATION'; $reason = 'bound-clarification'
        }
    }
    $watch.Stop()
    [pscustomobject]@{action=$proposal; reason=$reason; evidence_ref=$ref; observed=$post
        matcher_ms=$watch.Elapsed.TotalMilliseconds; complete_envelope=$Complete }
}
