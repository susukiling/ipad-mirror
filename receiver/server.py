#!/usr/bin/env python3
"""iPad Mirror receiver server (prototype v0, MJPEG over LAN).

No third-party packages needed. Run on the PC that shows the browser:

    python3 server.py            # macOS / Linux
    py server.py                 # Windows

Then open the printed http://localhost:8787/?key=XXXXXX URL in a browser
on the same PC, and enter the printed LAN IP + key in the iPad app.
Frames stay on your LAN; nothing is recorded or sent to the internet.
"""
import json
import os
import secrets
import socket
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

HOST = "0.0.0.0"
PORT = int(os.environ.get("MIRROR_PORT", "8787"))
KEY = os.environ.get("MIRROR_KEY") or f"{secrets.randbelow(900000) + 100000}"
MAX_FRAME_BYTES = 3 * 1024 * 1024
INDEX_HTML = (Path(__file__).parent / "index.html").read_bytes()


class FrameStore:
    def __init__(self):
        self.cond = threading.Condition()
        self.frame = None
        self.frame_id = 0
        self.last_frame_at = 0.0
        self.frame_times = []

    def put(self, data: bytes):
        now = time.time()
        with self.cond:
            self.frame = data
            self.frame_id += 1
            self.last_frame_at = now
            self.frame_times = [t for t in self.frame_times if now - t < 5] + [now]
            self.cond.notify_all()

    def wait_next(self, after_id: int, timeout: float = 15.0):
        with self.cond:
            self.cond.wait_for(lambda: self.frame_id > after_id, timeout=timeout)
            return self.frame_id, self.frame

    def status(self):
        now = time.time()
        with self.cond:
            fps = len([t for t in self.frame_times if now - t < 5]) / 5.0
            return {
                "frames_received": self.frame_id,
                "fps_recent": round(fps, 1),
                "last_frame_age_sec": None if not self.last_frame_at else round(now - self.last_frame_at, 1),
            }


STORE = FrameStore()


def lan_ip() -> str:
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("8.8.8.8", 80))  # no packet is sent; just picks the LAN interface
            return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):  # keep the console readable
        if "/frame" not in (self.path or ""):
            super().log_message(fmt, *args)

    def _authorized(self, query) -> bool:
        return parse_qs(query).get("key", [""])[0] == KEY

    def _send(self, code, body=b"", content_type="text/plain; charset=utf-8"):
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path == "/":
            self._send(200, INDEX_HTML, "text/html; charset=utf-8")
        elif parsed.path == "/status":
            if not self._authorized(parsed.query):
                return self._send(403, b"bad key")
            self._send(200, json.dumps(STORE.status()).encode(), "application/json")
        elif parsed.path == "/stream":
            if not self._authorized(parsed.query):
                return self._send(403, b"bad key")
            self.send_response(200)
            self.send_header("Content-Type", "multipart/x-mixed-replace; boundary=frame")
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            last_id = 0
            try:
                while True:
                    frame_id, frame = STORE.wait_next(last_id)
                    if frame is None or frame_id == last_id:
                        continue
                    last_id = frame_id
                    self.wfile.write(b"--frame\r\nContent-Type: image/jpeg\r\n")
                    self.wfile.write(f"Content-Length: {len(frame)}\r\n\r\n".encode())
                    self.wfile.write(frame)
                    self.wfile.write(b"\r\n")
                    self.wfile.flush()
            except (BrokenPipeError, ConnectionResetError):
                pass
        else:
            self._send(404, b"not found")

    def do_POST(self):
        parsed = urlparse(self.path)
        if parsed.path != "/frame":
            return self._send(404, b"not found")
        if not self._authorized(parsed.query):
            return self._send(403, b"bad key")
        length = int(self.headers.get("Content-Length") or 0)
        if length <= 0 or length > MAX_FRAME_BYTES:
            return self._send(413, b"bad frame size")
        data = self.rfile.read(length)
        if not data.startswith(b"\xff\xd8"):  # JPEG SOI marker
            return self._send(400, b"not a jpeg")
        STORE.put(data)
        self._send(204)


if __name__ == "__main__":
    print("iPad Mirror receiver")
    print(f"  Browser (this PC):  http://localhost:{PORT}/?key={KEY}")
    print(f"  iPad app settings:  host={lan_ip()}  port={PORT}  key={KEY}")
    print("  Keep this window open. Ctrl+C to stop.")
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()
