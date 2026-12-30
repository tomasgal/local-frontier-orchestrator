# LOCAL declares grounded changes. Only the runtime constructs typed L2 operations.
# Do not force a numeric unit into the model's subject enum.
function Get-LfoDeltaAnchors($Words) {
    $previous=''
    foreach ($word in $Words) {
        if ((Test-LfoNameAnchor $word) -and $previous -notmatch '^\d+$') { $word }
        if ($word) { $previous=$word }
    }
}

function Get-LfoSemanticDeltaSchema {
    $fields=[ordered]@{}
    foreach ($key in 'subject','attribute','value','evidence') {
        $fields[$key]=@{type='string';minLength=1;maxLength=240}
    }
    $tokens=$script:LfoTurnContext.Query -split '[\s,.;:!?]+'
    $words=@($tokens | Where-Object { $_ } | Select-Object -Unique)
    $names=@(Get-LfoDeltaAnchors $tokens | Select-Object -Unique)
    if ($names.Count) { $fields.subject.enum=$names }
    elseif (@($script:RuntimeState.executive | Where-Object { $_.slot -eq 'SUBJECT' -and $_.origin -eq 0 }).Count -eq 1) {
        $fields.subject.description='Use @active for the same object. Never append an attribute.'
    }
    if ($words.Count -and $words.Count -le 64) { $fields.attribute.enum=$words }
    $fields.attribute.description='One exact attribute word. One item per quantity or decision.'
    $fields.value.description='Copy its new value exactly, including units.'
    $fields.kind=@{type='string';enum=@('fact','requirement','decision','hypothesis','proposal')}
    @{type='array';maxItems=6;items=@{type='object';properties=$fields;required=@($fields.Keys);additionalProperties=$false}}
}

# Normalize only independently verifiable cardinal literals. Keep quoted text in L0.
$script:LfoCardinals=@{}
foreach ($series in 'nula jeden dva tri štyri päť šesť sedem osem deväť desať jedenásť dvanásť trinásť štrnásť pätnásť šestnásť sedemnásť osemnásť devätnásť','zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen') {
    $i=0
    foreach ($word in $series.Split(' ')) { $script:LfoCardinals[$word]=[string]$i; $i++ }
}

