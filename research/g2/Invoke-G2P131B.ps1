[CmdletBinding()]
param([ValidateSet('Unit','Inventory','Prepare','Live')][string]$Mode='Unit',
    [string]$WorkRoot='C:\Transfer\Export\LFO\P131B',
    [string]$BaselineResults='',
    [string]$DatasetCache='C:\Transfer\Export\LFO\P131\corpus-cache',
    [string]$SurrealBinary='',
    [string]$Model='',
    [string]$ModelConfig='')
$ErrorActionPreference='Stop'
& (Join-Path $PSScriptRoot 'Invoke-G2P131.ps1') -Mode $Mode -WorkRoot $WorkRoot -BaselineResults $BaselineResults -DatasetCache $DatasetCache -SurrealBinary $SurrealBinary -Model $Model -ModelConfig $ModelConfig -Continuation
