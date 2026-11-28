param([Parameter(Mandatory=$true)][string]$Version)
$ErrorActionPreference = 'Stop'
if (-not $env:UPDATE_SIGNING_KEY_XML) { throw 'UPDATE_SIGNING_KEY_XML must be configured. Unsigned updates will not be published.' }
if ($Version -notmatch '^v\d+(\.\d+){0,3}$') { throw 'Invalid release tag.' }
$root = Split-Path -Parent $PSScriptRoot
Add-Type -Path (Join-Path $root 'src/UpdateClient.cs') -ReferencedAssemblies System.Core,System.Web.Extensions,System.IO.Compression,System.IO.Compression.FileSystem
$zip = Join-Path $root ('dist/LetMeInForever-' + $Version + '.zip')
$packageVersion = [IO.File]::ReadAllText((Join-Path $root 'src/version.txt')).Trim()
if ([LmifUpdates]::ParseVersion($Version) -ne [LmifUpdates]::ParseVersion($packageVersion)) { throw 'Release tag and app version differ.' }
$rsa = New-Object Security.Cryptography.RSACryptoServiceProvider
$rsa.PersistKeyInCsp = $false
try {
    $rsa.FromXmlString($env:UPDATE_SIGNING_KEY_XML)
    $pinned = New-Object Security.Cryptography.RSACryptoServiceProvider
    $pinned.PersistKeyInCsp = $false
    try {
        $pinned.FromXmlString([IO.File]::ReadAllText((Join-Path $root 'src/update-public-key.xml')))
        if ($rsa.KeySize -lt 3072 -or $rsa.ToXmlString($false) -cne $pinned.ToXmlString($false)) { throw 'Signing key does not match the pinned public key.' }
    } finally { $pinned.Dispose() }
    $manifest = [ordered]@{
        Schema=1; Repository='Cultti/let-me-in-forever'; Version=$packageVersion; Tag=$Version
        PackageName=[IO.Path]::GetFileName($zip); PackageSize=(Get-Item -LiteralPath $zip).Length
        Sha256=[LmifUpdates]::HashFile($zip)
    } | ConvertTo-Json -Compress
    $bytes = (New-Object Text.UTF8Encoding($false)).GetBytes($manifest)
    $signature = $rsa.SignData($bytes,[Security.Cryptography.CryptoConfig]::MapNameToOID('SHA256'))
    $null = [LmifUpdates]::VerifyManifest($bytes,$signature,$rsa.ToXmlString($false),'0.0.0')
    [IO.File]::WriteAllBytes((Join-Path $root 'dist/update.json'),$bytes)
    [IO.File]::WriteAllBytes((Join-Path $root 'dist/update.sig'),$signature)
    'Update manifest signed and verified.'
} finally { $rsa.Dispose(); $env:UPDATE_SIGNING_KEY_XML = $null }
