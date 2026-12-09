#!/usr/bin/env python3
"""Fixture tests for opencode-status CLI against a mock herdr socket server."""
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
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


def make_snapshot(panes, workspaces):
    return {
        "result": {
            "snapshot": {
                "version": "0.8.2",
                "protocol": 20,
                "workspaces": workspaces,
                "tabs": [],
                "panes": panes,
                "layouts": [],
                "agents": [],
            }
        }
    }


def pane(pid, agent, status, cwd, title=None, ws="w1", focused=False):
    p = {
        "pane_id": pid, "agent": agent, "agent_status": status,
        "cwd": cwd, "foreground_cwd": cwd, "workspace_id": ws,
        "tab_id": ws + ":t1", "terminal_id": "term_" + pid,
        "focused": focused, "revision": 0,
    }
    if title is not None:
        p["terminal_title"] = title
        p["terminal_title_stripped"] = title
    return p


class MockHerdr:
    """Minimal herdr socket server: session.snapshot + events.subscribe."""

    def __init__(self, sock_path, panes, workspaces):
        self.sock_path = sock_path
        self.panes = panes
        self.workspaces = workspaces
        self.server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.server.bind(str(sock_path))
        self.server.listen(5)
        self.thread = threading.Thread(target=self._serve, daemon=True)
        self.thread.start()

    def _serve(self):
        while True:
            try:
                conn, _ = self.server.accept()
            except OSError:
                return
            threading.Thread(target=self._handle, args=(conn,), daemon=True).start()

    def _handle(self, conn):
        try:
            conn.settimeout(5)
            data = conn.recv(65536)
            req = json.loads(data.decode())
            method = req["method"]
            if method == "session.snapshot":
                resp = make_snapshot(self.panes, self.workspaces)
                resp["id"] = req["id"]
                conn.sendall(json.dumps(resp).encode() + b"\n")
            elif method == "events.subscribe":
                resp = {"id": req["id"], "result": {"type": "subscription_started"}}
                conn.sendall(json.dumps(resp).encode() + b"\n")
                # 推送一个 agent 状态变更事件
                time.sleep(2)
                evt = {"event": "pane.agent_status_changed",
                       "data": {"agent": "opencode", "agent_status": "blocked",
                                "pane_id": "w1:p1", "workspace_id": "w1"}}
                conn.sendall(json.dumps(evt).encode() + b"\n")
            conn.close()
        except Exception:
            pass

    def stop(self):
        self.server.close()


def run_cli(sock_path, extra=None):
    if isinstance(sock_path, (list, tuple)):
        value = os.pathsep.join(str(p) for p in sock_path)
    else:
        value = str(sock_path)
    env = dict(os.environ, HERDR_SOCKET_PATH=value)
    cmd = [sys.executable, str(CLI)]
    if extra:
        cmd += extra
    p = subprocess.run(cmd, capture_output=True, text=True, env=env)
    return p.returncode, p.stdout, p.stderr


