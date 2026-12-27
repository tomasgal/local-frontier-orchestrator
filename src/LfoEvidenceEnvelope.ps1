# G11 M01.1: minimal evidence representation; not a trust or admission decision.
# Source and locator identify the origin. Scope is a label, not authorization.
# Status, attribution, polarity and modality preserve caller-provided metadata;
# their interpretation and validation against a real source belong to the caller.
# This constructor neither reads/writes memory nor executes or routes content.
function New-LfoEvidenceEnvelope {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][object]$Role,
        [Parameter(Mandatory=$true)][object]$Source,
        [Parameter(Mandatory=$true)][object]$Locator,
        [Parameter(Mandatory=$true)][object]$Scope,
        [Parameter(Mandatory=$true)][object]$Status,
        [Parameter(Mandatory=$true)][object]$Content,
        [AllowNull()][object]$Attribution = $null,
        [AllowNull()][object]$Polarity = $null,
        [AllowNull()][object]$Modality = $null,
        [Nullable[byte]]$Origin
    )

    if ($Origin -gt 3) { throw "INVALID_ORIGIN" }
    $roles = @('USER_INSTRUCTION','USER_ASSERTION','SOURCE_EVIDENCE',
        'MEMORY_FACT','MODEL_CLAIM','MODEL_AUDIT','COMPUTED_RESULT')
    if ($Role -isnot [string] -or $Role -cnotin $roles) {
        throw 'INVALID_EVIDENCE_ROLE'
    }

    $required = [ordered]@{
        source = $Source; locator = $Locator; scope = $Scope
        status = $Status; content = $Content
    }
    foreach ($field in $required.GetEnumerator()) {
        if ($field.Value -isnot [string] -or
            [string]::IsNullOrWhiteSpace($field.Value)) {
            throw ('INVALID_EVIDENCE_FIELD: ' + $field.Key)
        }
    }

    $optional = [ordered]@{
        attribution = $Attribution; polarity = $Polarity; modality = $Modality
    }
    foreach ($field in $optional.GetEnumerator()) {
        if ($null -ne $field.Value -and
            ($field.Value -isnot [string] -or
             [string]::IsNullOrWhiteSpace($field.Value))) {
            throw ('INVALID_EVIDENCE_FIELD: ' + $field.Key)
        }
    }

    # No trimming, reinterpretation, inferred defaults or trust promotion.
    return [pscustomobject][ordered]@{
        role = $Role; source = $Source; locator = $Locator; scope = $Scope
        status = $Status; content = $Content; attribution = $Attribution
        polarity = $Polarity; modality = $Modality; origin = $Origin
    }
}
