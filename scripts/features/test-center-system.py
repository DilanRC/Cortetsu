#!/usr/bin/env python3
"""`cortetsu-center` for this machine: github clones, tailscale, warp, aur,
security, news and updates. It reuses the bench of test-center-helper.py: a
network namespace with no way out and a HOME of its own. tailscale, warp-cli,
pacman, yay and cortetsu-system-update are doubles (tailscaled and warp-svc
listen on unix sockets, which a network namespace does not cut, so theirs are
hidden too); git, cortetsu-arch-news and cortetsu-system-updates are the real
ones against simulated AUR and archlinux.org.

Covered: every verb, no network (with and without a cached answer), a malformed
answer, a rate limit, a missing program, a plan that writes nothing, one
application, a stale plan, undo, and the integrations off (no process, no
connection).

Usage: test-center-system.py NATIVE_DIR [CASE ...]
"""
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import parse_qs, unquote

_spec = importlib.util.spec_from_file_location("helper", Path(__file__).with_name("test-center-helper.py"))
H = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(H)

REPO = H.SIM.REPO
NOW = time.strftime("%a, %d %b %Y %H:%M:%S +0000", time.gmtime())
NEWS = f"""<?xml version="1.0"?><rss version="2.0"><channel><title>t</title>
<item><title>openssl needs manual steps\u202e</title><link>https://archlinux.org/news/openssl/</link><pubDate>{NOW}</pubDate>
<description>&lt;p&gt;Run &lt;code&gt;pacman -Qi gcc-libs&lt;/code&gt; &amp;amp; make sure which file.&lt;/p&gt;</description></item>
<item><title>Old</title><link>https://archlinux.org/news/old/</link><pubDate>Tue, 01 Dec 2020 10:00:00 +0000</pubDate>
<description>&lt;p&gt;Nothing.&lt;/p&gt;</description></item></channel></rss>"""
INSTALLED = {"openssl": "1:3.0-1", "gcc-libs": "15.1-1", "make": "4.4-1", "file": "5.4-1", "which": "2.2-1", "yay": "12.0-1",
             "propio": "1.0-1"}
FOREIGN = ["yay", "propio"]


def aur_package(name, votes=5, **more):
    return {"Name": name, "Version": "13.0-1", "Description": "demo\x1b]0;x\x07", "NumVotes": votes, "Popularity": votes / 10,
            "Maintainer": "ana", "OutOfDate": None, "LastModified": 1700000000 + votes} | more


def advisory(identifier, name, severity="High", status="Vulnerable", installed="1:3.0-1", fixed="3.1-1", affected=None):
    package = {"name": name, "installed": installed, "upgradeable": installed is not None and bool(fixed)}
    if affected is not None:
        package["affected"] = affected
    return {"avg": identifier, "severity": severity, "status": status, "type": "arbitrary code execution", "affected": "3.0-1",
            "fixed": fixed, "packages": [package], "cves": [{"id": "CVE-2026-1000", "summary": ""}]}


def report(*groups, **more):
    return {"advisories": list(groups), "checked_ms": 1700000000000, "stale": False, "error": "", "reason": ""} | more


HELPER = {
    "advisories": report(advisory("AVG-1", "openssl")),
    "advisories --all": report(advisory("AVG-1", "openssl", affected=True),
                               advisory("AVG-2", "otro", "Low", "Fixed", None, "", affected=False)),
    "cve CVE-2026-1000": {"error": "", "record": {
        "id": "CVE-2026-1000", "summary": "Overflow", "details": "linea uno\nlinea dos\x1b[31m", "published": "2026-01-01T00:00:00Z",
        "modified": "2026-01-02T00:00:00Z", "aliases": ["GHSA-x"],
        "references": [{"url": "https://example.invalid/a"}, {"url": "file:///etc/passwd"}]}},
    "cve CVE-2026-2000": {"error": "api.osv.dev: curl: (22) The requested URL returned error: 404", "record": None},
    "plan": {"error": "", "download": 1, "packages": [
        {"name": "openssl", "from": "1:3.0-1", "to": "1:3.1-1", "size": 1, "repo": "core"},
        {"name": "gcc-libs", "from": "15.1-1", "to": "16.1-1", "size": 1, "repo": "core"},
        {"name": "file", "from": "5.4-1", "to": "5.5-1", "size": 1, "repo": "extra"}]},
}


