#!/usr/bin/env python3
"""
Evaluates JavaScript in the shell's web view over the DevTools protocol (debug builds only), with
just the standard library. First forward the socket:

  adb forward tcp:9333 localabstract:webview_devtools_remote_$(adb shell pidof app.taskeni.android)
  python3 -I android/shell/e2e/cdp.py "location.href"
"""
import base64
import json
import os
import socket
import struct
import sys
import urllib.request


def page_ws(port):
    pages = json.load(urllib.request.urlopen(f"http://localhost:{port}/json"))
    return next(p["webSocketDebuggerUrl"] for p in pages if p["type"] == "page")


def ws_connect(url):
    host_port, path = url[len("ws://"):].split("/", 1)
    host, port = host_port.split(":")
    s = socket.create_connection((host, int(port)), timeout=30)
    key = base64.b64encode(os.urandom(16)).decode()
    s.sendall((f"GET /{path} HTTP/1.1\r\nHost: {host_port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
               f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
    resp = b""
    while b"\r\n\r\n" not in resp:
        resp += s.recv(1024)
    return s


def ws_send(s, text):
    data = text.encode()
    mask = os.urandom(4)
    header = bytes([0x81])
    n = len(data)
    header += bytes([0x80 | n]) if n < 126 else bytes([0x80 | 126]) + struct.pack(">H", n) if n < 65536 else bytes([0x80 | 127]) + struct.pack(">Q", n)
    s.sendall(header + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))


def ws_recv(s):
    def read(n):
        buf = b""
        while len(buf) < n:
            buf += s.recv(n - len(buf))
        return buf
    b1, b2 = read(2)
    n = b2 & 0x7F
    if n == 126:
        n = struct.unpack(">H", read(2))[0]
    elif n == 127:
        n = struct.unpack(">Q", read(8))[0]
    return read(n).decode()


def evaluate(expr, port=9333):
    s = ws_connect(page_ws(port))
    ws_send(s, json.dumps({"id": 1, "method": "Runtime.evaluate", "params": {"expression": expr, "returnByValue": True, "awaitPromise": True, "userGesture": True}}))
    while True:
        msg = json.loads(ws_recv(s))
        if msg.get("id") == 1:
            s.close()
            return msg.get("result", {}).get("result", {}).get("value")


if __name__ == "__main__":
    print(json.dumps(evaluate(sys.argv[1])))
