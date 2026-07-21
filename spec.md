# OpenCode Status Plasmoid — Specification (MVP)

Authoritative baseline for the `org.kde.plasma.systemmonitor.agents` applet.
This document freezes the **currently implemented** MVP. It is the reference
for reviewing CLI/QML changes. Future enhancements are NOT covered here.

## 1. Overview

A read-only KDE Plasma 6 applet that shows the **most recently updated**
OpenCode session from the local OpenCode SQLite database. It never writes to,
migrates, or copies the database.

## 2. Architecture & Data Flow (§15.1)

```
QML (main / Compact / Full)
   -> Plasma5Support.DataSource (engine: executable; fixed-path command)
      -> CLI: package/contents/code/opencode-status
         -> OpenCode SQLite (read-only)
```

**Iron rule:** QML MUST NOT read SQLite directly. The only component allowed
to touch the database is the CLI.

## 3. Package Structure

- Install source: `package/` (NOT the repo root). See §12 for the install trap.
- `KPackageStructure`: `Plasma/Applet`
- `KPlugin.Id`: `org.kde.plasma.systemmonitor.agents`
- `X-Plasma-API-Minimum-Version`: `6.0`
- Layout:
  - `package/metadata.json`
  - `package/contents/code/opencode-status` (Python 3, stdlib only)
  - `package/contents/ui/main.qml`
  - `package/contents/ui/CompactRepresentation.qml`
  - `package/contents/ui/FullRepresentation.qml`

## 4. CLI Protocol (§7.3 JSON)

Invocation:

```
opencode-status [--database PATH] [--pretty]
```

- `--database PATH`: explicit DB path. If given and missing -> `database_not_found` (exit 1).
- `--pretty`: pretty-print JSON (human inspection only; QML uses compact).

Output (single JSON object on stdout, UTF-8, `ensure_ascii=False`):

```jsonc
{
  "schema_version": 1,
  "ok": true,
  "database": "/abs/path/opencode.db",
  "has_session": true,
  "sessions": [
    {
      "id": "ses_xxx",
      "title": "…",
      "directory": "/home/u/proj",
      "project_id": "global",
      "project_label": "proj",  // basename of directory (project.name is usually null)
      "updated_at": "2026-07-17T12:34:56.789012+00:00",  // ISO 8601 UTC, or null
      "updated_relative": "3分钟前",  // human relative time (Chinese), or null
      "active": true,           // updated within ACTIVE_WINDOW_SECONDS
      "model": "hy3-free",      // extracted from model JSON {"id":...}
      "agent": "build"
    }
  ],
  "active_count": 1,            // sessions updated within ACTIVE_WINDOW_SECONDS (30s)
  "recent_count": 3,            // sessions updated within RECENT_WINDOW_MINUTES (5min)
  "queried_at": "2026-07-18T07:54:00.000000+00:00",
  // on failure:
  "error": "database_not_found",
  "message": "…",
  "details": "…"
}
```

- On success `ok=true`; `has_session=false` when the `session` table is empty
  (or has no rows). `sessions` is then `[]`.
- `sessions` lists rows whose `time_updated` falls inside the recent window,
  newest first, capped at 50 (a safety bound for clock skew / update bursts).
  Each row carries `updated_relative` (Chinese human time) and `active`
  (inside the 30s active window). `project_label` is the directory basename —
  the `project.name` column is usually null, so no JOIN is used.
- `active_count` / `recent_count` count sessions whose `time_updated` falls inside
  the active window (CLI constant `ACTIVE_WINDOW_SECONDS`, default 30) and the
  recent window (`RECENT_WINDOW_MINUTES`, default 5). The `session` table has no
  status column, so both approximate "running" by recency; they come from one
  conditional-aggregate `COUNT` over `session` (no message/part scan, spec 15.6 safe).
- On failure `ok=false` and `error`/`message`/`details` are present.

## 5. Database Location Priority

Resolved in order; first existing file wins:

1. `--database <path>` (explicit; missing -> `database_not_found`, exit 1)
2. `$OPENCODE_DB`
3. `$XDG_DATA_HOME/opencode/opencode.db`
4. `~/.local/share/opencode/opencode.db`

## 6. Read-Only Connection (§8.2)

```python
uri = f"{db.resolve().as_uri()}?mode=ro"
conn = sqlite3.connect(uri, uri=True)
conn.execute("PRAGMA query_only = ON")
conn.execute("PRAGMA busy_timeout = 2000")
```

- MUST NOT set `immutable=1` (hides WAL updates).
- MUST NOT copy the `.db` file for reads (WAL would be lost). Connect to the
  live file directly.

## 7. Schema Drift Handling (§8.3)

The CLI does NOT hardcode column names. It probes:

```sql
SELECT name FROM sqlite_master WHERE type='table';
PRAGMA table_info("session");
```

Logical field -> candidate columns (first present wins):

