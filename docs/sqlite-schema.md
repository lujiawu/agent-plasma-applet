# OpenCode SQLite Schema Notes

Read-only reference for the `opencode-status` CLI. The CLI never writes, never
migrates, and never copies the database (OpenCode uses WAL; copying the single
`.db` file loses uncommitted WAL data).

## Database location

Resolved in priority order (see `package/contents/code/opencode-status`):

1. `--database <path>` (explicit; if missing → `database_not_found`, exit 1)
2. `$OPENCODE_DB`
3. `$XDG_DATA_HOME/opencode/opencode.db`
4. `~/.local/share/opencode/opencode.db`

## Read-only connection

```python
uri = f"{db.resolve().as_uri()}?mode=ro"
conn = sqlite3.connect(uri, uri=True)
conn.execute("PRAGMA query_only = ON")
conn.execute("PRAGMA busy_timeout = 2000")
```

Do **not** set `immutable=1` — it hides WAL updates. Do not copy the `.db` file
for reads; connect to the live file directly.

## `session` table (probed 2026-07-17, 309 rows)

Stable columns used by the CLI:

| Logical field | Column        | Type    | Notes                          |
| ------------- | ------------- | ------- | ------------------------------ |
| id            | `id`          | TEXT    | primary key                    |
| title         | `title`       | TEXT    | nullable in schema, usually set |
| directory     | `directory`   | TEXT    | project working directory      |
| project       | `project_id`  | TEXT    | e.g. `global`                  |
| model         | `model`       | TEXT    | JSON `{"id":...,"providerID":...}`; CLI extracts `id` |
| agent         | `agent`       | TEXT    | e.g. `build`, `xmkj-standards-reviewer` |
| updated       | `time_updated`| INTEGER | Unix **milliseconds** in this DB (CLI handles ms/seconds) |

Derived fields (computed by the CLI, not columns):

| Field            | Source                                        |
| ---------------- | --------------------------------------------- |
| `project_label`  | basename of `directory` (`project.name` is usually null, so no JOIN) |
| `updated_relative` | Chinese human time from `time_updated` (刚刚 / N分钟前 / N小时前 / N天前) |
| `active`         | `time_updated` inside the 30s active window   |

Other present columns (not used by MVP): `workspace_id`, `parent_id`, `slug`,
`path`, `version`, `time_created`, `time_compacting`, `time_archived`, token
counters (`tokens_input`, `tokens_output`, …), `cost`, `permission`, `metadata`,
summary counters.

## Schema drift handling

The CLI does **not** hardcode column names. Before querying it runs:

```sql
SELECT name FROM sqlite_master WHERE type='table';
PRAGMA table_info("session");
```

and selects each logical field from a candidate list (e.g. updated ←
`time_updated` / `updated_at` / `updatedAt` / `time_created` / …). If `session`
is absent → `schema_error` (exit 3). If `id` or the updated column is missing →
`unsupported_schema` (exit 3).

## Timestamp conversion

`time_updated` is INTEGER. Conversion rule:

- value > `1e11` → treat as **milliseconds**
- otherwise → treat as **seconds**
- output: ISO 8601 with timezone (`datetime.fromtimestamp(..., tz=utc).isoformat()`)
- `NULL` or unparseable → preserved as-is / `null`, never aborts the query

## Query shape

```sql
-- probe newest row: detect ms/seconds + emptiness
SELECT id, title, directory, project_id, time_updated, model, agent
FROM "session" ORDER BY time_updated DESC LIMIT 1;

-- list inside the recent window, newest first, safety-capped
SELECT id, title, directory, project_id, time_updated, model, agent
FROM "session"
WHERE time_updated > :recent_thr
ORDER BY time_updated DESC LIMIT 50;
```

Reading N `session` rows is cheap. The hard rule (spec 15.6) is **no `message`/
`part` body scan** — no message/part tables are touched, no large fields read.
Token counters and `cost` are intentionally **not** queried (spec 3.3 excludes
Token statistics from this stage). The recent window bounds the list; `LIMIT 50`
is only a safety cap for clock skew / update bursts. No `project` JOIN —
`project_label` is the directory basename.

## Active / recent counts

`active_count` and `recent_count` (shown together in the compact view) count
sessions updated within two windows — CLI constants `ACTIVE_WINDOW_SECONDS`
(default 30) and `RECENT_WINDOW_MINUTES` (default 5). The thresholds' unit
follows the same `>1e11` ms/seconds heuristic as the timestamp conversion above.
One conditional-aggregate query yields both in a single scan:

```sql
SELECT COUNT(CASE WHEN "time_updated" > :active THEN 1 END),
       COUNT(CASE WHEN "time_updated" > :recent THEN 1 END)
FROM "session";
```

The `session` table has no status column, so recency is the only proxy for
"running". This scans only `session` (spec 15.6 safe).
