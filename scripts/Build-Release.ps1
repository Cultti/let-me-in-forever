param([string]$Version = 'v18')
$ErrorActionPreference = 'Stop'
if ($Version -notmatch '^v?\d+(\.\d+){0,3}([-.][A-Za-z0-9.-]+)?$') { throw 'Use a version tag such as v18 or v18.0.1.' }
$root = Split-Path -Parent $PSScriptRoot
$name = 'LetMeInForever-' + $Version
$stage = Join-Path $root ('release-stage/' + $name)
if (Test-Path -LiteralPath $stage) { throw 'Release staging folder exists. Choose a new version or remove the old staging folder.' }
$null = New-Item -ItemType Directory -Path $stage -Force
# Explicit allowlist: never package local settings, captures, diagnostics or old ZIPs.
foreach ($file in @('LetMeInForever.ps1','WowDetection.cs','Start Let Me In Forever.cmd','README.md','LICENSE')) {
    Copy-Item -LiteralPath (Join-Path $root $file) -Destination $stage
}
Copy-Item -LiteralPath (Join-Path $root 'assets') -Destination $stage -Recurse
Copy-Item -LiteralPath (Join-Path $root 'docs') -Destination $stage -Recurse
$output = Join-Path $root 'dist'
$null = New-Item -ItemType Directory -Path $output -Force
$zip = Join-Path $output ($name + '.zip')
Compress-Archive -LiteralPath $stage -DestinationPath $zip -Force
Write-Output $zip
