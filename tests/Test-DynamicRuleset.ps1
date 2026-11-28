param([string]$ReportDirectory = (Join-Path $PSScriptRoot '../diagnostics/20261127-053836-806-6c29a4'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
function Assert($condition, $message) { if (-not $condition) { throw $message } }
$detector = New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
foreach ($file in Get-ChildItem $ReportDirectory -Recurse -Filter screen.png) {
    $original = New-Object Drawing.Bitmap $file.FullName
    try {
        foreach ($size in @(@(1920,1080), @(1280,720), @(2560,1440), @(1600,900))) {
            $image = New-Object Drawing.Bitmap($size[0],$size[1])
            $g = [Drawing.Graphics]::FromImage($image)
            try { $g.InterpolationMode = 'HighQualityBilinear'; $g.DrawImage($original,0,0,$image.Width,$image.Height) } finally { $g.Dispose() }
            try {
                $r = $detector.Analyze($image)
                Assert ($r.Screen -eq 'Ruleset' -and $r.RpPvpSelected -and -not $r.PvpSelected -and $r.RulesetConfirmEnabled) "Picker missed: $($size -join 'x'); $($r.Details)"
                Assert ([Math]::Abs($r.PvpCard.X / $image.Width - 0.426) -lt 0.015 -and [Math]::Abs($r.RpPvpCard.X / $image.Width - 0.720) -lt 0.015) 'Card target outside icon'
                Assert ($r.SelectButton.X -gt $image.Width * 0.87 -and $r.SelectButton.Y -gt $image.Height * 0.94) 'Select target outside button'
                $flow = New-Object WowAutomation ('RP PvP','Horde')
                $null = $flow.Update($r,0)
                Assert ($flow.Update($r,2000).Action -eq 'ConfirmRuleset') 'Configured selected card was not confirmed'
                # Remove a required icon; a title and enabled button must never suffice.
                $g = [Drawing.Graphics]::FromImage($image)
                try { $g.FillRectangle([Drawing.Brushes]::Black,[int]($image.Width*0.69),[int]($image.Height*0.37),[int]($image.Width*0.06),[int]($image.Height*0.09)) } finally { $g.Dispose() }
                Assert ($detector.Analyze($image).Screen -ne 'Ruleset') 'Missing icon was accepted'
                "Passed $($file.Directory.Name) at $($size -join 'x'): selection, targets, workflow and missing-icon rejection."
            } finally { $image.Dispose() }
        }
        # Wider clients retain the centered picker and anchor Select to the right edge.
        foreach ($width in @(1440,2560)) {
            $image = New-Object Drawing.Bitmap($width,1080)
            $g = [Drawing.Graphics]::FromImage($image)
            $offset = [int](($width-1920)/2)
            try {
                $g.Clear([Drawing.Color]::Black)
                $g.DrawImageUnscaled($original,$offset,0)
                $g.FillRectangle([Drawing.Brushes]::Black,0,1005,$width,75)
                $g.DrawImage($original,(New-Object Drawing.Rectangle(($width-260),1005,260,75)),(New-Object Drawing.Rectangle(1660,1005,260,75)),[Drawing.GraphicsUnit]::Pixel)
            } finally { $g.Dispose() }
            try {
                $r = $detector.Analyze($image)
                Assert ($r.Screen -eq 'Ruleset' -and $r.RpPvpSelected -and $r.RulesetConfirmEnabled) "Aspect ratio failed at ${width}x1080: $($r.Details)"
                Assert ([Math]::Abs($r.RpPvpCard.X-(1383+$offset)) -lt 20 -and $r.SelectButton.X -gt $width-260) 'Aspect ratio target was distorted'
                "Passed centered picker with anchored button at ${width}x1080."
            } finally { $image.Dispose() }
        }
    } finally { $original.Dispose() }
}
'Dynamic ruleset checks passed. No game input sent.'