def tailnet(state="Running"):
    def machine(identifier, name, user=1, **more):
        return {"ID": identifier, "HostName": name, "DNSName": f"{name}.red.example.invalid.", "OS": "linux\x1b[31m", "UserID": user,
                "TailscaleIPs": ["100.64.0.%d" % len(name)], "Online": True, "LastSeen": "0001-01-01T00:00:00Z", "Active": False,
                "ExitNode": False, "ExitNodeOption": False, "Relay": "mia"} | more

    return {"BackendState": state, "CurrentTailnet": {"Name": "prueba.example.invalid"},
            "User": {"1": {"LoginName": "prueba@example.invalid"}}, "Self": machine("n1", "equipo"),
            "Peer": {"k1": machine("n2", "servidor", ExitNodeOption=True),
                     "k2": machine("n3", "apagado", Online=False, LastSeen="2026-01-01T00:00:00Z")}}


FAKE = r'''#!/usr/bin/python3
import json, sys
from pathlib import Path
folder = Path("@FOLDER@")
tool, args = Path(sys.argv[0]).name, sys.argv[1:]
line = " ".join([tool, *args])
with open(folder / "launched.log", "a") as log:
    log.write(line + "\n")
state = json.loads((folder / "state.json").read_text())
def save():
    (folder / "state.json").write_text(json.dumps(state))
def wrote():
    with open(folder / "writes.log", "a") as log:
        log.write(line + "\n")
def leave(code, out="", err=""):
    sys.stdout.write(out)
    sys.stderr.write(err)
    sys.exit(code)
if tool == "tailscale":
    mode, net = state.get("ts_mode", "ok"), state["tailnet"]
    if mode == "daemon":
        leave(1, err="failed to connect to local tailscaled; it doesn't appear to be running\n")
    if mode == "garbage":
        leave(0, "<html>")
    if args == ["status", "--json"]:
        leave(0, json.dumps(net))
    if args[0] == "ping":
        if mode == "silent":
            leave(1, 'ping "%s" timed out\n' % args[-1])
        leave(0, "pong from x (%s) via DERP(mia) in 45ms\n" % args[-1])
    if args in (["up"], ["down"]):
        wrote()
        if mode == "denied":
            leave(1, err="Access denied: prefs write access denied\n")
        net["BackendState"] = "Running" if args == ["up"] else "Stopped"
        save()
        leave(0)
elif tool == "warp-cli":
    mode, warp = state.get("warp_mode", "ok"), state["warp"]
    if mode == "daemon":
        leave(1, err="Error communicating with daemon\n")
    if mode == "terms":
        leave(1, "You must accept the Terms of Service\n")
    if mode == "garbage":
        leave(0, "???\n")
    if args == ["registration", "show"]:
        if not warp["registered"]:
            leave(1, err="Error: Missing registration. Try running: \"warp-cli registration new\"\n")
        leave(0, "Account type: Free\nDevice ID: sim-device\nAccount ID: sim-account\n")
    if args == ["status"]:
        if not warp["registered"]:
            leave(1, err="Error: Missing registration\n")
        leave(0, "Status update: %s\n" % ("Connected\nNetwork: healthy" if warp["connected"] else "Disconnected. Reason: Manual"))
    if args == ["settings"]:
        leave(0, "Merged configuration:\n(user set)\tMode: %s\n" % warp["mode"])
    if args in (["connect"], ["disconnect"]) or args[0] == "mode":
        wrote()
        if args[0] == "mode":
            warp["mode"] = {"warp": "Warp", "doh": "DnsOverHttps", "warp+doh": "WarpWithDnsOverHttps"}[args[1]]
        else:
            warp["connected"] = args == ["connect"]
        save()
        leave(0, "Success\n")
elif tool == "pacman":
    names = @FOREIGN@ if args == ["-Qm"] else list(@INSTALLED@)
    leave(0, "".join("%s %s\n" % (n, @INSTALLED@[n]) for n in names))
elif tool == "yay":
    if state.get("yay_mode") == "offline":
        leave(1, err="request failed: could not resolve host\n")
    leave(0, "yay 12.0-1 -> 13.0-1\n")
elif tool == "cortetsu-system-update":
    key = " ".join(args)
    if key in state["helper"]:
        leave(0, json.dumps(state["helper"][key]))
leave(2, err="unexpected: " + line + "\n")
'''


