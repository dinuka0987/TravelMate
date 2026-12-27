# Build a universal development APK, or check an existing APK before copying it to a phone.
[CmdletBinding()]
param(
    [ValidateSet('debug', 'release')]
    [string]$Mode = 'debug',
    [string]$ApkPath,
    [switch]$GoogleMaps,
    [ValidateSet('android-arm','android-arm64','android-x64')]
    [string[]]$TargetPlatform = @('android-arm','android-arm64','android-x64')
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$abiMap = @{
    'android-arm' = 'armeabi-v7a'
    'android-arm64' = 'arm64-v8a'
    'android-x64' = 'x86_64'
}
$expectedAbis = @($TargetPlatform | ForEach-Object { $abiMap[$_] } | Sort-Object -Unique)

if ($ApkPath -and $GoogleMaps) {
    throw '-GoogleMaps selects the renderer when building, not when verifying an existing APK.'
}
$builtApk = -not $ApkPath
if ($builtApk) {
    Push-Location -LiteralPath $root
    try {
        $flutterArgs = @('build', 'apk', "--$Mode", '--target-platform', ($TargetPlatform -join ','))
        if ($GoogleMaps) { $flutterArgs += '--dart-define=GOOGLE_MAPS_ENABLED=true' }
        & flutter @flutterArgs
        if ($LASTEXITCODE -ne 0) { throw "Flutter APK build failed (exit $LASTEXITCODE)." }
        $ApkPath = Join-Path $root "build/app/outputs/flutter-apk/app-$Mode.apk"
    } finally {
        Pop-Location
    }
}
if (-not (Test-Path -LiteralPath $ApkPath -PathType Leaf)) {
    throw "APK not found: $ApkPath"
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$resolvedApk = (Resolve-Path -LiteralPath $ApkPath).Path
$zip = [IO.Compression.ZipFile]::OpenRead($resolvedApk)
try {
    $nativeLibraries = @($zip.Entries | ForEach-Object { $_.FullName } | Where-Object { $_ -match '^lib/[^/]+/[^/]+\.so$' })
    $advertisedAbis = @($nativeLibraries | ForEach-Object { ($_ -split '/')[1] } | Sort-Object -Unique)
    $missingEngines = @($advertisedAbis | Where-Object { $nativeLibraries -notcontains "lib/$_/libflutter.so" })
    if ($missingEngines.Count -gt 0) {
        throw "APK advertises ABIs without the Flutter engine: $($missingEngines -join ', '). Rebuild for the intended device."
    }
    if (($advertisedAbis -join ',') -ne ($expectedAbis -join ',')) {
        throw "Expected ABIs: $($expectedAbis -join ', '); found: $($advertisedAbis -join ', ')."
    }
    if ($Mode -eq 'release') {
        $missingAppLibraries = @($advertisedAbis | Where-Object { $nativeLibraries -notcontains "lib/$_/libapp.so" })
        if ($missingAppLibraries.Count -gt 0) {
            throw "Release APK missing compiled Dart code for: $($missingAppLibraries -join ', ')."
        }
    }
    Write-Output "Verified APK: $resolvedApk"
    Write-Output "Flutter engine present for: $($advertisedAbis -join ', ')"
} finally {
    $zip.Dispose()
}

# Keep the verified distribution artifact separate from flutter run's output.
# flutter run can overwrite app-debug.apk with an emulator-only build.
if ($builtApk) {
    $artifactLabel = if ($expectedAbis.Count -eq $abiMap.Count) { 'universal' } else { $expectedAbis -join '_' }
    $artifactDir = Join-Path $root 'build/phone-apks'
    New-Item -ItemType Directory -Path $artifactDir -Force | Out-Null
    $rendererLabel = if ($GoogleMaps) { 'google-maps-' } else { '' }
    $artifactPath = Join-Path $artifactDir "TravelMate-$rendererLabel$artifactLabel-$Mode.apk"
    Copy-Item -LiteralPath $resolvedApk -Destination $artifactPath -Force
    Write-Output "Transfer this verified APK to your device: $artifactPath"
}
