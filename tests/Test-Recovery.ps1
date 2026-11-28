param([Parameter(Mandatory = $true)][string]$ScreenshotsDirectory)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
$detector = New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
$fixtures = @(
    @('Creation', 'a1181289-06c7-4b66-bf66-a99c08369c4a'),
    @('CharacterSelection', 'edab8b29-e19e-4943-b068-c1bcdf5b18ec'),
    @('Ruleset', 'fced7b56-29a7-4dc5-a543-8f7860445ff2'),
    @('RaceSelection', '05fde608-3f21-40b7-aa94-a4e64096c040'),
    @('InWorld', '40749989-4872-466f-a7e3-d80a5525d647')
)
$screens = @{}
function Assert([bool]$Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Check-Screen([Drawing.Bitmap]$Frame, [string]$Expected, [string]$Description) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $result = $detector.Analyze($Frame)
    $clock.Stop()
    Assert ($result.Screen -eq $Expected) "$Description expected $Expected, got $($result.Screen): $($result.Details)"
    "$Description -> $Expected ($($clock.ElapsedMilliseconds) ms)"
    return $result
}
try {
    foreach ($fixture in $fixtures) {
        $image = New-Object Drawing.Bitmap (Join-Path $ScreenshotsDirectory ('codex-clipboard-' + $fixture[1] + '.png'))
        $screens[$fixture[0]] = $image
        foreach ($size in @(@(2559,1439), @(1920,1080), @(1280,720))) {
            $scaled = New-Object Drawing.Bitmap($size[0],$size[1])
            $graphics = [Drawing.Graphics]::FromImage($scaled)
            try { $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear; $graphics.DrawImage($image,0,0,$size[0],$size[1]) }
            finally { $graphics.Dispose() }
            try {
                $checked = @(Check-Screen $scaled $fixture[0] ("{0} {1}x{2}" -f $fixture[0],$size[0],$size[1]))
                $checked[0]
                $result = $checked[-1]
                if ($fixture[0] -eq 'Ruleset') {
                    Assert $result.PvpSelected 'PvP selection highlight missed'
                    Assert $result.RulesetConfirmEnabled 'Enabled Select button was missed'
                    Assert (-not $result.RpPvpSelected) 'Unselected RP PvP incorrectly recognized as selected'
                    Assert ($result.RpPvpCard.X -gt $result.PvpCard.X) 'RP PvP target is on the wrong card'
                }
                if ($fixture[0] -eq 'RaceSelection') {
                    Assert (-not $result.HordeSelected) 'Alliance incorrectly recognized as Horde'
                    Assert $result.AllianceSelected 'Selected Human portrait was missed'
                    Assert (-not $result.BackButton.IsEmpty) 'Back navigation target missing'
                }
                if ($fixture[0] -eq 'Creation') {
                    Assert (-not $result.NamesVisible) 'Placeholder text incorrectly recognized as filled names'
                    Assert (-not $result.BackButton.IsEmpty) 'Appearance Back navigation target missing'
                }
                if ($fixture[0] -eq 'CharacterSelection') {
                    Assert ($result.CreateCharacterButton.X -gt $scaled.Width * 0.7 -and $result.CreateCharacterButton.Y -gt $scaled.Height * 0.8) 'Create Character target is not on the roster button'
                }
            } finally { $scaled.Dispose() }
        }
    }
    $black = New-Object Drawing.Bitmap(1280,720)
    try { $null = Check-Screen $black 'Unknown' 'Black/loading frame' } finally { $black.Dispose() }

    # Move the selected-card corner from PvP to RP PvP; neither icon or title changes.
    $rpFrame = [Drawing.Bitmap]$screens['Ruleset'].Clone()
    $graphics = [Drawing.Graphics]::FromImage($rpFrame)
    try {
        $graphics.DrawImage($screens['Ruleset'],(New-Object Drawing.Rectangle(965,464,70,80)),(New-Object Drawing.Rectangle(632,468,70,80)),[Drawing.GraphicsUnit]::Pixel)
        $graphics.DrawImage($screens['Ruleset'],(New-Object Drawing.Rectangle(1657,476,40,48)),(New-Object Drawing.Rectangle(977,476,40,48)),[Drawing.GraphicsUnit]::Pixel)
    } finally { $graphics.Dispose() }
    try {
        $rpResult = $detector.Analyze($rpFrame)
        Assert ($rpResult.Screen -eq 'Ruleset' -and $rpResult.RpPvpSelected -and -not $rpResult.PvpSelected) ('RP PvP selection was not distinguished: ' + $rpResult.Details)
        'RP PvP selected border distinguished from PvP'
    } finally { $rpFrame.Dispose() }

    # Fixed UI artwork on unrelated scenery, including different aspect ratios and UI sizes.
    foreach ($size in @(@(1920,1200), @(1024,768), @(3440,1440))) {
        foreach ($uiScale in @(0.8,1.0,1.2)) {
            $canvas = New-Object Drawing.Bitmap($size[0],$size[1])
            $graphics = [Drawing.Graphics]::FromImage($canvas)
            try {
                $graphics.Clear([Drawing.Color]::DarkSlateBlue)
                $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
                foreach ($marker in @('actionbar','minimap')) {
                    $asset = New-Object Drawing.Bitmap (Join-Path $PSScriptRoot ('../src/assets\' + $marker + '.png'))
                    try {
                        $scale = $size[1] / 1439.0 * $uiScale
                        $w = [int]($asset.Width * $scale); $h = [int]($asset.Height * $scale)
                        if ($marker -eq 'actionbar') { $x = [int]($size[0]*0.2); $y = $size[1] - [int](106*$scale) }
                        else { $x = $size[0] - [int](184*$scale); $y = [int](49*$scale) }
                        $graphics.DrawImage($asset,$x,$y,$w,$h)
                    } finally { $asset.Dispose() }
                }
            } finally { $graphics.Dispose() }
            try { $checked = @(Check-Screen $canvas 'InWorld' ("UI-only {0}x{1}, scale {2}" -f $size[0],$size[1],$uiScale)); $checked[0] }
            finally { $canvas.Dispose() }
        }
    }

    # Transplant the known selected portrait border to Undead. The portrait content stays unchanged.
    $race = [Drawing.Bitmap]$screens['RaceSelection'].Clone()
    $graphics = [Drawing.Graphics]::FromImage($race)
    try {
        foreach ($edge in @(@(49,134,109,12,275,252), @(49,134,12,109,275,252), @(146,134,12,109,372,252), @(49,231,109,12,275,349))) {
            $source = New-Object Drawing.Rectangle($edge[0],$edge[1],$edge[2],$edge[3])
            $target = New-Object Drawing.Rectangle($edge[4],$edge[5],$edge[2],$edge[3])
            $graphics.DrawImage($screens['RaceSelection'],$target,$source,[Drawing.GraphicsUnit]::Pixel)
        }
        $header = New-Object Drawing.Bitmap (Join-Path $PSScriptRoot '../src/assets\faction-horde.png')
        try {
            $graphics.FillRectangle([Drawing.Brushes]::Black,2170,85,150,40)
            $graphics.DrawImage($header,2176,90,$header.Width,$header.Height)
        } finally { $header.Dispose() }
    } finally { $graphics.Dispose() }
    try {
        $result = $detector.Analyze($race)
        Assert ($result.Screen -eq 'RaceSelection' -and $result.HordeSelected) ('Selected Undead border was missed: ' + $result.Details)
        'Selected Horde portrait recognized'
    } finally { $race.Dispose() }

    # With names drawn into both fields, the detector may proceed to Finish.
    $appearance = [Drawing.Bitmap]$screens['Creation'].Clone()
    $graphics = [Drawing.Graphics]::FromImage($appearance)
    $font = New-Object Drawing.Font('Arial',20)
    try {
        $graphics.FillRectangle([Drawing.Brushes]::Black,900,47,350,40)
        $graphics.FillRectangle([Drawing.Brushes]::Black,1300,47,350,40)
        $graphics.DrawString('Testmain',$font,[Drawing.Brushes]::White,1000,47)
        $graphics.DrawString('Testsecond',$font,[Drawing.Brushes]::White,1400,47)
    } finally { $graphics.Dispose(); $font.Dispose() }
    try { $result = $detector.Analyze($appearance); Assert $result.NamesVisible 'Filled fields were not recognized' }
    finally { $appearance.Dispose() }

    function Make-Screen([string]$Screen) {
        $frame = New-Object WowDetectionResult
        $frame.Available = $true; $frame.Screen = $Screen
        if ($Screen -eq 'Ruleset') {
            $frame.RulesetConfirmEnabled = $true
            $frame.SelectButton = New-Object Drawing.Point(100,100)
        }
        return $frame
    }
    $flow = New-Object WowAutomation
    $script:now = 0L
    function Step([WowDetectionResult]$Screen, [string]$Expected) {
        $script:now += 1600
        $decision = $flow.Update($Screen, $script:now)
        Assert ($decision.Action -eq $Expected) "Expected $Expected on $($Screen.Screen), got $($decision.Action): $($decision.Message)"
        "$($Screen.Screen) -> $Expected"
    }
    $selection = Make-Screen 'CharacterSelection'
    Step $selection 'Wait'; Step $selection 'OpenRuleset'
    $ruleset = Make-Screen 'Ruleset'
    Step $ruleset 'Wait'; Step $ruleset 'ChooseRuleset'
    $ruleset.PvpSelected = $true
    Step $ruleset 'ConfirmRuleset'
    $race = Make-Screen 'RaceSelection'
    Step $race 'Wait'; Step $race 'ChooseFaction'
    $race.HordeSelected = $true
    Step $race 'Customize'
    $appearance = Make-Screen 'Creation'
    Step $appearance 'Wait'; Step $appearance 'FillNames'
    $appearance.NamesVisible = $true
    Step $appearance 'Finish'; Step $appearance 'AllowEnter'
    Step (Make-Screen 'Unknown') 'Wait'
    Step $selection 'Wait'; Step $selection 'Wait'; Step $selection 'StopAfterCreation'
    $online = Make-Screen 'InWorld'
    Step $online 'Wait'; Step $online 'Wait'; Step $online 'StopOnline'
    $flow = New-Object WowAutomation
    Step $ruleset 'Wait'; Step $ruleset 'ConfirmRuleset'
    $race.HordeSelected = $false
    Step $race 'Wait'
    Step $race 'ChooseFaction'; Step $race 'ChooseFaction'; Step $race 'ChooseFaction'; Step $race 'Wait'
    $unavailable = New-Object WowDetectionResult
    Step $unavailable 'Wait'; Step $race 'Wait'
    $tokens = $null; $parseErrors = $null
    [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '../src/LetMeInForever.ps1'),[ref]$tokens,[ref]$parseErrors) | Out-Null
    Assert ($parseErrors.Count -eq 0) ($parseErrors | Out-String)
    'All recovery checks passed. No game input sent.'
} finally { foreach ($image in $screens.Values) { $image.Dispose() } }