def main():
    tmp = Path(tempfile.mkdtemp(prefix="agent-status-test-"))
    sock = tmp / "herdr.sock"
    try:
        # 1. socket unreachable -> exit 2, herdr_unreachable
        rc, out, err = run_cli(tmp / "nope.sock")
        j = json.loads(out)
        check("unreachable exit=2", rc == 2)
        check("unreachable error", j["ok"] is False and j["error"] == "herdr_unreachable")

        # 2. snapshot: mixed statuses -> counts, mapping, title prefix stripped
        panes = [
            pane("w1:p1", "opencode", "working", "/home/u/proj", "OC | 完善设备心跳", "w1"),
            pane("w1:p2", "opencode", "blocked", "/home/u/watch", "OC | 处理 OTA", "w1", focused=True),
            pane("w1:p3", "opencode", "done", "/home/u/old", "OC | 对比代码", "w1"),
            pane("w1:p4", "opencode", "weird", "/home/u/x", None, "w1"),
            pane("w1:p5", "hermes", "idle", "/home/u/.hermes", None, "w2"),
            # 无 agent 的 pane 应被跳过
            pane("w1:p6", None, "unknown", "/home/u/shell", None, "w1"),
        ]
        workspaces = [
            {"workspace_id": "w1", "label": "proj", "agent_status": "working"},
            {"workspace_id": "w2", "label": ".hermes", "agent_status": "idle"},
        ]
        mock = MockHerdr(sock, panes, workspaces)
        time.sleep(0.2)
        rc, out, err = run_cli(sock)
        j = json.loads(out)
        check("snapshot ok", j["ok"] and j["source"] == "herdr")
        check("snapshot count", j["count"] == 5)
        check("snapshot counts", j["counts"]["working"] == 1 and j["counts"]["blocked"] == 1
              and j["counts"]["done"] == 2 and j["counts"]["idle"] == 0
              and j["counts"]["unknown"] == 1)
        # 排序：focused 优先，然后 working > blocked > done > unknown
        check("snapshot focused first", j["agents"][0]["status"] == "blocked" and j["agents"][0]["focused"])
        check("snapshot working second", j["agents"][1]["status"] == "working")
        check("snapshot title stripped", j["agents"][1]["title"] == "完善设备心跳")
        check("snapshot workspace label", j["agents"][1]["workspace"] == "proj")
        check("snapshot folder", j["agents"][1]["folder"] == "/home/u/proj")
        check("snapshot folder_basename", j["agents"][1]["folder_basename"] == "proj")
        check("snapshot agent type", j["agents"][1]["agent"] == "opencode")
        check("snapshot idle->done", j["agents"][3]["status"] == "done")
        check("snapshot unknown last", j["agents"][4]["status"] == "unknown")
        check("snapshot no-agent skipped", all(a["status"] != "unknown" or a["folder"] != "/home/u/shell"
                                               for a in j["agents"]))

        # 3. --watch: blocks, then fires on agent status change event
        proc = subprocess.Popen(
            [sys.executable, str(CLI), "--watch"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            env=dict(os.environ, HERDR_SOCKET_PATH=str(sock)),
        )
        time.sleep(0.4)
        check("watch blocks (still running)", proc.poll() is None)
        out = proc.stdout.readline()
        proc.wait(timeout=5)
        check("watch exit=0", proc.returncode == 0)
        j = json.loads(out)
        check("watch got state", j["ok"] and j["count"] == 5)

        # 4. --pretty still valid JSON
        rc, out, err = run_cli(sock, ["--pretty"])
        check("pretty parseable", rc == 0 and json.loads(out)["ok"])

        # 5. 多 session 聚合：两个 mock server 的 agent 合并，带 session 字段
        a_dir, b_dir = tmp / "alpha", tmp / "beta"
        a_dir.mkdir()
        b_dir.mkdir()
        sock_a, sock_b = a_dir / "herdr.sock", b_dir / "herdr.sock"
        mock_a = MockHerdr(sock_a,
                           [pane("wA:p1", "opencode", "working", "/u/a", "OC | A", "wA")],
                           [{"workspace_id": "wA", "label": "alpha"}])
        mock_b = MockHerdr(sock_b,
                           [pane("wB:p1", "opencode", "blocked", "/u/b", "OC | B", "wB"),
                            pane("wB:p2", "hermes", "done", "/u/b2", None, "wB")],
                           [{"workspace_id": "wB", "label": "beta"}])
        time.sleep(0.2)
        rc, out, err = run_cli([sock_a, sock_b])
        j = json.loads(out)
        check("multi-session ok", rc == 0 and j["ok"])
        check("multi-session count", j["count"] == 3)
        check("multi-session counts", j["counts"]["working"] == 1
              and j["counts"]["blocked"] == 1 and j["counts"]["done"] == 1)
        check("multi-session names", {a["session"] for a in j["agents"]} == {"alpha", "beta"})
        check("multi-session workspace not mixed",
              {a["workspace"] for a in j["agents"]} == {"alpha", "beta"})

        # 6. --watch：任一 session 推事件都能触发退出
        proc = subprocess.Popen(
            [sys.executable, str(CLI), "--watch"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            env=dict(os.environ, HERDR_SOCKET_PATH=os.pathsep.join([str(sock_a), str(sock_b)])),
        )
        time.sleep(0.4)
        check("multi-watch blocks (still running)", proc.poll() is None)
        out = proc.stdout.readline()
        proc.wait(timeout=5)
        check("multi-watch exit=0", proc.returncode == 0)
        j = json.loads(out)
        check("multi-watch got merged state", j["ok"] and j["count"] == 3)

        mock_a.stop()
        mock_b.stop()
        mock.stop()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    print(f"\n{PASS} passed, {FAIL} failed")
    return 1 if FAIL else 0


if __name__ == "__main__":
    sys.exit(main())