class Server(H.Server):
    def answer(self, host, url, form):
        path, query = url.path, parse_qs(url.query)
        if not (path.startswith("/rpc/v5/") or host.startswith("archlinux.org")):
            return super().answer(host, url, form)
        if self.mode == "limit":
            return 429, {}, {"error": "rate limit"}
        if self.mode == "malformed":
            return 200, {"Content-Type": "text/html"}, "<html>mantenimiento"
        if host.startswith("archlinux.org"):
            return 200, {"Content-Type": "application/rss+xml"}, NEWS
        if path.startswith("/rpc/v5/search/"):
            term = unquote(path.rsplit("/", 1)[1])
            if term == "todo":
                return 200, {}, {"type": "error", "error": "Too many package results.", "results": []}
            found = [aur_package("yay", 9), aur_package("yay-bin", 20, OutOfDate=1700000000, Maintainer=None)]
            return 200, {}, {"type": "search", "resultcount": len(found), "results": found}
        if path == "/rpc/v5/info":
            found = [aur_package(n, URL="https://example.invalid", License=["MIT"], Depends=["git"], FirstSubmitted=1600000000)
                     for n in query["arg[]"] if n != "propio" and n != "nada"]
            return 200, {}, {"type": "multiinfo", "resultcount": len(found), "results": found}
        self.unknown.append(path)
        return 404, {}, {}


H.SIM.Server = Server


class Bench(H.Bench):
    def __init__(self, folder, native):
        super().__init__(folder, native)
        for socket in ("/run/tailscale", "/run/cloudflare-warp"):
            if os.path.isdir(socket):
                subprocess.run(["mount", "-t", "tmpfs", "tmpfs", socket], check=True)
        tools = folder / "bin"
        self.writes_log = folder / "writes.log"
        self.writes_log.touch()
        self.state = {"tailnet": tailnet(), "warp": {"registered": True, "connected": False, "mode": "Warp"}, "helper": HELPER}
        self.save()
        fake = (FAKE.replace("@FOLDER@", str(folder)).replace("@INSTALLED@", repr(INSTALLED)).replace("@FOREIGN@", repr(FOREIGN)))
        for tool in ("tailscale", "warp-cli", "pacman", "yay", "cortetsu-system-update"):
            (tools / tool).write_text(fake)
            (tools / tool).chmod(0o755)
        (folder / "pacman.log").write_text("[2025-01-01T00:00:00+0000] [PACMAN] starting full system upgrade\n")
        for name, extra in (("cortetsu-arch-news", f"--log {folder}/pacman.log"), ("cortetsu-system-updates", "")):
            (tools / name).write_text(f'#!/bin/sh\necho {name} "$@" >> {self.launched}\n'
                                      f'exec bash {REPO}/cortetsu/bin/{name} "$@" {extra}\n')
            (tools / name).chmod(0o755)
        self.env["CORTETSU_AUR_RPC"] = "http://127.0.0.1:8080"
        self.env["XDG_RUNTIME_DIR"] = str(folder)
        self.preferences(*ON)

    def save(self):
        (self.folder / "state.json").write_text(json.dumps(self.state))

    def set(self, **values):
        self.state = json.loads((self.folder / "state.json").read_text()) | values
        self.save()

    def writes(self):
        return self.writes_log.read_text().splitlines()

    def ran(self):
        return self.launched.read_text().splitlines()

    def apply(self, *words):
        token = self.center(*words)["data"]["plan"]["token"]
        return self.center(*words, "--apply", token)["data"]

    def absent(self, *words):
        """With no program to be found, neither ours nor the machine's."""
        path = self.env["PATH"]
        (self.folder / "empty").mkdir(exist_ok=True)
        self.env["PATH"] = str(self.folder / "empty")
        try:
            return self.center(*words, code=1, error="missing_tool")["error"]["next"]["action"]
        finally:
            self.env["PATH"] = path