function ConvertFrom-LfoSemanticDelta($Prompt,$Delta,$Claims=@{}) {
    if (!$Delta.Count) { return }
    $focus=@($script:RuntimeState.executive | Where-Object { $_.slot -eq 'SUBJECT' -and $_.origin -eq 0 })
    # Match on a working copy only. Preserve sentence boundaries and the raw L0 input.
    $Prompt=$Prompt -replace '[^\S\r\n]+',' '
    $words=$Prompt -split '[\s,.;:!?]+'
    $anchors=@(Get-LfoDeltaAnchors $words | Select-Object -Unique)
    $clauses=$Prompt.Trim() -split '(?<=[.!?;])\s+|\r?\n'
    $prior=@($script:LfoTurnContext.MemorySources | Where-Object { $_.SourceLayer -eq 'L2' -and !$_.PriorScope })
    $items=@{}
    $checked=@{}
    $quantity='(?<![\p{L}\d])(-?(?:\d{1,3}(?:[ \u00a0\u202f]\d{3})+|\d+)(?:[.,]\d+)?)(?![\d]|[.,]\d)'
    for ($i=0;$i -lt $Delta.Count;$i++) {
      $id="c$($i+1)"
      try {
        $d=$Delta[$i]
        $Claims[$id]='REJECTED:shape'
        if ($d.subject -isnot [string] -or $d.attribute -isnot [string] -or $d.value -isnot [string] -or
            $d.evidence -isnot [string] -or $d.kind -isnot [string]) { continue }
        $quote=($d.evidence -replace '[^\S\r\n]+',' ').Trim().TrimEnd('.',',').TrimEnd()
        $value=($d.value -replace '[^\S\r\n]+',' ').Trim()
        $attr=[string]$d.attribute
        $kind=[string]$d.kind
        $old=$null
        $Claims[$id]='REJECTED:evidence'
        if (!$quote -or !$value -or !$attr -or !$Prompt.Contains($quote)) { continue }
        $Claims[$id]='REJECTED:role'
        if ($kind -cin 'proposal','hypothesis') { $Claims[$id]='REJECTED:nonpersistent';continue }
        if ($kind -cnotin 'fact','requirement','decision') { continue }
        $span=@($clauses | Where-Object { $_.Contains($quote) })
        $Claims[$id]='UNRESOLVED:scope'
        if ($span.Count -ne 1 -or $Delta.Count -gt 6) { continue }
        $clause=$span[0]
        $Claims[$id]='REJECTED:modality'
        if (!$checked.ContainsKey($clause)) {
            $unsafe=(!(Test-DeclarativeStateUpdatePrompt $clause) -or $clause.Contains('?') -or
                $Prompt -match '[\u0022\u0027\u0060\u2018\u2019\u201C\u201D\u201E]' -or
                (ConvertTo-SearchText $clause) -match '\b(if|suppose|assume|hypothetical\w*|propos\w*|suggest\w*|ak|keby|vraj|podla|mozno|navrhujem|odporuc\w*|hypote\w*|predpoklad\w*|nie|nebol\w*|neschval\w*|not|never|recommend\w*|would|could|might|maybe|alebo|or)\b')
            $checked[$clause]=@{Unsafe=$unsafe;Choices=@(Get-LfoUserChoices $clause '')}
        }
        if ($checked[$clause].Unsafe) { continue }
        # A substring is not evidence for a different word or number.
        if ($clause -cnotmatch ('(?<![\p{L}\d])'+[regex]::Escape($quote)+'(?![\p{L}\d])')) { continue }

        # A qualified model label may identify an existing owner, never a predicate.
        $Claims[$id]='UNRESOLVED:owner'
        $subject=[string]$d.subject
        $active=$false
        if (!$subject) { continue }
        $owners=$anchors
        if ($anchors.Count -gt 1) {
            $owners=@($anchors | Where-Object { $_ -cin ($clause -split '[\s,.;:!?]+') })
            if ($owners.Count -ne 1) { continue }
        }
        if ($owners.Count) {
            if ($subject -cne $owners[0] -and !($subject -ceq '@active' -and $focus.Count -eq 1 -and $focus[0].note -ceq $owners[0])) { continue }
            $subject=$owners[0]
        } elseif ($focus.Count -eq 1 -and ($subject -ceq '@active' -or $subject -ceq $focus[0].note -or
            $subject.StartsWith(($focus[0].note+'.'),[StringComparison]::Ordinal))) {
            $active=$true
            $subject=$focus[0].note
        } elseif ($subject -cnotin ($clause -split '[\s,.;:!?]+') -or $subject -ceq '@active' -or $subject -eq $value) { continue }
        $Claims[$id]='UNRESOLVED:attribute'
        $tokens=$quote -split '[\s,.;:!?]+'
        $attribute=ConvertTo-LfoEntityNameKey $attr
        if ($attr -notin $tokens -or $attr -eq $subject -or ($attr -eq $value -and $kind -ne 'decision') -or $attribute -notmatch '^[a-z][a-z0-9]*$') { continue }
        $known=@($prior | Where-Object { $_.Subject -ceq $subject -and $_.Predicate.StartsWith($kind+'_') })
        $type='SET_TEXT';$unit=''
        $approval=$checked[$clause].Choices
        $Claims[$id]='REJECTED:authority'
        if ($kind -eq 'decision') {
            if (!$approval.Count) {
                # A replacement must identify the entire earlier choice and
                # explicitly authorize its complete successor in the same clause.
                $old=@($known | Where-Object { $_.Literal -and $quote.StartsWith(($_.Literal+' '),[StringComparison]::OrdinalIgnoreCase) })
                if ($old.Count -ne 1 -or $quote -cne $clause.TrimEnd('.','!',';')) { continue }
                $tail=$quote.Substring($old[0].Literal.Length+1).Split(' ',3)
                if ($tail.Count -ne 3 -or (ConvertTo-SearchText $tail[0]) -notin 'nahradzam','nahradzame','nahradim','nahradime' -or
                    !(Test-LfoPhraseMatch 'schvalena' $tail[1]) -or !(Test-LfoPhraseMatch $tail[2] $value)) { continue }
                $attribute=$old[0].Predicate.Split('_')[1]
                $value=$tail[2]
            } elseif ($approval.Count -ne 1 -or !$approval[0].Contains($quote)) { continue }
            else {
                # Retain exact user wording, including modifiers, even when the
                # model returned a nominative form or only the object head.
                $body=($quote.TrimEnd('.','!',';'))
                if ((ConvertTo-SearchText $body) -match (Get-LfoDecisionPrefix)) { $body=$body.Substring($Matches[0].Length) }
                if (!(Test-LfoPhraseMatch $body $value -Within)) { continue }
                $value=$body
            }
        } elseif ($approval.Count) { continue }
        else {
            $Claims[$id]='UNRESOLVED:value'
            $parts=$value.Split(' ',2)
            if ($script:LfoCardinals.ContainsKey($parts[0])) { $value=$script:LfoCardinals[$parts[0]]+' '+$parts[1];$value=$value.Trim() }
            if ($value -match '^(-?(?:\d{1,3}(?:[ \u00a0\u202f]\d{3})+|\d+)(?:[.,]\d+)?)(?:\s*([\p{L}%]+))?$') {
                $number=$Matches[1];$suffix=$Matches[2]
                $value=($number -replace '\s','').Replace(',','.')
                $numbers=@([regex]::Matches($clause,$quantity) | Where-Object { ($_.Value -replace '\s','').Replace(',','.') -ceq $value })
                $written=@($tokens | Where-Object { $script:LfoCardinals[$_] -ceq $value })
                if (($numbers.Count+$written.Count) -ne 1) { continue }
                $literal=if ($numbers.Count) { $numbers[0].Value } else { $written[0] }
                if (!$quote.Contains($literal) -or $attr -eq $literal) { continue }
                $at=$quote.IndexOf($literal,[StringComparison]::Ordinal)
                if ($at -lt 0) { continue }
                $tail=$quote.Substring($at+$literal.Length).TrimStart()
                if (!$suffix -and $tail -and (Test-LfoNameAnchor ($tail -split '[\s,.;:!?]+')[0])) { continue }
                $type=if ($value.Contains('.')) {'SET_REAL'} else {'SET_INTEGER'}
                if ($suffix -and $suffix -eq $attr) { $suffix='' }
                if ($suffix -and $quote -match ([regex]::Escape($literal)+'\s*'+[regex]::Escape($suffix)+'(?![\p{L}\d])')) {
                    $unit=if ($suffix -eq '%') {'percent'} else { ConvertTo-LfoEntityNameKey $suffix }
                } elseif ($suffix) {
                    # Count nouns are not units. Only reuse a unique, already
                    # recorded count explicitly named in the current evidence.
                    $nounKeys=@($tokens | ForEach-Object { ConvertTo-LfoEntityNameKey $_ })
                    $counts=@($known | Where-Object {
                        $p=$_.Predicate.Split('_')
                        $p.Count -eq 2 -and $p[1] -in $nounKeys -and
                            (Test-LfoPhraseMatch $p[1] $suffix -CountNoun)
                    })
                    if ($counts.Count -ne 1) { continue }
                    $attribute=$counts[0].Predicate.Split('_')[1]
                }
            } else {
                if ($quote -cnotmatch ('(?<![\p{L}\d])'+[regex]::Escape($value)+'(?![\p{L}\d]|[.,]\d)')) { continue }
                if ($value -cin 'true','false') { $type='SET_BOOLEAN' }
            }
        }
        $Claims[$id]='UNRESOLVED:binding'
        $key=$kind+'_'+$attribute
        if ($unit) { $key+='_'+$unit }
        $bindings=@($known | Where-Object { Test-LfoPhraseMatch $_.Predicate.Split('_',3)[1] $attribute })
        if ($bindings.Count -gt 1) { continue }
        if ($bindings.Count) {
            $key=$bindings[0].Predicate
            if ([string]$key.Split('_',3)[2] -ne $unit) { continue }
        }
        $Claims[$id]='REJECTED:type'
        $parsed=ConvertFrom-LfoStructuredMemoryOps @(@{op=$type;subject=$subject;subject_type='project';predicate=$key;target=$value})
        if ($parsed.Valid.Count -ne 1) { continue }
        $op=$parsed.Valid[0]
        if ($kind -eq 'decision' -and $old.Count) { $op | Add-Member NoteProperty PriorFact $old[0].SourceRef }
        if ($active) { $op | Add-Member NoteProperty RequiresCurrent $true }
        $slot=$subject+'|'+$key
        $Claims[$id]='UNRESOLVED:conflict'
        if ($items.ContainsKey($slot)) {
            $old=$items[$slot]
            if (!$old) { continue }
            if ($old.Op -cne $op.Op -or $old.TypedValue -cne $op.TypedValue) { $items[$slot]=$null;continue }
            $old.ClaimIds+=$id
        } else {
            $op | Add-Member NoteProperty ClaimIds @($id)
            $items[$slot]=$op
        }
      } catch { $Claims[$id]='FAILED:transform' }
    }
    $items.Values | Where-Object { $_ } | Sort-Object { $_.ClaimIds[0] }
}

