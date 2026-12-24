#!/usr/bin/env python3
"""The integrations nobody has verified with an account, against fake servers.

GitHub, Vercel, Google Tasks, Arch news, weather wallpapers, configuration
sync and Wallhaven: the real clients (gh, vercel, curl, cortetsu-calendar,
cortetsu-orbital, the shell's own services) talk to a local server that plays
each service. Everything runs in a network namespace with no way out, a HOME
of its own and invented credentials: no account is touched and none is needed.

Each one goes through: a good answer, no network, an expired session, a rate
limit and an answer that is not what the service documents. A failure must say
so, keep what was there, print no credential, and the next good answer must
work as if nothing had happened.

This proves the client side only. It is not a check with a real account.

Usage: test-integrations-simulated.py NATIVE_DIR [CASE ...]
NATIVE_DIR holds the built cortetsu-desktop-runtime (dist/native).
"""
import datetime
import http.server
import importlib.util
import json
import os
import re
import shutil
import ssl
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path
from urllib.parse import parse_qs, urlparse

REPO = Path(__file__).resolve().parents[2]
BIN = REPO / "cortetsu/bin"
HOSTS = ["api.github.com", "api.vercel.com", "vercel.com", "archlinux.org", "api.open-meteo.com", "nominatim.openstreetmap.org"]
SECRETS = ("sim-token-github", "sim-token-vercel", "sim-refresh", "sim-access", "sim-client-secret")
PNG = bytes.fromhex("89504e470d0a1a0a0000000d49484452")
NOW = datetime.datetime.now(datetime.timezone.utc)