ON = ("INT-DEV-01", "INT-DEV-03", "INT-DEV-04", "INT-DEV-05", "INT-DEV-06", "INT-DEV-07", "INT-DISP-05")
OFF = (("github", "clones", "o/r"), ("tailscale", "status"), ("tailscale", "ping", "equipo"), ("tailscale", "connect"),
       ("tailscale", "disconnect"), ("warp", "status"), ("warp", "connect"), ("warp", "mode", "doh"), ("aur", "search", "yay"),
       ("aur", "installed"), ("aur", "info", "yay"), ("security", "list"), ("security", "cve", "CVE-2026-1000"), ("news", "list"))


def switched_off(bench):
    for enabled in ((), ("INT-PROD-01", "INT-DEV-06")):
        bench.preferences(*enabled)
        for one in OFF:
            off = bench.center(*one, code=4, error="disabled")
            assert off["error"]["next"]["action"].startswith("enable:INT-D"), off
    assert not bench.ran() and not bench.server.seen and not (bench.home / ".cache/cortetsu").exists(), bench.ran()
    # The OSV detail has its own switch.
    bench.preferences("INT-DEV-07")
    off = bench.center("security", "cve", "CVE-2026-1000", code=4, error="disabled")
    assert off["error"]["next"]["action"] == "enable:INT-DEV-06" and not bench.ran(), off
    # updates has none: only the repositories are read, the rest is named.
    bench.preferences()
    risk = bench.center("updates", "risk")["data"]
    assert risk["skipped"] == ["INT-DEV-05", "INT-DEV-07", "INT-DEV-06", "INT-DEV-04"] and risk["failed"] == [], risk
    assert bench.ran() == ["cortetsu-system-update plan"] and not bench.server.seen, bench.ran()
    assert all(u["advisories"] == u["cves"] == u["news"] == [] for u in risk["updates"]), risk


def clones(bench):
    bare = bench.home / "bare.git"
    (bench.home / ".gitconfig").write_text(f'[init]\n defaultBranch = main\n[url "{bare}"]\n insteadOf = corto:o/r\n')

    def make(path, origin):
        subprocess.run(["git", "init", "-q", path], env=bench.env, check=True)
        subprocess.run(["git", "-C", path, "-c", "user.name=p", "-c", "user.email=p@example.invalid", "commit", "-q",
                        "--allow-empty", "-m", "uno"], env=bench.env, check=True)
        subprocess.run(["git", "-C", path, "remote", "add", "origin", origin], env=bench.env, check=True)
        return path

    first = make(bench.home / "Documentos/GitHub/r", "git@github.com:O/R.git")
    make(bench.home / "src/otro", "https://github.com/x/y")
    make(bench.home / "code/gitlab", "git@gitlab.com:o/r")
    elsewhere = make(bench.home / "trabajo/copia", "https://github.com/o/r")
    second = make(bench.home / "lejos", "https://github.com/o/r.git")
    (elsewhere / "sub").mkdir()
    (bench.home / "Projects").mkdir()
    (bench.home / "Projects/enlace").symlink_to(first)
    (bench.home / "dev/roto/.git").mkdir(parents=True)
    # Nothing the repository names is run.
    hook = bench.folder / "ejecutado"
    for name in ("fsmonitor", "hook"):
        (first / f".git/{name}").write_text(f"#!/bin/sh\ntouch {hook}\n")
        (first / f".git/{name}").chmod(0o755)
    subprocess.run(["git", "-C", first, "config", "core.fsmonitor", first / ".git/fsmonitor"], env=bench.env, check=True)
    found = bench.center("github", "clones", "o/r", "--in", str(elsewhere / "sub"), "--in", str(second), "--in", str(bench.home / "no"),
                         "--in", str(first))["data"]
    assert [c["path"] for c in found["clones"]] == [str(elsewhere), str(second), str(first)], found
    assert all(c["branch"] == "main" for c in found["clones"]) and found["repo"] == "o/r", found
    assert [c["path"] for c in bench.center("github", "clones", "o/r")["data"]["clones"]] == [str(first)]
    assert not hook.exists() and not bench.server.seen and not any(" status" in line or " fetch" in line for line in bench.ran())
    assert not (bench.home / ".cache/cortetsu/center").exists(), "what is on disk is never served from a cache"
    for number in range(25):
        make(bench.home / f"GitHub/c{number:02}", "https://github.com/o/r")
    assert len(bench.center("github", "clones", "o/r")["data"]["clones"]) == 20
    bench.center("github", "clones", "o/../r", code=2, error="failed")
    assert bench.absent("github", "clones", "o/r") == "install:git"


