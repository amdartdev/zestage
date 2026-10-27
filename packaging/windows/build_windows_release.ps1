# ==============================================================================
# Zestage Windows Release Build & Packaging Automation Script
# Builds trimmed AOT binary, portable .zip, and InnoSetup installer (<30MB)
# ==============================================================================

param(
    [string]$Version = "0.1.0-alpha",
    [switch]$SkipInstaller = $false,
    [switch]$Obfuscate = $false
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$BuildDir = Join-Path $ProjectRoot "build\windows\x64\runner\Release"
$SymbolsDir = Join-Path $ProjectRoot "build\windows\symbols"
$OutputDir = Join-Path $ProjectRoot "build\packaging\windows"

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "  Zestage Windows Release Build & Packaging (v$Version)" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Clean previous packaging output
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}
if (-not (Test-Path $SymbolsDir)) {
    New-Item -ItemType Directory -Path $SymbolsDir -Force | Out-Null
}

# 2. Build Release with optimization flags
Write-Host "`n[1/4] Compiling Flutter Windows release with AOT symbol stripping..." -ForegroundColor Yellow
Push-Location $ProjectRoot
try {
    $BuildArgs = @(
        "build", "windows",
        "--release",
        "--split-debug-info=$SymbolsDir",
        "--tree-shake-icons"
    )

    if ($Obfuscate) {
        $BuildArgs += "--obfuscate"
    }

    Write-Host "Executing: flutter $($BuildArgs -join ' ')" -ForegroundColor DarkGray
    & flutter @BuildArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter build failed with exit code $LASTEXITCODE"
    }
} finally {
    Pop-Location
}

if (-not (Test-Path (Join-Path $BuildDir "zestage.exe"))) {
    throw "Target executable not found at: $BuildDir\zestage.exe"
}

# 3. Trim non-essential linker artifacts (.exp, .lib, .pdb) from release folder
Write-Host "`n[2/4] Trimming development artifacts from release folder..." -ForegroundColor Yellow
Get-ChildItem -Path $BuildDir -Include "*.pdb", "*.exp", "*.lib", "*.ilk" -Recurse | ForEach-Object {
    Write-Host "  Trimming: $($_.Name)" -ForegroundColor DarkGray
    Remove-Item $_.FullName -Force
}

# 4. Generate Portable ZIP Package
Write-Host "`n[3/4] Packaging portable ZIP bundle..." -ForegroundColor Yellow
$ZipFilename = "Zestage-$Version-windows-portable.zip"
$ZipPath = Join-Path $OutputDir $ZipFilename
if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }

# Create portable marker file inside release folder
$PortableDat = Join-Path $BuildDir "portable.dat"
Set-Content -Path $PortableDat -Value "Zestage Portable Mode Enabled" -Encoding utf8

Compress-Archive -Path "$BuildDir\*" -DestinationPath $ZipPath -CompressionLevel Optimal
Remove-Item $PortableDat -Force

$ZipSizeMB = [math]::Round(((Get-Item $ZipPath).Length / 1MB), 2)
Write-Host "  Created Portable ZIP: $ZipPath ($ZipSizeMB MB)" -ForegroundColor Green

# 5. Compile InnoSetup Installer if ISCC is found
if (-not $SkipInstaller) {
    Write-Host "`n[4/4] Locating Inno Setup 6 Compiler (ISCC.exe)..." -ForegroundColor Yellow
    $IsccCandidates = @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe",
        (Get-Command "ISCC.exe" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
    )

    $IsccPath = $IsccCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

    if ($IsccPath) {
        Write-Host "  Found ISCC at: $IsccPath" -ForegroundColor DarkGray
        $IssFile = Join-Path $PSScriptRoot "installer.iss"
        & "$IsccPath" "$IssFile"
        if ($LASTEXITCODE -eq 0) {
            $InstallerFile = Join-Path $OutputDir "ZestageSetup-$Version-x64.exe"
            if (Test-Path $InstallerFile) {
                $InstallerSizeMB = [math]::Round(((Get-Item $InstallerFile).Length / 1MB), 2)
                Write-Host "  Installer compiled successfully: $InstallerFile ($InstallerSizeMB MB)" -ForegroundColor Green
            }
        } else {
            Write-Warning "InnoSetup compilation failed."
        }
    } else {
        Write-Host "  Inno Setup 6 not found in standard paths. Skipping .exe installer generation." -ForegroundColor Gray
        Write-Host "  (Install Inno Setup 6 from https://jrsoftware.org/isdl.php to produce ZestageSetup.exe)" -ForegroundColor DarkGray
    }
}

# 6. Verify Target Size Threshold (<30 MB)
Write-Host "`n----------------------------------------------------------" -ForegroundColor Cyan
Write-Host "Verification Against 30 MB Potato PC Guarantee:" -ForegroundColor Cyan
if ($ZipSizeMB -le 30.0) {
    Write-Host "  PASS: Portable bundle is $ZipSizeMB MB (<= 30 MB threshold)" -ForegroundColor Green
} else {
    Write-Warning "  FAIL: Portable bundle is $ZipSizeMB MB (> 30 MB threshold)"
}
Write-Host "----------------------------------------------------------" -ForegroundColor Cyan
