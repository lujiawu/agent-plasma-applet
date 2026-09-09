#!/usr/bin/env python3
"""Fixture tests for the read-only AI Tide CLI."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime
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
        dashboard = home / ".config" / "dashboard"
        dashboard.mkdir(parents=True)

        rc, state = run_cli(home, dws)
        check("missing shutdown remains readable", rc == 0 and state["shutdown"]["status"] == "missing")
        check("today todos summarized", state["todos"]["count"] == 1 and state["todos"]["urgent_count"] == 1)

        (dashboard / "WORK_SHUTDOWN.md").write_text("""# Work Shutdown

日期：%s

## 今天完成
- 完成
## 未完成
- 无
## 当前状态
- 干净
## 明天第一件事
- 开始
## 风险
- 无
## Agent 状态
- 无
""" % datetime.now().astimezone().date().isoformat(), encoding="utf-8")
        rc, state = run_cli(home, dws)
        check("complete shutdown enters OFF", rc == 0 and state["shutdown"]["status"] == "complete" and state["phase"] == "OFF")
        print("\n%d passed, %d failed" % (PASS, FAIL))
        return 1 if FAIL else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
