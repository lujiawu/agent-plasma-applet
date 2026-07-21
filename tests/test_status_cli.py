#!/usr/bin/env python3
"""Fixture tests for opencode-status CLI. Never touches the real OpenCode DB."""
import json
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLI = ROOT / "package" / "contents" / "code" / "opencode-status"

import sqlite3

PASS = 0
FAIL = 0


def check(name, cond):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"PASS  {name}")
    else:
        FAIL += 1
        print(f"FAIL  {name}")


def run_cli(db_path, extra=None):
    cmd = [sys.executable, str(CLI), "--database", str(db_path)]
    if extra:
        cmd += extra
    p = subprocess.run(cmd, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


def make_db(path, schema_sql, rows):
    conn = sqlite3.connect(str(path))
    conn.executescript(schema_sql)
    if rows:
        conn.executemany(
            'INSERT INTO "session" (id, title, directory, project_id, time_updated) VALUES (?,?,?,?,?)',
            rows,
        )
    conn.commit()
    conn.close()


SESSION_SCHEMA = """
CREATE TABLE "session" (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    directory TEXT NOT NULL,
    project_id TEXT,
    time_updated INTEGER
);
"""


def main():
    tmp = Path(tempfile.mkdtemp(prefix="opencode-status-test-"))
    try:
        # 1. explicit database not found -> exit 1, no fallback
        rc, out, err = run_cli(tmp / "nope.db")
        j = json.loads(out)
        check("explicit_missing exit=1", rc == 1)
        check("explicit_missing error", j["ok"] is False and j["error"] == "database_not_found")

        # 2. empty database (no session table) -> schema_error
        empty = tmp / "empty.db"
        sqlite3.connect(str(empty)).close()
        rc, out, err = run_cli(empty)
        j = json.loads(out)
        check("no_session_table exit=3", rc == 3 and j["error"] == "schema_error")

        # 3. empty session table -> has_session false, empty list
        edb = tmp / "esession.db"
        make_db(edb, SESSION_SCHEMA, [])
        rc, out, err = run_cli(edb)
        j = json.loads(out)
        check("empty_session ok+false", j["ok"] and j["has_session"] is False and j["sessions"] == [])

        # 4. standard fields, seconds timestamp, recent window, newest first
        sdb = tmp / "std.db"
        now_s = int(time.time())
        make_db(sdb, SESSION_SCHEMA, [
            ("ses_a", "First", "/home/u/proj", "p1", now_s - 100),
            ("ses_b", "Second 最新", "/home/u/proj two", "p2", now_s - 10),
        ])
        rc, out, err = run_cli(sdb)
        j = json.loads(out)
        s0 = j["sessions"][0]
        check("std ok+has_session", j["ok"] and j["has_session"])
        check("std list len", len(j["sessions"]) == 2)
        check("std newest first", s0["id"] == "ses_b")
        check("std unicode title", s0["title"] == "Second 最新")
        check("std space path", s0["directory"] == "/home/u/proj two")
        check("std project_label", s0["project_label"] == "proj two")
        check("std iso seconds", "T" in s0["updated_at"] and "1970" not in s0["updated_at"])
        check("std relative time", s0["updated_relative"] is not None)
        check("std active flags", s0["active"] is True and j["sessions"][1]["active"] is False)

        # 5. milliseconds timestamp
        mdb = tmp / "ms.db"
        now_ms = int(time.time() * 1000)
        make_db(mdb, SESSION_SCHEMA, [("ses_m", "Ms", "/d", "p", now_ms - 10000)])
        rc, out, err = run_cli(mdb)
        j = json.loads(out)
        s0 = j["sessions"][0]
        check("ms timestamp converted", "T" in s0["updated_at"] and "1970" not in s0["updated_at"])
        check("ms in list active", s0["id"] == "ses_m" and s0["active"] is True)

        # 6. null updated time does not crash -> has_session true, empty list
        ndb = tmp / "null.db"
        make_db(ndb, SESSION_SCHEMA, [("ses_n", "Null", "/d", "p", None)])
        rc, out, err = run_cli(ndb)
        j = json.loads(out)
        check("null time handled", j["ok"] and j["has_session"] and j["sessions"] == [])

        # 7. read-only: CLI must not modify the db file
        rdb = tmp / "ro.db"
        make_db(rdb, SESSION_SCHEMA, [("ses_r", "Ro", "/d", "p", 1700000000)])
        size_before = rdb.stat().st_size
        run_cli(rdb)
        size_after = rdb.stat().st_size
        check("read-only no write", size_before == size_after)

        # 8. compatible column naming (updated_at instead of time_updated)
        cdb = tmp / "compat.db"
        now_s = int(time.time())
        sqlite3.connect(str(cdb)).executescript(f"""
            CREATE TABLE "session" (
                id TEXT, title TEXT, directory TEXT, project_id TEXT, updated_at INTEGER
            );
            INSERT INTO "session" VALUES ('ses_c','C','/d','p',{now_s - 5});
        """)
        rc, out, err = run_cli(cdb)
        j = json.loads(out)
        check("compat updated_at picked", j["ok"] and j["sessions"][0]["id"] == "ses_c")

        # 9. invalid database file -> sqlite_error
        idb = tmp / "invalid.db"
        idb.write_text("not a sqlite file at all")
        rc, out, err = run_cli(idb)
        j = json.loads(out)
        check("invalid_db sqlite_error", rc == 2 and j["error"] == "sqlite_error")

        # 10. active/recent counts: seconds timestamps, 30s active + 5-min recent windows
        rdb2 = tmp / "running.db"
        now_s = int(time.time())
        make_db(rdb2, SESSION_SCHEMA, [
            ("ses_now", "Now", "/d", "p", now_s - 10),         # 10s ago -> active + recent
            ("ses_recent", "Recent", "/d", "p", now_s - 200),  # ~3 min ago -> recent only
            ("ses_stale", "Stale", "/d", "p", now_s - 3600),   # 1 h ago -> neither
        ])
        rc, out, err = run_cli(rdb2)
        j = json.loads(out)
        check("active seconds window", j["active_count"] == 1)
        check("recent seconds window", j["recent_count"] == 2)
        check("list = recent window", len(j["sessions"]) == 2 and j["sessions"][0]["id"] == "ses_now")
        check("list active flags", j["sessions"][0]["active"] is True and j["sessions"][1]["active"] is False)

        # 11. active/recent counts: millisecond timestamps use the same windows
        mdb2 = tmp / "running_ms.db"
        now_ms = int(time.time() * 1000)
        make_db(mdb2, SESSION_SCHEMA, [
            ("ses_mnow", "MNow", "/d", "p", now_ms - 10000),      # 10s ago -> active + recent
            ("ses_mstale", "MStale", "/d", "p", now_ms - 3600000),  # 1 h ago -> neither
        ])
        rc, out, err = run_cli(mdb2)
        j = json.loads(out)
        check("active ms window", j["active_count"] == 1)
        check("recent ms window", j["recent_count"] == 1)
        check("ms list = recent window", len(j["sessions"]) == 1 and j["sessions"][0]["id"] == "ses_mnow")

    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    print(f"\n{PASS} passed, {FAIL} failed")
    return 1 if FAIL else 0


if __name__ == "__main__":
    sys.exit(main())
