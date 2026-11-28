$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -Path (Join-Path $PSScriptRoot '../src/UpdateClient.cs') -ReferencedAssemblies System.Core,System.Web.Extensions,System.IO.Compression,System.IO.Compression.FileSystem
$testRoot = Join-Path $PSScriptRoot ('.test-updates-' + [Guid]::NewGuid().ToString('N') + " space's-" + [char]0x00E5)
$rsa = New-Object Security.Cryptography.RSACryptoServiceProvider(3072)
$rsa.PersistKeyInCsp = $false
$public = $rsa.ToXmlString($false)
$utf8 = New-Object Text.UTF8Encoding($false)
$required = @('src/LetMeInForever.ps1','src/WowDetection.cs','src/UpdateClient.cs','src/UpdateWorker.ps1','src/update-public-key.xml','src/version.txt','src/assets/actionbar.png','docs/screenshots/alliance.png','docs/screenshots/horde.png','README.md','LICENSE','Start Let Me In Forever.cmd')
function Assert($condition,$message) { if (-not $condition) { throw $message } }
function Reject([scriptblock]$Action,[string]$Message) {
    $failed = $false
    try { & $Action | Out-Null } catch { $failed = $true }
    Assert $failed $Message
}
function New-Fixture([string]$ExtraPath='', [string]$Omit='', [string]$PackagedVersion='21.0.0', [switch]$RestartStub) {
    $app = Join-Path $testRoot ([Guid]::NewGuid().ToString('N'))
    $stage = Join-Path $app ('.updates/' + [Guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $stage -Force
    foreach ($path in $required) {
        $target = Join-Path $app $path
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force
        [IO.File]::WriteAllText($target,'old-file',$utf8)
    }
    [IO.File]::WriteAllText((Join-Path $app 'settings.json'),'PRIVATE_LOCAL_SETTINGS',$utf8)
    $null = New-Item -ItemType Directory -Path (Join-Path $app 'diagnostics')
    [IO.File]::WriteAllText((Join-Path $app 'diagnostics/private.log'),'PRIVATE_LOCAL_REPORT',$utf8)
    $zip = Join-Path $stage 'package.zip'
    $archive = [IO.Compression.ZipFile]::Open($zip,[IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($path in (@($required) + @($ExtraPath))) {
            if (-not $path -or $path -eq $Omit) { continue }
            $entry = $archive.CreateEntry('LetMeInForever-v21/' + $path)
            $writer = New-Object IO.StreamWriter($entry.Open(),$utf8)
            try {
                $value = if ($path -eq 'src/version.txt') { $PackagedVersion } elseif ($RestartStub -and $path -eq 'src/LetMeInForever.ps1') {
                    'Set-Content -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) ''restart.marker'') -Value ''restarted'''
                } else { 'new-file' }
                $writer.Write($value)
            } finally { $writer.Dispose() }
        }
    } finally { $archive.Dispose() }
    $manifest = [ordered]@{ Schema=1; Repository='Cultti/let-me-in-forever'; Version='21.0.0'; Tag='v21'; PackageName='LetMeInForever-v21.zip'; PackageSize=(Get-Item $zip).Length; Sha256=[LmifUpdates]::HashFile($zip) }
    $bytes = $utf8.GetBytes(($manifest | ConvertTo-Json -Compress))
    $signature = $rsa.SignData($bytes,[Security.Cryptography.CryptoConfig]::MapNameToOID('SHA256'))
    [IO.File]::WriteAllBytes((Join-Path $stage 'update.json'),$bytes)
    [IO.File]::WriteAllBytes((Join-Path $stage 'update.sig'),$signature)
    return @{App=$app; Stage=$stage; Bytes=$bytes; Signature=$signature}
}
try {
    $null = New-Item -ItemType Directory -Path $testRoot
    Assert ([LmifUpdates]::ParseVersion('v20.10') -gt [LmifUpdates]::ParseVersion('20.9')) 'Version comparison is lexical'
    Assert ([LmifUpdates]::ParseVersion('v20') -eq [LmifUpdates]::ParseVersion('20.0.0')) 'Version normalization differs'
    Assert ([LmifUpdates]::QuoteArgument('C:\') -eq '"C:\\"') 'Trailing slash argument was not quoted safely'
    $fixture = New-Fixture
    $manifest = [LmifUpdates]::VerifyManifest($fixture.Bytes,$fixture.Signature,$public,'20.0.0')
    Assert ($manifest.Version -eq '21.0.0') 'Valid signature rejected'
    Reject { [LmifUpdates]::VerifyManifest($fixture.Bytes,$fixture.Signature,$public,'21.0.0') } 'Same version permitted'
    Reject { [LmifUpdates]::VerifyManifest($fixture.Bytes,$fixture.Signature,$public,'22.0.0') } 'Downgrade permitted'
    $changed = $fixture.Bytes.Clone(); $changed[0] = $changed[0] -bxor 1
    Reject { [LmifUpdates]::VerifyManifest($changed,$fixture.Signature,$public,'20.0.0') } 'Tampered manifest accepted'
    $badSignature = $fixture.Signature.Clone(); $badSignature[0] = $badSignature[0] -bxor 1
    Reject { [LmifUpdates]::VerifyManifest($fixture.Bytes,$badSignature,$public,'20.0.0') } 'Tampered signature accepted'
    $other = New-Object Security.Cryptography.RSACryptoServiceProvider(3072); $other.PersistKeyInCsp=$false
    try { Reject { [LmifUpdates]::VerifyManifest($fixture.Bytes,$fixture.Signature,$other.ToXmlString($false),'20.0.0') } 'Untrusted key accepted' } finally { $other.Dispose() }
    $extract = [LmifUpdates]::VerifyAndExtract($fixture.Stage,$public,'20.0.0')
    [IO.File]::WriteAllText((Join-Path $extract 'src/LetMeInForever.ps1'),'staged-tampering',$utf8)
    $result = [LmifUpdates]::Install($fixture.App,$fixture.Stage,$public,'20.0.0')
    Assert $result.Success 'Valid install failed'
    Assert ([IO.File]::ReadAllText((Join-Path $fixture.App 'src/LetMeInForever.ps1')) -eq 'new-file') 'Installer used previously extracted tampered files'
    Assert ([IO.File]::ReadAllText((Join-Path $fixture.App 'settings.json')) -eq 'PRIVATE_LOCAL_SETTINGS') 'Settings overwritten'
    Assert ([IO.File]::ReadAllText((Join-Path $fixture.App 'diagnostics/private.log')) -eq 'PRIVATE_LOCAL_REPORT') 'Diagnostics overwritten'
    Assert (Test-Path (Join-Path $fixture.Stage 'backup/src/LetMeInForever.ps1')) 'Backup missing'
    Reject { [LmifUpdates]::Install($fixture.App,$fixture.Stage,$public,'20.0.0') } 'Transaction reused'
    foreach ($unsafe in @('../escape.ps1','/absolute.ps1','src/../../escape.ps1','src/evil.ps1','settings.json','diagnostics/leak.log','src/version.txt','SRC/version.txt','src/assets/a:stream.png')) {
        $fixture = New-Fixture -ExtraPath $unsafe
        Reject { [LmifUpdates]::VerifyAndExtract($fixture.Stage,$public,'20.0.0') } "Unsafe archive entry permitted: $unsafe"
    }
    $fixture = New-Fixture -Omit 'src/UpdateWorker.ps1'
    Reject { [LmifUpdates]::VerifyAndExtract($fixture.Stage,$public,'20.0.0') } 'Missing updater accepted'
    $fixture = New-Fixture -PackagedVersion '20.0.0'
    Reject { [LmifUpdates]::VerifyAndExtract($fixture.Stage,$public,'20.0.0') } 'Package version mismatch accepted'
    $fixture = New-Fixture
    [IO.File]::AppendAllText((Join-Path $fixture.Stage 'package.zip'),'tamper')
    Reject { [LmifUpdates]::Install($fixture.App,$fixture.Stage,$public,'20.0.0') } 'Tampered ZIP installed'
    Assert ([IO.File]::ReadAllText((Join-Path $fixture.App 'src/LetMeInForever.ps1')) -eq 'old-file') 'Verification failure changed app'
    Reject { [LmifUpdates]::ValidateStage($fixture.App,$testRoot) } 'External stage accepted'
    $fixture = New-Fixture
    $locked = [IO.File]::Open((Join-Path $fixture.App 'LICENSE'),[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try { $result = [LmifUpdates]::Install($fixture.App,$fixture.Stage,$public,'20.0.0') } finally { $locked.Dispose() }
    Assert (-not $result.Success -and $result.RolledBack) 'Failed replacement did not roll back'
    foreach ($path in $required) { Assert ([IO.File]::ReadAllText((Join-Path $fixture.App $path)) -eq 'old-file') 'Rollback did not restore all files' }
    # Run the actual worker in a separate process; its newly installed app is a harmless restart marker.
    $fixture = New-Fixture -RestartStub
    foreach ($file in @('UpdateClient.cs','UpdateWorker.ps1')) { Copy-Item -LiteralPath (Join-Path $PSScriptRoot ('../src/'+$file)) -Destination $fixture.Stage }
    [IO.File]::WriteAllText((Join-Path $fixture.Stage 'trusted-key.xml'),$public,$utf8)
    $parent = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList '-NoProfile -Command "Start-Sleep -Seconds 3"' -WindowStyle Hidden -PassThru
    $parentTicks = $parent.StartTime.ToUniversalTime().Ticks
    $arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File ' + [LmifUpdates]::QuoteArgument((Join-Path $fixture.Stage 'UpdateWorker.ps1')) + ' -AppRoot ' + [LmifUpdates]::QuoteArgument($fixture.App) + ' -Stage ' + [LmifUpdates]::QuoteArgument($fixture.Stage) + ' -ParentId ' + $parent.Id + ' -ParentStartTicks ' + $parentTicks + ' -CurrentVersion 20.0.0'
    $worker = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WindowStyle Hidden -PassThru
    if (-not $worker.WaitForExit(20000)) { $worker.Kill(); throw 'Worker did not finish' }
    Assert ($worker.ExitCode -eq 0) 'Worker failed'
    $deadline = [DateTime]::UtcNow.AddSeconds(10)
    while (-not (Test-Path (Join-Path $fixture.App 'restart.marker')) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 100 }
    Assert (Test-Path (Join-Path $fixture.App 'restart.marker')) 'Updated app was not restarted'
    Assert ([IO.File]::ReadAllText((Join-Path $fixture.App 'settings.json')) -eq 'PRIVATE_LOCAL_SETTINGS') 'Worker changed settings'
    'Update checks passed: signatures, tampering, versions, unsafe archives, revalidation, preservation, rollback and actual worker/restart. No network or game input used.'
} finally {
    $rsa.Dispose()
    $boundary=[IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\')+'\'
    $absolute=[IO.Path]::GetFullPath($testRoot)
    if (-not $absolute.StartsWith($boundary,[StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe test cleanup target' }
    Remove-Item -LiteralPath $absolute -Recurse -Force -ErrorAction SilentlyContinue
}
