# update-octogent.ps1
# Pull the latest Octogent from upstream, rebuild, and reinstall globally.
# Idempotent: skips work when there are no upstream changes, unless -Force.
# Run from the repo root:
#   powershell -ExecutionPolicy Bypass -File .\update-octogent.ps1
#   powershell -ExecutionPolicy Bypass -File .\update-octogent.ps1 -Force

param(
    [switch]$Force,
    [switch]$NoSmokeTest
)

$ErrorActionPreference = 'Stop'

function Write-Section($msg) {
    Write-Host ""
    Write-Host ("=== " + $msg + " ===") -ForegroundColor Cyan
}
function Test-Cmd($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $repoRoot
if (-not (Test-Path (Join-Path $repoRoot 'package.json'))) {
    throw "package.json not found. Run this from the root of the cloned octogent repo."
}

Write-Section "Prerequisites"
foreach ($tool in 'git','node','pnpm','npm') {
    if (-not (Test-Cmd $tool)) { throw "$tool is not on PATH. Re-run install-octogent.ps1 first." }
}

Write-Section "Uncommitted changes check"
$dirty = git status --porcelain
if ($dirty) {
    Write-Host "Working tree has local changes:"
    Write-Host $dirty
    if (-not $Force) {
        throw "Refusing to update over local changes. Commit/stash them, or rerun with -Force to skip this check."
    }
    Write-Warning "-Force set; proceeding over local changes (they will NOT be discarded, but merge conflicts may surface)."
}

Write-Section "git fetch origin"
$previousHead = (git rev-parse HEAD).Trim()
git fetch origin 2>&1 | Out-Host
if ($LASTEXITCODE -ne 0) { throw "git fetch failed." }

$currentBranch = (git rev-parse --abbrev-ref HEAD).Trim()
$upstream = (git rev-parse --abbrev-ref "$currentBranch@{u}" 2>$null)
if (-not $upstream) {
    Write-Warning "Current branch '$currentBranch' has no upstream. Skipping pull."
} else {
    $behind = [int]((git rev-list --count "$currentBranch..$upstream").Trim())
    if ($behind -eq 0 -and -not $Force) {
        Write-Host "Already up to date with $upstream. Pass -Force to rebuild anyway."
        return
    }
    Write-Host ("{0} commit(s) behind {1}. Pulling..." -f $behind, $upstream)
    git pull --ff-only 2>&1 | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "git pull failed (non-fast-forward?)." }
}

$newHead = (git rev-parse HEAD).Trim()
$codeChanged = $newHead -ne $previousHead

# --- Reinstall deps if lockfile moved
$lockChanged = $codeChanged -and ((git diff --name-only "$previousHead..$newHead") -match '^(pnpm-lock\.yaml|package\.json|apps/.*/package\.json)$')
if ($lockChanged -or $Force) {
    Write-Section "pnpm install"
    & pnpm install
    if ($LASTEXITCODE -ne 0) { throw "pnpm install failed." }
} else {
    Write-Host "No package/lock changes; skipping pnpm install."
}

# --- Rebuild (fast — under a minute)
Write-Section "pnpm build"
& pnpm build
if ($LASTEXITCODE -ne 0) { throw "pnpm build failed." }

# --- Reinstall global symlink/copy
Write-Section "npm install -g ."
& npm install -g .
if ($LASTEXITCODE -ne 0) { throw "npm install -g . failed." }

# --- Smoke tests
if (-not $NoSmokeTest) {
    Write-Section "Smoke test: octogent projects"
    if (-not (Test-Cmd 'octogent')) { throw "octogent not on PATH after install." }
    & octogent projects | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "octogent projects failed (exit $LASTEXITCODE)." }
    Write-Host "octogent CLI OK"

    Write-Section "Smoke test: node-pty native module"
    $ptyProbe = 'try { require("node-pty"); console.log("node-pty OK"); } catch (e) { console.error("node-pty LOAD FAILED:", e.message); process.exit(1); }'
    & node -e $ptyProbe
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "node-pty native binding failed to load. Try: pnpm rebuild node-pty"
    }
}

Write-Section "Done"
if ($codeChanged) {
    Write-Host ("Updated: {0} -> {1}" -f $previousHead.Substring(0,7), $newHead.Substring(0,7))
} else {
    Write-Host "Rebuilt without code changes (--Force)."
}
