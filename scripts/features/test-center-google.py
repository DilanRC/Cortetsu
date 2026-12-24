#!/usr/bin/env python3
"""`cortetsu-center calendar` and `tasks` against a simulated Google. It reuses
the bench of test-center-helper.py: a network namespace with no way out, a HOME
of its own, invented credentials, a fake keyring and a fake browser. No account
is touched and no request reaches Google.

Covered: every verb, no network (with and without a cached answer), an expired
session, a missing scope, a rate limit, a malformed answer, consent refused or
cut short, a plan that writes nothing, one application, a stale plan, undo, and
the integrations off (nothing is read, asked or connected).

Usage: test-center-google.py NATIVE_DIR [CASE ...]
"""
import datetime
import importlib.util
import io
import json
import os
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse

_spec = importlib.util.spec_from_file_location("helper", Path(__file__).with_name("test-center-helper.py"))
H = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(H)

ME = "prueba@example.invalid"
ZONE = "America/Mexico_City"
AUTH = "https://www.googleapis.com/auth/"
READ = [AUTH + "calendar.events.readonly", AUTH + "calendar.calendarlist.readonly"]
WRITE = [AUTH + "calendar.events.owned", AUTH + "tasks"]
EVERYTHING = READ + WRITE


def day(offset, hour=None, minute=0):
    """A date, or a time of that date in ZONE, `offset` days from today."""
    date = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(hours=6)).date() + datetime.timedelta(days=offset)
    return date.isoformat() if hour is None else f"{date.isoformat()}T{hour:02}:{minute:02}:00-06:00"


def timed(identifier, title, start, end, **more):
    return {"id": identifier, "status": "confirmed", "etag": f'"{identifier}-1"', "updated": "u1", "summary": title,
            "start": {"dateTime": start}, "end": {"dateTime": end}, "htmlLink": f"https://calendar.google.com/{identifier}"} | more


