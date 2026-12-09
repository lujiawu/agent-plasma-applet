# Agent Status Plasmoid — Specification (MVP)

Authoritative baseline for the `org.kde.plasma.systemmonitor.agents` applet.
This document freezes the **currently implemented** MVP. It is the reference
for reviewing CLI/QML changes. Future enhancements are NOT covered here.

## 1. Overview

A read-only KDE Plasma 6 applet that shows the **current status** of herdr
agents from the **herdr socket API**. It discovers every running herdr session
(`~/.config/herdr/herdr.sock` + `~/.config/herdr/sessions/*/herdr.sock`) and
merges their agents; `$HERDR_SOCKET_PATH` overrides discovery (`:` separates
multiple sockets). It never writes to, migrates, or copies any herdr file or
socket.

## 2. Architecture & Data Flow

```
QML (main / Compact / Full)
   -> Plasma5Support.DataSource (engine: executable; fixed-path command)
      -> CLI: package/contents/code/opencode-status
         -> herdr socket API (session.snapshot + events.subscribe)
```

**Iron rule:** QML MUST NOT read any file or socket directly. The only
component allowed to touch herdr state is the CLI.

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
opencode-status [--watch] [--pretty]
```

- `--watch`: subscribe to `pane.agent_status_changed` + `pane.created`/
  `pane.closed` via `events.subscribe` on **every** discovered session socket,
  block until an event arrives from any of them, then print once and exit.
  Default (no `--watch`) is a one-shot merged snapshot. No socket could be
  subscribed -> `watch_failed` (exit 2).
- `--pretty`: pretty-print JSON (human inspection only; QML uses compact).

Socket paths: see §5. Each session is queried independently; a dead session is
skipped while the others still render.

Output (single JSON object on stdout, UTF-8, `ensure_ascii=False`):

```jsonc
{
  "schema_version": 2,
  "ok": true,
  "source": "herdr",
  "count": 2,
  "counts": {
    "working": 1, "blocked": 0, "done": 0, "idle": 0, "unknown": 1
  },
  "agents": [
    {
      "status": "working",
      "folder": "/home/u/gitlab/c-iot-server",
      "workspace": "c-iot-server",
      "title": "完善设备心跳与 OTA 状态处理",
      "session": "default"
    }
  ],
  "queried_at": "2026-08-03T07:36:36.946831+00:00",
  // on failure:
  "error": "herdr_unreachable",
  "message": "…",
  "details": "…"
}
```

- `counts` always contains all five keys (`working|blocked|done|idle|unknown`).
- Unknown/absent `status` values are bucketed into `unknown`. Panes without an
  `agent` field are skipped. Empty `folder/workspace/title` are kept as empty
  strings.
- Field mapping (herdr snapshot -> CLI output): `status` <- `agent_status`,
  `folder` <- `cwd`, `workspace` <- workspace `label`, `title` <-
  `terminal_title_stripped` (with `OC | ` prefix stripped).

## 5. Socket Discovery

- `$HERDR_SOCKET_PATH` set -> use exactly those paths (`:`-separated); one path
  keeps the single-session behaviour.
- Otherwise, in order: `~/.config/herdr/herdr.sock` (session `default`), then
  `~/.config/herdr/sessions/*/herdr.sock` (session = directory name). Only
  sockets that exist are used.

Each snapshot is fetched with a fresh connection. `session` identifies the
source session of each agent; a session's workspace labels are resolved only
within that session's snapshot (`workspace_id` may collide across sessions).

## 6. Read-Only Guarantees

- The agent-status CLI only ever reads herdr state via the socket API
  (`session.snapshot` / `events.subscribe`); it never writes, never creates
  temp files, never copies. The token CLI (`opencode-tokens`) maintains its own
  derived data file `~/.config/ds-balance.log` (DeepSeek actual weekly cost) by
  querying the DeepSeek API directly — writing its own data is permitted; it
  never touches herdr state.
- State semantics are only the four documented fields
  (`status/folder/workspace/title`). See `docs/herdr-state.md`.

## 7. Error Types & Exit Codes

| error              | exit | trigger                                          |
| ------------------ | ---- | ------------------------------------------------ |
| `herdr_unreachable`| 2    | no session socket reachable / all snapshots failed |
| `watch_failed`     | 2    | events.subscribe failed on every session socket   |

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
     the CLI subscribes to herdr events until an agent status changes, then
     prints and exits; the next `onNewData` repeats the cycle.
- The 500ms debounce prevents a tight spawn loop if `--watch` exits
     immediately with an error (e.g. herdr not running).
   - The executable engine takes a shell command STRING; this is safe because
     the command is a fixed path and the CLI self-resolves the socket path — no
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

- Stateless and single-shot per invocation. `--watch` adds an
  `events.subscribe` block before reading.
- Each RPC request uses a **new socket connection** (one-shot request-response).
  `events.subscribe` is the exception: it returns `subscription_started` and
  keeps the connection open, pushing events in real time (a message with `id`
  is a response; a message with `event` is an event push).
- `--watch` subscribes to `pane.agent_status_changed` for every current pane,
  plus `pane.created`/`pane.closed` to catch pane additions/removals. Any event
  triggers a fresh snapshot.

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
(`tests/test_status_cli.py`) using `subprocess` + a mock herdr socket server.
They MUST never touch the real herdr socket — only the mock server in a temp
dir. The `--watch` test verifies the CLI blocks, then fires on a pushed
`pane.agent_status_changed` event.
