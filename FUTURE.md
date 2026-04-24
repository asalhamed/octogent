# Octogent — Future Ideas

Things that would be nice but aren't built yet. Low → high effort, roughly.
Cross out when done.

## Low effort (couple of hours each)

### 1. PowerShell tab-completion for `octogent`
Register an `ArgumentCompleter` in `octogent-profile.ps1` so `octogent t<Tab>` expands to `tentacle`, and `octogent tentacle create <Tab>` lists tentacles already in `.octogent/tentacles/`. Pattern:

```powershell
Register-ArgumentCompleter -Native -CommandName octogent -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    # Parse $commandAst.CommandElements, dispatch to known subcommands:
    #   tentacle list/create/delete
    #   terminal create/list/stop/kill/prune
    #   channel send/list
    #   projects, init
}
```

The tentacle list comes from reading `.octogent/tentacles/` or calling `octogent tentacle list`. Same for terminal IDs. Skip for projects (quick change: Ahmed will notice if the list is stale vs. accurate).

### 2. Start-menu shortcut / Explorer right-click "Open Octogent here"
Lightweight version: a `.lnk` file in Start Menu pointing to `wt.exe -p "🐙 Octogent" -d %USERPROFILE%`. Heavier version: add an Explorer context-menu entry via a registry shim at `HKCU:\Software\Classes\Directory\Background\shell\Octogent`. Heavier change — ASK FIRST, it edits the registry.

### 3. Octogent status in the prompt
Opt-in function `Add-OctogentPromptHint` that wraps the user's `prompt` function to show `[octogent:<project>]` when inside a registered project. Low-risk because it's opt-in.

### 4. `octogent-rebuild` alias
In `octogent-profile.ps1`, add a shortcut that cd's to the source checkout, runs `update-octogent.ps1 -Force`, and returns to the previous directory. Useful while iterating on the fork locally.

## Medium effort (a day each)

### 5. Auto-update check
A lightweight scheduled task (Task Scheduler, `mcp__scheduled-tasks__create_scheduled_task` or `schtasks`) that runs `update-octogent.ps1` weekly and writes the result to a log. Notify on failure only (toast via `BurntToast` module, or just a visible log line in the first interactive shell of the day).

### 6. Project-type templates for tentacles
Today `octogent tentacle create <name>` writes bare `CONTEXT.md` + `todo.md`. Extend to `--template node | python | go | next-app` that seeds the two files with project-type-appropriate context (package manager hints, common commands, common gotchas). Upstream-able — would make a good PR against `hesamsheikh/octogent`.

### 7. Shared CLAUDE.md inheritance in tentacles
Each tentacle gets a fresh CONTEXT.md today. Often the first thing you want is the project's root CLAUDE.md (or AGENTS.md) as a preamble. Add an `octogent.config.json` key that lists files to prepend into every new tentacle's CONTEXT.md. Saves copy-paste and keeps context sharp.

### 8. `octogent-doctor` command
Helper that checks: Node ≥22, Claude CLI reachable, gh reachable (warn), codex reachable (warn), node-pty native binding loads, `%APPDATA%\npm` on PATH, `.octogent` dir integrity for the current project, dashboard port availability. Equivalent to the install-time smoke tests but runnable anytime.

## Larger investments

### 9. Cross-machine project registry sync
Global registry lives at `%USERPROFILE%\.octogent\projects.json`. On a multi-machine setup (laptop + desktop), that file diverges. Options: store it under `%USERPROFILE%\OneDrive\...` and symlink; or ship an `octogent projects export/import`; or let the registry be a thin derivation over `.octogent/project.json` files discovered via a configured set of search roots. Third option is nicest — no divergent state at all.

### 10. Smaller Octogent footprint for quick one-shots
Current flow: `octogent init <name>` → full `.octogent/` scaffold → dashboard on 8787. For a quick "spin up two Claude sessions in this folder and let them talk to each other" use case, a lighter `octogent quick` mode that skips registration + uses an ephemeral port + auto-tears-down when the last terminal closes would make it much more attractive for throwaway work.

## Skip unless asked

- **Electron/Tauri wrapper** — UI is already a web app at 127.0.0.1:8787, wrapping it adds maintenance cost without much win. A browser tab pinned as an app works.
- **Systemd-style auto-start on boot** — Octogent is meant to be invoked per-project, not as a background service. Auto-start would surprise more than help.