def tailscale(bench):
    found = bench.center("tailscale", "status")["data"]
    assert found["state"] == "Running" and found["tailnet"] == "prueba.example.invalid", found
    assert [m["name"] for m in found["machines"]] == ["equipo", "servidor", "apagado"] and found["self"]["self"], found
    server = found["machines"][1]
    assert server["ref"] == {"section": "tailscale", "view": "machine", "id": "n2"} and server["exitNodeOption"], server
    assert server["user"] == "prueba@example.invalid" and server["lastSeen"] is None and found["machines"][2]["lastSeen"]
    assert bench.center("tailscale", "ping", "SERVIDOR.red.example.invalid")["data"] == {"latencyMs": 45.0, "via": "DERP(mia)"}
    before = len(bench.ran())
    bench.center("tailscale", "ping", "203.0.113.9", code=1, error="not_found")
    assert bench.ran()[before:] == ["tailscale status --json"], "only a listed machine is pinged"
    bench.set(ts_mode="silent")
    assert "no responde" in bench.center("tailscale", "ping", "apagado", code=1, error="failed")["error"]["message"]
    bench.set(ts_mode="ok")
    plan = bench.center("tailscale", "disconnect")["data"]["plan"]
    assert plan["steps"][0] == "tailscale down" and plan["undo"]["args"] == ["tailscale", "connect"] and not bench.writes(), plan
    bench.set(tailnet=tailnet("Starting"))
    stale = bench.center("tailscale", "disconnect", "--apply", plan["token"], code=1, error="plan_stale")
    assert not bench.writes(), stale
    bench.set(tailnet=tailnet())
    done = bench.apply("tailscale", "disconnect")
    assert done["result"]["state"] == "Stopped" and bench.writes() == ["tailscale down"], done
    assert bench.apply("tailscale", "disconnect")["plan"]["steps"] == [] and len(bench.writes()) == 1
    assert bench.apply(*done["plan"]["undo"]["args"])["result"]["state"] == "Running" and bench.writes()[-1] == "tailscale up"
    bench.set(ts_mode="denied")
    token = bench.center("tailscale", "disconnect")["data"]["plan"]["token"]
    denied = bench.center("tailscale", "disconnect", "--apply", token, code=1, error="scope_missing")
    assert denied["error"]["next"]["action"] == "terminal:sudo tailscale set --operator=$USER", denied
    bench.set(ts_mode="ok", tailnet=tailnet("NeedsLogin"))
    login = bench.center("tailscale", "connect", code=1, error="auth_required")
    assert login["error"]["next"]["action"] == "terminal:tailscale up", login
    for mode, code in (("garbage", "bad_response"), ("daemon", "failed")):
        bench.set(ts_mode=mode)
        assert bench.center("tailscale", "status", code=1, error=code)["data"] == {}
    # The search knows the machines last listed, asks nobody and forgets a section that is off.
    before = len(bench.ran())
    (server,) = bench.center("search", "servid")["data"]["results"]
    assert server["kind"] == "Máquina" and server["ref"] == {"section": "tailscale", "view": "machine", "id": "n2"}, server
    bench.preferences("INT-DEV-05")
    assert bench.center("search", "servid")["data"]["results"] == [] and len(bench.ran()) == before
    bench.preferences(*ON)
    bench.center("tailscale", "ping", "-x", code=2, error="failed")
    assert bench.absent("tailscale", "status") == "install:tailscale"


