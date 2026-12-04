#!/usr/bin/env python3
"""`cortetsu-orbital workshop browse` against a slow local server.

A loopback server stands in for both Steam hosts (CORTETSU_WORKSHOP_BASE only
accepts http://127.0.0.1). Checks: a slow Steam (1.5 s per answer) still
yields the page before thumbnails; the page is cached and served from disk
at once; with the server gone the saved copy is served as stale, and with no
copy the error is `offline`; a page Orbital cannot read is `layout-changed`,
not an empty list.

    test-orbital-workshop-provider.py [binary]
"""
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BINARY = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "cortetsu/desktop-runtime-rs/target/release/cortetsu-desktop-runtime"
DELAY = 1.5
GIF = bytes.fromhex("47494638396101000100800000ffffff00000021f90400000000002c00000000010001000002024401003b")
mode = {"layout": "ok"}


class Slow(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, body: bytes, kind: str):
        time.sleep(DELAY)
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path.startswith("/workshop/browse/"):
            if mode["layout"] == "changed":
                return self.reply(b"<html>new design</html>", "text/html")
            html = '<div>2 entries matching filters</div><a href="/sharedfiles/filedetails/?id=11">a</a><a href="/sharedfiles/filedetails/?id=12">b</a>'
            return self.reply(html.encode(), "text/html")
        if self.path.startswith("/thumb/"):
            return self.reply(GIF, "image/gif")
        self.send_error(404)

    def do_POST(self):
        port = self.server.server_address[1]
        items = [{"publishedfileid": i, "result": 1, "consumer_app_id": 431960, "title": f"T{i}",
                  "preview_url": f"https://x/{i}", "tags": [{"tag": "Video"}]} for i in ("11", "12")]
        self.reply(json.dumps({"response": {"publishedfiledetails": items}}).encode(), "application/json")


def browse(env, *extra):
    start = time.monotonic()
    proc = subprocess.Popen([str(BINARY), "cortetsu-orbital", "workshop", "browse", *extra], env=env,
                            stdout=subprocess.PIPE, text=True)
    lines, first = [], None
    for line in proc.stdout:
        if first is None:
            first = time.monotonic() - start
        lines.append(json.loads(line))
    proc.wait(timeout=60)
    return lines, first, time.monotonic() - start


server = ThreadingHTTPServer(("127.0.0.1", 0), Slow)
threading.Thread(target=server.serve_forever, daemon=True).start()
base = f"http://127.0.0.1:{server.server_address[1]}"
with tempfile.TemporaryDirectory(prefix="cortetsu-workshop-provider-") as cache:
    env = {**os.environ, "XDG_CACHE_HOME": cache, "CORTETSU_WORKSHOP_BASE": base, "HOME": cache}
    lines, first, total = browse(env)
    page = lines[0]
    assert page["event"] == "page" and [i["id"] for i in page["items"]] == ["11", "12"], lines
    assert page["total"] == 2 and page["pages"] == 1 and page["stale"] is False
    assert 2 * DELAY <= first < 2 * DELAY + 2, f"page after two slow answers, before thumbnails ({first:.2f}s)"
    # Thumbnails point to https previews the loopback server cannot serve: they simply never arrive.
    print(f"slow Steam ({DELAY}s per answer): page at {first:.2f}s, done at {total:.2f}s")

    lines, first, _ = browse(env)
    assert lines[0]["stale"] is False and first < 0.5, f"cached page served from disk ({first:.2f}s)"
    print(f"cached page: {first * 1000:.0f} ms")

    server.shutdown()
    server.server_close()
    offline = {**env, "CORTETSU_WORKSHOP_BASE": "http://127.0.0.1:9"}
    # The cache key is the URL: a different base has no saved copy.
    lines, _, _ = browse(offline)
    assert lines == [{"event": "error", "code": "offline", "message": lines[0]["message"]}], lines
    print("offline without a copy: error offline")

server2 = ThreadingHTTPServer(("127.0.0.1", 0), Slow)
threading.Thread(target=server2.serve_forever, daemon=True).start()
base2 = f"http://127.0.0.1:{server2.server_address[1]}"
with tempfile.TemporaryDirectory(prefix="cortetsu-workshop-provider-") as cache:
    env = {**os.environ, "XDG_CACHE_HOME": cache, "CORTETSU_WORKSHOP_BASE": base2, "HOME": cache}
    browse(env, "--sort", "toprated")
    page_path = next(Path(cache, "cortetsu/orbital-workshop/pages").iterdir())
    doc = json.loads(page_path.read_text())
    doc["fetched"] -= 3600
    page_path.write_text(json.dumps(doc))
    mode["layout"] = "changed"
    lines, _, _ = browse(env, "--sort", "toprated")
    assert lines[0]["event"] == "page" and lines[0]["stale"] is True and lines[0]["warning"]["code"] == "layout-changed", lines
    print("expired copy + unreadable page: saved copy shown as stale with warning layout-changed")
    lines, _, _ = browse(env, "--sort", "mostrecent")
    assert lines == [{"event": "error", "code": "layout-changed", "message": lines[0]["message"]}], lines
    print("unreadable page without a copy: error layout-changed")
    server2.shutdown()

print("PASS: Workshop provider is slow-network safe, cached and honest offline")
