param([Parameter(Mandatory = $true)][string]$ReportZip)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
$detector = New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
function Assert([bool]$Condition,[string]$Message) { if (-not $Condition) { throw $Message } }
$archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $ReportZip).Path)
$buffer = New-Object IO.MemoryStream
try {
    $entry = @($archive.Entries | Where-Object { $_.Name -eq 'screen.png' })[0]
    Assert ($null -ne $entry) 'Report has no screenshot'
    $stream = $entry.Open()
    try { $stream.CopyTo($buffer) } finally { $stream.Dispose() }
} finally { $archive.Dispose() }
$buffer.Position = 0
$original = New-Object Drawing.Bitmap $buffer
try {
    foreach ($size in @(@(2560,1440), @(1920,1080), @(1280,720))) {
        $image = New-Object Drawing.Bitmap($size[0],$size[1])
        $graphics = [Drawing.Graphics]::FromImage($image)
        try { $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear; $graphics.DrawImage($original,0,0,$size[0],$size[1]) }
        finally { $graphics.Dispose() }
        try {
            $result = $detector.Analyze($image)
            Assert ($result.Screen -eq 'Ruleset') ("Unselected picker missed at {0}x{1}: {2}" -f $size[0],$size[1],$result.Details)
            Assert (-not $result.PvpSelected -and -not $result.RpPvpSelected) 'A card was falsely marked selected'
            Assert (-not $result.RulesetConfirmEnabled -and $result.SelectButton.IsEmpty) 'Disabled Select button was treated as enabled'
            foreach ($ruleset in @('PvP','RP PvP')) {
                $flow = New-Object WowAutomation ($ruleset,'Alliance')
                Assert ($flow.Update($result,0).Action -eq 'Wait') 'First observation was not confirmed'
                $decision = $flow.Update($result,2000)
                $expected = if ($ruleset -eq 'PvP') { $result.PvpCard } else { $result.RpPvpCard }
                Assert ($decision.Action -eq 'ChooseRuleset' -and $decision.Target -eq $expected -and -not $expected.IsEmpty) 'Configured card was not selected before Select was enabled'
            }
            "Reported unselected picker recognized at $($size[0])x$($size[1]); both ruleset choices produce the correct card target."
        } finally { $image.Dispose() }
    }

    # Select RP PvP without enabling Select yet, as during a UI transition.
    $selected = [Drawing.Bitmap]$original.Clone()
    $corner = New-Object Drawing.Bitmap (Join-Path $PSScriptRoot '../src/assets\ruleset-selected.png')
    $graphics = [Drawing.Graphics]::FromImage($selected)
    try { $graphics.DrawImage($corner,1657,476,$corner.Width,$corner.Height) }
    finally { $graphics.Dispose(); $corner.Dispose() }
    try {
        $result = $detector.Analyze($selected)
        Assert ($result.Screen -eq 'Ruleset' -and $result.RpPvpSelected -and -not $result.RulesetConfirmEnabled) 'Selected-card/disabled-button transition was not recognized'
        $flow = New-Object WowAutomation ('RP PvP','Alliance')
        $null = $flow.Update($result,0)
        Assert ($flow.Update($result,2000).Action -eq 'Wait') 'Disabled Select was clicked after card selection'
        $button = New-Object Drawing.Bitmap (Join-Path $PSScriptRoot '../src/assets\ruleset-select.png')
        $graphics = [Drawing.Graphics]::FromImage($selected)
        try { $graphics.DrawImage($button,2335,1374,$button.Width,$button.Height) }
        finally { $graphics.Dispose(); $button.Dispose() }
        $result = $detector.Analyze($selected)
        Assert ($result.Screen -eq 'Ruleset' -and $result.RpPvpSelected -and $result.RulesetConfirmEnabled) 'Enabled Select button was not recognized'
        $decision = $flow.Update($result,4000)
        Assert ($decision.Action -eq 'ConfirmRuleset' -and $decision.Target -eq $result.SelectButton) 'Enabled Select button was not confirmed'
        'RP PvP card selection waits for enabled Select, then confirms it.'
    } finally { $selected.Dispose() }

    # A title alone must not classify an unrelated screen as the ruleset picker.
    $incomplete = [Drawing.Bitmap]$original.Clone()
    $graphics = [Drawing.Graphics]::FromImage($incomplete)
    try { $graphics.FillRectangle([Drawing.Brushes]::Black,1720,540,140,150) }
    finally { $graphics.Dispose() }
    try { Assert ($detector.Analyze($incomplete).Screen -eq 'Unknown') 'Missing card marker did not pause detection' }
    finally { $incomplete.Dispose() }
    'Reported-screen regression passed. No game input sent.'
} finally { $original.Dispose(); $buffer.Dispose() }
