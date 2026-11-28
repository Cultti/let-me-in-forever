param([string]$SessionLog)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
function Assert($condition,$message) { if (-not $condition) { throw $message } }
$screen = New-Object WowDetectionResult
$screen.Available = $true; $screen.Screen = 'Ruleset'
$screen.RpPvpSelected = $true; $screen.RulesetConfirmEnabled = $true
$screen.SelectButton = New-Object Drawing.Point(1785,1038)
$ages = @(0,1,100,500,1000,1500,1800,2000,2500,3000,4000,4999,5000)
if ($SessionLog) { $ages = @(Get-Content $SessionLog | ForEach-Object {
    if ($_ -match '\[Screen\] Ruleset; available=True;.*checkMs=(\d+)') { [long]$Matches[1] }
}) }
Assert ($ages.Count -gt 0) 'No reported ruleset timings found'
foreach ($age in $ages) {
    $accepted = [WowDetector]::ValidateObservation($screen,$true,$age)
    Assert $accepted.Available "Reported $age ms check was discarded"
    $flow = New-Object WowAutomation ('RP PvP','Horde')
    Assert ($flow.Update($accepted,0).Action -eq 'Wait') 'Confirmation was skipped'
    $decision = $flow.Update($accepted,2000)
    Assert ($decision.Action -eq 'ConfirmRuleset' -and $decision.Target -eq $screen.SelectButton) 'Slow focused detection did not progress'
}
foreach ($age in @(0,1800,5000)) {
    Assert ([WowDetector]::ValidateObservation($screen,$true,$age).Available) 'Valid age rejected'
    $rejected = [WowDetector]::ValidateObservation($screen,$false,$age)
    $flow = New-Object WowAutomation ('RP PvP','Horde')
    $decision = $flow.Update($rejected,0)
    Assert (-not $rejected.Available -and $decision.Action -eq 'Wait' -and $decision.Message -match 'focus WoW') 'Unfocused observation authorized input'
}
foreach ($age in @(-1,5001,10000)) {
    $rejected = [WowDetector]::ValidateObservation($screen,$true,$age)
    $flow = New-Object WowAutomation ('RP PvP','Horde')
    $decision = $flow.Update($rejected,0)
    Assert (-not $rejected.Available -and $decision.Action -eq 'Wait' -and $decision.Message -match 'took too long' -and $decision.Message -notmatch 'focus') 'Expired observation used or mislabeled'
    $null = $flow.Update($screen,2000)
    Assert ($flow.Update($screen,4000).Action -eq 'ConfirmRuleset') 'Fresh observations did not recover'
}
foreach ($state in @('Unknown','CharacterListLoading','ModalWaiting')) {
    $waiting = New-Object WowDetectionResult; $waiting.Available=$true; $waiting.Screen=$state
    $flow = New-Object WowAutomation ('RP PvP','Horde')
    $null = $flow.Update([WowDetector]::ValidateObservation($waiting,$true,10000),0)
    Assert ($flow.Update([WowDetector]::ValidateObservation($waiting,$true,10000),60000).Action -eq 'StopTimeout') 'Slow waiting frame prevented timeout'
}
$source = Get-Content (Join-Path $PSScriptRoot '../src/LetMeInForever.ps1') -Raw
Assert ($source.Contains('[WowDetector]::ValidateObservation($result,')) 'UI does not use the tested observation gate'
"Passed $($ages.Count) reported timings, focus loss, expiry boundaries, recovery and waiting timeout. No game input sent."
