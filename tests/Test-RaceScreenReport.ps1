param([Parameter(Mandatory = $true)][string]$Screenshot)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
function Assert([bool]$Condition,[string]$Message) { if(-not $Condition) { throw $Message } }
$detector=New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
$original=New-Object Drawing.Bitmap $Screenshot
try {
    foreach($size in @(@(2560,1440),@(1920,1080),@(1280,720))) {
        $image=New-Object Drawing.Bitmap($size[0],$size[1])
        $graphics=[Drawing.Graphics]::FromImage($image)
        try { $graphics.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear; $graphics.DrawImage($original,0,0,$size[0],$size[1]) }
        finally { $graphics.Dispose() }
        try {
            $screen=$detector.Analyze($image)
            Assert ($screen.Screen -eq 'RaceSelection' -and $screen.HordeSelected -and -not $screen.AllianceSelected) ('Female Horde screen was not recognized: '+$screen.Details)
            Assert ([Math]::Abs($screen.HordeRace.X-$size[0]*330/2560.0) -lt 12 -and [Math]::Abs($screen.HordeRace.Y-$size[1]*308/1440.0) -lt 12) 'Horde fallback target is not on the Undead slot'
            Assert ([Math]::Abs($screen.AllianceRace.X-$size[0]*103/2560.0) -lt 12 -and [Math]::Abs($screen.AllianceRace.Y-$size[1]*188/1440.0) -lt 12) 'Alliance fallback target is not on the Human slot'
            foreach($faction in @('Horde','Alliance')) {
                $flow=New-Object WowAutomation ('RP PvP',$faction)
                $ruleset=New-Object WowDetectionResult
                $ruleset.Available=$true; $ruleset.Screen='Ruleset'; $ruleset.RpPvpSelected=$true
                $ruleset.RulesetConfirmEnabled=$true; $ruleset.SelectButton=New-Object Drawing.Point(100,100)
                $null=$flow.Update($ruleset,0); $null=$flow.Update($ruleset,2000)
                $null=$flow.Update($screen,4000)
                $decision=$flow.Update($screen,6000)
                if($faction -eq 'Horde') { Assert ($decision.Action -eq 'Customize' -and $decision.Target -eq $screen.CustomizeButton) 'Already-selected Horde race was unnecessarily changed' }
                else { Assert ($decision.Action -eq 'ChooseFaction' -and $decision.Target -eq $screen.AllianceRace) 'Alliance setting did not target the Human slot' }
            }
            "Reported female Troll screen recognized at $($size[0])x$($size[1]); Horde continues and Alliance selects the correct slot."
        } finally { $image.Dispose() }
    }
    # Portrait art is not evidence for screen identity or selected faction.
    $changed=[Drawing.Bitmap]$original.Clone()
    $graphics=[Drawing.Graphics]::FromImage($changed)
    try {
        foreach($x in @(68,294)) {
            for($row=0;$row -lt 4;$row++) { $graphics.FillRectangle([Drawing.Brushes]::DarkSlateBlue,$x,(152+116*$row),70,74) }
        }
    } finally { $graphics.Dispose() }
    try {
        $result=$detector.Analyze($changed)
        Assert ($result.Screen -eq 'RaceSelection' -and $result.HordeSelected) ('Changing portrait interiors broke detection: '+$result.Details)
        'Changing every portrait interior preserves race-screen and faction detection.'
    } finally { $changed.Dispose() }
    $missing=[Drawing.Bitmap]$original.Clone()
    $graphics=[Drawing.Graphics]::FromImage($missing)
    try { $graphics.FillRectangle([Drawing.Brushes]::Black,40,96,130,42) } finally { $graphics.Dispose() }
    try { Assert ($detector.Analyze($missing).Screen -ne 'RaceSelection') 'Missing faction banner was accepted as a race screen' }
    finally { $missing.Dispose() }
    'Race-screen report regression passed. No game input sent.'
} finally { $original.Dispose() }
