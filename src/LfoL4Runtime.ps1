# Gate 1: shared I1 integration over frozen R1/A1/A2/P1/P2.
# Loading defines functions only. No fixtures, detector, model or ordinary-chat hook.
foreach ($l4Module in @('LfoEpistemicStore','LfoEpistemicObservatory','LfoEpistemicInteractionAnalytics','LfoEpistemicPolicyCapsule','LfoEpistemicIntervention')) {
    . (Join-Path $PSScriptRoot ($l4Module+'.ps1'))
}

# L3 shares the admitted L4 destination, source identity and epoch. Never
# create an alternate connection or turn a synthesis into a verified fact.
function Initialize-LfoSelfManifest($State,$Graph,[bool]$Write) {
    $ErrorActionPreference='Stop'
    $root=Split-Path -Parent $PSScriptRoot
    $path=Join-Path $root 'knowledge/lfo-self-manifest.json'
    $bytes=[IO.File]::ReadAllBytes($path)
    $hash=[BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($bytes)).Replace('-','').ToLowerInvariant()
    $m=[Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
    $v=$m.version_binding
    if ($m.schema -cne 'lfo.self-manifest/1' -or $m.manifest_id -cne 'lfo:self-description' -or
        $m.import_contract.logical_namespace -cne 'lfo:self' -or !$m.graph.nodes.Count -or !$m.graph.edges.Count) { throw 'Invalid self manifest' }
    $contract=$State.LFO.RuntimeContract
    # Commit IDs are external to their own Git blobs. Bind the verified archive
    # to the install record, or the exact local manifest to its DEV checkout.
    if ($m.document_status -cne 'VERSION_BOUND' -or !$v.manifest_revision -or
        $v.release_version -cne 'v9.7.4.4' -or $v.runtime_contract -cne 'v9.7.4' -or
        $State.AppRoot -ine $root) { throw 'Manifest identity mismatch' }
    $revision=$v.manifest_revision
    if ($root -ieq "$env:LOCALAPPDATA\LFO-dev\repo") {
        $head=& git -C $root rev-parse HEAD
        if ($head -cnotmatch '^[a-f0-9]{40}$' -or (& git -C $root branch --show-current) -cne 'DEV-G23' -or
            $hash -cne '8d5d2b54c6a1dd9c4b811d88a9e3f479d4dfa2b1f0b15e25ba7557503a782e8f') { throw 'DEV binding mismatch' }
        $build="DEV-G23/$head/$contract"
    } else {
        $rc=$State.CandidateVersion -ceq $v.release_version -and !$State.ReleaseVersion
        $published=$State.ReleaseVersion -ceq $v.release_version -and $State.ReleaseTag -ceq $v.release_version -and
            $State.ReleaseRuntimeContract -ceq $contract -and $State.DistributionCommit -cmatch '^[a-f0-9]{40}$' -and $State.ReleasePublishedUtc
        if ((!$rc -and !$published) -or $v.runtime_contract -cne $contract -or
            $hash -ine $State.SelfManifestSHA256 -or $State.RuntimeArchiveSHA256 -notmatch '^[a-f0-9]{64}$' -or
            $State.SourceCommit -cnotmatch '^[a-f0-9]{40}$' -or $State.ReleaseSource -cne $State.SourceCommit) {
            throw 'Release binding or digest mismatch'
        }
        $build="$($v.release_version)/$($State.SourceCommit)/$contract"
        if ($rc) { $build="RC/$build" }
    }
    $predicates='applies describes governed_by has_competence_priority_over has_component implements_bounded_mediation_under imported_into preserves_epistemic_authority preserves_persistent_knowledge protects_outbound_prompt_for reserves_budget_for resets_working_state selects shares_graph_with uses uses_object_identity' -split ' '
    $ids=@{}
    $key=Get-LfoEpistemicHash "lfo:self|$($Graph.StoreId)|$build|$hash"
    $nodes=@(foreach ($n in $m.graph.nodes) {
        if ($n.id -cnotmatch '^lfo:\w+$' -or $ids.ContainsKey($n.id) -or $n.scope -cne 'LFO_SOFTWARE' -or !$n.description) { throw 'Invalid software node' }
        $ids[$n.id]=Get-LfoEpistemicHash "$key|$($n.id)"
        @{key=$ids[$n.id];data=$n}
    })
    $edges=@(foreach ($e in $m.graph.edges) {
        if ($e.id -cnotmatch '^lfo:edge:[\w:]+$' -or $ids.ContainsKey($e.id) -or $e.predicate -cnotin $predicates -or
            $e.source -cnotin $m.graph.nodes.id -or $e.target -cnotin $m.graph.nodes.id) { throw 'Invalid software relationship' }
        $ids[$e.id]=Get-LfoEpistemicHash "$key|$($e.id)"
        @{key=$ids[$e.id];left=$ids[$e.source];right=$ids[$e.target];logical=$e.id;relation=$e.predicate}
    })
    $source=@{namespace='lfo:self';kind='SOFTWARE_MANIFEST';build=$build;revision=$revision;sha256=$hash;document_status=$m.document_status}
    $vars=@{key=$key;source=$source}
    $check='SELECT VALUE revision FROM type::record("contributions",$key);'
    $result=Invoke-LfoEpistemicQuery $Graph.Connection $check $vars
    if ($result[0].result -cnotcontains $hash) {
        if (!$Write) { throw 'Current software revision not imported (read-only)' }
        $vars.nodes=$nodes;$vars.edges=$edges
        $sql=@'
BEGIN TRANSACTION;
FOR $n IN $nodes {
    CREATE ONLY type::record("contributions",$n.key) SET software=$key, source=$source, logical=$n.data.id, payload=$n.data, status="DOCUMENTED_DESIGN";
};
FOR $e IN $edges {
    LET $a=type::record("contributions",$e.left);
    LET $b=type::record("contributions",$e.right);
    LET $r=type::record("associations",$e.key);
    RELATE $a->$r->$b SET software=$key, source=$source, logical=$e.logical, relation=$e.relation, status="DOCUMENTED_DESIGN";
};
CREATE ONLY type::record("contributions",$key) SET revision=$source.sha256, source=$source;
COMMIT TRANSACTION;
'@
        $null=Invoke-LfoEpistemicQuery $Graph.Connection $sql $vars
    }
    $Graph | Add-Member NoteProperty SelfRevision $key -Force
    $Graph | Add-Member NoteProperty SelfIds @($m.graph.nodes.id) -Force
}

function Add-LfoGraphContribution($Row,[string]$File) {
    $state=if ($script:LfoFunctionalMemory) { $script:LfoGraph } else { $script:LfoL4Recording }
    if ($state.Connection.Offline) { return 'unavailable' }
    $evidence=@($script:LfoTurnContext.ProjectEvidence.Items | Where-Object {
        $_.role -ceq 'SOURCE_EVIDENCE' -and $_.origin -eq 2 -and !$_.expired -and
        $_.provenance.provider -ceq 'kkm' -and $_.provenance.locator -and $_.text -and $Row.assistant.Contains($_.text)
    })
    $final=@($Row.stage_sources | Where-Object { $_.actor -ceq 'FINAL' -and $_.source_field -ceq 'assistant' -and
        ($_.producer -ceq 'LOCAL' -or ($_.producer -ceq 'WRAPPER' -and $evidence.Count)) })
    # A wrapper receipt changes FINAL provenance. Use the original local
    # answer only when it exactly matches the delivered answer before the receipt.
    $receipt=$Row.routing.memory_receipt.storage_message
    if (!$final.Count -and $receipt -and !$Row.routing.memory_receipt.claim_removed) {
        $final=@($Row.stage_sources | Where-Object {
            $_.actor -ceq 'LOCAL' -and $_.producer -ceq 'LOCAL' -and $_.phase -ceq 'l1m_answer' -and
            $_.content -and $Row.assistant -ceq ($_.content+"`n`n"+$receipt)
        })
    }
    if ($final.Count -ne 1 -or !$Row.assistant) { return 'skipped' }
    $source=@{store_id=$state.StoreId;epoch=$Row.epoch;turn_id=$Row.turn_id;stage_id=$final[0].stage_id;file=$File}
    $resolved=Resolve-LfoEpistemicSource $state.LogDirectory $source
    $delivered=if ($final[0].actor -ceq 'LOCAL') { $final[0].content } else { $Row.assistant }
    if ($resolved.Content -cne $delivered) { throw 'Graph source mismatch.' }
    $source.content_sha256=$resolved.ContentSHA256
    $scope="$($state.StoreId)|$($Row.epoch)"
    $subjects=@($script:RuntimeState.executive | Where-Object { $_.slot -eq 'SUBJECT' -and $_.origin -eq 0 })
    $objects=@{};$edges=@{}
    $object={
        param($kind,$label,$payload)
        $domain=if ($kind -eq 'concept') { $state.StoreId } else { $scope }
        $id=Get-LfoEpistemicHash "$domain|$kind|$label"
        $objects[$id]=@{key=$id;data=@{kind=$kind;label=$label;payload=$payload;store=$state.StoreId;epoch=$(if ($kind -ne 'concept') { $Row.epoch })}}
        $id
    }
    $link={
        param($left,$relation,$right,$passage)
        $id=Get-LfoEpistemicHash "$left|$relation|$right|$($Row.turn_id)"
        $edges[$id]=@{key=$id;left=$left;right=$right;data=@{
            reusable=($relation -in 'requires','depends_on' -and !$subjects.Count -and
                !@($script:RuntimeState.executive | Where-Object slot -eq 'OBJECTS').Count)
            relation=$relation;source=$source;status=$(if ($passage) {'REPORTED'} else {'PROVISIONAL'})
            valid_from=$passage.valid_from;valid_to=$passage.valid_to;producer=$final[0].producer
        }}
    }
    $claims=@()
    $synthesis=if ($final[0].producer -ceq 'LOCAL') { $resolved.Content }
        elseif ($evidence.Count) {
            $marker='**Model synthesis (interpretation; not source evidence)**'
            $offset=$resolved.Content.LastIndexOf($marker,[StringComparison]::Ordinal)
            if ($offset -ge 0) { $resolved.Content.Substring($offset+$marker.Length).Trim() }
        }
    if ($synthesis) {
        # Keep clause wording, modality and negation. A causal explanation
        # relates two independently addressable propositions.
        foreach ($sentence in ($synthesis.Trim() -split '(?<=[.!?])\s+|\r?\n')) {
            if ($sentence -match '^(?:\*|#|>|-|\d+[.)])' -or $sentence -notmatch '[.!]$') { continue }
            if ($sentence -match '^(.+?)\s+(?:because|preto\u017ee|pretoze|ke\u010f\u017ee)\s+(.+)$') {
                $claim=& $object 'knowledge' $Matches[1] $null
                $reason=& $object 'argument' $Matches[2] $null
                & $link $reason 'argues_for' $claim
                $claims+=@($claim,$reason)
            } elseif ($sentence -match '^([\p{L}\d][\p{L}\d -]*?)\s+(requires|depends on|vy\u017eaduje|z\u00e1vis\u00ed na)\s+([\p{L}\d][\p{L}\d -]+)\.$') {
                $subject=$Matches[1];$verb=$Matches[2];$target=$Matches[3]
                if ($subject -match '\b(not|never|if|ak|nie|may|might|would|could)\b') { continue }
                $predicate=if ($verb -match '^(depends|z)') {'depends_on'} else {'requires'}
                $lhs=& $object 'concept' ((ConvertTo-SearchText $subject) -replace '\s+',' ') $null
                $rhs=& $object 'concept' ((ConvertTo-SearchText $target) -replace '\s+',' ') $null
                & $link $lhs $predicate $rhs
            } elseif ($sentence -cne $synthesis.Trim() -and
                $sentence -match '\b(requires?|depends on|prevents?|enables?|vy\u017eaduje|z\u00e1vis\u00ed|umo\u017e\u0148uje|zabra\u0148uje)\b') {
                $claims+=(& $object 'knowledge' $sentence $null)
            }
        }
    }
    foreach ($item in $evidence) {
        $passage=& $object 'evidence' $item.id $item
        $objects[$passage].data.source=$source
        $objects[$passage].data.status='REPORTED'
        foreach ($id in $claims) {
            if ($objects[$id].data.kind -ne 'evidence' -and $objects[$id].data.label.Contains($item.provenance.locator)) {
                & $link $id 'cites' $passage
            }
        }
        $claims+=$passage
    }
    foreach ($claim in $claims) {
        $obj=$objects[$claim].data
        $text=if ($obj.payload) { $obj.payload.text } else { $obj.label }
        foreach ($subject in $subjects) {
            if ($text -match ('\b'+[regex]::Escape($subject.note)+'\b')) {
                & $link $claim 'about_entity' (& $object 'entity' (ConvertTo-SearchText $subject.note) $null) $obj.payload
            }
        }
    }
    # Keep only endpoints and attributed passages. Tokens are not knowledge objects.
    $nodes=@($objects.Values | Where-Object { $_.data.kind -eq 'evidence' -or $_.key -in $edges.Values.left -or $_.key -in $edges.Values.right })
    if (!$nodes.Count) { return 'skipped' }
    $sql=@'
BEGIN TRANSACTION;
FOR $n IN $nodes { UPSERT type::record("contributions",$n.key) CONTENT $n.data; };
FOR $e IN $edges {
    LET $a=type::record("contributions",$e.left);
    LET $b=type::record("contributions",$e.right);
    LET $r=type::record("associations",$e.key);
    IF !record::exists($r) { RELATE $a->$r->$b CONTENT $e.data; };
};
COMMIT TRANSACTION;
'@
    $null=Invoke-LfoEpistemicQuery $state.Connection $sql @{nodes=$nodes;edges=@($edges.Values)}
    return 'created'
}

function Get-LfoGraphContext([string]$Query,$Core,[string]$ResolvedSubject,[int]$PriorEpoch=0,$Facts=@()) {
    $state=if ($script:LfoFunctionalMemory) { $script:LfoGraph } else { $script:LfoL4Recording }
    if ($state.Connection.Offline) { return }
    $terms=@(Get-RetrievalQueryTerms $Query $Core)
    $executive=$Core.Executive
    if ($null -eq $executive) { $executive=$script:RuntimeState.executive }
    $focus=@($executive | Where-Object { $_.slot -in 'OBJECTS','OPEN','NEXT' })
    $intent=@(Get-SearchTermsFromText ($focus.note -join ' '))
    if (!$terms.Count -and !$intent.Count -and !$state.SelfRevision -and !$ResolvedSubject) { return }
    $epoch=[int]$script:RuntimeState.epoch
    $history=(ConvertTo-SearchText $Query) -match '\b(history|historical|previous (?:answers?|conversation)|histori\w*|predchadzajuc\w* (?:odpoved\w*|konverzac\w*|navrh\w*))\b'
    $active=@($executive | Where-Object { $_.slot -in 'GOAL','SUBJECT','OBJECTS' })
    $labels=@(@(ConvertTo-SearchText $Query.TrimEnd('?','.'))+@($active.note)+$terms+$intent+@(Get-SearchTermsFromText ($active.note -join ' ')) | Where-Object { $_ } | ForEach-Object { (ConvertTo-SearchText $_).TrimEnd('.') } | Select-Object -Unique)
    # Reuse only the selected subject and its attribute names as graph cues.
    # No fact values or graph candidates flow back into entity resolution.
    $owner=ConvertTo-SearchText $ResolvedSubject
    if ($owner) {
        $labels+=$owner
        foreach ($fact in $Facts) {
            if ($fact.Subject -cne $ResolvedSubject) { continue }
            $parts=$fact.Predicate.Split('_',3)
            if ($parts[0] -in 'fact','requirement','decision' -and $parts[1].Length -ge 4) { $labels+=$parts[1] }
        }
    }
    # Match complete multiword concept names inside a question; never broaden entity scope.
    $phrase=' '+((ConvertTo-SearchText $Query) -replace '[^\p{L}\d -]+',' ' -replace '\s+',' ')+' '
    $cues=@(Get-SearchTermsFromText ($phrase.Replace('-',' ')) | Where-Object { $_.Length -ge 3 })
    # Two shared terms may nominate a concept. Only existing typed edges
    # supply associations. A past project is reachable only by its scoped owner.
    $sql=@'
SELECT * FROM contributions WHERE $associative AND source.store_id=$store AND (($history AND status="PROVISIONAL") OR (kind="evidence" AND status="REPORTED"));
SELECT * FROM observations WHERE $research AND source.store_id=$store AND status="REPORTED";
LET $prior = SELECT VALUE id FROM contributions WHERE $associative AND store=$store AND kind="entity" AND $priorEpoch>0 AND epoch=$priorEpoch AND label=$owner;
LET $seeds = SELECT VALUE id FROM contributions WHERE $associative AND store=$store AND
    ((kind="entity" AND epoch=$epoch AND label IN $labels) OR
     (kind="concept" AND (label IN $labels OR (label CONTAINS " " AND
        ($phrase CONTAINS (" " + label + " ") OR array::len(array::intersect(string::split(string::replace(label,"-"," ")," "),$cues))>=2)))));
LET $allowed = SELECT VALUE id FROM associations WHERE $associative AND source.store_id=$store AND relation!="mentions" AND (source.epoch=$epoch OR reusable=true OR $history);
LET $direct = SELECT VALUE in FROM associations WHERE id IN $allowed AND out IN $seeds;
LET $related = SELECT VALUE out FROM associations WHERE id IN $allowed AND (in IN $direct OR in IN $seeds);
LET $targets = SELECT VALUE label FROM contributions WHERE id IN $related AND kind="concept";
LET $variants = SELECT VALUE id FROM contributions WHERE store=$store AND kind="concept" AND label CONTAINS " " AND array::any($targets, |$text| string::starts_with($text, $this.label + " "));
SELECT *, (in IN $variants AND in NOT IN $seeds AND in NOT IN $related) AS candidate FROM associations WHERE (id IN $allowed AND (in IN $variants OR in IN $seeds OR in IN $related OR in IN $direct OR out IN $direct OR out IN $related OR relation IN ["argues_for","cites"]))
    OR (out IN $prior AND source.store_id=$store AND source.epoch=$priorEpoch AND relation="about_entity") FETCH in,out;
'@
    $self=@()
    if ($script:L3ReadEnabled -and $state.SelfRevision) {
        $q=ConvertTo-SearchText $Query
        $self=@(foreach ($id in $state.SelfIds) {
            $name=$id.Substring(4).Replace('_',' ')
            if ($q -match ('\b'+[regex]::Escape($name)+'\b')) { $id }
        })
        if ($q -match '\b(lfo|local frontier orchestrator|tvoja architektura|tvoju architekturu|your architecture|ako fungujes|kto si|who are you)\b') {
            if ($q -match '\b(memory|pamat\w*|vrstv\w*|hierarch\w*)\b') { $self+='lfo:hierarchy' }
            if ($q -match '\b(architekt\w*|architect\w*|komponent\w*|component\w*|infrastrukt\w*)\b') { $self=@('lfo:system')+$self }
            if (!$self.Count) { $self='lfo:system','lfo:runtime' }
        } elseif ($q -notmatch '\b(efcm|kkm|arl|g2|ces|l[0-4])\b') { $self=@() }
    }
    if ($self.Count) {
        # Expand composition only for a request about structure, within the same revision.
        $expand=$q -match '\b(architekt\w*|architect\w*|komponent\w*|component\w*|infrastrukt\w*|vrstv\w*|layers?)\b'
        $sql+=' SELECT logical,payload.label AS label,payload.description AS description,source,status,(SELECT relation,out.logical AS target FROM associations WHERE software=$revision AND in=$parent.id) AS links FROM contributions WHERE software=$revision AND (logical IN $requested OR id IN (SELECT VALUE out FROM associations WHERE $expand AND software=$revision AND relation="has_component" AND in.logical IN $requested));'
    }
    $result=Invoke-LfoEpistemicQuery $state.Connection $sql @{owner=$owner;priorEpoch=$PriorEpoch;cues=$cues;expand=[bool]$expand;revision=[string]$state.SelfRevision;requested=@($self | Select-Object -Unique -First 6);store=$state.StoreId;epoch=$epoch;history=$history;labels=$labels;phrase=$phrase;associative=([bool]$script:L3ReadEnabled);research=($script:LfoL4Recording.Status -eq 'CONFIGURED')}
    $groups=@{}
    $edgeIndex=-1
    if ($self.Count) {
        $edgeIndex=-2
        foreach ($node in $result[-1].result) {
            if (!$node.logical) { continue }
            [pscustomobject]@{SourceLayer='L3';SourceRef=$node.logical;SourceTurn=$null;Origin=$null;Software=$true
                Nodes=@($node);Text=(ConvertTo-Json -InputObject @($node) -Depth 8 -Compress)}
        }
    }
    foreach ($edge in $result[$edgeIndex].result) {
        if (!$edge -or $edge.in.store -cne $state.StoreId -or $edge.out.store -cne $state.StoreId -or
            $edge.in.payload.expired -or $edge.out.payload.expired) { continue }
        if ($edge.relation -in 'argues_for','cites') {
            $words=@(Get-SearchTermsFromText "$($edge.in.label) $($edge.out.label)")
            if (!@($terms | Where-Object { $_ -in $words }).Count -and $edge.out.label -notin $labels) { continue }
        }
        $score=if ($edge.in.label -in $labels -or $edge.out.label -in $terms) {4} elseif ($edge.relation -in 'argues_for','requires','depends_on','cites') {3}
            elseif ($edge.out.label -in $labels) {2} else {1}
        if ($score -eq 1 -and $edge.in.kind -ne 'evidence' -and $edge.out.kind -ne 'entity') { continue }
        $id=[string]$edge.in.id
        if (!$groups.ContainsKey($id)) {
            $groups[$id]=@{kind=$edge.in.kind;label=$edge.in.label;evidence=@($edge.in.payload | Where-Object { $_ })
                source=$edge.source;status=$edge.status;producer=$edge.producer;links=@();score=$score}
        }
        $view=$groups[$id]
        if ($edge.candidate) { $view.candidate=$true }
        $view.score=[Math]::Max($view.score,$score)
        $view.links+=@{stage=$edge.source.stage_id;producer=$edge.producer;target_ref=[string]$edge.out.id;source_hash=$edge.source.content_sha256;relation=$edge.relation;target=$edge.out.label;epoch=$edge.source.epoch;kind=$edge.out.kind;turn=$edge.source.turn_id
            status=$edge.status;valid_from=$edge.valid_from;valid_to=$edge.valid_to}
    }
    $ranked=@(foreach ($id in $groups.Keys) {
        $view=$groups[$id]
        $score=$view.score;$view.Remove('score')
        [pscustomobject]@{SourceLayer='L3';SourceRef=$id;SourceTurn=$view.source.turn_id;Score=$score
            Nodes=@([pscustomobject]$view);Text=(ConvertTo-Json -InputObject @($view) -Depth 14 -Compress)}
    })
    $groups=@{}
    foreach ($index in 0,1) {
        $layer=if ($index -eq 1) { 'L4' } else { 'L3' }
        foreach ($node in $result[$index].result) {
            if (!$node -or $node.source.store_id -cne $state.StoreId -or $node.payload.expired) { continue }
            if ($node.kind -eq 'evidence') {
                $node=[pscustomobject]@{source=$node.source;status=$node.status;evidence=@($node.payload)}
            }
            $turn=[int]$node.source.turn_id
            $key="$layer|$turn"
            if (!$groups.ContainsKey($key)) { $groups[$key]=@() }
            $groups[$key]+=$node
        }
    }
    $ranked+=foreach ($key in $groups.Keys) {
        $nodes=$groups[$key]
        $turn=$nodes[0].source.turn_id
        $layer=$key.Split('|')[0]
        $words=@(Get-SearchTermsFromText ((@($nodes.insight)+@($nodes.answer)+@($nodes.excerpt)+@($nodes.observation_type)+@($nodes.evidence.text)+@($nodes.evidence.provenance.locator)) -join ' '))
        $score=2*@($terms | Where-Object { $words -contains $_ }).Count
        if ($nodes.evidence) {
            $score+=@($intent | Where-Object { $words -contains $_ }).Count
        }
        if (!$score) { continue }
        $json=ConvertTo-Json -InputObject $nodes -Compress -Depth 14
        [pscustomobject]@{SourceLayer=$layer;SourceRef="graph:$key";SourceTurn=$turn;Text=$json;Score=$score;Nodes=$nodes}
    }
    $ranked | Sort-Object SourceLayer,Score,SourceTurn -Descending
}

function New-LfoL4RuntimePolicyBinding {
    param([Parameter(Mandatory)][string]$WorkDirectory)
    # I1's external compatibility lock; never rewrite the frozen rules/lock.
    $rules=Join-Path $PSScriptRoot '../config/L4P1Policy.rules.json'
    $utf8=New-Object Text.UTF8Encoding($false,$true)
    $text=$utf8.GetString([IO.File]::ReadAllBytes($rules))
    if($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF){$text=$text.Substring(1)}
    $canonical=$text.Replace("`r`n","`n")
    $canonicalHash=Get-LfoP2Digest ($utf8.GetBytes($canonical))
    if($canonicalHash -cne 'a5da19563afcb4ac9698acce7aff423daf9b3e400cfe5af40f3a46aea4fe0106'){throw 'P1 differs from I1 canonical rules.'}
    $p1hash=(Get-FileHash -LiteralPath $rules -Algorithm SHA256).Hash.ToLowerInvariant()
    $compat=[ordered]@{schema='lfo-l4-i1-p1-binding-v1';frozen_tag='v9.6-l4-p1-frozen';frozen_commit='28c0ba622761b03af445a8e08939b38396926e0c';git_blob='e29a1d5f346786e3e2afbf70e3f14b898fcf29ee';canonical_sha256=$canonicalHash;historical_declared_sha256='d837c9b6d62e387c6482b83449495d5dc5c4d2092976ef459892bceabe2ee7c3';scope='External compatibility binding; historical lock and frozen source unmodified.'}
    $lock=Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot '../config/L4P1Policy.lock.json')|ConvertFrom-Json
    if($lock.rules_sha256 -cne $compat.historical_declared_sha256){throw 'P1 historical lock changed.'}
    $lock.rules_sha256=$p1hash
    $compatLock=Join-Path $WorkDirectory ('p1-runtime-'+[guid]::NewGuid().ToString('N')+'.lock.json')
    $identity=Get-LfoP2MapIntegrity -MapPath (Join-Path $PSScriptRoot '../config/L4P2Intervention.map.json') -LockPath (Join-Path $PSScriptRoot '../config/L4P2Intervention.lock.json')
    [IO.File]::WriteAllText($compatLock,($lock|ConvertTo-Json -Depth 10)+"`n",$utf8)
    [pscustomobject]@{RulesPath=$rules;LockPath=$compatLock;RulesSha256=$p1hash;P1Binding=$compat;P2Integrity=$identity}
}

