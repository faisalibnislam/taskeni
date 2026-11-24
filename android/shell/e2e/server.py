#!/usr/bin/env python3
"""
A stand-in for taskeni.app and its REST API, to test the Android shell end to end on an emulator
before the web app speaks the Android bridge. Serves:

  /                 bridge.html: shows window.TaskeniNative, sends every bridge message, logs events
  /oauth/start      a page whose link returns to the app (taskeni://auth-callback?path=/&code=e2e)
  /api/v1/home      a fixed day (two overdue, three due today, a running timer)
  /api/v1/boards    three boards (two starred)
  /api/v1/tasks     POST: records the task (the share target) and returns it
  /log              GET: what the app sent (JSON lines)

Run:  python3 -I android/shell/e2e/server.py 3199
App:  ./gradlew :shell:installDebug -Ptaskeni.appUrl=http://10.0.2.2:3199
"""
import json
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

HERE = os.path.dirname(os.path.abspath(__file__))
LOG = []
TODAY = time.strftime("%Y-%m-%d")


def task(i, title, board, board_id, due=None, time_=None):
    return {"id": f"t{i}", "key": f"TSK-{i}", "title": title, "board": board, "board_id": board_id,
            "due_date": due, "due_time": time_, "done": False, "priority": "none"}


HOME = {
    "today": TODAY,
    "workspace": {"id": "w1", "name": "Airly Studio"},
    "counts": {"overdue": 2, "today": 3},
    "overdue": [task(12, "Send the Q4 invoice", "Finance", "b2", "2026-11-20"),
                task(15, "Reply to the venue", "Events", "b3", "2026-11-22")],
    "due_today": [task(21, "Review the landing page copy", "Marketing", "b1", TODAY, "09:30"),
                  task(22, "Plan the sprint", "Product", "b4", TODAY, "14:00"),
                  task(23, "Water the plants", "Office", "b5", TODAY)],
    "unread": 3,
    "running_timer": {"id": "t21", "key": "TSK-21", "title": "Review the landing page copy", "board": "Marketing",
                      "board_id": "b1", "started_at": (time.time() - 42 * 60) * 1000},
}
BOARDS = {"workspace": {"id": "w1", "name": "Airly Studio"}, "boards": [
    {"id": "b1", "name": "Marketing", "starred": True, "color_hex": "#F6E47D"},
    {"id": "b4", "name": "Product", "starred": True, "color_hex": "#7DB8F6"},
    {"id": "b2", "name": "Finance", "starred": False, "color_hex": "#9BE29B"},
]}


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body, ctype="application/json"):
        data = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _authed(self):
        ok = self.headers.get("Authorization") == "Bearer tk_e2e_token"
        LOG.append({"path": self.path, "method": self.command, "auth": ok, "ua": self.headers.get("User-Agent", "")})
        if not ok:
            self._send(401, '{"error":"unauthorized"}')
        return ok

    def do_GET(self):
        path = urlparse(self.path).path
        if path == "/api/v1/home":
            if self._authed():
                self._send(200, json.dumps(HOME))
        elif path == "/api/v1/boards":
            if self._authed():
                self._send(200, json.dumps(BOARDS))
        elif path == "/log":
            self._send(200, "\n".join(json.dumps(x) for x in LOG))
        elif path == "/oauth/start":
            LOG.append({"path": self.path, "method": "GET", "oauthStart": True})
            self._send(200, '<!doctype html><meta name="viewport" content="width=device-width">'
                            '<h1 style="font:500 22px sans-serif">Pretend Google</h1>'
                            '<a id="back" style="font:18px sans-serif" href="taskeni://auth-callback?path=%2F%3Fsignedin%3D1&code=e2e_code">Return to Taskeni</a>',
                       "text/html")
        elif path == "/report.csv":
            self.send_response(200)
            self.send_header("Content-Type", "text/csv")
            body = b"task,minutes\nTSK-21,42\n"
            self.send_header("Content-Disposition", 'attachment; filename="report.csv"')
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            with open(os.path.join(HERE, "bridge.html"), "rb") as f:
                self._send(200, f.read(), "text/html; charset=utf-8")

    def do_POST(self):
        path = urlparse(self.path).path
        length = int(self.headers.get("Content-Length", "0") or 0)
        body = self.rfile.read(length).decode() if length else ""
        if path == "/api/v1/tasks":
            if self._authed():
                LOG[-1]["body"] = json.loads(body or "{}")
                LOG[-1]["idempotency"] = self.headers.get("Idempotency-Key")
                t = json.loads(body or "{}")
                self._send(201, json.dumps(task(99, t.get("title", ""), "Marketing", t.get("board", ""))))
        elif path == "/api/v1/devices/push":
            if self._authed():
                self._send(400, '{"error":"FCM not supported yet"}')
        else:
            self._send(404, "{}")

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 3199
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()
