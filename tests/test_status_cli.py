#!/usr/bin/env python3
"""Fixture tests for opencode-status CLI. Never touches the real herdr state file."""
import json
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLI = ROOT / "package" / "contents" / "code" / "opencode-status"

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


def run_cli(state_path, extra=None):
    cmd = [sys.executable, str(CLI), "--state-file", str(state_path)]
    if extra:
        cmd += extra
    p = subprocess.run(cmd, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


def write_state(path, items):
    path.write_text(json.dumps(items, ensure_ascii=False))


def main():
    tmp = Path(tempfile.mkdtemp(prefix="agent-status-test-"))
    try:
        # 1. missing state file -> exit 1
        rc, out, err = run_cli(tmp / "nope.json")
        j = json.loads(out)
        check("missing exit=1", rc == 1)
        check("missing error", j["ok"] is False and j["error"] == "state_not_found")

        # 2. invalid JSON -> exit 2
        bad = tmp / "bad.json"
        bad.write_text("not json at all")
        rc, out, err = run_cli(bad)
        j = json.loads(out)
        check("invalid_json exit=2", rc == 2 and j["error"] == "invalid_json")

        # 3. root not an array -> exit 2
        obj = tmp / "obj.json"
        obj.write_text('{"status":"working"}')
        rc, out, err = run_cli(obj)
        j = json.loads(out)
        check("root_not_array exit=2", rc == 2 and j["error"] == "invalid_json")

        # 4. empty array -> ok, count 0, no agents
        empty = tmp / "empty.json"
        write_state(empty, [])
        rc, out, err = run_cli(empty)
        j = json.loads(out)
        check("empty ok", j["ok"] and j["count"] == 0 and j["agents"] == [])

        # 5. mixed statuses -> counts, mapping, order preserved
        mixed = tmp / "mixed.json"
        write_state(mixed, [
            {"status": "working", "folder": "proj", "workspace": "w1", "title": "t1"},
            {"status": "blocked", "folder": "watch", "workspace": "w2", "title": "t2"},
            {"status": "done", "folder": "old", "workspace": "w3", "title": "t3"},
            {"status": "weird", "folder": "x", "workspace": "", "title": ""},
            "not-a-dict",
        ])
        rc, out, err = run_cli(mixed)
        j = json.loads(out)
        check("mixed ok count", j["ok"] and j["count"] == 4)
        check("mixed counts", j["counts"]["working"] == 1 and j["counts"]["blocked"] == 1
              and j["counts"]["done"] == 1 and j["counts"]["unknown"] == 1)
        check("mixed unknown fallback", j["agents"][3]["status"] == "unknown")
        check("mixed non-dict skipped", len(j["agents"]) == 4)
        check("mixed fields mapped", j["agents"][0] == {"status": "working", "folder": "proj",
                                                         "workspace": "w1", "title": "t1"})
        check("mixed empty fields kept", j["agents"][3]["folder"] == "x" and j["agents"][3]["workspace"] == "")

        # 6. read-only: CLI must not modify the state file
        ro = tmp / "ro.json"
        write_state(ro, [{"status": "working", "folder": "p", "workspace": "w", "title": "t"}])
        size_before = ro.stat().st_size
        run_cli(ro)
        check("read-only no write", ro.stat().st_size == size_before)

        # 7. --watch: blocks, then fires on atomic replace with the new state
        wfile = tmp / "watch.json"
        write_state(wfile, [{"status": "working", "folder": "p", "workspace": "w", "title": "t"}])
        proc = subprocess.Popen(
            [sys.executable, str(CLI), "--state-file", str(wfile), "--watch"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        time.sleep(0.4)
        check("watch blocks (still running)", proc.poll() is None)
        tmp_file = tmp / "watch.json.tmp"
        tmp_file.write_text(json.dumps([{"status": "blocked", "folder": "p", "workspace": "w", "title": "t"}]))
        tmp_file.replace(wfile)
        out = proc.stdout.readline()
        proc.wait(timeout=5)
        check("watch exit=0", proc.returncode == 0)
        j = json.loads(out)
        check("watch got new state", j["ok"] and j["counts"]["blocked"] == 1 and j["agents"][0]["status"] == "blocked")

        # 8. --pretty still valid JSON
        pretty = tmp / "pretty.json"
        write_state(pretty, [{"status": "working", "folder": "p", "workspace": "w", "title": "t"}])
        rc, out, err = run_cli(pretty, ["--pretty"])
        check("pretty parseable", rc == 0 and json.loads(out)["ok"])

    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    print(f"\n{PASS} passed, {FAIL} failed")
    return 1 if FAIL else 0


if __name__ == "__main__":
    sys.exit(main())
