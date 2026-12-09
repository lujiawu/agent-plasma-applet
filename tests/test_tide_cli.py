#!/usr/bin/env python3
"""Fixture tests for the read-only AI Tide CLI."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
CLI = ROOT / "package" / "contents" / "code" / "ai-tide-status"
PASS = FAIL = 0


def check(name, condition):
    global PASS, FAIL
    if condition:
        PASS += 1
        print("PASS ", name)
    else:
        FAIL += 1
        print("FAIL ", name)


def run_cli(home, dws):
    env = dict(os.environ, HOME=str(home), PATH=str(dws.parent) + ":" + os.environ["PATH"])
    output = subprocess.run([sys.executable, str(CLI)], capture_output=True, text=True, env=env)
    return output.returncode, json.loads(output.stdout)


def main():
    tmp = Path(tempfile.mkdtemp(prefix="ai-tide-test-"))
    try:
        dws = tmp / "dws"
        dws.write_text("#!/bin/sh\nprintf '%s\\n' '{\"result\":{\"todoCards\":[{\"subject\":\"Urgent task\",\"priority\":40}]}}'\n", encoding="utf-8")
        dws.chmod(0o755)
        home = tmp / "home"
        home.mkdir()

        rc, state = run_cli(home, dws)
        check("today todos summarized", rc == 0 and state["todos"]["label"] == "今日待办" and state["todos"]["count"] == 1)
        check("no markdown shutdown field", "shutdown" not in state and state["phase"] != "OFF")
        dws.write_text("#!/bin/sh\nprintf '%s\\n' '{\"result\":{\"todoCards\":[]}}'\n", encoding="utf-8")
        rc, state = run_cli(home, dws)
        check("empty today switches to tomorrow", rc == 0 and state["todos"]["label"] == "明日待办")
        dws.write_text("#!/bin/sh\nprintf '%s\\n' '{\"result\":{\"todoCards\":null}}'\n", encoding="utf-8")
        rc, state = run_cli(home, dws)
        check("null todoCards treated as empty", rc == 0 and state["todos"]["available"]
              and state["todos"]["count"] == 0)
        check("null todoCards no format warning", not any("格式无效" in w for w in state["warnings"]))
        print("\n%d passed, %d failed" % (PASS, FAIL))
        return 1 if FAIL else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
