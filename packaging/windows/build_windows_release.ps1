# ==============================================================================
# Zestage Windows Release Build & Packaging Automation Script
# Builds trimmed AOT binary, portable .zip, and InnoSetup installer (<30MB)
# ==============================================================================

param(
    [string]$Version = "1.0.0-beta.5",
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

    $FlutterCmd = (Get-Command "flutter" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
    if (-not $FlutterCmd) {
        $Candidates = @(
            "C:\frameworks\flutter\bin\flutter.bat",
            "$env:LOCALAPPDATA\Programs\flutter\bin\flutter.bat",
            "C:\src\flutter\bin\flutter.bat"
        )
        $FlutterCmd = $Candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    }
    if (-not $FlutterCmd) {
        $FlutterCmd = "flutter"
    }

    Write-Host "Executing: $FlutterCmd $($BuildArgs -join ' ')" -ForegroundColor DarkGray
    & $FlutterCmd @BuildArgs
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

# 5. Compile Windows Installer (.exe) via Inno Setup 6 or Native C# Self-Extracting Setup Stub
if (-not $SkipInstaller) {
    Write-Host "`n[4/4] Building Windows Setup Installer (ZestageSetup-$Version-x64.exe)..." -ForegroundColor Yellow
    $InstallerFile = Join-Path $OutputDir "ZestageSetup-$Version-x64.exe"
    if (Test-Path $InstallerFile) { Remove-Item $InstallerFile -Force }

    $IsccCandidates = @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe",
        (Get-Command "ISCC.exe" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
    )

    $IsccPath = $IsccCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

    if ($IsccPath) {
        Write-Host "  Found ISCC at: $IsccPath" -ForegroundColor DarkGray
        $IssFile = Join-Path $PSScriptRoot "installer.iss"
        & "$IsccPath" "/DMyAppVersion=$Version" "$IssFile"
        if ($LASTEXITCODE -eq 0 -and (Test-Path $InstallerFile)) {
            $InstallerSizeMB = [math]::Round(((Get-Item $InstallerFile).Length / 1MB), 2)
            Write-Host "  Installer compiled successfully via Inno Setup: $InstallerFile ($InstallerSizeMB MB)" -ForegroundColor Green
        } else {
            Write-Warning "InnoSetup compilation failed."
        }
    } else {
        Write-Host "  Inno Setup 6 not found. Compiling native self-contained Setup Wizard via .NET Framework C# compiler..." -ForegroundColor DarkGray
        $CscCandidates = @(
            "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
            "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
        )
        $CscPath = $CscCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
        if (-not $CscPath) {
            throw "Neither Inno Setup 6 (ISCC.exe) nor .NET Framework C# compiler (csc.exe) was found."
        }

        # Create clean installer payload zip (without portable.dat so installed app uses standard %APPDATA%)
        $PayloadZip = Join-Path $OutputDir "installer_payload_temp.zip"
        if (Test-Path $PayloadZip) { Remove-Item $PayloadZip -Force }
        Compress-Archive -Path "$BuildDir\*" -DestinationPath $PayloadZip -CompressionLevel Optimal

        $StubCsFile = Join-Path $PSScriptRoot "ZestageSetupStub.cs"
        $IconFile = Join-Path $ProjectRoot "windows\runner\resources\app_icon.ico"

        $CscArgs = @(
            "/nologo",
            "/target:winexe",
            "/optimize+",
            "/platform:x64",
            "/out:$InstallerFile",
            "/win32icon:$IconFile",
            "/resource:$PayloadZip,payload.zip",
            "/r:System.dll",
            "/r:System.Drawing.dll",
            "/r:System.Windows.Forms.dll",
            "/r:System.IO.Compression.dll",
            "/r:System.IO.Compression.FileSystem.dll",
            "$StubCsFile"
        )

        & $CscPath @CscArgs
        $CscExit = $LASTEXITCODE
        if (Test-Path $PayloadZip) { Remove-Item $PayloadZip -Force }

        if ($CscExit -ne 0 -or -not (Test-Path $InstallerFile)) {
            throw "Native Windows Setup compilation failed with exit code $CscExit"
        }

        $InstallerSizeMB = [math]::Round(((Get-Item $InstallerFile).Length / 1MB), 2)
        Write-Host "  Created Standalone Windows Setup EXE: $InstallerFile ($InstallerSizeMB MB)" -ForegroundColor Green
    }
}

# 6. Generate SHA256SUMS.txt
$ChecksumFile = Join-Path $OutputDir "SHA256SUMS.txt"
$HashLines = @()
Get-ChildItem -Path $OutputDir -File | Where-Object { $_.Name -ne "SHA256SUMS.txt" } | ForEach-Object {
    $Hash = (Get-FileHash -Path $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $HashLines += "$Hash  $($_.Name)"
}
Set-Content -Path $ChecksumFile -Value ($HashLines -join "`r`n") -Encoding utf8
Write-Host "  Generated SHA-256 Checksums: $ChecksumFile" -ForegroundColor Green

# 6. Verify Target Size Threshold (<30 MB)
Write-Host "`n----------------------------------------------------------" -ForegroundColor Cyan
Write-Host "Verification Against 30 MB Potato PC Guarantee:" -ForegroundColor Cyan
if ($ZipSizeMB -le 30.0) {
    Write-Host "  PASS: Portable bundle is $ZipSizeMB MB (<= 30 MB threshold)" -ForegroundColor Green
} else {
    Write-Warning "  FAIL: Portable bundle is $ZipSizeMB MB (> 30 MB threshold)"
}
Write-Host "----------------------------------------------------------" -ForegroundColor Cyan
