# Experimental D1 CONSTRUCT_OUTPUT. Trusted typed caller only. No I/O or model calls.
. (Join-Path $PSScriptRoot 'LfoG2PostArithmetic.ps1')

function Get-LfoG2ConstructionHash([string]$Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Test-LfoG2ConstructionFields($Object, [string[]]$Fields) {
    if ($Object -isnot [System.Collections.IDictionary] -or $Object.Count -ne $Fields.Count) { return $false }
    foreach ($key in $Object.Keys) {
        if ($key -isnot [string] -or $key -cnotin $Fields) { return $false }
    }
    return $true
}

function Read-LfoG2ConstructionOperand($Binding, $Sources, [string]$Unit) {
    if (!(Test-LfoG2ConstructionFields $Binding @('source_id', 'sha256', 'start', 'length')) -or
        $Binding.source_id -isnot [string] -or !$Sources.ContainsKey($Binding.source_id)) {
        throw 'MISSING_OR_INVALID_BINDING'
    }
    $source = $Sources[$Binding.source_id]
    if ($source.unit -cne $Unit) { throw 'UNIT_MISMATCH' }
    if ($Binding.sha256 -isnot [string] -or $Binding.sha256 -cne (Get-LfoG2ConstructionHash $source.text)) {
        throw 'SOURCE_CHANGED'
    }
    $start = $Binding.start
    $length = $Binding.length
    if ($start -isnot [int] -or $length -isnot [int] -or $start -lt 0 -or $length -lt 1 -or
        $start -ge $source.text.Length -or $length -gt ($source.text.Length - $start)) {
        throw 'INVALID_SPAN'
    }
    $end = $start + $length
    # A boundary must not split a number, an identifier or a unit attached to the number.
    if (($start -gt 0 -and $source.text[$start - 1] -match '[\p{L}\p{N}.,+%/-]') -or
        ($end -lt $source.text.Length -and $source.text[$end] -match '[\p{L}\p{N}.,+%/-]')) {
        throw 'PARTIAL_TOKEN'
    }
    $literal = $source.text.Substring($start, $length)
    if ($literal -cnotmatch '\A[+-]?[0-9]{1,9}(?:\.[0-9]{1,6})?\z') { throw 'UNSUPPORTED_NUMBER' }
    $value = [decimal]::Parse($literal, [Globalization.CultureInfo]::InvariantCulture)
    if ($Unit -ceq 'COUNT' -and ($value -lt 0 -or $value -ne [decimal]::Truncate($value))) {
        throw 'INVALID_COUNT'
    }
    [pscustomobject]@{
        value = $value; unit = $Unit; source_id = $Binding.source_id
        sha256 = $Binding.sha256; start = $start; length = $length
    }
}

function Get-LfoG2ExactRatePercent([decimal]$Hits, [decimal]$Total) {
    if ($Total -le 0 -or $Hits -gt $Total) { throw 'INVALID_RATE' }
    $numerator = $Hits * 100
    $percent = [decimal]::Round(($numerator / $Total), 6)
    # The bounded integer counts permit an exact multiplication check; no implicit rounding.
    if ($percent * $Total -ne $numerator) { throw 'ROUNDING_UNSPECIFIED' }
    return $percent
}

function Format-LfoG2ConstructionNumber([decimal]$Value) {
    $Value.ToString('0.######', [Globalization.CultureInfo]::InvariantCulture)
}

function Invoke-LfoG2ConstructOutput {
    [CmdletBinding()]
    param(
        [string]$Request,
        [string]$ScopeId,
        $Contract,
        [object[]]$Sources,
        [ValidateSet('UNKNOWN', 'CONSISTENT', 'CONFLICT')][string]$EvidenceState = 'UNKNOWN',
        [switch]$TrustedContract
    )
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $decision = [ordered]@{
        operation = 'CONSTRUCT_OUTPUT'; mode = 'D3'; state = 'ABSTAIN'; reason = 'NO_CONTRACT'
        scope_id = $ScopeId; output = $null; bindings = @()
        composition_ms = $null; verification_ms = $null; total_ms = $null
    }
    try {
        if ($null -eq $Contract) { throw 'NO_CONTRACT' }
        if (!$TrustedContract) { throw 'UNTRUSTED_CONTRACT' }
        if (!(Test-LfoG2ConstructionFields $Contract @('schema', 'scope_id', 'request_sha256', 'coverage', 'format', 'operator', 'operands'))) {
            throw 'INVALID_CONTRACT'
        }
        foreach ($field in @('schema', 'scope_id', 'request_sha256', 'coverage', 'format', 'operator')) {
            if ($Contract[$field] -isnot [string]) { throw 'INVALID_CONTRACT' }
        }
        if ($Contract.schema -cne 'g2-construction-v1' -or $Contract.format -cne 'DISPLAY_EQUALITY') {
            throw 'UNSUPPORTED_CONTRACT'
        }
        if ($Contract.coverage -cne 'EXACT_OUTPUT') { throw 'INCOMPLETE_CONTRACT' }
        if ([string]::IsNullOrWhiteSpace($ScopeId) -or $Contract.scope_id -cne $ScopeId -or
            [string]::IsNullOrWhiteSpace($Request) -or $Request.Length -gt 65536 -or
            $Contract.request_sha256 -cne (Get-LfoG2ConstructionHash $Request)) {
            throw 'REQUEST_MISMATCH'
        }
        if ($EvidenceState -cne 'CONSISTENT') { throw 'EVIDENCE_UNRESOLVED' }

        $sourcesById = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        if ($Sources.Count -lt 1 -or $Sources.Count -gt 64) { throw 'INVALID_SOURCE_SET' }
        foreach ($source in $Sources) {
            if (!(Test-LfoG2ConstructionFields $source @('id', 'scope_id', 'text', 'unit')) -or
                $source.scope_id -isnot [string] -or $source.scope_id -cne $ScopeId -or $source.id -isnot [string] -or
                [string]::IsNullOrWhiteSpace($source.id) -or $source.text -isnot [string] -or
                $source.text.Length -gt 4096 -or $source.unit -isnot [string] -or $sourcesById.ContainsKey($source.id)) {
                throw 'INVALID_SOURCE_SET'
            }
            $sourcesById.Add($source.id, $source)
        }

        switch -CaseSensitive ($Contract.operator) {
            'SUM' { $roles = @('left', 'right'); $unit = 'NUMBER'; $symbol = '+' }
            'DIFFERENCE' { $roles = @('left', 'right'); $unit = 'NUMBER'; $symbol = '-' }
            'RATE_CHANGE' { $roles = @('after_hits', 'after_total', 'before_hits', 'before_total'); $unit = 'COUNT'; $symbol = '-' }
            default { throw 'UNSUPPORTED_OPERATOR' }
        }
        if (!(Test-LfoG2ConstructionFields $Contract.operands $roles)) { throw 'INCOMPLETE_OPERANDS' }
        $operands = @{}
        $bindings = @(foreach ($role in $roles) {
            $operand = Read-LfoG2ConstructionOperand $Contract.operands[$role] $sourcesById $unit
            $operands[$role] = $operand.value
            $operand | Add-Member -NotePropertyName role -NotePropertyValue $role -PassThru
        })

        $operandSuffix = ''
        $resultSuffix = ''
        $scale = 1
        if ($Contract.operator -ceq 'RATE_CHANGE') {
            $left = Get-LfoG2ExactRatePercent $operands.after_hits $operands.after_total
            $right = Get-LfoG2ExactRatePercent $operands.before_hits $operands.before_total
            $operandSuffix = '\%'
            $resultSuffix = ' \text{percentage points}'
            $scale = 100
        } else {
            $left = $operands.left
            $right = $operands.right
        }
        $value = if ($symbol -ceq '+') { $left + $right } else { $left - $right }
        $lhs = (Format-LfoG2ConstructionNumber $left) + $operandSuffix
        $rhs = (Format-LfoG2ConstructionNumber $right) + $operandSuffix
        if ($right -lt 0) { $rhs = '(' + $rhs + ')' }
        $text = '$$' + $lhs + ' ' + $symbol + ' ' + $rhs + ' = ' + (Format-LfoG2ConstructionNumber $value) + $resultSuffix + '$$'
        $decision.composition_ms = $timer.Elapsed.TotalMilliseconds

        # The fixed renderer enforces format, units and operand order. The existing
        # POST parser independently checks the resulting equality on its numeric scale.
        $observation = (Get-LfoG2ArithmeticObservations $text).observations
        if (@($observation).Count -ne 1 -or $observation[0].state -cne 'EQUAL' -or
            $observation[0].right_value -ne ($value / $scale)) {
            throw 'VERIFICATION_FAILED'
        }
        $decision.output = $text
        $decision.bindings = $bindings
        $decision.mode = 'D1'
        $decision.state = 'CONSTRUCTED'
        $decision.reason = 'EXACT_BOUND_OUTPUT'
    } catch {
        $decision.reason = $_.Exception.Message
    } finally {
        $timer.Stop()
        $decision.total_ms = $timer.Elapsed.TotalMilliseconds
        if ($null -ne $decision.composition_ms) {
            $decision.verification_ms = $decision.total_ms - $decision.composition_ms
        }
    }
    [pscustomobject]$decision
}
