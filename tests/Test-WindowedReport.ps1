param([Parameter(Mandatory=$true)][string]$ReportZip)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
function Assert([bool]$Condition,[string]$Message) { if(-not $Condition) { throw $Message } }
$detector=New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
$archive=[IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $ReportZip).Path)
try {
    $screens=@($archive.Entries | Where-Object { $_.Name -eq 'screen.png' })
    Assert ($screens.Count -gt 0) 'Report has no screenshots'
    foreach($entry in $screens) {
        $buffer=New-Object IO.MemoryStream
        $stream=$entry.Open()
        try { $stream.CopyTo($buffer) } finally { $stream.Dispose() }
        $buffer.Position=0
        $image=New-Object Drawing.Bitmap $buffer
        try {
            # Analyze the actual native render. Do not resize a 1440p fixture to simulate 1080p.
            Assert ($image.Width -eq 1920 -and $image.Height -eq 1080) 'Expected the native 1920x1080 client frame'
            $result=$detector.Analyze($image)
            Assert ($result.Screen -eq 'RaceSelection') ('Native windowed race screen was missed: '+$result.Details)
            Assert ($result.HordeSelected -and -not $result.AllianceSelected -and -not $result.FactionSelectionAmbiguous) ('Selected Tauren faction was missed: '+$result.Details)
            Assert ($result.FrameWidth -eq 1920 -and $result.FrameHeight -eq 1080) 'Client dimensions were changed'
            Assert ($result.CustomizeButton.X -ge 1630 -and $result.CustomizeButton.X -le 1868 -and $result.CustomizeButton.Y -ge 992 -and $result.CustomizeButton.Y -le 1047) 'Customize target is outside the native client button'
            Assert ($result.AllianceRace.X -ge 45 -and $result.AllianceRace.X -le 130 -and $result.AllianceRace.Y -ge 116 -and $result.AllianceRace.Y -le 201) 'Alliance target is outside the Human slot'
            Assert ($result.HordeRace.X -ge 233 -and $result.HordeRace.X -le 319 -and $result.HordeRace.Y -ge 211 -and $result.HordeRace.Y -le 298) 'Horde fallback target is outside the Undead slot'
            foreach($faction in @('Horde','Alliance')) {
                $flow=New-Object WowAutomation ('RP PvP',$faction)
                $ruleset=New-Object WowDetectionResult; $ruleset.Available=$true; $ruleset.Screen='Ruleset'
                $ruleset.RpPvpSelected=$true; $ruleset.RulesetConfirmEnabled=$true; $ruleset.SelectButton=New-Object Drawing.Point(100,100)
                $null=$flow.Update($ruleset,0); $null=$flow.Update($ruleset,2000)
                $null=$flow.Update($result,4000)
                $decision=$flow.Update($result,6000)
                if($faction -eq 'Horde') { Assert ($decision.Action -eq 'Customize' -and $decision.Target -eq $result.CustomizeButton) 'Selected native Tauren was unnecessarily changed' }
                else { Assert ($decision.Action -eq 'ChooseFaction' -and $decision.Target -eq $result.AllianceRace) 'Alliance profile did not use the native Human target' }
                $ambiguous=New-Object WowDetectionResult; $ambiguous.Available=$true; $ambiguous.Screen='RaceSelection'; $ambiguous.FactionSelectionAmbiguous=$true
                Assert ($flow.Update($ambiguous,8000).Action -eq 'Wait') 'Ambiguous faction evidence caused input'
            }
            "Native 1920x1080 frame passed: $($entry.FullName); selected Horde retained and client targets verified."
        } finally { $image.Dispose(); $buffer.Dispose() }
    }
    $flow=New-Object WowAutomation
    $unknown=New-Object WowDetectionResult; $unknown.Available=$true; $unknown.Screen='Unknown'
    $null=$flow.Update($unknown,0)
    Assert ($flow.Update($unknown,30000).Action -eq 'Wait') 'Old 30-second timeout is active'
    Assert ($flow.Update($unknown,59999).Action -eq 'Wait') '60-second deadline fired early'
    Assert ($flow.Update($unknown,60000).Action -eq 'StopTimeout') '60-second deadline did not fire'
    'Native windowed report and 60-second timeout passed. No game input sent.'
} finally { $archive.Dispose() }