| Logical       | Candidates                                            |
| ------------- | ----------------------------------------------------- |
| id            | `id`, `session_id`                                    |
| title         | `title`, `name`                                       |
| directory     | `directory`, `cwd`, `path`                            |
| project_id    | `project_id`, `projectId`                             |
| model         | `model`                                               |
| agent         | `agent`                                               |
| updated       | `time_updated`, `updated_at`, `updatedAt`, `time_created`, `created_at`, `createdAt` |

- `session` table absent -> `schema_error` (exit 3).
- `id` or `updated` column missing -> `unsupported_schema` (exit 3).

## 8. Timestamp Conversion

`updated` is INTEGER (or ISO string, or NULL).

- value `> 1e11` -> milliseconds
- otherwise -> seconds
- output: timezone-aware ISO 8601 (`datetime.fromtimestamp(..., tz=utc).isoformat()`)
- `NULL` or unparseable -> preserved as-is / `null`, never aborts the query

## 9. Error Types & Exit Codes

| error                 | exit | trigger                                          |
| --------------------- | ---- | ------------------------------------------------ |
| `database_not_found`  | 1    | explicit path missing, or no candidate DB found  |
| `database_unreadable` | 2    | cannot open in read-only mode                    |
| `sqlite_error`        | 2    | query failed after open                          |
| `schema_error`        | 3    | `session` table absent                          |
| `unsupported_schema`  | 3    | required `id`/`updated` column missing          |

## 10. Query Shape & Refresh (§15.6)

```sql
-- probe newest row: detect timestamp unit (ms vs s) + emptiness
SELECT <probed cols> FROM "session" ORDER BY "<updated>" DESC LIMIT 1;
-- true counts, one conditional aggregate (no body scan):
SELECT COUNT(CASE WHEN "<updated>" > :active_thr THEN 1 END),
       COUNT(CASE WHEN "<updated>" > :recent_thr THEN 1 END) FROM "session";
-- list inside the recent window, newest first, safety-capped:
SELECT <probed cols> FROM "session"
  WHERE "<updated>" > :recent_thr ORDER BY "<updated>" DESC LIMIT 50;
```

- Reading N `session` rows is cheap; the hard rule (§15.6) is **no `message`/
  `part` body scan**. Token counters and `cost` are intentionally NOT queried.
- The recent window bounds the list; `LIMIT 50` is only a safety cap. No
  `project` JOIN (its `name` column is usually null) — `project_label` is the
  directory basename instead.
- The CLI is stateless and single-shot. Refresh is driven by the QML Timer.

## 11. QML Contract

- `main.qml` owns state: `loading`, `dataAvailable`, `errorMessage`, `errorType`,
  `sessions` (array), `activeCount`, `recentCount`.
- Refresh: `Plasma5Support.DataSource` with `engine: "executable"` (Plasma 6 has
  NO `Process` QML type). `refresh()` calls `cli.connectSource(cliCommand)`;
  `onNewData` reads `data["stdout"]` / `data["exit code"]` then
  `disconnectSource(sourceName)`. `cliCommand` is the fixed resolved path
  `Qt.resolvedUrl("../code/opencode-status").replace("file://","")`. The
  executable engine takes a shell command STRING; this still satisfies §9.2
  because the command is a fixed path and the CLI self-resolves the DB (§5) — no
  untrusted data enters the command.
- Timer: `interval: 15000`, `repeat: true`, `running: true`; also fires on
  `Component.onCompleted`. `refresh()` is a no-op while `loading` is true.
- Four states:
  - **loading**: `BusyIndicator` visible; icon shows `view-refresh`.
  - **success**: `dataAvailable` (`sessions.length > 0`) -> render a count row
    plus a `ListView` of sessions (active dot + title + `project_label · model ·
    updated_relative`).
  - **empty**: `!dataAvailable && errorType === ""` -> "无活跃 / 近5分钟会话".
  - **error**: `errorType !== ""` -> show `errorMessage`/`errorType`; compact
    shows a `!` badge.
- `onFinished`: parse stdout JSON; map `exitCode != 0` / empty / `!ok` /
  empty `sessions` / parse failure to the appropriate state.

## 12. Install Constraint

`kpackagetool6` refuses (and can lock the shell cwd) when the install source is
the same as the target dir. Always install from `package/`:

```bash
cd /tmp && bash scripts/install.sh
```

`scripts/install.sh` runs `--upgrade` then falls back to `--install`.

## 13. Testing Constraint

`pytest` is NOT installed on this host. Tests are hand-written
(`tests/test_status_cli.py`) using `subprocess` + `sqlite3` fixtures. They MUST
never touch the real OpenCode DB — only temp copies / synthetic DBs.

## 14. Environment Notes (probed 2026-07-17)

- Real DB: `~/.local/share/opencode/opencode.db` (~835 MB, active WAL, 309 sessions).
- `session` columns used: `id, title, directory, project_id, time_updated(INTEGER ms),
  model(JSON), agent`. Other columns (token counters, cost, etc.) are out of scope.
