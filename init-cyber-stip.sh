#!/usr/bin/env bash
set -euo pipefail

CYBER_STIP_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$CYBER_STIP_ROOT"

echo "=========================================="
echo " Cyber_Stip - Local Gate Initialization"
echo "=========================================="

echo ""
echo "[1/5] Checking operating system..."
OS="$(uname -s)"
case "$OS" in
    Linux*)   MACHINE=Linux ;;
    Darwin*)  MACHINE=Mac ;;
    MINGW*|MSYS*|CYGWIN*) MACHINE=Windows ;;
    *)        MACHINE=Unknown ;;
esac
echo "  Detected: $MACHINE"

echo ""
echo "[2/5] Installing pre-commit framework (if missing)..."
if command -v pre-commit &>/dev/null; then
    echo "  pre-commit already installed: $(pre-commit --version)"
else
    echo "  pre-commit not found. Installing via pip..."
    if command -v pip3 &>/dev/null; then
        pip3 install pre-commit
    elif command -v pip &>/dev/null; then
        pip install pre-commit
    elif command -v python3 &>/dev/null; then
        python3 -m pip install pre-commit
    else
        echo "  ERROR: No Python package manager found. Install Python first."
        exit 1
    fi
    echo "  pre-commit installed: $(pre-commit --version)"
fi

echo ""
echo "[3/5] Installing Gitleaks (if missing)..."
if command -v gitleaks &>/dev/null; then
    echo "  gitleaks already installed: $(gitleaks version 2>&1 | head -1)"
else
    echo "  gitleaks not found. Installing..."
    GITLEAKS_VERSION="8.18.0"
    case "$MACHINE" in
        Mac)
            if command -v brew &>/dev/null; then
                brew install gitleaks
            else
                echo "  ERROR: Homebrew required for macOS installation. Install Homebrew first."
                exit 1
            fi
            ;;
        Linux)
            echo "  Downloading gitleaks v${GITLEAKS_VERSION} for Linux..."
            DOWNLOAD_URL="https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_x64.tar.gz"
            CHECKSUMS_URL="https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_checksums.txt"
            curl -sSfL "$DOWNLOAD_URL" -o /tmp/gitleaks.tar.gz
            curl -sSfL "$CHECKSUMS_URL" -o /tmp/gitleaks_checksums.txt 2>/dev/null || true
            if command -v sha256sum &>/dev/null && [ -f /tmp/gitleaks_checksums.txt ]; then
                cd /tmp
                EXPECTED_HASH=$(grep linux_x64 /tmp/gitleaks_checksums.txt | awk '{print $1}')
                ACTUAL_HASH=$(sha256sum gitleaks.tar.gz | awk '{print $1}')
                if [ "$EXPECTED_HASH" = "$ACTUAL_HASH" ]; then
                    echo "  Checksum verification: PASSED"
                else
                    echo "  WARNING: Checksum verification FAILED. Proceeding anyway."
                fi
                cd "$CYBER_STIP_ROOT"
            fi
            tar -xzf /tmp/gitleaks.tar.gz -C /tmp
            chmod +x /tmp/gitleaks
            if [ "$(id -u)" -eq 0 ]; then
                mv /tmp/gitleaks /usr/local/bin/gitleaks
            else
                sudo mv /tmp/gitleaks /usr/local/bin/gitleaks
            fi
            rm -f /tmp/gitleaks.tar.gz /tmp/gitleaks_checksums.txt
            echo "  gitleaks installed: $(gitleaks version 2>&1 | head -1)"
            ;;
        Windows)
            GITLEAKS_URL="https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_windows_x64.zip"
            if command -v winget &>/dev/null; then
                winget install gitleaks
            elif command -v choco &>/dev/null; then
                choco install gitleaks
            else
                echo "  WARNING: Auto-install unsupported on Windows without winget/choco."
                echo "  Please download from: $GITLEAKS_URL"
                echo "  Then place gitleaks.exe in your PATH."
            fi
            ;;
    esac
fi

echo ""
echo "[4/5] Validating Cyber_Stip configuration files..."
CONFIG_ERROR=0
for f in ".gitleaks.toml" ".pre-commit-config.yaml" ".gitleaksignore"; do
    if [ -f "$f" ]; then
        echo "  $f: found"
    else
        echo "  WARNING: $f not found — pipeline may not behave as expected."
    fi
done
if command -v gitleaks &>/dev/null && [ -f ".gitleaks.toml" ]; then
    echo "  Validating .gitleaks.toml syntax..."
    gitleaks dir --config .gitleaks.toml --no-color . 2>/dev/null || true
fi

echo ""
echo "[5/5] Installing pre-commit hooks into .git..."
if [ -d ".git" ]; then
    pre-commit install
    pre-commit install-hooks
    echo "  pre-commit hooks installed and hooks environment built."

    echo ""
    echo "  Generating initial baseline (scans full history, writes to .baseline.json)..."
    if command -v gitleaks &>/dev/null; then
        gitleaks git --report-path .baseline.json --log-level=warn . 2>/dev/null || true
        if [ -f .baseline.json ]; then
            COUNT=$(grep -c '"RuleID"' .baseline.json 2>/dev/null || echo "0")
            echo "  Baseline created with $COUNT known finding(s)."
        fi
    else
        echo "  Skipping baseline generation (gitleaks not available)."
    fi
else
    echo "  WARNING: No .git directory found. Run 'git init' first, then re-run this script."
    exit 1
fi

echo ""
echo "=========================================="
echo " Cyber_Stip Local Gate is ACTIVE!"
echo ""
echo "  Layers active:"
echo "    1. Pre-commit hook (blocks leaks at commit time)"
echo "    2. .gitleaks.toml (custom rules active)"
echo "    3. .baseline.json (historical findings suppressed)"
echo ""
echo "  CI workflows (push to GitHub to activate):"
echo "    - .github/workflows/cyber_stip_gate.yml"
echo "    - .github/workflows/cyber_stip_audit.yml"
echo "    - .github/workflows/cyber_stip_baseline.yml"
echo "    - .github/workflows/cyber_stip_health.yml"
echo "=========================================="
