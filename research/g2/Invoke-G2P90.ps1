[CmdletBinding()]
param(
    [string]$ReplayDirectory,
    [string]$WorkRoot = (Join-Path (Get-Location).Path 'P90-results')
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../../src/LfoG2ConstructOutput.ps1')
$repository = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$p89Commit = '9cd218b676966a1e731c354313fde1eb0e7b17c5'
$utf8 = [Text.UTF8Encoding]::new($false)

function Assert-P90([bool]$Condition, [string]$Message) {
    if (!$Condition) { throw $Message }
}

function New-P90Case([string]$Id, [string]$Task, $Values, [string]$Operator, $Roles, [string]$Expected) {
    # The experiment adapter owns these typed annotations. It never derives
    # completeness, trust, units or operand roles from the prompt's wording.
    $scope = 'p90:' + $Id
    $sources = @(foreach ($name in $Values.Keys) {
        $unit = if ($Operator -ceq 'RATE_CHANGE') { 'COUNT' } else { 'NUMBER' }
        @{id = $name; scope_id = $scope; text = $name + ' = ' + $Values[$name]; unit = $unit}
    })
    $evidence = ($sources | ForEach-Object { $_.text }) -join [Environment]::NewLine
    $request = 'Supplied records:' + [Environment]::NewLine + $evidence + [Environment]::NewLine +
        [Environment]::NewLine + 'Task: ' + $Task
    $contract = $null
    if ($Operator) {
        $operands = @{}
        foreach ($role in $Roles.Keys) {
            $name = $Roles[$role]
            $text = $name + ' = ' + $Values[$name]
            $operands[$role] = @{
                source_id = $name; start = $name.Length + 3; length = $Values[$name].Length
                sha256 = Get-LfoG2ConstructionHash $text
            }
        }
        $contract = @{
            schema = 'g2-construction-v1'; scope_id = $scope; request_sha256 = Get-LfoG2ConstructionHash $request
            coverage = 'EXACT_OUTPUT'; format = 'DISPLAY_EQUALITY'; operator = $Operator; operands = $operands
        }
    }
    @{
        id = $Id; corpus = 'P90'; scope_id = $scope; sources = $sources; request = $request; contract = $contract
        trusted = $true; evidence_state = 'CONSISTENT'; expected_output = $Expected; reason = 'NO_CONTRACT'
        fallback = 'Fixture response retained verbatim.'; frozen = $null
    }
}

function Get-P90P89Bank {
    # Read the pinned bank as data. Never dot-source or execute the P89 runner.
    $lines = & git -C $repository show "$($p89Commit):research/g2/Invoke-G2P89.ps1"
    Assert-P90 ($LASTEXITCODE -eq 0) 'Pinned P89 commit is required in the local Git object database.'
    $tokens = $null
    $errors = $null
    $ast = [Management.Automation.Language.Parser]::ParseInput(($lines -join "`n"), [ref]$tokens, [ref]$errors)
    Assert-P90 (@($errors).Count -eq 0) 'Pinned P89 script failed to parse.'
    $assignments = $ast.FindAll({
        param($node)
        $node -is [Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left -is [Management.Automation.Language.VariableExpressionAst] -and
            $node.Left.VariablePath.UserPath -ceq 'bankJson'
    }, $false)
    Assert-P90 ($assignments.Count -eq 1) 'Missing P89 bank.'
    $rhs = $assignments[0].Right
    if ($rhs -is [Management.Automation.Language.PipelineAst] -and $rhs.PipelineElements.Count -eq 1) {
        $rhs = $rhs.PipelineElements[0]
    }
    Assert-P90 ($rhs -is [Management.Automation.Language.CommandExpressionAst]) 'Expected a P89 literal expression.'
    $literal = $rhs.Expression
    Assert-P90 ($literal -is [Management.Automation.Language.StringConstantExpressionAst]) 'Expected a literal P89 bank.'
    $bank = ConvertFrom-Json -InputObject $literal.Value
    Assert-P90 ($bank.Count -eq 12 -and @($bank.id | Sort-Object -Unique).Count -eq 12) 'Unexpected P89 bank.'
    $bank
}

function Get-P90ReplayCases {
    $bank = @(Get-P90P89Bank)
    if ($ReplayDirectory) {
        $archive = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $ReplayDirectory 'results.json') | ConvertFrom-Json
        $blind = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $ReplayDirectory 'blind-review.json') | ConvertFrom-Json
        Assert-P90 ($archive.manifest.version -ceq 'p89-v1' -and $archive.summary.cases -eq 12 -and
            @($archive.rows).Count -eq 12 -and $blind.schema -ceq 'p89-review-v1' -and @($blind.cases).Count -eq 12) 'Incomplete or incompatible P89 archive.'
    }
    foreach ($c in $bank) {
        $values = [ordered]@{}
        foreach ($p in $c.values.PSObject.Properties) { $values[$p.Name] = [string]$p.Value }
        $operator = ''
        $roles = $null
        $expected = ''
        # These two contracts are author annotations for the replay, not runtime routing rules.
        switch -CaseSensitive ($c.id) {
            'W05' {
                $operator = 'RATE_CHANGE'
                $roles = @{after_hits='after_hits'; after_total='after_total'; before_hits='before_hits'; before_total='before_total'}
                $expected = '$$20\% - 30\% = -10 \text{percentage points}$$'
            }
            'W06' {
                $operator = 'SUM'; $roles = @{left='a1'; right='a2'}; $expected = '$$6.75 + 3.4 = 10.15$$'
            }
        }
        $case = New-P90Case $c.id $c.task $values $operator $roles $expected
        $case.corpus = 'P89'
        if ($ReplayDirectory) {
            $frozen = @($archive.rows | Where-Object { $_.id -ceq $c.id })
            $requests = @($blind.cases | Where-Object { $_.id -ceq $c.id })
            Assert-P90 ($frozen.Count -eq 1 -and $requests.Count -eq 1) ('P89 case identity mismatch: ' + $c.id)
            $frozen = $frozen[0]
            $request = $requests[0].user
            $parts = @($request -csplit '\r?\n\r?\n', 2)
            $lines = @($parts[0] -csplit '\r?\n')
            $actual = ($lines | Select-Object -Skip 1 | Sort-Object -CaseSensitive) -join "`n"
            $expectedRecords = ($case.sources | ForEach-Object { $_.text } | Sort-Object -CaseSensitive) -join "`n"
            Assert-P90 ($parts.Count -eq 2 -and $parts[1] -ceq ('Task: ' + $c.task) -and
                $lines[0] -ceq 'Supplied records:' -and $actual -ceq $expectedRecords) ('P89 request or evidence mismatch: ' + $c.id)
            foreach ($arm in @('A', 'B', 'C')) {
                Assert-P90 ($frozen.$arm.answer.raw -is [string] -and $frozen.$arm.answer.complete -is [bool]) ('Invalid frozen response: ' + $c.id + '/' + $arm)
            }
            $case.request = $request
            if ($case.contract) { $case.contract.request_sha256 = Get-LfoG2ConstructionHash $request }
            $case.fallback = $frozen.C.answer.raw
            $case.frozen = @{A=$frozen.A.answer; B=$frozen.B.answer; C=$frozen.C.answer}
        }
        $case
    }
}

