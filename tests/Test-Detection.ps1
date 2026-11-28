param(
    [Parameter(Mandatory = $true)][string]$Before,
    [Parameter(Mandatory = $true)][string]$After
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
$detector = New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
function Check-Frame([string]$Name, [System.Drawing.Bitmap]$Frame, [bool]$Expected) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $result = $detector.Analyze($Frame)
    $clock.Stop()
    '{0}: in-world={1}; actionbar error={2:N2}; minimap error={3:N2}; {4}ms' -f $Name, $result.InWorld, $result.ActionbarError, $result.MinimapError, $clock.ElapsedMilliseconds
    if ($result.InWorld -ne $Expected) { throw "Unexpected detection result for $Name" }
}
$beforeImage = New-Object System.Drawing.Bitmap $Before
$afterImage = New-Object System.Drawing.Bitmap $After
try {
    Check-Frame 'Before creation' $beforeImage $false
    Check-Frame 'After creation' $afterImage $true
    $blank = New-Object System.Drawing.Bitmap(2559, 1439)
    try {
        Check-Frame 'Black/loading screen' $blank $false
        # Copy only UI regions onto an unrelated background: terrain must not matter.
        $graphics = [System.Drawing.Graphics]::FromImage($blank)
        try {
            $graphics.Clear([System.Drawing.Color]::Magenta)
            $barRect = New-Object System.Drawing.Rectangle(490, 1320, 95, 80)
            $mapRect = New-Object System.Drawing.Rectangle(2360, 35, 100, 70)
            $graphics.DrawImage($afterImage, $barRect, $barRect, [System.Drawing.GraphicsUnit]::Pixel)
            Check-Frame 'Only action bar' $blank $false
            $graphics.DrawImage($afterImage, $mapRect, $mapRect, [System.Drawing.GraphicsUnit]::Pixel)
            Check-Frame 'Both markers, different environment' $blank $true
            $graphics.Clear([System.Drawing.Color]::Magenta)
            $graphics.DrawImage($afterImage, $mapRect, $mapRect, [System.Drawing.GraphicsUnit]::Pixel)
            Check-Frame 'Only minimap' $blank $false
        } finally { $graphics.Dispose() }
    } finally { $blank.Dispose() }
    foreach ($size in @(@(1920,1080), @(1280,720))) {
        $scaled = New-Object System.Drawing.Bitmap($size[0], $size[1])
        $graphics = [System.Drawing.Graphics]::FromImage($scaled)
        try {
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
            $graphics.DrawImage($afterImage, 0, 0, $size[0], $size[1])
        } finally { $graphics.Dispose() }
        try { Check-Frame ("Success resized to {0}x{1}" -f $size[0],$size[1]) $scaled $true }
        finally { $scaled.Dispose() }
    }
    foreach ($uiScale in @(0.8, 1.2)) {
        $frame = New-Object System.Drawing.Bitmap(2559, 1439)
        $graphics = [System.Drawing.Graphics]::FromImage($frame)
        try {
            $graphics.Clear([System.Drawing.Color]::Magenta)
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
            foreach ($region in @(@(503,1333,64,45), @(2375,49,65,39))) {
                $sourceRect = New-Object System.Drawing.Rectangle($region[0],$region[1],$region[2],$region[3])
                $targetRect = New-Object System.Drawing.Rectangle($region[0],$region[1],([int]($region[2]*$uiScale)),([int]($region[3]*$uiScale)))
                $graphics.DrawImage($afterImage, $targetRect, $sourceRect, [System.Drawing.GraphicsUnit]::Pixel)
            }
        } finally { $graphics.Dispose() }
        try { Check-Frame ("UI artwork at {0:P0} size" -f $uiScale) $frame $true }
        finally { $frame.Dispose() }
    }
    $tokens = $null; $parseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '../src/LetMeInForever.ps1'), [ref]$tokens, [ref]$parseErrors) | Out-Null
    if ($parseErrors.Count) { throw ($parseErrors | Out-String) }
    'All offline checks passed. No keyboard input was sent.'
} finally { $beforeImage.Dispose(); $afterImage.Dispose() }
