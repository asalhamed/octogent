# Octogent — Local Setup (Windows)

This folder is a clone of [hesamsheikh/octogent](https://github.com/hesamsheikh/octogent).
Octogent is **not on npm yet**, so we install it globally from this source checkout.
Once installed, you can run `octogent` from any project directory to launch the
local API + web UI for that project.

## 1. Prerequisites

Install these once on the machine. On Windows, `winget` is the cleanest path:

```powershell
winget install OpenJS.NodeJS.LTS        # Node 24 LTS (satisfies Octogent's >=22)
winget install Anthropic.ClaudeCode     # Claude Code CLI
winget install GitHub.cli               # gh (optional; enables PR features)
winget install OpenAI.Codex             # codex CLI (optional; enables Codex terminals)
winget install Git.Git                  # if not already installed
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser   # so npm.ps1 / pnpm.ps1 shims load
npm install -g pnpm@10.4.1              # matches packageManager in package.json
```

**Why `npm -g pnpm` instead of `corepack enable`?** On a standard Windows Node install, `corepack enable` tries to write shims into `C:\Program Files\nodejs\` and fails with EPERM in a non-admin shell. `npm install -g` uses `%APPDATA%\npm` which is writable without admin. The install script tries corepack first and falls back automatically.

**Codex shim note:** `winget install OpenAI.Codex` drops binaries into `%LOCALAPPDATA%\Microsoft\WinGet\Packages\OpenAI.Codex_*\` but fails to create the `codex.exe` symlink unless Developer Mode is on. The install adds a `codex.cmd` shim at `%APPDATA%\npm\codex.cmd` that dispatches to the real binary — keep it there or enable Developer Mode and reinstall.

Quick check:

```powershell
node --version   # v22+ (currently installs 24.x)
pnpm --version
git --version
claude --version
gh --version
codex --version
```

## 2. One-time install

From this folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\install-octogent.ps1
```

The script will:

1. Verify Node 22+ and enable pnpm if needed
2. Run `pnpm install`
3. Run `pnpm build`
4. Run `npm install -g .` so the `octogent` command is on your PATH

Verify:

```powershell
octogent --help
```

## 3. Using Octogent in a project

```powershell
cd C:\path\to\your-project
octogent
```

On first run inside a project, Octogent will:

- create `.octogent/` and add it to `.gitignore`
- write a stable project ID to `.octogent/project.json`
- register the project under `~/.octogent/projects.json`
- pick an open local port starting at `8787`
- open the UI in your browser (set `OCTOGENT_NO_OPEN=1` to suppress)

Then in the UI's **Deck** view you can:

- create **tentacles** (scoped job folders with `CONTEXT.md` + `todo.md`)
- spawn Claude Code terminals attached to a tentacle
- delegate items from `todo.md` to child agents
- message between terminals

## 4. Useful CLI commands

```powershell
octogent tentacle create api-backend --description "API runtime and request handling"
octogent terminal create --name "API worker" --tentacle-id api-backend
octogent terminal create --name "Isolated work" --tentacle-id api-backend --workspace-mode worktree
octogent terminal list
octogent channel send terminal-2 "Need review on the request parser changes"
```

## 5. Updating later

To pull in upstream changes, use the bundled update script (idempotent; no-ops if already up to date):

```powershell
cd $env:USERPROFILE\Octogent
powershell -ExecutionPolicy Bypass -File .\update-octogent.ps1
# or -Force to rebuild without upstream changes
# or -NoSmokeTest to skip the CLI / node-pty probes
```

The script fetches, fast-forwards the current branch, runs `pnpm install` only when the lockfile moved, always rebuilds + reinstalls, and runs the smoke tests. It refuses to run over a dirty working tree unless you pass `-Force`.

## 6. Where things live

The examples below assume this source checkout is at `$env:USERPROFILE\Octogent`, but the scripts don't care — they resolve paths from their own location via `$MyInvocation.MyCommand.Path`, so you can clone anywhere.

- `<repo-root>\` — this source checkout (rebuild + reinstall here to update)
- `<repo-root>\octogent-profile.ps1` — PowerShell helpers; referenced by `$PROFILE` via `$env:USERPROFILE\Octogent\octogent-profile.ps1` (edit that one line of the PowerShell profile if you cloned elsewhere)
- `<project>\.octogent\` — per-project tentacles, worktrees, `project.json`
- `%USERPROFILE%\.octogent\projects\<project-id>\state\` — runtime state, transcripts, monitor cache
- `%APPDATA%\npm\` — where `octogent`, `pnpm`, and the `codex.cmd` shim land (should be on user PATH after Node is installed)

## 7. Verified install flow

The install script was validated end-to-end in a Node 22 sandbox:

1. `pnpm install` → OK (prints a harmless "Ignored build scripts: node-pty, esbuild, @biomejs/biome" warning — node-pty ships a win32-x64 prebuild that loads at runtime)
2. `pnpm build` → OK (web app + API bundle)
3. `npm install -g .` → OK (`octogent` on PATH)
4. `octogent --help` → OK (CLI responds)
5. `octogent init` in a sample folder → creates `.octogent/{project.json, tentacles/, worktrees/}` and appends `.octogent` to `.gitignore`
6. `node -e 'require("node-pty")'` probe → included in the install script as a smoke test; prints a remediation warning if the native binding doesn't load

## 8. Troubleshooting

- **`octogent: command not found`** — re-open your terminal after `npm install -g .`,
  or run `npm root -g` and make sure that `bin` folder is on PATH.
- **`pnpm` is missing** — the install script tries `corepack enable` first and falls back to `npm install -g pnpm@10.4.1`. If you want to force the npm path (e.g. avoiding admin elevation), install pnpm directly before running the script: `npm install -g pnpm@10.4.1`.
- **"Ignored build scripts: node-pty, ..." during `pnpm install`** — expected. node-pty ships a prebuilt binary for Windows x64 under `prebuilds/win32-x64/pty.node` that loads at runtime. The script's post-install smoke test will catch it if the binding actually fails to load.
- **node-pty native module fails to load (Windows ARM64 or unusual platform)** — install Visual Studio Build Tools with the C++ workload plus Python 3, then run `pnpm rebuild node-pty` from `$env:USERPROFILE\Octogent`.
- **Startup warns about `codex` or `gh`** — both are optional. `claude` is the supported provider; install Claude Code if it's not on PATH.
- **Port already in use** — Octogent auto-picks the next free port starting at 8787; check the console output for the actual URL.
- **Stale terminals after restart** — use `octogent terminal list`, `stop`, `kill`, `prune`.

## 9. Quality-of-life extras bundled with this clone

These live in the repo root next to `install-octogent.ps1`:

- **`octogent-profile.ps1`** — PowerShell helper module. Defines:
  - `Start-Octogent` (alias `octogent-here`) — `octogent-here` runs octogent in the current folder if it's already a project; `octogent-here D:\work\api [-Name backend]` cd's there, inits if needed, then starts.
  - `Get-OctogentStatus` (alias `octogent-status`) — walks up from `$PWD` and reports the enclosing Octogent project (root, display name, UUID, created-at), or nothing if there isn't one.
  - `Use-OctogentProject` (alias `oproj`) — `oproj test-1` cd's to the registered project by name or UUID prefix (parses `octogent projects` output).

  The helper is auto-loaded by a two-line profile at `$PROFILE` (i.e. `~\Documents\PowerShell\Microsoft.PowerShell_profile.ps1`). If you already had a profile, append:
  ```powershell
  . "$env:USERPROFILE\Octogent\octogent-profile.ps1"
  ```

- **Windows Terminal profile "🐙 Octogent"** — added to `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_*\LocalState\settings.json`. Opens pwsh and runs `octogent-here` on entry. Pin it to the taskbar via right-click → "Pin this tab to the taskbar", or launch from any folder with `wt -d . -p "🐙 Octogent"`.

- **`update-octogent.ps1`** — see section 5.

## 10. Future ideas

See `FUTURE.md` for the backlog of optional enhancements (tab-completion, desktop shortcut, Explorer context menu, auto-update schedule, project templates).

## Links

- Repo: <https://github.com/hesamsheikh/octogent>
- Installation doc: <https://github.com/hesamsheikh/octogent/blob/main/docs/getting-started/installation.md>
- Quickstart: <https://github.com/hesamsheikh/octogent/blob/main/docs/getting-started/quickstart.md>
- Troubleshooting: <https://github.com/hesamsheikh/octogent/blob/main/docs/reference/troubleshooting.md>
