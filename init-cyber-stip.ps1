param(
    [switch]$SkipBaseline
)

Write-Host "==========================================" -ForegroundColor Cyan
Write-Host " Cyber_Stip - Local Gate Initialization" -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan

Write-Host "`n[1/5] Checking Python and pre-commit..." -ForegroundColor Yellow
if (Get-Command python -ErrorAction SilentlyContinue) {
    $pyVersion = python --version
    Write-Host "  Python: $pyVersion" -ForegroundColor Green
} else {
    Write-Host "  ERROR: Python not found. Install Python 3.8+ from https://python.org" -ForegroundColor Red
    exit 1
}

if (Get-Command pre-commit -ErrorAction SilentlyContinue) {
    $pcVersion = pre-commit --version
    Write-Host "  pre-commit already installed: $pcVersion" -ForegroundColor Green
} else {
    Write-Host "  Installing pre-commit via pip..." -ForegroundColor Yellow
    python -m pip install pre-commit
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  ERROR: Failed to install pre-commit" -ForegroundColor Red
        exit 1
    }
    $pcVersion = pre-commit --version
    Write-Host "  pre-commit installed: $pcVersion" -ForegroundColor Green
}

Write-Host "`n[2/5] Checking Gitleaks..." -ForegroundColor Yellow
$gitleaksVersion = "8.18.0"
if (Get-Command gitleaks -ErrorAction SilentlyContinue) {
    $glVersion = gitleaks version 2>&1
    Write-Host "  gitleaks already installed: $glVersion" -ForegroundColor Green
} else {
    Write-Host "  gitleaks not found." -ForegroundColor Yellow
    Write-Host "  Downloading gitleaks v$gitleaksVersion for Windows..." -ForegroundColor Yellow
    $tempZip = "$env:TEMP\gitleaks.zip"
    $tempDir = "$env:TEMP\gitleaks"
    $downloadUrl = "https://github.com/gitleaks/gitleaks/releases/download/v$gitleaksVersion/gitleaks_${gitleaksVersion}_windows_x64.zip"

    try {
        Invoke-WebRequest -Uri $downloadUrl -OutFile $tempZip -ErrorAction Stop
        Expand-Archive -Path $tempZip -DestinationPath $tempDir -Force
        $gitleaksExe = Get-ChildItem -Path $tempDir -Recurse -Filter "gitleaks.exe" | Select-Object -First 1
        if (-not $gitleaksExe) {
            Write-Host "  ERROR: gitleaks.exe not found in archive" -ForegroundColor Red
            exit 1
        }
        $destPath = "$env:LOCALAPPDATA\Microsoft\WindowsApps"
        Copy-Item -Path $gitleaksExe.FullName -Destination "$destPath\gitleaks.exe" -Force
        Write-Host "  gitleaks installed to $destPath\gitleaks.exe" -ForegroundColor Green
    } catch {
        Write-Host "  WARNING: Auto-install failed: $_" -ForegroundColor Red
        Write-Host "  Please download manually from:" -ForegroundColor Yellow
        Write-Host "  $downloadUrl" -ForegroundColor Yellow
        Write-Host "  Then place gitleaks.exe in your PATH." -ForegroundColor Yellow
    } finally {
        Remove-Item -Path $tempZip -ErrorAction SilentlyContinue
    }
}

Write-Host "`n[3/5] Validating Cyber_Stip configuration files..." -ForegroundColor Yellow
$configFiles = @(".gitleaks.toml", ".pre-commit-config.yaml", ".gitleaksignore")
foreach ($f in $configFiles) {
    if (Test-Path $f) {
        Write-Host "  ${f}: found" -ForegroundColor Green
    } else {
        Write-Host "  WARNING: ${f}: not found" -ForegroundColor Yellow
    }
}

Write-Host "`n[4/5] Checking git repository..." -ForegroundColor Yellow
if (Test-Path ".git") {
    Write-Host "  Git repository found." -ForegroundColor Green
} else {
    Write-Host "  Initializing git repository..." -ForegroundColor Yellow
    git init
    git checkout -b main
    Write-Host "  Git repository initialized on branch 'main'." -ForegroundColor Green
}

Write-Host "`n[5/5] Installing pre-commit hooks..." -ForegroundColor Yellow
pre-commit install
if ($LASTEXITCODE -eq 0) {
    Write-Host "  pre-commit hooks installed successfully." -ForegroundColor Green
} else {
    Write-Host "  ERROR: Failed to install pre-commit hooks" -ForegroundColor Red
    exit 1
}

if (-not $SkipBaseline -and (Get-Command gitleaks -ErrorAction SilentlyContinue)) {
    Write-Host "`n  Generating initial baseline (scans full history)..." -ForegroundColor Yellow
    $baselineResult = gitleaks git --report-path .baseline.json --log-level=warn . 2>&1
    if (Test-Path ".baseline.json") {
        $content = Get-Content ".baseline.json" -Raw
        try {
            $json = $content | ConvertFrom-Json
            $count = $json.Count
            Write-Host "  Baseline created with $count known finding(s)." -ForegroundColor Green
        } catch {
            Write-Host "  Baseline generated (unable to parse count)." -ForegroundColor Green
        }
    } else {
        Write-Host "  No baseline generated (no historical findings)." -ForegroundColor Green
    }
}

Write-Host "`n==========================================" -ForegroundColor Cyan
Write-Host " Cyber_Stip Local Gate is ACTIVE!" -ForegroundColor Green
Write-Host "" -ForegroundColor Green
Write-Host "  Layers active:" -ForegroundColor Green
Write-Host "    1. Pre-commit hook (blocks leaks at commit time)" -ForegroundColor Green
Write-Host "    2. .gitleaks.toml (custom rules active)" -ForegroundColor Green
Write-Host "    3. .baseline.json (historical findings suppressed)" -ForegroundColor Green
Write-Host "" -ForegroundColor Green
Write-Host "  CI workflows (push to GitHub to activate):" -ForegroundColor Green
Write-Host "    - .github/workflows/cyber_stip_gate.yml" -ForegroundColor Green
Write-Host "    - .github/workflows/cyber_stip_audit.yml" -ForegroundColor Green
Write-Host "    - .github/workflows/cyber_stip_baseline.yml" -ForegroundColor Green
Write-Host "    - .github/workflows/cyber_stip_health.yml" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Cyan