def stamp(days):
    return (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%S.000Z")


class Google(H.Server):
    def __init__(self, folder):
        super().__init__(folder)
        self.scopes, self.grant, self.revision, self.made = READ + [AUTH + "tasks.readonly"], None, 0, 0
        self.request, self.gone = ("GET", ""), set()
        self.events = {
            ME: [timed("cita", "Dentista\x1b[31m", day(1, 16), day(1, 17), location="Centro", description="una\nnota"),
                 timed("borrado", "Cancelado", day(1, 10), day(1, 11)) | {"status": "cancelled"},
                 {"id": "fiesta", "status": "confirmed", "summary": "Feriado", "start": {"date": day(1)}, "end": {"date": day(2)}}],
            "equipo": [timed("junta", "Junta", day(2, 9), day(2, 10))],
            "oculto": [timed("secreto", "No elegido", day(1, 8), day(1, 9))],
        }
        self.tasks = {"lista": [
            {"id": "t1", "title": "Entregar informe", "due": day(2) + "T00:00:00.000Z", "status": "needsAction", "position": "1",
             "notes": "ver https://github.com/o/r/issues/1.\notra línea", "updated": "1"},
            {"id": "sub", "title": "Parte uno", "status": "needsAction", "position": "0", "parent": "t1", "updated": "1"},
            {"id": "hecha", "title": "Hecha ayer", "status": "completed", "completed": stamp(1), "position": "2", "hidden": True},
            {"id": "vieja", "title": "Hecha hace un mes", "status": "completed", "completed": stamp(30), "position": "3", "hidden": True}],
            "otra": []}
        outer = self
        for server in (self.plain, self.tls):
            base = server.RequestHandlerClass

            class Handler(base):
                def do_GET(self, base=base):
                    outer.request = (self.command, self.headers.get("If-Match") or "")
                    base.do_GET(self)
                do_POST = do_PATCH = do_DELETE = do_GET

            server.RequestHandlerClass = Handler

    def body(self):
        return json.loads(self.writes[-1][2] or "{}")

    def answer(self, host, url, form):
        path, query = url.path, parse_qs(url.query)
        if path == "/token":
            if form.get("grant_type") == ["refresh_token"]:
                if self.mode == "expired":
                    return 400, {}, {"error": "invalid_grant"}
                return 200, {}, {"access_token": "sim-access", "scope": " ".join(self.scopes), "expires_in": 3600}
            self.scopes = self.grant if self.grant is not None else self.asked
            return 200, {}, {"access_token": "sim-access", "refresh_token": "sim-refresh-2", "scope": " ".join(self.scopes)}
        if self.mode == "limit":
            return 429, {}, {"error": {"code": 429, "errors": [{"reason": "rateLimitExceeded"}]}}
        if self.mode == "malformed":
            return 200, {"Content-Type": "text/html"}, "<html>mantenimiento</html>"
        if self.mode == "broken" and "/events" in path:
            return 500, {}, {"error": {"code": 500, "errors": [{"reason": "backendError"}]}}
        if self.mode == "scope":
            return 403, {}, {"error": {"code": 403, "errors": [{"reason": "insufficientPermissions"}]}}
        parts = [unquote(part) for part in path.split("/")[1:]]
        if parts[:2] == ["calendar", "v3"]:
            return self.calendar(parts[2:], query)
        if parts[:2] == ["tasks", "v1"]:
            return self.task_api(parts[2:], query)
        self.unknown.append(path)
        return 404, {}, {}

    def calendar(self, parts, query):
        method, match = self.request
        if parts == ["users", "me", "calendarList"]:
            if "pageToken" not in query:
                return 200, {}, {"kind": "calendar#calendarList", "nextPageToken": "dos", "items": [
                    {"id": ME, "summary": ME, "summaryOverride": "Personal", "primary": True, "accessRole": "owner", "backgroundColor": "#123456"}]}
            return 200, {}, {"kind": "calendar#calendarList", "items": [
                {"id": "equipo", "summary": "Equipo", "selected": True, "accessRole": "reader"},
                {"id": "oculto", "summary": "Oculto", "accessRole": "owner"}]}
        calendar, rest = parts[1], parts[3:]
        if calendar in self.gone:
            return 404, {}, {"error": {"code": 404, "errors": [{"reason": "notFound"}]}}
        events = self.events[calendar]
        if not rest and method == "GET":
            start = int(query.get("pageToken", ["0"])[0])
            page = {"kind": "calendar#events", "items": events[start:start + 2]}
            if start + 2 < len(events):
                page["nextPageToken"] = str(start + 2)
            return 200, {}, page
        if not rest and method == "POST":
            body = self.body()
            if any(e["id"] == body["id"] for e in events):
                return 409, {}, {"error": {"code": 409, "errors": [{"reason": "duplicate"}]}}
            self.made += 1
            events.append(body | {"status": "confirmed", "etag": '"n1"', "updated": "u1", "htmlLink": "https://calendar.google.com/n"})
            return 200, {}, events[-1]
        found = next((e for e in events if e["id"] == rest[0]), None)
        if found is None:
            return 404, {}, {"error": {"code": 404, "errors": [{"reason": "notFound"}]}}
        if method == "DELETE":
            if match and match != found.get("etag"):
                return 412, {}, {"error": {"code": 412}}
            found["status"] = "cancelled"
            return 204, {}, ""
        return 200, {}, found

    def task_api(self, parts, query):
        method, _ = self.request
        names = {"lista": "Mis tareas", "otra": "Otra"}
        if parts[:3] == ["users", "@me", "lists"]:
            if len(parts) == 3:
                return 200, {}, {"kind": "tasks#taskLists", "items": [{"id": k, "title": v} for k, v in names.items()]}
            identifier = "lista" if parts[3] == "@default" else parts[3]
            return 200, {}, {"kind": "tasks#taskList", "id": identifier, "title": names[identifier]}
        tasks = self.tasks[parts[1]]
        if len(parts) == 3 and method == "GET":
            open_only = query.get("showCompleted") == ["false"]
            found = [t for t in tasks if not t.get("deleted") and (t["status"] != "completed" if open_only else True)]
            # Google leaves `items` out of an empty page.
            return 200, {}, {"kind": "tasks#tasks"} | ({"items": found} if found else {})
        if len(parts) == 3:
            self.made += 1
            tasks.append(self.body() | {"id": f"n{self.made}", "status": "needsAction", "position": "9", "updated": "1"})
            return 200, {}, tasks[-1]
        found = next((t for t in tasks if t["id"] == parts[3]), None)
        if found is None:
            return 404, {}, {"error": {"code": 404}}
        if method == "PATCH":
            self.revision += 1
            found.update(self.body(), updated=f"r{self.revision}")
            found["completed"] = stamp(0) if found["status"] == "completed" else None
        if method == "DELETE":
            found["deleted"] = True
            return 204, {}, ""
        return 200, {}, found


H.SIM.Server = Google


class Bench(H.Bench):
    def __init__(self, folder, native):
        super().__init__(folder, native)
        self.env["TZ"] = ZONE
        config = self.home / ".config/cortetsu"
        self.auth, self.client = config / "calendar-auth.json", config / "calendar-client.json"
        self.cache = self.home / ".cache/cortetsu/center/google"
        self.locked = folder / "locked"
        secret_tool = folder / "bin/secret-tool"
        secret_tool.write_text(secret_tool.read_text().replace("#!/bin/sh\n", f'#!/bin/sh\necho secret-tool "$1" >> {self.launched}\n'))
        self.consent("?code=sim-code")
        self.preferences("INT-PROD-01", "INT-PROD-02")

    def consent(self, answer):
        """What the fake browser does with the consent page."""
        (self.folder / "consent.py").write_text(
            "import sys, urllib.request\nfrom urllib.parse import urlparse, parse_qs\n"
            "q = parse_qs(urlparse(sys.argv[1]).query)\n"
            f"urllib.request.urlopen(f\"{{q['redirect_uri'][0]}}{answer}&state={{q['state'][0]}}\", timeout=5)\n")

    def center(self, *words, **expected):
        # The server needs what the last consent page asked for.
        self.server.asked = self.asked() if words[:2] == ("calendar", "authorize") else READ
        return super().center(*words, **expected)

    def asked(self):
        opened = [line for line in self.calls.read_text().splitlines() if line.startswith("open ")]
        return parse_qs(urlparse(opened[-1][5:]).query)["scope"][0].split() if opened else []

    def opened(self):
        return len([line for line in self.calls.read_text().splitlines() if line.startswith("open ")])

    def authorize(self, *words, asked, **expected):
        # The browser runs while the helper waits: the server reads the URL then.
        server = self.server
        original = server.answer

        def answer(host, url, form):
            server.asked = self.asked()
            return original(host, url, form)

        server.answer = answer
        try:
            found = H.Bench.center(self, "calendar", "authorize", *words, **expected)
        finally:
            server.answer = original
        assert sorted(self.asked()) == sorted(asked), self.asked()
        return found

    def apply(self, *words):
        token = self.center(*words)["data"]["plan"]["token"]
        return self.center(*words, "--apply", token)["data"]

    def writes(self):
        return [(method, path.split("?")[0]) for method, path, _ in self.server.writes if path != "/token"]


def switched_off(bench):
    opened = H.watch_credentials(bench)
    bench.auth.write_text("{}")
    libc = H.ctypes.CDLL(None, use_errno=True)
    watch = libc.inotify_init1(os.O_NONBLOCK)
    for path in (bench.auth, bench.client):
        assert libc.inotify_add_watch(watch, os.fsencode(path), 0x20) >= 0

    def read_config():
        try:
            return bool(os.read(watch, 65536))
        except BlockingIOError:
            return False

    words = (("calendar", "status"), ("calendar", "authorize"), ("calendar", "authorize", "--write"), ("calendar", "logout"),
             ("calendar", "range", "--from", day(0), "--days", "7"), ("calendar", "slots", "--before", day(3, 12), "--minutes", "60"),
             ("calendar", "create", "--title", "x", "--date", day(1)), ("calendar", "delete", "cita", "--calendar", ME),
             ("tasks", "lists"), ("tasks", "add", "--title", "x"), ("tasks", "done", "t1", "--list", "lista"),
             ("tasks", "undone", "t1", "--list", "lista"), ("tasks", "delete", "t1", "--list", "lista"))
    for enabled in ((), ("INT-PROD-02",), ("INT-DEV-01",)):
        bench.preferences(*enabled)
        for one in words:
            off = bench.center(*one, code=4, error="disabled")
            assert off["error"]["next"]["action"] == "enable:INT-PROD-01", off
    bench.preferences("INT-PROD-01")
    off = bench.center("tasks", "lists", code=4, error="disabled")
    assert off["error"]["next"]["action"] == "enable:INT-PROD-02", off
    bench.preferences()
    # Reading a phrase has no switch, no session and no network.
    bench.server.mode = "offline"
    parsed = bench.center("calendar", "parse", "dentista mañana a las 4", "--now", "2026-12-31T10:00")["data"]
    assert (parsed["title"], parsed["start"]) == ("dentista", "2027-01-01T16:00:00-06:00"), parsed
    assert bench.launched.read_text() == "" and not bench.server.seen and not bench.opened()
    assert not (bench.home / ".cache/cortetsu").exists(), "nothing is written while off"
    assert not opened() and not read_config(), "a credential or session file was opened while off"


def phrases(bench):
    def read(text, now="2027-03-01T10:00"):
        return bench.center("calendar", "parse", text, "--now", now)["data"]

    assert read("")["title"] == "" and read("")["date"] is None
    assert read("- comprar pan")["title"] == "comprar pan"
    assert read("x mañana", "2028-02-28T10:00")["date"] == "2028-02-29"
    assert read("x mañana", "2027-02-28T10:00")["date"] == "2027-03-01"
    # Clocks change: Madrid skips 02:00-03:00 on 28 March 2027.
    bench.env["TZ"] = "Europe/Madrid"
    spring = read("x 28/3 a las 02:30")
    assert spring["start"] == "2027-03-28T03:30:00+02:00", spring
    across = read("x 28/3 de 01:00 a 04:00")
    assert (across["start"], across["end"]) == ("2027-03-28T01:00:00+01:00", "2027-03-28T04:00:00+02:00"), across
    autumn = read("x 31/10 a las 02:30", "2027-10-01T10:00")
    assert autumn["start"] == "2027-10-31T02:30:00+02:00" and autumn["end"] == "2027-10-31T02:30:00+01:00", autumn
    bench.env["TZ"] = ZONE
    for words in (("parse", "x", "--now", "ayer"), ("parse", "x" * 501)):
        bench.center("calendar", *words, code=2, error="failed")
    assert not bench.server.seen and bench.launched.read_text() == ""


def read_all(bench):
    status = bench.center("calendar", "status")["data"]
    assert status == {"signedIn": True, "account": None, "canWrite": False, "canReadTasks": False, "canWriteTasks": False}, status
    assert not bench.server.seen, "status asks nothing"
    found = bench.center("calendar", "range", "--from", day(0), "--days", "7")["data"]
    assert [(c["id"], c["name"], c["primary"], c["writable"], c["selected"]) for c in found["calendars"]] == [
        (ME, "Personal", True, True, True), ("equipo", "Equipo", False, False, True), ("oculto", "Oculto", False, True, False)], found
    assert [e["id"] for e in found["events"]] == ["fiesta", "cita", "junta"], found["events"]
    assert not found["truncated"] and found["skipped"] == []
    # The first reading keeps Google's choice, so hiding one leaves the others.
    bench.run("cortetsu-calendar", "set-selection", "equipo", "false")
    left = bench.center("calendar", "range", "--from", day(0), "--days", "7")["data"]["calendars"]
    assert [c["id"] for c in left if c["selected"]] == [ME], left
    bench.run("cortetsu-calendar", "set-selection", "equipo", "true")
    holiday, cita, junta = found["events"]
    assert holiday["allDay"] and holiday["end"] == day(2), holiday
    assert cita["title"] == "Dentista" and cita["description"] == "una\nnota" and cita["writable"] and not junta["writable"], cita
    assert cita["color"] == "#123456" and cita["ref"] == {"section": "calendar", "view": "event", "id": "cita",
                                                          "calendarId": ME, "date": day(1)}, cita
    asked = [path for _, path, _ in bench.server.seen if "/events" in path]
    assert any("pageToken=2" in p for p in asked) and all("singleEvents=true" in p for p in asked), asked
    assert not any("oculto" in p for p in asked)
    printed = bench.run("cortetsu-calendar", "status")
    assert printed["status"] == "ready" and ME not in json.dumps(printed) and "scopes" not in printed["auth"], printed
    status = bench.center("calendar", "status")["data"]
    assert status["account"] == ME and status["canReadTasks"] and not status["canWrite"], status
    lists = bench.center("tasks", "lists")["data"]
    mine, other = lists["lists"]
    assert [t["id"] for t in mine["tasks"]] == ["t1", "sub", "hecha"] and other["tasks"] == [], mine
    first, sub, done = mine["tasks"]
    assert first["due"] == day(2) and first["link"] == "https://github.com/o/r/issues/1" and "\n" in first["notes"], first
    assert sub["parent"] == "t1" and sub["due"] is None and done["done"] and done["completedAt"], (sub, done)
    assert first["ref"] == {"section": "tasks", "view": "task", "id": "t1", "listId": "lista"}
    table = bench.raw("tasks", "lists")
    assert table.returncode == 0 and "Listas (2)" in table.stdout and "Entregar informe" in table.stdout, table.stdout
    assert not bench.writes() and not bench.opened(), "a read writes nothing and opens no browser"
    assert "sim-" not in bench.auth.read_text()
    for words in (("range", "--from", day(0)), ("range", "--from", day(0), "--days", "43"), ("range", "--from", "1/2", "--days", "1"),
                  ("slots", "--before", day(1, 9)), ("slots", "--before", day(1, 9), "--minutes", "9", "--from-hour", "9", "--to-hour", "9"),
                  ("create", "--title", "x"), ("create", "--title", "x", "--start", day(1, 9)), ("delete", "..", "--calendar", ME),
                  ("delete", "cita"), ("nada",)):
        bench.center("calendar", *words, code=2, error="failed")
    for words in (("add",), ("add", "--title", "x", "--due", "mañana"), ("done", "t1"), ("nada",)):
        bench.center("tasks", *words, code=2, error="failed")
    assert bench.raw("tasks", "lists", "--apply", "x").returncode == 2


def failures(bench):
    bench.server.scopes = READ + [AUTH + "tasks.readonly"]
    for words, never in ((("calendar", "range", "--from", day(0), "--days", "7"), ("calendar", "range", "--from", day(9), "--days", "1")),
                         (("tasks", "lists"), None)):
        good = bench.center(*words)
        assert bench.cache.stat().st_mode & 0o777 == 0o700 and all(f.stat().st_mode & 0o777 == 0o600 for f in bench.cache.iterdir())
        time.sleep(1.1)
        bench.server.mode = "offline"
        stale = bench.center(*words, error="offline")
        assert stale["stale"] and stale["data"] == good["data"] and stale["fetchedAt"] == good["fetchedAt"], stale
        if never:
            empty = bench.center(*never, code=1, error="offline")
            assert empty["data"] == {} and not empty["stale"]
        for mode, code, action in (("expired", "auth_required", "authorize:read"), ("limit", "rate_limited", "retry"),
                                   ("malformed", "bad_response", "retry"), ("scope", "scope_missing", "authorize:read")):
            bench.server.mode = mode
            failed = bench.center(*words, code=1, error=code)
            assert failed["data"] == {} and failed["error"]["next"]["action"] == action, (mode, failed)
        bench.server.mode = "ok"
        assert bench.center(*words)["data"] == good["data"]
    # Google down for every calendar is a failure, never an empty week saved.
    week = ("calendar", "range", "--from", day(0), "--days", "7")
    good = bench.center(*week)["data"]
    bench.server.mode = "broken"
    bench.center(*week, code=1, error="failed")
    bench.server.mode = "offline"
    assert bench.center(*week, error="offline")["data"] == good
    bench.server.mode = "ok"
    assert bench.secret.read_text() == "sim-refresh" and not bench.opened(), "a failed read keeps the session"
    # One calendar gone does not hide the rest; for free time it must.
    bench.server.gone = {"equipo"}
    found = bench.center("calendar", "range", "--from", day(0), "--days", "7")["data"]
    assert [s["id"] for s in found["skipped"]] == ["equipo"] and len(found["events"]) == 2, found
    bench.center("calendar", "slots", "--before", day(3, 12), "--minutes", "60", code=1, error="not_found")
    # Without the Tasks scope: said before asking Google for anything.
    bench.server.scopes = READ
    seen = len([1 for _, path, _ in bench.server.seen if "/tasks/" in path])
    missing = bench.center("tasks", "lists", code=1, error="scope_missing")
    assert missing["error"]["next"]["action"] == "authorize:read"
    assert len([1 for _, path, _ in bench.server.seen if "/tasks/" in path]) == seen
    # Expired: status says signed out until the next consent.
    bench.server.mode = "expired"
    bench.center("calendar", "range", "--from", day(0), "--days", "1", code=1, error="auth_required")
    assert bench.center("calendar", "status")["data"]["signedIn"] is False


def session(bench):
    bench.secret.unlink()
    assert bench.center("calendar", "status")["data"] == {
        "signedIn": False, "account": None, "canWrite": False, "canReadTasks": False, "canWriteTasks": False}
    for words in (("range", "--from", day(0), "--days", "1"), ("create", "--title", "x", "--date", day(1))):
        out = bench.center("calendar", *words, code=1, error="auth_required")
        assert out["error"]["next"]["action"] == "authorize:read", out
    assert not bench.opened() and not bench.server.seen, "only authorize opens a browser"
    client = bench.client.read_text()
    bench.client.unlink()
    none = bench.center("calendar", "authorize", code=1, error="auth_required")
    assert none["error"]["next"]["action"].startswith("url:") and not bench.opened(), none
    bench.client.write_text(client)
    # Reading only; Tasks' permission only while Tasks is on.
    bench.preferences("INT-PROD-01")
    status = bench.authorize(asked=READ)["data"]
    assert status["signedIn"] and status["account"] == ME and not status["canWrite"] and not status["canReadTasks"], status
    bench.preferences("INT-PROD-01", "INT-PROD-02")
    status = bench.authorize(asked=READ + [AUTH + "tasks.readonly"])["data"]
    assert status["canReadTasks"] and not status["canWrite"] and not status["canWriteTasks"], status
    bench.center("calendar", "range", "--from", day(0), "--days", "1")
    for words in (("calendar", "create", "--title", "x", "--date", day(1)), ("tasks", "add", "--title", "x")):
        refused = bench.center(*words, code=1, error="scope_missing")
        assert refused["error"]["next"]["action"] == "authorize:write", refused
    assert not bench.writes()
    # Widening that fails leaves the session as it was.
    bench.secret.write_text("sim-refresh")
    before = bench.auth.read_text()
    wanted = READ + [AUTH + "calendar.events.owned", AUTH + "tasks"]
    bench.consent("?error=access_denied")
    bench.authorize("--write", asked=wanted, code=1, error="failed")
    bench.consent("?code=sim-code")
    no_list = [AUTH + "calendar.events.readonly", AUTH + "calendar.events.owned", AUTH + "tasks"]
    for grant in ([AUTH + "tasks"], no_list, READ + [AUTH + "calendar.events.owned"]):
        bench.server.grant = grant
        kept = bench.authorize("--write", asked=wanted, code=1, error="scope_missing")
        assert kept["error"]["next"]["action"] == "authorize:write", kept
        bench.server.scopes = READ + [AUTH + "tasks.readonly"]
    assert bench.secret.read_text() == "sim-refresh" and bench.auth.read_text() == before
    bench.center("calendar", "range", "--from", day(0), "--days", "1")
    bench.server.grant = None
    status = bench.authorize("--write", asked=wanted)["data"]
    assert status["canWrite"] and status["canWriteTasks"] and status["canReadTasks"], status
    assert bench.secret.read_text() == "sim-refresh-2"
    assert bench.cache.exists() is False, "a new sign-in forgets the answers of the last one"
    # Signing out says so only when the token is gone.
    bench.center("calendar", "range", "--from", day(0), "--days", "1")
    bench.locked.touch()
    bench.center("calendar", "logout", code=1, error="failed")
    assert bench.secret.exists() and bench.cache.exists()
    bench.locked.unlink()
    for _ in range(2):
        out = bench.center("calendar", "logout")["data"]
        assert out["signedIn"] is False and out["account"] is None and not out["canWrite"], out
    assert not bench.secret.exists() and not bench.cache.exists()


def event_write(bench):
    bench.server.scopes = EVERYTHING
    create = ("calendar", "create", "--title", "Estudiar redes", "--start", day(2, 15), "--end", day(2, 17), "--location", "Biblioteca")
    plan = bench.center(*create)["data"]["plan"]
    assert plan["account"] == ME and plan["target"] == "Personal" and "de 15:00 a 17:00" in plan["steps"][0], plan
    assert plan["undo"]["args"][:2] == ["calendar", "delete"] and not bench.writes(), "a plan writes nothing"
    applied = bench.center(*create, "--apply", plan["token"])["data"]
    result = applied["result"]
    assert applied["applied"] and result["title"] == "Estudiar redes" and plan["undo"]["args"][2] == result["id"], applied
    assert bench.server.made == 1 and bench.server.body()["id"] == result["id"]
    # The same token again creates nothing.
    again = bench.center(*create, "--apply", plan["token"], code=1, error="plan_stale")["data"]["plan"]
    assert again["undo"] is None and any("ya existe" in step for step in again["steps"]), again
    assert bench.center(*create, "--apply", again["token"])["data"]["result"]["id"] == result["id"]
    assert bench.server.made == 1
    # Undo, then ask for the same once more: Google never frees an id.
    undo = plan["undo"]["args"]
    removal = bench.center(*undo)["data"]["plan"]
    assert removal["undo"] is None and "No se puede deshacer" in removal["steps"][-1] and bench.server.made == 1, removal
    assert bench.center(*undo, "--apply", removal["token"])["data"]["result"] == {"deleted": True}
    bench.center(*undo, "--apply", removal["token"], code=1, error="not_found")
    second = bench.apply(*create)["result"]
    assert second["id"] == result["id"] + "1" and bench.server.made == 2, second
    # What changed since the plan voids it.
    removal = bench.center("calendar", "delete", "cita", "--calendar", ME)["data"]["plan"]
    bench.server.events[ME][0]["etag"] = '"cita-2"'
    writes = len(bench.writes())
    stale = bench.center("calendar", "delete", "cita", "--calendar", ME, "--apply", removal["token"], code=1, error="plan_stale")
    assert len(bench.writes()) == writes and stale["data"]["plan"]["token"] != removal["token"]
    whole = ("calendar", "create", "--title", "Feria", "--date", day(5))
    plan = bench.center(*whole)["data"]["plan"]
    assert "todo el día" in plan["steps"][0], plan
    feria = bench.center(*whole, "--apply", plan["token"])["data"]["result"]
    assert feria["allDay"] and (feria["start"], feria["end"]) == (day(5), day(6)), feria
    bench.center("calendar", "create", "--title", "x", "--date", day(1), "--calendar", "equipo", code=1, error="failed")
    bench.center("calendar", "create", "--title", "x", "--date", day(1), "--calendar", "no", code=1, error="not_found")
    bench.center("calendar", "delete", "nada", "--calendar", ME, code=1, error="not_found")
    for mode, code in (("offline", "offline"), ("limit", "rate_limited"), ("malformed", "bad_response"), ("scope", "scope_missing")):
        bench.server.mode = mode
        bench.center(*whole, code=1, error=code)


def task_write(bench):
    bench.server.scopes = EVERYTHING
    add = ("tasks", "add", "--title", "Leer capítulo", "--due", day(3), "--notes", "https://example.invalid/a")
    plan = bench.center(*add)["data"]["plan"]
    assert plan["account"] == ME and plan["target"] == "Mis tareas" and plan["undo"] is None and not bench.writes(), plan
    applied = bench.center(*add, "--apply", plan["token"])["data"]
    result, undo = applied["result"], applied["plan"]["undo"]
    assert result["title"] == "Leer capítulo" and result["due"] == day(3) and "undo" not in result, applied
    assert undo["args"] == ["tasks", "delete", result["id"], "--list", "lista"], undo
    again = bench.center(*add, "--apply", plan["token"], code=1, error="plan_stale")["data"]["plan"]
    assert any("ya está pendiente" in step for step in again["steps"]), again
    assert bench.center(*add, "--apply", again["token"])["data"]["result"]["id"] == result["id"] and bench.server.made == 1
    assert bench.center("tasks", "add", "--title", "-Werror rompe todo")["data"]["plan"]["title"] == "Añadir «-Werror rompe todo»"
    # Two applications of one plan at once still create one.
    twice = ("tasks", "add", "--title", "Una sola vez")
    token = bench.center(*twice)["data"]["plan"]["token"]
    both = [subprocess.Popen([str(bench.native), "cortetsu-center", *twice, "--apply", token, "--json"], env=bench.env,
                             stdout=subprocess.PIPE, text=True) for _ in range(2)]
    answers = [json.loads(p.communicate(timeout=30)[0]) for p in both]
    assert sorted(a["ok"] for a in answers) == [False, True] and bench.server.made == 2, answers
    done = ("tasks", "done", "t1", "--list", "lista")
    marked = bench.apply(*done)
    assert marked["result"]["done"] and marked["plan"]["undo"]["args"][1] == "undone", marked
    nothing = bench.center(*done)["data"]["plan"]
    writes = len(bench.writes())
    assert nothing["undo"] is None and bench.center(*done, "--apply", nothing["token"])["data"]["result"]["done"]
    assert len(bench.writes()) == writes
    reopened = bench.apply(*marked["plan"]["undo"]["args"])
    assert not reopened["result"]["done"] and reopened["result"]["completedAt"] is None, reopened
    removal = bench.center("tasks", "delete", "t1", "--list", "lista")["data"]["plan"]
    assert removal["undo"] is None and any("subtarea" in step for step in removal["steps"]), removal
    bench.server.tasks["lista"][0]["updated"] = "otro"
    stale = bench.center("tasks", "delete", "t1", "--list", "lista", "--apply", removal["token"], code=1, error="plan_stale")
    gone = bench.center("tasks", "delete", "t1", "--list", "lista", "--apply", stale["data"]["plan"]["token"])["data"]
    assert gone["result"] == {"deleted": True}
    bench.center("tasks", "done", "t1", "--list", "lista", code=1, error="not_found")
    bench.apply(*undo["args"])
    assert [m for m, _ in bench.writes()] == ["POST", "POST", "PATCH", "PATCH", "DELETE", "DELETE"], bench.writes()


def slots(bench):
    bench.server.events = {ME: [timed("a", "Ocupado", day(1, 0), day(1, 12)), timed("b", "Solapado", day(1, 11), day(1, 13)),
                                timed("libre", "Libre", day(1, 13), day(1, 14), transparency="transparent"),
                                {"id": "d", "status": "confirmed", "start": {"date": day(1)}, "end": {"date": day(2)}},
                                timed("c", "Tarde", day(2, 8), day(2, 22))], "equipo": [], "oculto": []}
    words = ("calendar", "slots", "--before", day(2, 23), "--minutes", "90")
    found = bench.center(*words)["data"]["slots"]
    tomorrow = [s for s in found if s["start"] >= day(1, 0)]
    assert tomorrow == [{"start": day(1, 13), "end": day(1, 14, 30)}], found
    assert len(found) <= 2 and all(s["start"][14:16] in ("00", "15", "30", "45") for s in found), found
    assert bench.center("calendar", "slots", "--before", day(-1, 12), "--minutes", "30")["data"]["slots"] == []
    assert not bench.writes() and not bench.cache.exists(), "free time is never served from a cache"
    bench.server.mode = "offline"
    bench.center(*words, code=1, error="offline")


CASES = {"apagada": (switched_off,), "parse": (phrases,), "read": (read_all,), "failures": (failures,), "session": (session,),
         "event-write": (event_write,), "task-write": (task_write,), "slots": (slots,)}
H.CASES, H.Bench = CASES, Bench

if __name__ == "__main__":
    H.main(__file__, lambda name: "", "Google Calendar and Tasks")
