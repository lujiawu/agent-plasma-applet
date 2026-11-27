#!/usr/bin/env python3
"""Fixture tests for the read-only usage CLI (xmkj + qwen).

The opencode plan source is disabled in the CLI (2026-11-27); the envelope
must NOT contain an "opencode" key. qwen comes from the qianwen CLI, which is
independent of bb-browser: either source failing only hides its own row.
"""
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

XK_OK = '{"user":"lujiawu","budget_limit_cny":120,"remaining_cny":109.3651,"consumed":{"week":{"cny":10.6349},"month":{"cny":10.6349}},"monitor":{"status":"normal"}}'
QW_OK = '{"individual":{"monthlyCredits":{"total":20000,"usedPct":25.0,"resetTime":"2026-12-18T00:00:00.000+08:00"}}}'


def check(name, cond):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"PASS  {name}")
    else:
        FAIL += 1
        print(f"FAIL  {name}")


def make_shims(tmp, xk=XK_OK, qw=QW_OK, bb_broken=False):
    bb = tmp / "bb-browser"
    if bb_broken:
        bb.write_text("#!/bin/sh\nexit 1\n", encoding="utf-8")
    else:
        bb.write_text(
            "#!/bin/sh\n"
            "case \"$2\" in\n"
            "  newapi/usage) printf '%s\\n' '" + xk + "' ;;\n"
            "  *) exit 1 ;;\n"
            "esac\n",
            encoding="utf-8",
        )
    bb.chmod(0o755)
    qianwen = tmp / "qianwen"
    qianwen.write_text(
        "#!/bin/sh\nprintf '%s\\n' '" + qw + "'\n", encoding="utf-8"
    )
    qianwen.chmod(0o755)
    return bb, qianwen


def run_cli(bb, qianwen):
    env = dict(os.environ, BB_BROWSER=str(bb), QIANWEN=str(qianwen))
    output = subprocess.run([sys.executable, str(CLI)], capture_output=True, text=True, env=env)
    return output.returncode, json.loads(output.stdout)


def main():
    tmp = Path(tempfile.mkdtemp(prefix="usage-cli-test-"))
    try:
        rc, state = run_cli(*make_shims(tmp))
        check("both sources ok", rc == 0 and state["ok"])
        check("opencode key absent (disabled)", "opencode" not in state)
        check("xmkj fields parsed",
              state["xmkj"]["ok"] and state["xmkj"]["remaining_cny"] == 109.3651
              and state["xmkj"]["budget_limit_cny"] == 120
              and state["xmkj"]["month_cny"] == 10.6349)
        check("qwen fields derived",
              state["qwen"]["ok"] and state["qwen"]["total"] == 20000
              and state["qwen"]["used"] == 5000 and state["qwen"]["used_pct"] == 25.0
              and state["qwen"]["reset_date"] == "2026-12-18")

        rc, state = run_cli(*make_shims(tmp, xk='{"error":"fetch failed","hint":"未登录"}'))
        check("xmkj failure keeps qwen", rc == 0 and state["ok"]
              and not state["xmkj"]["ok"] and state["qwen"]["ok"])

        rc, state = run_cli(*make_shims(tmp, qw='{"individual":{}}'))
        check("qwen unsubscribed keeps xmkj", rc == 0 and state["ok"]
              and not state["qwen"]["ok"] and state["qwen"]["error"] == "not_subscribed"
              and state["xmkj"]["ok"])

        rc, state = run_cli(*make_shims(tmp, xk='{"error":"boom"}', qw='{"error":"boom"}', bb_broken=False))
        check("both failures -> top-level error", rc != 0 and not state["ok"]
              and state["error"] == "cli_error")

        rc, state = run_cli(*make_shims(tmp, bb_broken=True))
        check("bb-browser failing keeps qwen row", rc == 0 and state["ok"]
              and not state["xmkj"]["ok"] and state["qwen"]["ok"])

        print("\n%d passed, %d failed" % (PASS, FAIL))
        return 1 if FAIL else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
