# Agent Status Plasmoid — Specification (MVP)

Authoritative baseline for the `org.kde.plasma.systemmonitor.agents` applet.
This document freezes the **currently implemented** MVP. It is the reference
for reviewing CLI/QML changes. Future enhancements are NOT covered here.

## 1. Overview

A read-only KDE Plasma 6 applet that shows the **current status** of herdr
agents from `~/.cache/agent-status.json` (written atomically by herdr-bridge).
It never writes to, migrates, or copies the state file.

## 2. Architecture & Data Flow

```
QML (main / Compact / Full)
   -> Plasma5Support.DataSource (engine: executable; fixed-path command)
      -> CLI: package/contents/code/opencode-status
         -> ~/.cache/agent-status.json (read-only)
```

**Iron rule:** QML MUST NOT read the state file (or anything else) directly.
The only component allowed to touch the file is the CLI.

## 3. Package Structure

- Install source: `package/` (NOT the repo root). See §10 for the install trap.
- `KPackageStructure`: `Plasma/Applet`
- `KPlugin.Id`: `org.kde.plasma.systemmonitor.agents`
- `X-Plasma-API-Minimum-Version`: `6.0`
- Layout:
  - `package/metadata.json`
  - `package/contents/code/opencode-status` (Python 3, stdlib only)
  - `package/contents/ui/main.qml`
  - `package/contents/ui/CompactRepresentation.qml`
  - `package/contents/ui/FullRepresentation.qml`

## 4. CLI Protocol

Invocation:

```
opencode-status [--state-file PATH] [--watch] [--pretty]
```

- `--state-file PATH`: explicit state file path (default `$HERDR_STATE_FILE`,
  else `$XDG_CACHE_HOME/agent-status.json`, else `~/.cache/agent-status.json`).
- `--watch`: block (inotify on the parent directory) until the state file
  changes, then print once and exit. Default (no `--watch`) is a one-shot
  snapshot. `--watch` setup failure -> `watch_failed` (exit 2).
- `--pretty`: pretty-print JSON (human inspection only; QML uses compact).

Output (single JSON object on stdout, UTF-8, `ensure_ascii=False`):

```jsonc
{
  "schema_version": 2,
  "ok": true,
  "state_file": "/home/u/.cache/agent-status.json",
  "count": 2,
  "counts": {
    "working": 1, "blocked": 0, "done": 0, "idle": 0, "unknown": 1
  },
  "agents": [
    {
      "status": "working",
      "folder": "c-iot-server",
      "workspace": "w1E",
      "title": "✅ c-iot-server"
    }
  ],
  "queried_at": "2026-08-03T07:36:36.946831+00:00",
  // on failure:
  "error": "state_not_found",
  "message": "…",
  "details": "…"
}
```

- `counts` always contains all five keys (`working|blocked|done|idle|unknown`).
- Unknown/absent `status` values are bucketed into `unknown`. Non-dict array
  items are skipped. Empty `folder/workspace/title` are kept as empty strings.
- The array order is preserved from the state file (already sorted by
  herdr-bridge by `workspace, folder`).

## 5. State File Location Priority

Resolved in order; first existing file wins:

1. `--state-file <path>` (explicit; missing -> `state_not_found`, exit 1)
2. `$HERDR_STATE_FILE`
3. `$XDG_CACHE_HOME/agent-status.json`
4. `~/.cache/agent-status.json`

## 6. Read-Only Guarantees

- The agent-status CLI only ever reads `agent-status.json` (`read_text`); it
  never writes, never creates temp files, never copies. The token CLI
  (`opencode-tokens`) maintains its own derived data file
  `~/.config/ds-balance.log` (DeepSeek actual weekly cost) by querying the
  DeepSeek API directly — writing its own data is permitted; it never touches
  the herdr state file.
- State semantics are only the four documented fields
  (`status/folder/workspace/title`). See `docs/herdr-state.md`.

## 7. Error Types & Exit Codes

| error              | exit | trigger                                          |
| ------------------ | ---- | ------------------------------------------------ |
| `state_not_found`  | 1    | state file missing                               |
| `state_unreadable` | 2    | read error (OSError)                             |
| `invalid_json`     | 2    | file is not valid JSON, or root is not an array  |
| `watch_failed`     | 2    | inotify init / add_watch failed (dir missing)    |

## 8. QML Contract

- `main.qml` owns state: `loading`, `watching`, `dataAvailable`,
  `errorMessage`, `errorType`, `agents` (array), `counts`, `totalCount`, and
  `statusColor(s)` for the per-status dot colors:
  - `working` -> `#2ecc71` (green), `blocked` -> `#e74c3c` (red),
    `done` -> `#3498db` (blue), idle/unknown -> `#95a5a6` (grey).
- Refresh is **event-driven** (no Timer polling):
  1. `Component.onCompleted` -> `refresh()`: one-shot snapshot
     `cli.connectSource(cliCommand)`.
  2. `onNewData`: `disconnectSource`, parse `data["stdout"]`/`data["exit code"]`,
     update state, then start a single-shot 500ms `rearmTimer`.
  3. `rearmTimer` -> `watch()`: `cli.connectSource(cliCommand + " --watch")`;
     the CLI blocks on inotify until the state file changes, then prints and
     exits; the next `onNewData` repeats the cycle.
  - The 500ms debounce prevents a tight spawn loop if `--watch` exits
    immediately with an error (e.g. state-file directory missing).
  - The executable engine takes a shell command STRING; this is safe because
    the command is a fixed path and the CLI self-resolves the state file — no
    untrusted data enters the command.
- Four states:
  - **loading**: `BusyIndicator` visible; compact icon shows `view-refresh`.
  - **success**: `dataAvailable` (`agents.length > 0`) -> count row
    (`working/blocked/done`) plus a `ListView` of agents
    (status dot + title + `status · folder · workspace`).
  - **empty**: `!dataAvailable && errorType === ""` -> "无正在运行的 agent".
  - **error**: `errorType !== ""` -> show `errorMessage`/`errorType`; compact
    shows a `!` badge.
- Compact representation: three dot+count groups (working / blocked / done).
- `onFinished` mapping: `exitCode != 0` / empty stdout / `!ok` / empty
  `agents` / parse failure -> the appropriate state above.

## 9. CLI Invariants

- Stateless and single-shot per invocation. `--watch` adds an inotify block
  before reading.
- Listening on the **parent directory** (not the file inode) is required:
  herdr-bridge writes atomically via `os.replace`, which invalidates the file
  inode.
- Watch mask: `IN_ATTRIB | IN_CLOSE_WRITE | IN_MOVED_TO | IN_DELETE |
  IN_CREATE`, filtered to the target basename.

## 10. Install Constraint

`kpackagetool6` refuses (and can lock the shell cwd) when the install source is
the same as the target dir. Always install from `package/`:

```bash
bash /home/lujiawu/scripts/org.kde.plasma.systemmonitor.agents/scripts/install.sh
```

`install.sh` resolves all paths from `BASH_SOURCE` and never `cd`s into the
package or target dir, so `cd /tmp` is unnecessary (and breaks the relative
`scripts/install.sh` path). It runs `--upgrade`, falling back to `--install`.
Only `cd /tmp` first if a prior `kpackagetool6` run locked your shell's cwd.

## 11. Testing Constraint

`pytest` is NOT installed on this host. Tests are hand-written
(`tests/test_status_cli.py`) using `subprocess` + temp-file fixtures. They MUST
never touch the real herdr state file — only temp copies / synthetic files.
The `--watch` test writes via tmp+`os.replace` to mirror herdr-bridge's atomic
write.