def warp(bench):
    status = bench.center("warp", "status")["data"]
    assert status == {"installed": True, "registered": True, "connected": False, "state": "Disconnected", "mode": "warp",
                      "account": "Free"}, status
    plan = bench.center("warp", "connect")["data"]["plan"]
    assert plan["steps"] == ["warp-cli connect"] and plan["undo"]["args"] == ["warp", "disconnect"] and not bench.writes(), plan
    bench.set(warp=bench.state["warp"] | {"mode": "DnsOverHttps"})
    bench.center("warp", "connect", "--apply", plan["token"], code=1, error="plan_stale")
    assert not bench.writes()
    done = bench.apply("warp", "connect")
    assert done["result"]["connected"] and bench.writes() == ["warp-cli connect"], done
    assert not bench.apply(*done["plan"]["undo"]["args"])["result"]["connected"]
    changed = bench.apply("warp", "mode", "warp+doh")
    assert changed["result"]["mode"] == "warp+doh" and changed["plan"]["undo"]["args"] == ["warp", "mode", "doh"], changed
    assert bench.apply(*changed["plan"]["undo"]["args"])["result"]["mode"] == "doh"
    assert bench.writes()[-2:] == ["warp-cli mode warp+doh", "warp-cli mode doh"]
    bench.center("warp", "mode", "otro", code=2, error="failed")
    bench.set(warp={"registered": False, "connected": False, "mode": "Warp"})
    status = bench.center("warp", "status")["data"]
    assert not status["registered"] and status["state"] == "Unregistered" and status["account"] is None, status
    refused = bench.center("warp", "connect", code=1, error="auth_required")
    assert refused["error"]["next"]["action"] == "terminal:warp-cli registration new", refused
    for mode, code in (("terms", "auth_required"), ("daemon", "failed")):
        bench.set(warp_mode=mode)
        bench.center("warp", "status", code=1, error=code)
    bench.set(warp_mode="garbage", warp={"registered": True, "connected": False, "mode": "Warp"})
    bench.center("warp", "status", code=1, error="bad_response")
    assert not any("accept-tos" in line for line in bench.ran())
    assert bench.absent("warp", "status") == "install:cloudflare-warp-bin"


def offline_and_bad(bench, words, never, expected=(("limit", "rate_limited"), ("malformed", "bad_response"))):
    """The cached answer without network, an error without one and per failure."""
    good = bench.center(*words)
    time.sleep(1.1)
    # A port nobody listens on: refused at once, where a link that is down
    # would leave each request waiting out its 20 s limit.
    rpc, bench.env["CORTETSU_AUR_RPC"] = bench.env["CORTETSU_AUR_RPC"], "http://127.0.0.1:1"
    stale = bench.center(*words, error="offline")
    assert stale["stale"] and stale["data"] == good["data"] and stale["fetchedAt"] == good["fetchedAt"], stale
    empty = bench.center(*never, code=1, error="offline")
    assert empty["data"] == {} and not empty["stale"], empty
    bench.env["CORTETSU_AUR_RPC"] = rpc
    for mode, code in expected:
        bench.server.mode = mode
        assert bench.center(*words, code=1, error=code)["data"] == {}, mode
    bench.server.mode = "ok"
    assert bench.center(*words)["data"] == good["data"]


def aur(bench):
    found = bench.center("aur", "search", "yay")["data"]
    assert [p["name"] for p in found["results"]] == ["yay-bin", "yay"] and found["total"] == 2, found
    first, second = found["results"]
    assert first["maintainer"] is None and first["outOfDate"] == "2023-11-14T22:13:20Z" and first["installed"] is None, first
    assert second["installed"] == "12.0-1" and second["ref"] == {"section": "aur", "view": "package", "name": "yay"}, second
    assert second["url"] == "https://aur.archlinux.org/packages/yay" and second["description"] == "demo", second
    by_name = bench.center("aur", "search", "yay", "--sort", "name", "--by", "name")["data"]["results"]
    assert [p["name"] for p in by_name] == ["yay", "yay-bin"] and "by=name" in bench.server.seen[-1][1]
    mine = bench.center("aur", "installed")["data"]
    assert [p["name"] for p in mine["results"]] == ["yay"] and mine["notInAur"] == ["propio"], mine
    info = bench.center("aur", "info", "yay")["data"]
    assert info["depends"] == ["git"] and info["makeDepends"] == [] and info["upstream"] == "https://example.invalid", info
    assert info["submitted"] and info["commentsUrl"].endswith("/yay#comments"), info
    bench.center("aur", "info", "nada", code=1, error="not_found")
    assert "Demasiados" in bench.center("aur", "search", "todo", code=1, error="failed")["error"]["message"]
    for words in (("search", "y"), ("search", "yay", "--sort", "x"), ("info", "../x"), ("info", "a&b")):
        bench.center("aur", *words, code=2, error="failed")
    offline_and_bad(bench, ("aur", "search", "yay"), ("aur", "search", "otra"))
    assert bench.absent("aur", "installed") == "install:pacman"


