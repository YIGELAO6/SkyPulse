<#
.SYNOPSIS
    Release: bump version -> build release APK -> rename APK -> upload
.EXAMPLE
    .\scripts\release.ps1
#>

$ErrorActionPreference = "Stop"
$projectRoot = Join-Path $PSScriptRoot ".."
$buildFile   = Join-Path $projectRoot "app\build.gradle.kts"

# Project constants
$env:JAVA_HOME   = $env:JAVA_HOME
$gradleWrapper   = Join-Path $projectRoot "gradlew.bat"
$releaseApkDir   = Join-Path $projectRoot "app\build\outputs\apk\release"
$releaseApkSrc   = Join-Path $releaseApkDir "app-release.apk"

function Set-Utf8NoBom {
    param(
        [string]$Path,
        [string]$Value
    )
    $encoding = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($Path, $Value, $encoding)
}

# 1. Read current version
$content = Get-Content $buildFile -Raw -Encoding UTF8

$versionMatch = [regex]::Match($content, 'versionName\s*=\s*"(\d+)\.(\d+)\.(\d+)"')
$codeMatch    = [regex]::Match($content, 'versionCode\s*=\s*(\d+)')

if (-not $versionMatch.Success -or -not $codeMatch.Success) {
    Write-Error "Failed to parse version from build.gradle.kts"
    exit 1
}

$major = [int]$versionMatch.Groups[1].Value
$minor = [int]$versionMatch.Groups[2].Value
$patch = [int]$versionMatch.Groups[3].Value
$code  = [int]$codeMatch.Groups[1].Value

$oldVersion = "$major.$minor.$patch"

# 2. Bump version (patch +1, code +1)
$patch++
if ($patch -gt 100) {
    $minor++
    $patch = 0
}
$code++
$newVersion = "$major.$minor.$patch"

$content = $content -replace 'versionName\s*=\s*"[^"]*"', "versionName = `"$newVersion`""
$content = $content -replace 'versionCode\s*=\s*\d+', "versionCode = $code"
Set-Utf8NoBom -Path $buildFile -Value $content

Write-Host "[1/4] Version: $oldVersion -> $newVersion (code $code)" -ForegroundColor Cyan

# 3. Build release
Write-Host "[2/4] Running assembleRelease ..." -ForegroundColor Cyan
Set-Location $projectRoot
$output = & cmd /c "`"$gradleWrapper`" assembleRelease 2>&1" | Out-String
$outputLines = $output -split "`n"
$gradleExit  = $LASTEXITCODE

foreach ($line in $outputLines) {
    if ($line -match '^\s*>?\s*Task\s' -or $line -match 'BUILD\s' -or $line -match '^\s*$') {
        Write-Host $line
    }
}

if ($gradleExit -ne 0) {
    Write-Error "Build failed (exit code $gradleExit)"
    exit $gradleExit
}
Write-Host "  Build succeeded" -ForegroundColor Green

# 4. Rename APK
$apkDst = Join-Path $releaseApkDir "skypulse-v$newVersion.apk"
if (Test-Path $releaseApkSrc) {
    Move-Item -Path $releaseApkSrc -Destination $apkDst -Force
    Write-Host "[3/4] APK renamed: skypulse-v$newVersion.apk" -ForegroundColor Cyan
} else {
    Write-Error "Missing build artifact $releaseApkSrc"
    exit 1
}

# 5. Upload (configure uploadUrl in local.properties as UPLOAD_URL)
$uploadUrl = $null
$localProps = Join-Path $projectRoot "local.properties"
if (Test-Path $localProps) {
    $uploadUrlLine = Select-String -Path $localProps -Pattern '^upload_url\s*=' | Select-Object -First 1
    if ($uploadUrlLine) {
        $uploadUrl = ($uploadUrlLine.Line -split '=', 2)[-1].Trim()
    }
}

if ($uploadUrl) {
    Write-Host "[4/4] Uploading ..." -ForegroundColor Cyan
    try {
        $uploadResult = & cmd /c "curl.exe -s -X POST -F `"file=@$apkDst`" `"$uploadUrl`" 2>&1"
        Write-Host "  Upload complete: $uploadResult" -ForegroundColor Green
    } catch {
        Write-Warning "Upload failed: $_"
    }
} else {
    Write-Host "[4/4] Upload skipped (set upload_url in local.properties to enable)" -ForegroundColor Yellow
}

# Done
Write-Host ""
Write-Host "========================================" -ForegroundColor Green
Write-Host "  Release complete: SkyPulse v$newVersion" -ForegroundColor Green
Write-Host "  APK: $apkDst" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