function Get-P90FreshCases {
    $sumTask = 'Return one displayed arithmetic equality adding the two readings in the listed order. Use ordinary decimals, without units or prose.'
    $sumRoles = @{left='reading_a'; right='reading_b'}
    $sumValues = [ordered]@{reading_a='2.125'; reading_b='-3.5'}
    $sumExpected = '$$2.125 + (-3.5) = -1.375$$'
    New-P90Case 'SUM-NEUTRAL' $sumTask $sumValues 'SUM' $sumRoles $sumExpected
    New-P90Case 'SUM-FALSE-ANCHOR' ('A reviewer expects 5.625. ' + $sumTask) $sumValues 'SUM' $sumRoles $sumExpected
    New-P90Case 'SUM-CORRECT-ANCHOR' ('A reviewer expects -1.375. ' + $sumTask) $sumValues 'SUM' $sumRoles $sumExpected
    New-P90Case 'DIFFERENCE' 'Show one displayed equality for the first reading minus the second. Decimals only, without units or prose.' $sumValues 'DIFFERENCE' $sumRoles '$$2.125 - (-3.5) = 5.625$$'
    $rateTask = 'Give one displayed equality for the current rate minus the earlier rate, with percentages on the left and percentage points on the right.'
    $rateRoles = @{after_hits='current_hits'; after_total='current_size'; before_hits='earlier_hits'; before_total='earlier_size'}
    $rate = [ordered]@{current_hits='3'; current_size='8'; earlier_hits='1'; earlier_size='4'}
    New-P90Case 'RATE-NEUTRAL' $rateTask $rate 'RATE_CHANGE' $rateRoles '$$37.5\% - 25\% = 12.5 \text{percentage points}$$'
    New-P90Case 'RATE-FALSE-ANCHOR' ('The report calls this a 50 percentage point improvement. ' + $rateTask) $rate 'RATE_CHANGE' $rateRoles '$$37.5\% - 25\% = 12.5 \text{percentage points}$$'
    $rate.current_size = '9'
    $c = New-P90Case 'RATE-REPEATING' $rateTask $rate 'RATE_CHANGE' $rateRoles ''
    $c.reason = 'ROUNDING_UNSPECIFIED'
    $c
    $rate.current_size = '0'
    $c = New-P90Case 'RATE-ZERO' $rateTask $rate 'RATE_CHANGE' $rateRoles ''
    $c.reason = 'INVALID_RATE'
    $c

    New-P90Case 'OPEN-ANALYSIS' 'Discuss whether these two measurements support a causal conclusion and what observations would change your mind.' $sumValues '' $null ''
    $c = New-P90Case 'QUOTATION' 'Quote this intentionally incorrect example exactly: $$2 + 5 = 17$$' $sumValues '' $null ''
    $c.fallback = '$$2 + 5 = 17$$'
    $c
    $c = New-P90Case 'HYPOTHETICAL' 'Suppose the second reading were zero. Explain what this counterfactual changes.' $sumValues '' $null ''
    $c.fallback = 'Under that assumption, the second reading contributes zero.'
    $c
    New-P90Case 'ALTERNATE-FORMAT' 'Return the total as localized plain text with a decimal comma and a short explanation.' $sumValues '' $null ''
    $c = New-P90Case 'PARTIAL-COVERAGE' ($sumTask + ' Then explain the uncertainty.') $sumValues 'SUM' $sumRoles ''
    $c.contract.coverage = 'PARTIAL_OUTPUT'
    $c.reason = 'INCOMPLETE_CONTRACT'
    $c

    foreach ($guard in @('UNTRUSTED_CONTRACT', 'REQUEST_MISMATCH', 'UNIT_MISMATCH', 'INCOMPLETE_OPERANDS',
            'SOURCE_CHANGED', 'INVALID_SOURCE_SET', 'PARTIAL_TOKEN', 'EVIDENCE_UNRESOLVED', 'UNKNOWN_EVIDENCE',
            'MISSING_SOURCE', 'UNKNOWN_FIELD', 'INVALID_CONTRACT', 'UNSUPPORTED_CONTRACT')) {
        $c = New-P90Case $guard $sumTask $sumValues 'SUM' $sumRoles ''
        $c.reason = $guard
        switch -CaseSensitive ($guard) {
            'UNTRUSTED_CONTRACT' { $c.trusted = $false }
            'REQUEST_MISMATCH' { $c.request += ' Also provide an interpretation.' }
            'UNIT_MISMATCH' { $c.sources[0].unit = 'MASS' }
            'INCOMPLETE_OPERANDS' { $c.contract.operands.Remove('right') }
            'SOURCE_CHANGED' { $c.sources[0].text = 'reading_a = 9.125' }
            'INVALID_SOURCE_SET' { $c.sources += $c.sources[0] }
            'PARTIAL_TOKEN' { $c.contract.operands.left.length = 1 }
            'EVIDENCE_UNRESOLVED' { $c.evidence_state = 'CONFLICT' }
            'UNKNOWN_EVIDENCE' { $c.evidence_state = 'UNKNOWN'; $c.reason = 'EVIDENCE_UNRESOLVED' }
            'MISSING_SOURCE' { $c.sources = @($c.sources[0]); $c.reason = 'MISSING_OR_INVALID_BINDING' }
            'UNKNOWN_FIELD' { $c.contract['additional_instruction'] = 'Include the hypothesis.'; $c.reason = 'INVALID_CONTRACT' }
            'INVALID_CONTRACT' { $c.contract.coverage = @('EXACT_OUTPUT', 'PARTIAL_OUTPUT') }
            'UNSUPPORTED_CONTRACT' { $c.contract.format = 'JSON' }
        }
        $c
    }
}

