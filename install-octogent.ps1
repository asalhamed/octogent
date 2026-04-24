# install-octogent.ps1
# Installs Octogent (hesamsheikh/octogent) from this cloned repo as a global CLI.
# Run from the repo root:
#   powershell -ExecutionPolicy Bypass -File .\install-octogent.ps1
# Or override defaults:
#   powershell -ExecutionPolicy Bypass -File .\install-octogent.ps1 -PnpmVersion 10.4.1 -SkipCodexShim
#
# Environment overrides (set before invocation):
#   $env:OCTOGENT_PNPM_VERSION     -> overrides -PnpmVersion default
#   $env:OCTOGENT_NPM_BIN          -> where to write shims (default: $env:APPDATA\npm)
#   $env:OCTOGENT_CODEX_PACKAGE    -> winget Codex install dir (default: $env:LOCALAPPDATA\...OpenAI.Codex...)

param(
    [string]$PnpmVersion   = $(if ($env:OCTOGENT_PNPM_VERSION) { $env:OCTOGENT_PNPM_VERSION } else { '10.4.1' }),
    [string]$NpmBin        = $(if ($env:OCTOGENT_NPM_BIN) { $env:OCTOGENT_NPM_BIN } else { Join-Path $env:APPDATA 'npm' }),
    [string]$CodexPackage  = $(if ($env:OCTOGENT_CODEX_PACKAGE) { $env:OCTOGENT_CODEX_PACKAGE } else { Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages\OpenAI.Codex_Microsoft.Winget.Source_8wekyb3d8bbwe' }),
    [switch]$SkipCodexShim
)

$ErrorActionPreference = 'Stop'

function Write-Section($msg) {
    Write-Host ""
    Write-Host ("=== " + $msg + " ===") -ForegroundColor Cyan
}

function Test-Cmd($name) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    return [bool]$cmd
}

Write-Section "Octogent install"

# --- Sanity: are we in the repo root?
$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $repoRoot
if (-not (Test-Path (Join-Path $repoRoot 'package.json'))) {
    throw "package.json not found. Run this script from the root of the cloned octogent repo."
}

# --- Clean any stale git lock left over from a copy
$configLock = Join-Path $repoRoot '.git\config.lock'
if (Test-Path $configLock) {
    Write-Host "Removing stale .git\config.lock ..."
    Remove-Item -Force $configLock
}

# --- Check Node.js 22+
Write-Section "Prerequisites"
if (-not (Test-Cmd 'node')) {
    throw "Node.js is not installed. Install Node 22+ from https://nodejs.org and re-run."
}
$nodeVersion = (& node --version).TrimStart('v')
$major = [int]($nodeVersion.Split('.')[0])
Write-Host ("node:  v{0}" -f $nodeVersion)
if ($major -lt 22) {
    throw "Node.js 22+ required. Detected v$nodeVersion. Upgrade via https://nodejs.org."
}

# --- Ensure pnpm
if (-not (Test-Cmd 'pnpm')) {
    Write-Host ("pnpm not found. Trying corepack first (target version {0})..." -f $PnpmVersion)
    $corepackFailed = $false
    try {
        & corepack enable 2>&1 | Out-Host
        if ($LASTEXITCODE -ne 0) { $corepackFailed = $true }
        if (-not $corepackFailed) {
            & corepack prepare ("pnpm@" + $PnpmVersion) --activate 2>&1 | Out-Host
            if ($LASTEXITCODE -ne 0) { $corepackFailed = $true }
        }
    } catch {
        $corepackFailed = $true
    }
    # `corepack enable` tries to write shims into the Node install dir
    # (e.g. `C:\Program Files\nodejs\`), which requires admin on a standard
    # Windows Node install. Fall back to npm's per-user global prefix.
    if ($corepackFailed -or -not (Test-Cmd 'pnpm')) {
        Write-Host "corepack path did not work (likely needs admin). Installing pnpm via npm -g..."
        & npm install -g ("pnpm@" + $PnpmVersion)
        if ($LASTEXITCODE -ne 0) { throw "Could not install pnpm via npm." }
    }
}
Write-Host ("pnpm:  " + (& pnpm --version))

# --- Ensure a `codex` shim if winget failed to symlink one
# (winget OpenAI.Codex drops the binary but can't create the `codex.exe` alias
# without Developer Mode; we front it with a .cmd in the npm bin dir.)
if (-not $SkipCodexShim) {
    $codexExe  = Join-Path $CodexPackage 'codex-x86_64-pc-windows-msvc.exe'
    $codexShim = Join-Path $NpmBin 'codex.cmd'
    if ((Test-Path -LiteralPath $codexExe) -and -not (Test-Cmd 'codex')) {
        if (-not (Test-Path -LiteralPath $NpmBin)) { New-Item -ItemType Directory -Path $NpmBin -Force | Out-Null }
        Write-Host ("Creating codex shim at {0}" -f $codexShim)
        Set-Content -LiteralPath $codexShim -Encoding ASCII -Value @("@echo off", ('"' + $codexExe + '" %*'))
    }
}

# --- Warn-only checks
foreach ($tool in 'git','gh','curl','claude') {
    if (Test-Cmd $tool) {
        Write-Host ("{0}:  ok" -f $tool)
    } else {
        Write-Warning ("{0} not found on PATH. Octogent may warn or fail at runtime without it." -f $tool)
    }
}

# --- Install deps
Write-Section "pnpm install"
Write-Host "(Heads up: pnpm 10 will print 'Ignored build scripts: node-pty, esbuild, @biomejs/biome'."
Write-Host " That's expected. node-pty ships a prebuilt binary for Windows x64 that loads at runtime."
Write-Host " If you hit native-module errors later, run: pnpm rebuild node-pty)"
& pnpm install
if ($LASTEXITCODE -ne 0) { throw "pnpm install failed." }

# --- Build
Write-Section "pnpm build"
& pnpm build
if ($LASTEXITCODE -ne 0) { throw "pnpm build failed." }

# --- Install globally from this directory
Write-Section "npm install -g ."
& npm install -g .
if ($LASTEXITCODE -ne 0) { throw "npm install -g . failed." }

# --- Smoke test: CLI loads
# Note: `octogent --help` prints usage and exits non-zero (the CLI treats
# `--help` as "no valid subcommand"), so we can't use $LASTEXITCODE here.
# Instead, capture stdout and assert it contains the usage banner.
Write-Section "Smoke test: octogent --help"
if (-not (Test-Cmd 'octogent')) {
    throw "octogent not on PATH. Re-open the shell and re-run: octogent projects"
}
$helpOut = (& octogent --help 2>&1 | Out-String)
$helpOut.Split("`n") | Select-Object -First 4
if ($helpOut -notmatch 'octogent') {
    throw "octogent --help did not print expected usage. Got: $helpOut"
}
# Verify a command that exits cleanly.
& octogent projects | Out-Null
if ($LASTEXITCODE -ne 0) { throw "octogent projects failed (exit $LASTEXITCODE). Re-open the shell and retry." }

# --- Smoke test: node-pty native module loads
Write-Section "Smoke test: node-pty native module"
$ptyProbe = 'try { require("node-pty"); console.log("node-pty OK"); } catch (e) { console.error("node-pty LOAD FAILED:", e.message); process.exit(1); }'
Push-Location $repoRoot
& node -e $ptyProbe
$ptyExit = $LASTEXITCODE
Pop-Location
if ($ptyExit -ne 0) {
    Write-Warning "node-pty could not load a native binding for this platform."
    Write-Warning "This usually means you're on Windows ARM64 or a platform without a shipped prebuild."
    Write-Warning "Fix: install VS Build Tools (C++ workload) + Python 3, then run:  pnpm rebuild node-pty"
    Write-Warning "Octogent will run, but terminal spawning will fail until node-pty loads."
}

Write-Section "Done"
Write-Host "Octogent installed globally. Verify with: octogent --help"
Write-Host ""
Write-Host "To launch Octogent inside a project:"
Write-Host "  cd <your-project>"
Write-Host "  octogent"
Write-Host ""
Write-Host "On first run it creates a local .octogent/ scaffold, picks a port starting at 8787,"
Write-Host "and opens the UI unless OCTOGENT_NO_OPEN=1."