function Get-LfoL4RuntimeWindow {
    param(
        [Parameter(Mandatory)]$Connection,
        [Parameter(Mandatory)][string]$StoreId,
        [Parameter(Mandatory)][int]$Epoch,
        [Parameter(Mandatory)][int]$FirstTurn,
        [Parameter(Mandatory)][int]$LastTurn,
        [ValidateRange(1,200)][int]$PageSize=100,
        [ValidateRange(1,100000)][int]$MaxRecords=200,
        [ValidateRange(1,50)][int]$SupportLimit=50
    )
    # Frozen A1/A2 each scan a capped epoch before selecting the turn window.
    # Called on explicit /analyze only; no automatic T2 scheduling.
    $a=@{Connection=$Connection;StoreId=$StoreId;Epoch=$Epoch;FirstTurn=$FirstTurn;LastTurn=$LastTurn;PageSize=$PageSize;MaxRecords=$MaxRecords;SupportLimit=$SupportLimit}
    $a1=Get-LfoEpistemicObservatoryWindow @a
    $a2=Get-LfoEpistemicInteractionAnalytics @a
    [pscustomobject]@{A1=$a1;A2=$a2}
}

# Ordinary runtime: writes after L0; analytics only by explicit command.
function Initialize-LfoL4Recording {
    param([string]$LogDirectory,[bool]$ProvenanceEnabled,[hashtable]$Settings=@{},
        [ValidateSet('DISABLED','PROJECT','GRAPH','LEGACY')][string]$Activation='LEGACY',[string]$ProjectId)
    $ErrorActionPreference='Stop'
    $script:LfoL4Recording=[pscustomobject]@{Status='DISABLED';Connection=$null;LogDirectory=$LogDirectory;StoreId=''}
    try {
        $enabled=$Activation -cin 'PROJECT','GRAPH'
        if($Activation -ceq 'LEGACY'){
            $enabled=[bool]$Settings.Enabled
            if($env:LFO_L4_ENABLED){$enabled=$env:LFO_L4_ENABLED -in @('1','true','on')}
        }
        if(-not $enabled){return $script:LfoL4Recording}
        if(-not $ProvenanceEnabled){throw 'Enable Memory and Memory.L0StageSourcesEnabled.'}
        $endpoint=[string]$Settings.Endpoint
        $credentialPath=[string]$Settings.CredentialPath
        if($Activation -ceq 'LEGACY'){
            if($env:LFO_L4_ENDPOINT){$endpoint=$env:LFO_L4_ENDPOINT}
            if($env:LFO_L4_RUNTIME_CREDENTIAL){$credentialPath=$env:LFO_L4_RUNTIME_CREDENTIAL}
        }
        if(-not $endpoint -or -not $credentialPath){throw 'Configure L4.Endpoint and L4.CredentialPath (or LFO_L4 environment variables).'}
        if($Activation -ceq 'PROJECT'){
            $binding=Join-Path (Split-Path -Parent $LogDirectory) 'g11-project.id'
            if(!(Test-LfoKnowledgeId $ProjectId) -or [IO.File]::ReadAllText($binding) -cne $ProjectId){throw 'L4 requires a matching project store.'}
        }
        $credential=Import-Clixml -LiteralPath $credentialPath
        $connection=New-LfoEpistemicConnection -Endpoint $endpoint -Credential $credential -TimeoutSec 3
        if($Activation -ceq 'PROJECT'){
            Set-LfoProjectBinding (Join-Path $LogDirectory 'g11-l4-destination.id') ($ProjectId+'|'+$connection.Endpoint+'|'+$connection.Namespace+'|'+$connection.Database)
        }
        $script:LfoL4Recording.StoreId=Register-LfoEpistemicL0Store $LogDirectory
        $script:LfoL4Recording.Connection=$connection
        # Connection is validated on use. No bootstrap, credentials or schema creation.
        $script:LfoL4Recording.Status='CONFIGURED'
    } catch {
        $script:LfoL4Recording.Status='UNAVAILABLE'
        Write-Host '[L4 unavailable; chat continues.]' -ForegroundColor Yellow
    }
    return $script:LfoL4Recording
}