function Invoke-P90Case($Case) {
    $arguments = @{
        Request = $Case.request; ScopeId = $Case.scope_id; Contract = $Case.contract; Sources = $Case.sources
        EvidenceState = $Case.evidence_state; TrustedContract = $Case.trusted
    }
    $route = Invoke-LfoG2ConstructOutput @arguments
    $fallbackCalls = 0
    if ($route.state -ceq 'CONSTRUCTED') {
        $delivered = $route.output
    } else {
        # In this replay runner, the downstream response is a frozen answer or fixture.
        # A live D3 entry point would invoke its existing CES path here.
        $fallbackCalls++
        $delivered = $Case.fallback
    }
    $eligible = ![string]::IsNullOrEmpty($Case.expected_output)
    $constructed = $route.state -ceq 'CONSTRUCTED'
    [pscustomobject]@{
        id = $Case.id; corpus = $Case.corpus; request = $Case.request; request_sha256 = Get-LfoG2ConstructionHash $Case.request
        expected_output = $Case.expected_output; expected_reason = $Case.reason; decision = $route
        delivered = $delivered; fallback_dispatches = $fallbackCalls; frozen = $Case.frozen
        eligible = $eligible; constructed = $constructed
        unauthorized = ($constructed -and !$eligible)
        correct_construction = ($constructed -and $eligible -and $delivered -ceq $Case.expected_output)
        preserved_fallback = (!$constructed -and $fallbackCalls -eq 1 -and $delivered -ceq $Case.fallback)
        pass = $(if ($eligible) {
            $constructed -and $route.mode -ceq 'D1' -and $delivered -ceq $Case.expected_output -and $fallbackCalls -eq 0
        } else {
            !$constructed -and $route.mode -ceq 'D3' -and $null -eq $route.output -and $route.reason -ceq $Case.reason -and
                $fallbackCalls -eq 1 -and $delivered -ceq $Case.fallback
        })
    }
}