# Positional operation IDs survive coalescing. Resolve only after COMMIT.
function Complete-LfoDeltaClaims($Claims,$Ops,$Result) {
    for ($i=0;$i -lt $Ops.Count;$i++) {
        $state='FAILED:store'
        if ($Result.Status -eq 'applied' -and $Result.Results.Count -gt $i) {
            $state=switch ($Result.Results[$i].Status) {
                written { 'COMMITTED:write' }
                duplicate { 'UNCHANGED:same' }
                ambiguous { 'UNRESOLVED:identity' }
                stale { 'UNRESOLVED:revision' }
                default { 'FAILED:result' }
            }
        }
        foreach ($id in $Ops[$i].ClaimIds) { $Claims[$id]="$state@$($i+1)" }
    }
}

function Get-LfoStructuredMemoryOperationSchema([int]$MaxOps = 6) {
    return @{
        type = 'array'
        maxItems = $MaxOps
        items = @{
            type = 'object'
            properties = @{
                op = @{
                    type = 'string'
                    enum = @(
                        'SET_TEXT',
                        'SET_INTEGER',
                        'SET_REAL',
                        'SET_BOOLEAN',
                        'ADD_RELATION'
                    )
                }
                subject = @{
                    type = 'string'
                    maxLength = 80
                }
                subject_type = @{
                    type = 'string'
                    maxLength = 40
                }
                predicate = @{
                    type = 'string'
                    pattern = '^[a-z][a-z0-9_]{0,47}$'
                }
                target = @{
                    type = 'string'
                    description = 'Literal scalar value only, or an entity name for ADD_RELATION. SET_INTEGER uses digits without units.'
                    maxLength = 160
                }
                target_entity_type = @{
                    description = 'Empty string for every SET operation. Entity type for ADD_RELATION only.'
                    type = 'string'
                    maxLength = 40
                }
            }
            required = @(
                'op',
                'subject',
                'subject_type',
                'predicate',
                'target',
                'target_entity_type'
            )
            additionalProperties = $false
        }
    }
}