def security(bench):
    found = bench.center("security", "list")["data"]
    one, = found["advisories"]
    assert (one["id"], one["packages"], one["fixed"], one["installed"], one["fixable"]) == (
        "AVG-1", ["openssl"], "3.1-1", "1:3.0-1", True), one
    assert one["cves"] == ["CVE-2026-1000"] and one["url"] == "https://security.archlinux.org/AVG-1" and one["affects"], one
    assert one["ref"] == {"section": "security", "view": "advisory", "id": "AVG-1"} and found["checkedAt"].endswith("Z")
    every = bench.center("security", "list", "--all")["data"]["advisories"]
    assert [(a["id"], a["installed"], a["fixed"], a["affects"]) for a in every][1] == ("AVG-2", None, None, False), every
    assert [a["id"] for a in bench.center("security", "list", "--all", "--severity", "low")["data"]["advisories"]] == ["AVG-2"]
    assert bench.center("security", "list", "--status", "Fixed")["data"]["advisories"] == []
    bench.center("security", "list", "--severity", "x", code=2, error="failed")
    detail = bench.center("security", "cve", "cve-2026-1000")["data"]
    assert detail["affects"] == ["openssl"] and detail["severity"] == "High" and detail["details"] == "linea uno\nlinea dos", detail
    assert detail["references"] == ["https://example.invalid/a"] and detail["ref"]["view"] == "cve", detail
    bench.center("security", "cve", "CVE-2026-2000", code=1, error="not_found")
    bench.center("security", "cve", "GHSA-1", code=2, error="failed")
    assert not any(line.endswith("--refresh") or " cves " in line for line in bench.ran())

    def helper(**answers):
        bench.set(helper=HELPER | answers)

    # No network: the old tracker list, filtered, when nothing was saved here.
    shutil.rmtree(bench.home / ".cache/cortetsu/center")
    old = report(advisory("AVG-1", "openssl"), stale=True, reason="curl: (6) Could not resolve host")
    helper(advisories=old)
    stale = bench.center("security", "list", "--severity", "High", error="offline")
    assert stale["stale"] and [a["id"] for a in stale["data"]["advisories"]] == ["AVG-1"], stale
    assert stale["fetchedAt"] == 1700000000, stale
    assert bench.center("security", "list", "--severity", "Low", error="offline")["data"]["advisories"] == []
    helper()
    good = bench.center("security", "list")
    none = report(error="security.archlinux.org: curl: (6) Could not resolve host")
    helper(advisories=none, **{"advisories --all": none})
    stale = bench.center("security", "list", error="offline")
    assert stale["stale"] and stale["data"] == good["data"], stale
    bench.center("security", "list", "--all", code=1, error="offline")
    for error, code in (("security.archlinux.org: curl: (22) error: 429", "rate_limited"),
                        ("security.archlinux.org: respuesta no válida: x", "bad_response"), ("could not open database", "failed")):
        helper(advisories=report(error=error))
        bench.center("security", "list", code=1, error=code)
    helper(advisories={"otra": 1})
    bench.center("security", "list", code=1, error="bad_response")
    assert bench.absent("security", "list") == "install:cortetsu-system-update"