class Server:
    """Every service in one: `mode` says how it answers from now on."""

    def __init__(self, folder: Path):
        self.mode, self.items, self.seen = "ok", 1, []
        outer = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                length = int(self.headers.get("Content-Length") or 0)
                form = parse_qs(self.rfile.read(length).decode()) if length else {}
                outer.seen.append((self.command, self.path, self.headers.get("Authorization") or ""))
                status, headers, body = outer.answer(self.headers.get("Host", ""), urlparse(self.path), form)
                if not isinstance(body, (bytes, str)):
                    body = json.dumps(body)
                data = body.encode() if isinstance(body, str) else body
                self.send_response(status)
                for name, value in ({"Content-Type": "application/json"} | headers).items():
                    self.send_header(name, value)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
            do_POST = do_GET

            def log_message(self, *_):
                pass

        self.plain = http.server.ThreadingHTTPServer(("127.0.0.1", 8080), Handler)
        self.tls = http.server.ThreadingHTTPServer(("127.0.0.1", 443), Handler)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(folder / "cert.pem", folder / "key.pem")
        self.tls.socket = context.wrap_socket(self.tls.socket, server_side=True, do_handshake_on_connect=False)
        for one in (self.plain, self.tls):
            one.handle_error = lambda *_: None
            threading.Thread(target=one.serve_forever, daemon=True).start()

    def answer(self, host, url, form):
        path, query = url.path, parse_qs(url.query)
        if path == "/token":
            if self.mode == "expired" and form.get("grant_type") == ["refresh_token"]:
                return 400, {}, {"error": "invalid_grant"}
            return 200, {}, {"access_token": "sim-access", "refresh_token": "sim-refresh", "expires_in": 3600}
        if self.mode == "malformed":
            return 200, {"Content-Type": "text/html"}, "<html>mantenimiento</html>"
        if self.mode == "limit" and "calendar/v3" not in path:
            reset = {"Retry-After": "1", "X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "1"}
            return 429, reset, {"message": "API rate limit exceeded", "error": {"code": "rate_limited", "message": "limit"}}
        if self.mode == "expired" and host.startswith(("api.github", "api.vercel")):
            return (401 if "github" in host else 403), {}, {"message": "Bad credentials", "error": {"code": "forbidden", "message": "Not authorized", "invalidToken": True}}
        if host.startswith("api.github.com"):
            page = int(query.get("page", ["1"])[0])
            item = {"id": str(page), "unread": True, "updated_at": f"t{self.items}", "reason": "mention",
                    "subject": {"title": f"Aviso {page}", "url": f"https://api.github.com/repos/o/r/issues/{page}"}, "repository": {"full_name": "o/r"}}
            link = {"Link": '<https://api.github.com/notifications?per_page=50&page=2>; rel="next"'} if page == 1 else {}
            return 200, link, [item]
        if host.startswith("api.vercel.com"):
            if path == "/v2/user":
                return 200, {}, {"user": {"id": "u", "username": "prueba", "email": "", "defaultTeamId": None}}
            created = int(time.time() * 1000)
            found = [{"uid": f"dpl_{n}", "id": f"dpl_{n}", "name": "web", "url": f"web-{n}.vercel.app", "state": "ERROR", "readyState": "ERROR",
                      "created": created, "createdAt": created, "target": "production", "creator": {"uid": "u", "username": "prueba"}} for n in range(self.items)]
            return 200, {}, {"deployments": found, "pagination": {"count": len(found), "next": None, "prev": None}}
        if host.startswith("archlinux.org"):
            date = NOW.strftime("%a, %d %b %Y %H:%M:%S +0000")
            return 200, {"Content-Type": "application/rss+xml"}, (
                f"<rss><channel><item><title>Intervención manual</title><link>https://archlinux.org/news/x/</link><pubDate>{date}</pubDate></item></channel></rss>")
        if path.startswith("/calendar/v3"):
            return 200, {}, {"items": [{"id": "personal", "summary": "Personal", "primary": True}] if path.endswith("calendarList") else []}
        if path.startswith("/tasks/v1"):
            if self.mode == "scope":
                return 403, {}, {"error": {"code": 403, "details": [{"reason": "ACCESS_TOKEN_SCOPE_INSUFFICIENT"}]}}
            if self.mode == "disabled-api":
                return 403, {}, {"error": {"code": 403, "details": [{"reason": "SERVICE_DISABLED"}]}}
            if path.endswith("/lists"):
                return 200, {}, {"items": [{"id": "lista", "title": "Tareas"}]}
            return 200, {}, {"items": [{"id": "t1", "title": "Entregar informe", "due": NOW.strftime("%Y-%m-%dT00:00:00.000Z"), "status": "needsAction"}]}
        if path == "/v1/forecast":
            return 200, {}, INTEGRATIONS.FORECAST
        if path == "/api/v1/search":
            return 200, {}, {"data": [{"id": "gjxzk7", "path": "https://w.wallhaven.cc/full/gj/wallhaven-gjxzk7.png", "resolution": "1x1",
                                       "thumbs": {"large": "https://th.wallhaven.cc/lg/gj/gjxzk7.jpg"}, "file_size": 16}], "meta": {"last_page": 1, "total": 1}}
        if path == "/api/v1/w/gjxzk7":
            return 200, {}, {"data": {"id": "gjxzk7", "purity": "sfw", "path": "https://w.wallhaven.cc/full/gj/wallhaven-gjxzk7.png"}}
        if path.startswith(("/full/", "/lg/")):
            return 200, {"Content-Type": "image/png"}, PNG
        return 404, {}, {}


class Bench:
    def __init__(self, folder: Path, native: Path):
        self.folder, self.home, self.server = folder, folder / "home", Server(folder)
        self.transcript = ""
        tools = folder / "bin"
        for path in (tools, self.home / ".config/cortetsu", self.home / ".local/share/com.vercel.cli"):
            path.mkdir(parents=True)
        self.calls = folder / "calls.log"
        self.calls.touch()
        (self.home / ".local/share/com.vercel.cli/auth.json").write_text('{"token":"sim-token-vercel"}')
        (self.home / ".config/cortetsu/calendar-client.json").write_text(
            '{"installed":{"client_id":"sim-client","client_secret":"sim-client-secret"}}')
        self.secret = folder / "secret"
        self.secret.write_text("sim-refresh")
        for name, body in {
                "notify-send": f'echo "notify $*" >> {self.calls}',
                "secret-tool": f'case "$1" in lookup) cat {self.secret} 2>/dev/null ;; store) cat > {self.secret} ;; clear) [ ! -e {folder}/locked ] || {{ echo "secret-tool: Cannot unlock" >&2; exit 1; }}; [ -e {self.secret} ] && rm {self.secret} ;; esac',
                # The browser of the consent page: accepts and goes back.
                "xdg-open": f'echo "open $1" >> {self.calls}; python3 {folder}/consent.py "$1"',
                "cortetsu-calendar": f'exec {native}/cortetsu-desktop-runtime cortetsu-calendar "$@"',
                "cortetsu-orbital": f'exec {native}/cortetsu-desktop-runtime cortetsu-orbital "$@"'}.items():
            (tools / name).write_text(f"#!/bin/sh\n{body}\n")
            (tools / name).chmod(0o755)
        (folder / "consent.py").write_text(
            "import sys, urllib.request\nfrom urllib.parse import urlparse, parse_qs\n"
            "q = parse_qs(urlparse(sys.argv[1]).query)\n"
            "urllib.request.urlopen(f\"{q['redirect_uri'][0]}?code=sim-code&state={q['state'][0]}\", timeout=5)\n")
        self.env = {"HOME": str(self.home), "PATH": f"{tools}:{os.environ['PATH']}", "LANG": "C.UTF-8", "CI": "1",
                    "XDG_CONFIG_HOME": str(self.home / ".config"), "XDG_CACHE_HOME": str(self.home / ".cache"),
                    "XDG_STATE_HOME": str(self.home / ".local/state"), "GH_TOKEN": "sim-token-github",
                    "SSL_CERT_FILE": str(folder / "cert.pem"), "CURL_CA_BUNDLE": str(folder / "cert.pem"),
                    "NODE_EXTRA_CA_CERTS": str(folder / "cert.pem"),
                    "CORTETSU_GOOGLE_BASE": "http://127.0.0.1:8080", "CORTETSU_WALLHAVEN_BASE": "http://127.0.0.1:8080"}

    def network(self):
        """As the mode says: offline, no name resolves and no link is up."""
        up = self.server.mode != "offline"
        (self.folder / "hosts").write_text("127.0.0.1 localhost " + (" ".join(HOSTS) if up else "") + "\n")
        subprocess.run(["ip", "link", "set", "lo", "up" if up else "down"], check=True)

    def run(self, *command, code=0):
        """The last JSON line of a helper."""
        self.network()
        result = subprocess.run([str(part) for part in command], env=self.env, capture_output=True, text=True, timeout=90)
        self.transcript += result.stdout + result.stderr
        assert code is None or result.returncode == code, (command, result.returncode, result.stdout, result.stderr)
        lines = [json.loads(line) for line in result.stdout.splitlines() if line.startswith("{")]
        return lines[-1] if lines else {}

    def calls_of(self, word, count):
        for _ in range(40):
            found = [line for line in self.calls.read_text().splitlines() if line.startswith(word)]
            if len(found) >= count:
                break
            time.sleep(0.05)
        return found


FAILURES = ("offline", "expired", "limit", "malformed")


def poller(bench, helper, count, failures):
    """GitHub and Vercel: record, announce once, and survive each failure."""
    server = bench.server
    state = bench.home / f".local/state/cortetsu/{helper.split('-')[1]}-seen.json"
    server.mode, server.items = "ok", 1
    first = bench.run(BIN / helper, "poll")
    assert first == {count: first[count], "announced": 0, "error": ""} and first[count] > 0, first
    before = state.read_text()
    for mode in failures:
        server.mode = mode
        answer = bench.run(BIN / helper, "poll")
        assert answer["error"] and answer["announced"] == 0, (mode, answer)
        assert state.read_text() == before, f"{mode} changed what was already announced"
    server.mode, server.items = "ok", 2
    again = bench.run(BIN / helper, "poll")
    assert again["error"] == "" and again["announced"] > 0, again
    assert len(bench.calls_of("notify", again["announced"])) == again["announced"]
    assert bench.run(BIN / helper, "poll")["announced"] == 0, "announced twice"
    assert all(method == "GET" for method, _, _ in server.seen), "a poll only reads"


def github(bench):
    poller(bench, "cortetsu-github", "unread", FAILURES)
    assert bench.server.seen[0][2] == "token sim-token-github" and any("page=2" in path for _, path, _ in bench.server.seen)


def vercel(bench, failure):
    poller(bench, "cortetsu-vercel", "failed", (failure,))


def arch_news(bench):
    log = bench.folder / "pacman.log"
    log.write_text("[2020-01-01T00:00:00+0000] [PACMAN] starting full system upgrade\n")
    command = (BIN / "cortetsu-arch-news", "--log", log)
    good = bench.run(*command)
    assert good["error"] == "" and good["news"][0]["title"] == "Intervención manual" and good["news"][0]["unread"], good
    for mode in ("offline", "limit", "malformed"):  # public feed: no session
        bench.server.mode = mode
        answer = bench.run(*command)
        assert answer["error"] and answer["news"] == [], (mode, answer)
    bench.server.mode = "ok"
    assert bench.run(*command) == good


def google_tasks(bench):
    cache = bench.home / ".cache/cortetsu/calendar-events.json"
    sync = ("cortetsu-calendar", "sync", "--tasks", "--force")

    def tasks():
        data = json.loads(cache.read_text())
        return data["tasksStatus"], [event["title"] for event in data["events"] if event.get("kind") == "task"]
    assert bench.run(*sync)["status"] == "ok" and tasks() == ("ok", ["Entregar informe"]), tasks()
    # Tasks fails alone: its state says why and the last tasks stay.
    for mode, status in (("limit", "error"), ("scope", "scope_missing"), ("disabled-api", "api_error")):
        bench.server.mode = mode
        assert bench.run(*sync)["status"] == "ok" and tasks() == (status, ["Entregar informe"]), (mode, tasks())
    # The whole sync fails: the cache is not touched.
    before = cache.read_text()
    for mode in ("offline", "malformed"):
        bench.server.mode = mode
        assert bench.run(*sync, code=3)["status"] == "error" and cache.read_text() == before, mode
    assert bench.secret.exists() and not bench.calls_of("open", 1), "only Google saying so ends the session"
    # Google ends the session: a new consent, for the read-only scopes alone.
    bench.server.mode = "expired"
    assert bench.run(*sync)["status"] == "ok" and tasks()[0] == "ok"
    asked = parse_qs(urlparse(bench.calls_of("open", 1)[0].split(" ", 1)[1]).query)
    assert sorted(scope.rsplit("/", 1)[1] for scope in asked["scope"][0].split()) == [
        "calendar.calendarlist.readonly", "calendar.events.readonly", "tasks.readonly"], asked
    assert bench.secret.read_text().strip() == "sim-refresh"
    assert json.loads((bench.home / ".config/cortetsu/calendar-auth.json").read_text())["expiredAt"] > 0
    assert all(method == "GET" or path == "/token" for method, path, _ in bench.server.seen), "a sync only reads"
    # Signing out says so only when the token is gone; with none stored
    # secret-tool exits 1 in silence, and that is signed out too.
    locked = bench.folder / "locked"
    locked.touch()
    assert bench.run("cortetsu-calendar", "disconnect", code=3)["status"] != "disconnected" and bench.secret.exists()
    locked.unlink()
    for _ in range(2):
        assert bench.run("cortetsu-calendar", "disconnect")["status"] == "disconnected" and not bench.secret.exists()


def wallhaven(bench):
    fondos = bench.home / "fondos"
    browse = ("cortetsu-orbital", "wallhaven", "browse", "--search")
    download = ("cortetsu-orbital", "wallhaven", "download", "gjxzk7", "--dir", fondos)
    bench.network()
    result = subprocess.run([*browse, "bosque"], env=bench.env, capture_output=True, text=True, timeout=30)
    page, thumb = (json.loads(line) for line in result.stdout.splitlines())
    assert page["event"] == "page" and len(page["items"]) == 1 and Path(thumb["path"]).read_bytes() == PNG, page
    assert all("purity=100" in path for _, path, _ in bench.server.seen if "search" in path) and not any(auth for *_, auth in bench.server.seen)
    # No account: there is no session to expire.
    for mode, code in (("offline", "offline"), ("limit", "busy"), ("malformed", "layout-changed")):
        bench.server.mode = mode
        assert bench.run(*browse, mode)["code"] == code, mode
        assert bench.run(*download)["code"] == code and not fondos.exists(), mode
    bench.server.mode = "ok"
    assert bench.run(*download)["event"] == "downloaded" and [path.read_bytes() for path in fondos.iterdir()] == [PNG]


def weather_wallpaper(bench):
    """The real shell services with the real curl; only the wallpaper is a double."""
    folder = bench.folder / "shell"
    INTEGRATIONS.build(folder)
    fakes = {name: body for name, body in INTEGRATIONS.FAKES.items() if name != "curl"}
    INTEGRATIONS.FAKES.clear()
    INTEGRATIONS.FAKES.update(fakes)
    os.environ.update({name: bench.env[name] for name in ("CURL_CA_BUNDLE",)})
    for mode, applied in (("ok", True), ("limit", False), ("malformed", False), ("offline", False)):
        bench.server.mode = mode
        bench.network()
        seen = INTEGRATIONS.run(folder, f"weather-{mode}", ["INT-PERS-03", "INT-INFO-01"])
        assert any(re.match("wallpaper .*/clima/despejado/", call) for call in seen["calls"]) == applied, (mode, seen["calls"])
        assert not seen["pending"], f"{mode}: a request was never released"
        assert "#integration-INT-PERS-03" in seen["ui"], f"{mode}: the rest of the shell keeps working"


def config_sync(bench):
    """No server: the bundle is a file. What can fail is the file."""
    preferences = bench.home / ".config/cortetsu/preferences.json"
    bundle, sync = bench.home / "bundle.json", BIN / "cortetsu-config-sync"
    preferences.write_text('{"schema":1,"enabledIntegrations":["INT-PERS-04"],"integrationsRevision":2,"reducedMotion":true}')
    before = preferences.read_text()
    bench.run(sync, "export", bundle)
    good = bundle.read_text()
    assert "sim-" not in good and "enabledIntegrations" not in good
    for text in (None, "<html>", "{}", good[: len(good) // 2], good.replace('"cortetsu-config"', '"otro"')):
        bundle.unlink(missing_ok=True) if text is None else bundle.write_text(text)
        assert subprocess.run([sync, "import", bundle], env=bench.env, capture_output=True).returncode != 0, text
        assert preferences.read_text() == before, text
    bundle.write_text(good.replace('"reducedMotion": true', '"reducedMotion": false').replace('"reducedMotion":true', '"reducedMotion":false'))
    bench.run(sync, "import", bundle)
    assert json.loads(preferences.read_text())["reducedMotion"] is False
    bench.run(sync, "restore")
    assert json.loads(preferences.read_text())["reducedMotion"] is True
    assert not bench.server.seen, "it never uses the network"


CASES = {"INT-DEV-01": (github, "gh"), "INT-DEV-02": (vercel, "vercel"), "INT-PROD-02": (google_tasks, None),
         "INT-DEV-04": (arch_news, "xmllint"), "INT-PERS-03": (weather_wallpaper, "quickshell"),
         "INT-PERS-04": (config_sync, None), "INT-PERS-01": (wallhaven, None)}

_spec = importlib.util.spec_from_file_location("integrations", Path(__file__).with_name("test-integrations-disabled.py"))
INTEGRATIONS = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(INTEGRATIONS)


def inside(native: Path, identifier: str, *failure: str) -> None:
    """One case, already in its own user, mount and network namespaces."""
    with tempfile.TemporaryDirectory(prefix="cortetsu-simulated-") as temporary:
        folder = Path(temporary)
        (folder / "hosts").touch()
        # Names come from that file alone: no resolver of the host is asked.
        (folder / "nsswitch").write_text("hosts: files\npasswd: files\ngroup: files\n")
        for name, target in (("hosts", "/etc/hosts"), ("nsswitch", "/etc/nsswitch.conf")):
            subprocess.run(["mount", "--bind", folder / name, target], check=True)
        subprocess.run(["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes", "-days", "2",
                        "-keyout", folder / "key.pem", "-out", folder / "cert.pem", "-subj", "/CN=simulado",
                        "-addext", "subjectAltName=" + ",".join(f"DNS:{host}" for host in HOSTS)], check=True, capture_output=True)
        bench = Bench(folder, native)
        CASES[identifier][0](bench, *failure)
        leaked = [secret for secret in SECRETS if secret in bench.transcript + bench.calls.read_text()]
        assert not leaked, f"credentials in the output: {leaked}"


def main() -> None:
    if len(sys.argv) > 1 and sys.argv[1] == "--inside":
        inside(Path(sys.argv[2]), *sys.argv[3:])
        return
    if len(sys.argv) < 2 or not (Path(sys.argv[1]) / "cortetsu-desktop-runtime").is_file():
        sys.exit("usage: test-integrations-simulated.py NATIVE_DIR [CASE ...]")
    native, failed, missing = Path(sys.argv[1]).resolve(), [], []
    running = {}
    for identifier in sys.argv[2:] or CASES:
        tool = CASES[identifier][1]
        if tool and not shutil.which(tool):
            missing.append(f"{identifier} (falta {tool})")
            continue
        # vercel retries for up to a minute: its failures run side by side.
        for failure in ([one] for one in FAILURES) if CASES[identifier][0] is vercel else ([],):
            running[identifier, *failure] = subprocess.Popen(
                ["unshare", "--user", "--map-root-user", "--net", "--mount", sys.executable, __file__, "--inside", str(native), identifier, *failure],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    for identifier, process in running.items():
        output = process.communicate(timeout=240)[0]
        if process.returncode:
            failed.append(f"{identifier}: {output[-3000:]}")
    if failed:
        sys.exit("\n\n".join(["FAIL: simulated integrations"] + failed))
    if missing:
        print("SIN COMPROBAR: " + ", ".join(missing))
    print(f"PASS: {len({one for one, *_ in running})} integrations work against their simulated service and survive its failures")


if __name__ == "__main__":
    main()