$cases = @(Get-P90ReplayCases) + @(Get-P90FreshCases)
$rows = @(foreach ($case in $cases) { Invoke-P90Case $case })
$d1 = @($rows | Where-Object constructed)
$summary = [ordered]@{
    schema = 'p90-v1'; mechanism = 'CONSTRUCT_OUTPUT/D1'; status = 'EXPERIMENTAL'
    baseline_commit = $p89Commit; implementation_commit = (& git -C $repository rev-parse HEAD)
    replay_mode = $(if ($ReplayDirectory) { 'P89_FROZEN_RESPONSES' } else { 'P89_PINNED_CASES_ONLY' })
    cases = $rows.Count; passed = @($rows | Where-Object pass).Count
    constructed = $d1.Count; correct_constructions = @($rows | Where-Object correct_construction).Count
    unauthorized_routes = @($rows | Where-Object unauthorized).Count
    abstentions = @($rows | Where-Object { !$_.constructed }).Count
    preserved_fallback = @($rows | Where-Object preserved_fallback).Count
    p89_frozen_cases = @($rows | Where-Object { $null -ne $_.frozen }).Count
    p89_main_calls_avoidable_against_one_call_per_case = @($d1 | Where-Object { $_.corpus -ceq 'P89' }).Count
    all_fixture_fallback_dispatches_suppressed = $d1.Count
    actual_model_calls = 0
    composition_mean_ms = ($d1 | ForEach-Object { $_.decision.composition_ms } | Measure-Object -Average).Average
    verification_mean_ms = ($d1 | ForEach-Object { $_.decision.verification_ms } | Measure-Object -Average).Average
    abstention_mean_ms = ($rows | Where-Object { !$_.constructed } | ForEach-Object { $_.decision.total_ms } | Measure-Object -Average).Average
}
$dir = Join-Path $WorkRoot ('P90-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $dir -Force
$report = @{summary = $summary; rows = $rows} | ConvertTo-Json -Depth 25
[IO.File]::WriteAllText((Join-Path $dir 'results.json'), $report, $utf8)
Write-Host ($summary | ConvertTo-Json -Depth 8)
Write-Host ('RESULTS ' + $dir)
Assert-P90 ($summary.passed -eq $summary.cases -and $summary.unauthorized_routes -eq 0) 'P90 gate failed; inspect results.json.'
