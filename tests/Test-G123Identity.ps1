# Negative and boundary checks independent of the scoring key.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../research/g2/G123Identity.ps1')
$record="Amount as specified."+[char]10+'SOURCE/1|parcel|mass|all|20270201|20270228|shipper|asserted|pos|0.8|kg'
function Read-Example([string]$value) { Read-G123SourceTuple $value 'Amount as specified.' }
$first=Read-Example $record
if (!$first) {throw 'Expected typed source'}
$checks=0
foreach ($bad in @($record.Replace('20270228','20270229'),$record.Replace('20270201','20270301'),
    $record.Replace('mass','length'),$record.Replace('kg','tons'),$record.Replace('0.8','8e-1'),
    $record.Replace('Amount','Different'),($record+'|extra'),$record.Replace('asserted','perhaps'),
    $record.Replace('pos','neg'),$record.Replace('SOURCE/1','SOURCE/9'),'Amount as specified.')) {
    if ((Compare-G123SourceTuple $first (Read-Example $bad)) -cne 'UNKNOWN') {throw 'Unsafe fallback'}
    $checks++
}
foreach ($distinct in @($record.Replace('all','part'),$record.Replace('shipper','buyer'),
    $record.Replace('asserted','possible'),$record.Replace('20270228','20270226'),
    $record.Replace('parcel','container'))) {
    if ((Compare-G123SourceTuple $first (Read-Example $distinct)) -cne 'DISTINCT') {throw 'Context lost'}
    $checks++
}
if ((Compare-G123SourceTuple $first (Read-Example $record.Replace('0.8|kg','800|g'))) -cne 'SAME') {throw 'Conversion'}
if ((Compare-G123SourceTuple $first (Read-Example $record.Replace('0.8|kg','0.8|g'))) -cne 'CONFLICT') {throw 'Unit'}
"PASS $($checks+2) source boundaries"