function ConvertFrom-LfoStructuredMemoryOps($RawOps, [int]$MaxOps = 6) {
    $valid = @()
    $rejected = @()

    if ($null -eq $RawOps) {
        return [pscustomobject]@{
            Valid = @()
            Rejected = @()
        }
    }

    $items = @($RawOps)
    if ($items.Count -gt $MaxOps) {
        $rejected += [pscustomobject]@{
            Reason = 'too-many-operations'
            Raw = $null
        }
        $items = @($items | Select-Object -First $MaxOps)
    }

    foreach ($item in $items) {
        try {
            $op = ([string]$item.op).Trim().ToUpperInvariant()
            $subject = ([string]$item.subject).Trim()
            $subjectType = ([string]$item.subject_type).Trim().ToLowerInvariant()
            $predicate = ([string]$item.predicate).Trim().ToLowerInvariant()
            $rawTarget = ([string]$item.target).Trim()
            $target = $rawTarget
            $targetEntityType = ([string]$item.target_entity_type).Trim().ToLowerInvariant()
            $normalization = ''

            if ($op -notin @(
                'SET_TEXT',
                'SET_INTEGER',
                'SET_REAL',
                'SET_BOOLEAN',
                'ADD_RELATION'
            )) {
                throw "unsupported op '$op'"
            }
            if ([string]::IsNullOrWhiteSpace($subject)) {
                throw 'empty subject'
            }
            if ($predicate -notmatch '^[a-z][a-z0-9_]{0,47}$') {
                throw "invalid predicate '$predicate'"
            }
            if ([string]::IsNullOrWhiteSpace($target)) {
                throw 'empty target'
            }

            $targetType = switch ($op) {
                'SET_TEXT'     { 'text' }
                'SET_INTEGER'  { 'integer' }
                'SET_REAL'     { 'real' }
                'SET_BOOLEAN'  { 'boolean' }
                'ADD_RELATION' { 'entity' }
            }

            if ($op -ne 'ADD_RELATION' -and -not [string]::IsNullOrWhiteSpace($targetEntityType)) {
                throw "$op requires empty target_entity_type"
            }

            $typedValue = $target
            switch ($op) {
                'SET_INTEGER' {
                    # Qwen 4B occasionally serializes a scalar integer string as
                    # "{32}". Accept only this exact, semantics-preserving wrapper;
                    # do not repair arbitrary malformed numeric text.
                    if ($target -match '^\{(-?\d+)\}$') {
                        $target = $Matches[1]
                        $normalization = 'brace-wrapped-integer'
                    }
                    if ($target -notmatch '^-?\d+$') {
                        throw "invalid integer lexical form '$rawTarget'"
                    }
                    $parsed = [int64]0
                    if (-not [int64]::TryParse(
                        $target,
                        [Globalization.NumberStyles]::Integer,
                        [Globalization.CultureInfo]::InvariantCulture,
                        [ref]$parsed)) {
                        throw "integer out of range '$target'"
                    }
                    $typedValue = $parsed
                }
                'SET_REAL' {
                    if ($target -notmatch '^-?(?:\d+\.\d+|\d+|\.\d+)$') {
                        throw "invalid real lexical form '$target'"
                    }
                    $parsed = [double]0
                    if (-not [double]::TryParse(
                        $target,
                        [Globalization.NumberStyles]::Float,
                        [Globalization.CultureInfo]::InvariantCulture,
                        [ref]$parsed)) {
                        throw "invalid real '$target'"
                    }
                    $typedValue = $parsed
                }
                'SET_BOOLEAN' {
                    if ($target -ceq 'true') {
                        $typedValue = $true
                    } elseif ($target -ceq 'false') {
                        $typedValue = $false
                    } else {
                        throw "invalid boolean lexical form '$target'"
                    }
                }
            }

            $valid += [pscustomobject]@{
                Op = $op
                Subject = $subject
                SubjectType = $subjectType
                Predicate = $predicate
                Target = $target
                RawTarget = $rawTarget
                TargetType = $targetType
                TargetEntityType = $targetEntityType
                TypedValue = $typedValue
                Normalization = $normalization
            }
        } catch {
            $rejected += [pscustomobject]@{
                Reason = $_.Exception.Message
                Raw = $item
            }
        }
    }

    return [pscustomobject]@{
        Valid = @($valid)
        Rejected = @($rejected)
    }
}