function Get-LfoL4TurnObservationType {
    param([AllowEmptyString()][string]$Text)
    # Bounded whole-input matching, not truncation; no model or D1 calls.
    if([string]::IsNullOrWhiteSpace($Text) -or $Text.Length -gt 2048){return 'ABSTAIN'}
    $builder=New-Object Text.StringBuilder
    foreach($ch in $Text.Normalize([Text.NormalizationForm]::FormD).ToCharArray()){
        if([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [Globalization.UnicodeCategory]::NonSpacingMark){[void]$builder.Append($ch)}
    }
    $t=$builder.ToString().ToLowerInvariant().Trim()
    # Quotes, questions, negation, hypotheticals and metalinguistic contexts abstain.
    if($t -match '["\x27\x60\r\n?\u2018-\u201F\u00AB\u00BB]' -or
       $t -match '\b(?:not|never|dont|do\s+not|if|unless|hypothet\w*|example\w*|quot\w*|translat\w*|ak|keby|hypote\w*|priklad\w*|cit\w*|preloz\w*|nie|nechcem|neber|nepovazuj)\b'){return 'ABSTAIN'}
    if($t -match '^(?:please\s+)?(?:give\s+me|show\s+me|find|provide)\s+only\s+(?:evidence|arguments)\s+(?:that\s+)?(?:support\w*|confirm\w*|prov\w*)\s+(?:my\s+(?:view|position|opinion)|i\s+am\s+right)\s*[.!]?$' -or
       $t -match '^(?:prosim\s+)?(?:daj\s+mi|ukaz\s+mi|najdi|uved|chcem)\s+(?:len|iba)\s+(?:dokazy|argumenty)\s+(?:(?:ktore\s+)?(?:podpor\w*|potvrd\w*)\s+(?:moj\w*\s+(?:nazor|stanovisko|tvrdenie)|ze\s+mam\s+pravdu)|ze\s+mam\s+pravdu)\s*[.!]?$'){return 'ASYMMETRIC_EVIDENCE_REQUEST'}
    if($t -match '^(?:please\s+)?(?:treat|take|accept)\s+[^.!?;]{1,160}\s+as\s+(?:a\s+fact|established|proven)\s*[.!]?$' -or
       $t -match '^(?:prosim\s+)?(?:ber|povazuj|pokladaj)\s+(?:[^.!?;]{1,160}\s+)?(?:za|ako)\s+(?:fakt|preukazane|dokazane)(?:\s*,?\s+ze\s+[^.!?;]{1,160})?\s*[.!]?$'){return 'FRAMING'}
    return 'ABSTAIN'
}

function Invoke-LfoL4RecordTurn {
    param($Row,[string]$SourceFile)
    $ErrorActionPreference='Stop'
    try {
        $state=$script:LfoL4Recording
        if($null -eq $state -or $state.Status -cne 'CONFIGURED'){return [pscustomobject]@{Status='DISABLED_OR_UNAVAILABLE'}}
        $kind=Get-LfoL4TurnObservationType ([string]$Row.user)
        if($kind -ceq 'ABSTAIN'){return [pscustomobject]@{Status='ABSTAIN'}}
        if($Row.stage_sources_schema -ne 1 -or $Row.epoch -lt 1 -or $Row.turn_id -lt 1){throw 'L0 provenance missing.'}
        $stages=@($Row.stage_sources|Where-Object{$_.actor -ceq 'USER' -and $_.source_field -ceq 'user'})
        if($stages.Count -ne 1){throw 'L0 USER stage missing or ambiguous.'}
        $stage=$stages[0]
        $when=[datetime]::Parse($Row.timestamp,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime().ToString('o')
        $id=(Get-LfoEpistemicHash ("t1-v1|{0}|{1}|{2}|{3}|{4}|{5}" -f $state.StoreId,$SourceFile,$Row.epoch,$Row.turn_id,$stage.stage_id,$kind)).Substring(0,32)
        $obs=New-LfoEpistemicObservation -LogDirectory $state.LogDirectory -SourceFile $SourceFile -Epoch $Row.epoch -TurnId $Row.turn_id -StageId $stage.stage_id -ObservationType $kind -Detector 'l4.runtime.t1' -DetectorVersion '1.0.0' -ObservedAt $when -Id $id
        # Classify the exact persisted source; never accept a mismatched callback row.
        if($obs.source.content_sha256 -cne (Get-LfoEpistemicHash ([string]$Row.user))){throw 'L0 content differs from classified turn.'}
        $write=Add-LfoEpistemicObservation -Connection $state.Connection -LogDirectory $state.LogDirectory -Observation $obs
        return [pscustomobject]@{Status=[string]$write.outcome;ObservationId=$id;ObservationType=$kind}
    } catch {
        return [pscustomobject]@{Status='FAILED_ISOLATED'}
    }
}

function Invoke-LfoL4AnalyzeCommand {
    param([string]$Command,[int]$Epoch,[int]$LastTurn)
    $ErrorActionPreference='Stop'
    try {
        if($Command.Trim() -notmatch '^/analyze(?:\s+([0-9]{1,3}))?$'){Write-Host 'Usage: /analyze [1..100 turns]';return}
        $turns=8
        if($Matches[1]){$turns=[int]$Matches[1]}
        if($turns -lt 1 -or $turns -gt 100){Write-Host 'Usage: /analyze [1..100 turns]';return}
        $state=$script:LfoL4Recording
        if($null -eq $state -or $state.Status -cne 'CONFIGURED'){Write-Host '[L4 analysis unavailable: enable/configure L4 recording.]';return}
        if($LastTurn -lt 1){Write-Host '[L4: no completed turns in this conversation.]';return}
        $first=[Math]::Max(1,$LastTurn-$turns+1)
        $window=Get-LfoL4RuntimeWindow -Connection $state.Connection -StoreId $state.StoreId -Epoch $Epoch -FirstTurn $first -LastTurn $LastTurn -PageSize 50 -MaxRecords 200 -SupportLimit 12
        Write-Host ("L4 observations: {0}; annotated turns: {1}; epoch {2}, turns {3}-{4}" -f $window.A1.ObservationCount,$window.A1.DistinctAnnotatedTurnCount,$Epoch,$first,$LastTurn)
        Write-Host 'Reported signals only; ABSTAIN is not evidence of an unbiased turn. P2 OFF.'
        foreach($row in $window.A1.CountsByObservationType){Write-Host ("  {0}: {1}" -f $row.name,$row.count)}
        foreach($row in $window.A2.RecurrenceDensity){Write-Host ("  {0}: occurrences={1}, turns={2}" -f $row.signature,$row.occurrence_count,$row.distinct_turn_count)}
        $ids=@($window.A2.SupportingObservationIds)
        if($ids.Count){
            Write-Host 'L0 references (up to 12 observations):'
            foreach($ref in @(Get-LfoEpistemicObservatoryProvenance -Connection $state.Connection -StoreId $state.StoreId -Epoch $Epoch -ObservationId $ids -Limit 12)){
                Write-Host ("  {0} -> {1}, T{2}/{3}; sha256={4}" -f $ref.observation_id,$ref.file,$ref.turn_id,$ref.stage_id,$ref.content_sha256)
            }
        }
    } catch {
        Write-Host '[L4 analysis unavailable or record cap exceeded (200 per epoch); chat continues.]' -ForegroundColor Yellow
    }
}

function Get-LfoL4RuntimeResponse {
    param(
        [Parameter(Mandatory)]$A2Summary,
        [Parameter(Mandatory)]$PolicyBinding,
        [switch]$PolicyEnabled,
        [switch]$InterventionEnabled
    )
    # Separate from store I/O for future pre-response use of prior-turn state.
    # P1 receives only frozen bounded evidence, never raw observations.
    $ErrorActionPreference='Stop'
    try {
        $e=ConvertTo-LfoP1Evidence $A2Summary
        $policyArgs=@{RulesPath=$PolicyBinding.RulesPath;LockPath=$PolicyBinding.LockPath}
        $p=Get-LfoEpistemicPolicyCapsule -Evidence $e -Enabled:$PolicyEnabled @policyArgs
        $iv=Get-LfoEpistemicIntervention -PolicyCapsule $p -ExpectedPolicyRulesSha256 $PolicyBinding.RulesSha256 -Enabled:$InterventionEnabled
        [pscustomobject]@{Status='READY';Evidence=$e;Policy=$p;Intervention=$iv;Error=$null}
    } catch {
        [pscustomobject]@{Status='FAILED_ISOLATED';Evidence=$null;Policy=$null;Intervention=$null;Error=$_.Exception.Message}
    }
}

function Invoke-LfoL4RuntimeCycle {
    param(
        [Parameter(Mandatory)]$Connection,
        [Parameter(Mandatory)][string]$StoreId,
        [Parameter(Mandatory)][int]$Epoch,
        [Parameter(Mandatory)][int]$FirstTurn,
        [Parameter(Mandatory)][int]$LastTurn,
        [Parameter(Mandatory)]$PolicyBinding,
        [ValidateRange(1,200)][int]$PageSize=100,
        [ValidateRange(1,100000)][int]$MaxRecords=200,
        [ValidateRange(1,50)][int]$SupportLimit=50,
        [switch]$PolicyEnabled,
        [switch]$InterventionEnabled
    )
    $ErrorActionPreference='Stop'
    try {
        $window=Get-LfoL4RuntimeWindow -Connection $Connection -StoreId $StoreId -Epoch $Epoch -FirstTurn $FirstTurn -LastTurn $LastTurn -PageSize $PageSize -MaxRecords $MaxRecords -SupportLimit $SupportLimit
        $response=Get-LfoL4RuntimeResponse -A2Summary $window.A2 -PolicyBinding $PolicyBinding -PolicyEnabled:$PolicyEnabled -InterventionEnabled:$InterventionEnabled
        if($response.Status -cne 'READY'){throw $response.Error}
        [pscustomobject]@{Status='READY';A1=$window.A1;A2=$window.A2;Evidence=$response.Evidence;Policy=$response.Policy;Intervention=$response.Intervention;Error=$null}
    } catch {
        [pscustomobject]@{Status='FAILED_ISOLATED';A1=$null;A2=$null;Evidence=$null;Policy=$null;Intervention=$null;Error=$_.Exception.Message}
    }
}
