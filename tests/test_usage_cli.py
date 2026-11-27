#!/usr/bin/env python3
"""Fixture tests for the read-only usage CLI (opencode + xmkj)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLI = ROOT / "package" / "contents" / "code" / "opencode-usage"

PASS = 0
FAIL = 0

OC_OK = '{"weekly":{"label":"每周用量","status":"ok","usagePercent":4.7},"monthly":{"label":"每月用量","status":"ok","usagePercent":65.8}}'
XK_OK = '{"user":"lujiawu","budget_limit_cny":120,"remaining_cny":109.3651,"consumed":{"week":{"cny":10.6349},"month":{"cny":10.6349}},"monitor":{"status":"normal"}}'


def check(name, cond):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"PASS  {name}")
    else:
        FAIL += 1
        print(f"FAIL  {name}")


def make_shim(tmp, oc=OC_OK, xk=XK_OK):
    shim = tmp / "bb-browser"
    shim.write_text(
        "#!/bin/sh\n"
        "case \"$2\" in\n"
        "  opencode/usage) printf '%s\\n' '" + oc + "' ;;\n"
        "  newapi/usage) printf '%s\\n' '" + xk + "' ;;\n"
        "  *) exit 1 ;;\n"
        "esac\n",
        encoding="utf-8",
    )
    shim.chmod(0o755)
    return shim


def run_cli(shim):
    env = dict(os.environ, BB_BROWSER=str(shim))
    output = subprocess.run([sys.executable, str(CLI)], capture_output=True, text=True, env=env)
    return output.returncode, json.loads(output.stdout)


def main():
    tmp = Path(tempfile.mkdtemp(prefix="usage-cli-test-"))
    try:
        rc, state = run_cli(make_shim(tmp))
        check("both sources ok", rc == 0 and state["ok"])
        check("opencode weekly/monthly parsed",
              state["opencode"]["ok"] and state["opencode"]["weekly"]["usagePercent"] == 4.7
              and state["opencode"]["monthly"]["usagePercent"] == 65.8)
        check("xmkj fields parsed",
              state["xmkj"]["ok"] and state["xmkj"]["remaining_cny"] == 109.3651
              and state["xmkj"]["budget_limit_cny"] == 120
              and state["xmkj"]["month_cny"] == 10.6349)

        rc, state = run_cli(make_shim(tmp, xk='{"error":"fetch failed","hint":"未登录"}'))
        check("xmkj failure keeps opencode", rc == 0 and state["ok"]
              and state["opencode"]["ok"] and not state["xmkj"]["ok"]
              and state["xmkj"]["error"] == "fetch failed")

        rc, state = run_cli(make_shim(tmp, oc='{"error":"boom"}', xk='{"error":"boom"}'))
        check("both failures -> top-level error", rc != 0 and not state["ok"]
              and state["error"] == "cli_error")

        print("\n%d passed, %d failed" % (PASS, FAIL))
        return 1 if FAIL else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())