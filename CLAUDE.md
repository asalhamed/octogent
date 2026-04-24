# Octogent — Windows Fork Notes

Local instructions for Claude Code sessions working in this fork
([asalhamed/octogent](https://github.com/asalhamed/octogent), a Windows-focused
fork of [hesamsheikh/octogent](https://github.com/hesamsheikh/octogent)).

For upstream contributor guidelines, see [AGENTS.md](AGENTS.md).
For user-facing install steps, see [SETUP.md](SETUP.md).
For planned enhancements, see [FUTURE.md](FUTURE.md).

## Why this fork exists

The goal is to install Octogent globally on Windows so `octogent` runs
from any project directory to orchestrate multiple Claude Code sessions
per project. Octogent is not on npm; installation is from source via
[install-octogent.ps1](install-octogent.ps1).

## Toolchain on record

Validated end-to-end on 2026-04-24:

- **Node.js 24.x** via `winget install OpenJS.NodeJS.LTS` (satisfies the
  `>=22.0.0` engine in `package.json`; winget's LTS pointer is now 24).
- **Claude Code CLI** via `winget install Anthropic.ClaudeCode`.
- **pnpm 10.4.1** via `npm install -g pnpm@10.4.1`. The install script
  tries `corepack enable` first and falls back to `npm -g` when corepack
  hits EPERM (the default shim target `C:\Program Files\nodejs\` needs
  admin on a standard Windows Node install).
- **PowerShell execution policy** `RemoteSigned` at `CurrentUser` scope
  so `npm.ps1` / `pnpm.ps1` shims load under Windows PowerShell.
- **Global entry** at `%APPDATA%\npm\octogent.ps1` (on the user PATH
  that the Node installer adds).

Smoke tests the installer runs after a fresh install:
`node -e 'require("node-pty")'` → `node-pty OK` on win32-x64;
`octogent init` → scaffold + gitignore correct; dashboard →
`http://127.0.0.1:8787` with no native-module errors; full Deck flow
(`tentacle create` → `terminal create --tentacle-id <name>` →
`channel send`/`channel list`) green. Tentacle name works directly as
the `--tentacle-id` value; no UUID lookup needed.

## Known quirks worth carrying forward

- **`corepack enable` fails with EPERM** on a stock Windows Node install
  in a non-admin shell — it tries to write shims into
  `C:\Program Files\nodejs\`. The installer's fallback to `npm install
  -g pnpm@<version>` is the fix; don't revert it.
- **`octogent --help` exits non-zero** (the CLI treats `--help` as "no
  valid subcommand"). The install-time smoke test asserts on stdout
  content and then runs `octogent projects` (which exits 0) instead of
  trusting `$LASTEXITCODE` after `--help`.
- **winget's Codex install** ships binaries under
  `%LOCALAPPDATA%\Microsoft\WinGet\Packages\OpenAI.Codex_*\` but can't
  create the `codex.exe` alias without Developer Mode. The installer
  writes a `codex.cmd` dispatcher to `%APPDATA%\npm\codex.cmd` to close
  the gap — see the installer's `-SkipCodexShim` / `-CodexPackage`
  params.
- **"Ignored build scripts"** from pnpm 10 is expected. node-pty ships
  prebuilt bindings for win32-x64 and win32-arm64 inside the package
  and loads them via `loadNativeModule` in `node-pty/lib/utils.js`. The
  installer's post-install `node-pty` probe is the authoritative check.
- **`.git\config.lock` leftover** gets cleaned by the installer
  (artifact from copy-based clones).
- **Octogent ≠ Claude Code.** This repo orchestrates Claude Code
  terminals — don't confuse the tool with the `claude` CLI it drives.
- **State locations.** Per-project scaffold lives at
  `<project>\.octogent\`. Global runtime state (transcripts, monitor
  cache, terminal lifecycle) lives at
  `%USERPROFILE%\.octogent\projects\<project-id>\state\`.
- **PTY cap.** Octogent defaults to 32 live PTY sessions. Set
  `OCTOGENT_MAX_TERMINAL_SESSIONS` to raise it.

## Windows tooling idioms

Things that tripped us in early sessions — recording so they don't bite
next time:

- **PowerShell `Get-ChildItem` hides dot-files by default.** Use
  `-Force` or `[System.IO.Directory]::GetFileSystemEntries` when
  checking `.octogent`-style scaffolds.
- **Environment variables don't persist across shell invocations.**
  After a `winget install` that updates PATH, either restart the shell
  or rebuild the process PATH:
  ```powershell
  $env:PATH = [System.Environment]::GetEnvironmentVariable('PATH','Machine') + ';' +
              [System.Environment]::GetEnvironmentVariable('PATH','User')
  ```
- **Background dashboard cleanup.** `Start-Process powershell ... octogent`
  launches a wrapper whose child `node.exe` outlives it on Stop. Kill both:
  ```powershell
  Get-CimInstance Win32_Process -Filter "Name='node.exe'" |
      Where-Object { $_.CommandLine -match 'octogent' } |
      ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
  ```

## Key files in this fork

- [install-octogent.ps1](install-octogent.ps1) — Windows installer
  (`-PnpmVersion`, `-NpmBin`, `-CodexPackage`, `-SkipCodexShim`).
- [update-octogent.ps1](update-octogent.ps1) — idempotent updater
  (git fetch + conditional rebuild + reinstall + smoke tests; refuses
  dirty tree without `-Force`).
- [octogent-profile.ps1](octogent-profile.ps1) — PowerShell helpers
  (`Start-Octogent` / `octogent-here`, `Get-OctogentStatus` /
  `octogent-status`, `Use-OctogentProject` / `oproj`).
- [SETUP.md](SETUP.md) — user-facing install + troubleshooting doc.
- [FUTURE.md](FUTURE.md) — backlog (tab-completion, prompt hint,
  auto-update, templates, cross-machine registry, etc.).
- [AGENTS.md](AGENTS.md) — upstream contributor guidelines.

## Re-cloning from scratch

```powershell
cd $env:USERPROFILE
Remove-Item -Recurse -Force .\Octogent
git clone https://github.com/asalhamed/octogent.git Octogent
cd Octogent
powershell -ExecutionPolicy Bypass -File .\install-octogent.ps1
```