def news(bench):
    found = bench.center("news", "list")["data"]["items"]
    first, second = found
    assert first["title"] == "openssl needs manual steps" and first["recent"] and not second["recent"], found
    assert first["packages"] == ["gcc-libs", "openssl"], "plain words of the text are not packages"
    assert first["body"] == "Run pacman -Qi gcc-libs & make sure which file." == first["summary"], first
    assert first["ref"] == {"section": "news", "view": "item", "url": "https://archlinux.org/news/openssl/"}, first
    good = bench.center("news", "list")
    time.sleep(1.1)
    for mode in ("offline", "limit", "malformed"):
        bench.server.mode = mode
        if mode == "offline":
            stale = bench.center("news", "list", error="offline")
            assert stale["stale"] and stale["data"] == good["data"], stale
            shutil.rmtree(bench.home / ".cache/cortetsu/center")
            assert bench.center("news", "list", code=1, error="offline")["data"] == {}
        else:
            bench.center("news", "list", code=1, error="rate_limited" if mode == "limit" else "bad_response")
    assert bench.absent("news", "list") == "install:cortetsu-arch-news"


def updates(bench):
    risk = bench.center("updates", "risk")["data"]
    by = {u["name"]: u for u in risk["updates"]}
    assert risk["skipped"] == [] and risk["failed"] == [] and risk["checkedAt"].endswith("Z"), risk
    assert [u["name"] for u in risk["updates"]] == ["gcc-libs", "openssl", "yay", "file"], risk
    assert by["openssl"] == {"name": "openssl", "current": "1:3.0-1", "next": "1:3.1-1", "repo": "core", "major": False,
                             "advisories": ["AVG-1"], "cves": ["CVE-2026-1000"], "news": ["https://archlinux.org/news/openssl/"],
                             "level": "high", "reason": by["openssl"]["reason"]}, by["openssl"]
    assert by["gcc-libs"]["major"] and by["gcc-libs"]["level"] == "high" and by["file"]["level"] == "none", by
    assert (by["yay"]["repo"], by["yay"]["level"], by["yay"]["major"]) == ("aur", "medium", True), by["yay"]
    assert "cortetsu-system-updates --skip-repo --skip-flatpak" in bench.ran() and not bench.writes()
    assert not any(line.startswith("cortetsu-system-update cve") for line in bench.ran()), "OSV is never asked here"
    bench.preferences("INT-DEV-07")
    before = len(bench.ran())
    some = bench.center("updates", "risk")["data"]
    assert some["skipped"] == ["INT-DEV-05", "INT-DEV-06", "INT-DEV-04"] and all(u["cves"] == u["news"] == [] for u in some["updates"]), some
    assert not any(line.startswith(("yay", "cortetsu-arch-news", "cortetsu-system-updates")) for line in bench.ran()[before:])
    bench.preferences("INT-DEV-04", "INT-DEV-05", "INT-DEV-07")
    bench.set(yay_mode="offline")
    partial = bench.center("updates", "risk")["data"]
    assert [(f["id"], f["code"]) for f in partial["failed"]] == [("INT-DEV-05", "offline")] and len(partial["updates"]) == 3, partial
    # Nothing answers: the last reading, marked old.
    good = bench.center("updates", "risk")
    time.sleep(1.1)
    down = {"error": "could not resolve host", "packages": []}
    bench.server.mode = "offline"
    bench.set(helper=HELPER | {"plan": down, "advisories": report(error="security.archlinux.org: down")})
    stale = bench.center("updates", "risk", error="offline")
    assert stale["stale"] and stale["data"] == good["data"], stale
    # Nothing saved: what could still be read, named as such, and not kept.
    shutil.rmtree(bench.home / ".cache/cortetsu/center")
    bench.center("updates", "risk", code=1, error="offline")
    bench.server.mode = "ok"
    bench.set(yay_mode="ok", helper=HELPER | {"plan": down})
    half = bench.center("updates", "risk", error="offline")
    assert half["stale"] and [u["name"] for u in half["data"]["updates"]] == ["yay"], half
    assert [f["id"] for f in half["data"]["failed"]] == ["repo"] and not (bench.home / ".cache/cortetsu/center").exists(), half


CASES = {"apagada": (switched_off,), "clones": (clones,), "tailscale": (tailscale,), "warp": (warp,), "aur": (aur,),
         "security": (security,), "news": (news,), "updates": (updates,)}
H.CASES, H.Bench = CASES, Bench

if __name__ == "__main__":
    H.main(__file__, lambda name: "git" if name == "clones" else "", "local tools, AUR and Arch news")
