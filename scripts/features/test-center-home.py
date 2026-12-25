#!/usr/bin/env python3
"""`cortetsu-center home` and `search`. It reuses the benches of
test-center-helper.py and test-center-google.py: a network namespace with no
way out, a HOME of its own, simulated GitHub, Vercel and Google, the real gh and
vercel; cortetsu-system-update, cortetsu-arch-news and pacman are doubles.

Covered: what each level shows and in which order, its actions, the saved
answers, a write that makes them old, a source that fails, no network, a source
that is late, everything off, and a search that asks nobody.

Usage: test-center-home.py NATIVE_DIR [CASE ...]
"""
import importlib.util
import json
import subprocess
import time
from pathlib import Path

_spec = importlib.util.spec_from_file_location("google", Path(__file__).with_name("test-center-google.py"))
G = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(G)
H = G.H

ME, day, timed = G.ME, G.day, G.timed
ALL = ("INT-DEV-01", "INT-DEV-02", "INT-PROD-01", "INT-PROD-02", "INT-DEV-07", "INT-DEV-04")
SOURCES = ["github", "vercel", "calendar", "tasks", "security", "news"]


class Server(G.Google):
    def __init__(self, folder):
        super().__init__(folder)
        self.broken_vercel, self.scopes = False, G.EVERYTHING

        def task(identifier, title, due, position):
            return {"id": identifier, "title": title, "status": "needsAction", "position": position, "updated": "1"} | (
                {"due": day(due) + "T00:00:00.000Z"} if due is not None else {})

        self.events = {ME: [
            {"id": "feria", "status": "confirmed", "summary": "Feria de hoy", "start": {"date": day(0)}, "end": {"date": day(1)}},
            timed("pasada", "Clase ya dada", day(0, 0), day(0, 0, 1)),
            timed("final", "Entrega final", day(3, 9), day(3, 10)),
            timed("examen", "Exámen de redes", day(4, 9), day(4, 10)),
            timed("estudio", "Estudiar: Exámen de redes", day(2, 18), day(2, 19)),
            timed("lejos", "Quiz lejano", day(12, 9), day(12, 10))], "equipo": [], "oculto": []}
        self.tasks = {"lista": [task("vencida", "Informe de sombras", -2, "1"), task("hoy", "Proyecto de hoy", 0, "2"),
                                task("luego", "Ensayo", 2, "3"), task("otra", "Muy lejos", 20, "4"), task("suelta", "Sin fecha", None, "5")],
                      "otra": []}

    def answer(self, host, url, form):
        if url.path == "/token" or url.path.startswith(("/calendar/", "/tasks/")):
            return super().answer(host, url, form)
        if self.broken_vercel and host.startswith("api.vercel"):
            return 500, {}, {"error": {"code": "internal", "message": "boom"}}
        return H.Server.answer(self, host, url, form)


H.SIM.Server = Server

ADVISORIES = {"error": "", "reason": "", "stale": False, "checked_ms": 1700000000000, "advisories": [
    {"avg": "AVG-1", "severity": "High", "status": "Fixed", "type": "arbitrary code execution", "affected": "3.0-1", "fixed": "3.1-1",
     "packages": [{"name": "openssl", "installed": "3.0-1", "upgradeable": True}], "cves": [{"id": "CVE-2026-1000"}]}]}
NEWS = {"error": "", "news": [{"title": "openssl necesita intervención", "link": "https://archlinux.org/news/x/", "unread": True,
                               "date": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "body": "<p>Sombras de openssl.</p>"}]}


class Bench(G.Bench):
    def __init__(self, folder, native):
        super().__init__(folder, native)
        (folder / "advisories.json").write_text(json.dumps(ADVISORIES))
        (folder / "news.json").write_text(json.dumps(NEWS))
        for name, body in {"cortetsu-system-update": f"cat {folder}/advisories.json", "pacman": "echo openssl 3.0-1",
                           "cortetsu-arch-news": f"[ ! -e {folder}/slow ] || sleep 15\ncat {folder}/news.json"}.items():
            tool = folder / "bin" / name
            tool.write_text(f'#!/bin/sh\necho {name} "$@" >> {self.launched}\n{body}\n')
            tool.chmod(0o755)
        self.preferences(*ALL)

    def network(self):
        """Offline, no name resolves and Google is a port nobody answers."""
        super().network()
        subprocess.run(["ip", "link", "set", "lo", "up"], check=True)
        self.env["CORTETSU_GOOGLE_BASE"] = "http://127.0.0.1:9" if self.server.mode == "offline" else "http://127.0.0.1:8080"

    def age(self, seconds=1000):
        for saved in (self.home / ".cache/cortetsu/center").rglob("*.json"):
            entry = json.loads(saved.read_text())
            entry["fetchedAt"] -= seconds
            saved.write_text(json.dumps(entry))

    def home_(self):
        data = self.center("home")["data"]
        return data["items"], {s["section"]: s for s in data["sources"]}


def read(bench):
    items, sources = bench.home_()
    assert list(sources) == SOURCES and all(s["ok"] and not s["stale"] and s["code"] is None for s in sources.values()), sources
    ids = {level: [i["id"] for i in items if i["level"] == level] for level in ("urgent", "today", "info")}
    assert ids["urgent"] == ["vercel-api", "vercel-doc", "github-run-o/r-7", "github-pr-o/r-2", "task-lista-vencida", "security-AVG-1",
                             "vercel-web"], ids
    assert sorted(ids["today"]) == sorted(["calendar-" + ME + "-feria", "task-lista-hoy", "task-lista-luego", "calendar-" + ME + "-final"]), ids
    assert ids["today"][-1] == "calendar-" + ME + "-final", "soonest first"
    assert ids["info"] == ["news-https://archlinux.org/news/x/-openssl necesita intervención", "github-notification-9"], ids
    assert [i["level"] for i in items] == sorted((i["level"] for i in items), key=["urgent", "today", "info"].index)
    by = {i["id"]: i for i in items}
    run = by["github-run-o/r-7"]
    assert run["ref"] == {"section": "github", "view": "run", "repo": "o/r", "run": 7}, run
    assert run["action"] == {"label": "Reintentar", "ref": None, "args": ["github", "rerun", "o/r", "7", "--failed", "--why"]}, run
    pull = by["github-pr-o/r-2"]
    assert pull["ref"] == {"section": "github", "view": "item", "repo": "o/r", "number": 2, "kind": "pr"}, pull
    assert pull["action"] == {"label": "Reintentar", "ref": None, "args": ["github", "rerun", "o/r", "17", "--failed", "--why"]}, pull
    assert by["vercel-web"]["ref"] == {"section": "vercel", "view": "deployment", "project": "web", "id": "dpl_web2"}
    for identifier in ("vencida", "hoy"):
        action = by[f"task-lista-{identifier}"]["action"]
        assert action == {"label": "Completar", "ref": None, "args": ["tasks", "done", identifier, "--list", "lista"]}, action
    for identifier in ("task-lista-luego", "calendar-" + ME + "-final"):
        action = by[identifier]["action"]
        assert action == {"label": "Reservar tiempo", "args": None, "ref": by[identifier]["ref"]}, action
    assert by["calendar-" + ME + "-feria"]["action"] is None
    assert all(set(i) == {"id", "section", "level", "title", "detail", "when", "ref", "action", "kind"} for i in items)
    assert {i["kind"] for i in items if i["section"] == "github"} == {"run", "pull", "notification"}, items
    # What was just read is not asked again.
    seen, ran = len(bench.server.seen), bench.launched.read_text()
    assert bench.home_()[0] == items and len(bench.server.seen) == seen
    assert bench.launched.read_text().count("gh ") == ran.count("gh ")
    # A write makes it old.
    words = by["task-lista-hoy"]["action"]["args"]
    token = bench.center(*words)["data"]["plan"]["token"]
    bench.center(*words, "--apply", token)
    assert "task-lista-hoy" not in [i["id"] for i in bench.home_()[0]]


def failures(bench):
    items, _ = bench.home_()
    bench.age()
    bench.server.broken_vercel = True
    some, sources = bench.home_()
    assert not sources["vercel"]["ok"] and sources["vercel"]["code"] == "failed" and sources["vercel"]["message"], sources
    assert all(sources[name]["ok"] for name in SOURCES if name != "vercel"), sources
    assert [i["id"] for i in some] == [i["id"] for i in items if i["section"] != "vercel"]


def offline(bench):
    items, _ = bench.home_()
    bench.age()
    bench.server.mode = "offline"
    kept, sources = bench.home_()
    for name in ("github", "vercel", "calendar", "tasks"):
        assert sources[name]["stale"] and sources[name]["code"] == "offline", sources[name]
    assert [i["id"] for i in kept] == [i["id"] for i in items], "the saved answers stand"


def never_read(bench):
    bench.server.mode = "offline"
    none, sources = bench.home_()
    assert not sources["github"]["ok"] and not sources["github"]["stale"] and sources["security"]["ok"], sources
    assert {i["section"] for i in none} == {"security", "news"}


def late(bench):
    bench.home_()
    bench.age()
    (bench.folder / "slow").touch()
    start = time.monotonic()
    items, sources = bench.home_()
    assert time.monotonic() - start < 14.5, "one deadline for all"
    assert sources["news"]["stale"] and sources["news"]["code"] == "offline", sources["news"]
    assert all(sources[name]["ok"] and not sources[name]["stale"] for name in SOURCES if name != "news"), sources
    assert any(i["section"] == "news" for i in items), "the saved answer of the late one"


def early(bench):
    """The window shows the last visit while it asks again."""
    def lines(*words, code=0):
        start = time.monotonic()
        bench.network()
        process = subprocess.Popen([str(bench.native), "cortetsu-center", *words, "--json", "--early"], env=bench.env, stdout=subprocess.PIPE, text=True)
        first = process.stdout.readline()
        took = time.monotonic() - start
        rest = process.stdout.read().splitlines()
        assert process.wait() == code, words
        return [json.loads(line) for line in [first, *rest]], took

    places = (("home",), ("github", "attention"), ("security", "list"))
    for words in places:
        assert len(lines(*words)[0]) == (1 if words[0] == "home" else 2), f"{words}: nothing to remember yet"
    bench.age()
    bench.server.slow = 0.6
    for words in places[1:] + places[:1]:
        (before, now), took = lines(*words)
        assert before.pop("early") is True and "early" not in now and set(before) == set(now), words
        assert before["ok"] and before["error"] is None and now["ok"], words
        if words[0] != "home":
            assert before["data"] == now["data"], words
        assert before["fetchedAt"] <= now["fetchedAt"], words
        assert took < 0.25, f"{words}: {took * 1000:.0f} ms"
        print(f"{' '.join(words)}: lo último leído en {took * 1000:.0f} ms")
    bench.server.slow = 0
    # As old as the oldest source.
    bench.age()
    assert time.time() - lines("home")[0][0]["fetchedAt"] > 900
    # Without a network the copy says so after it.
    bench.server.mode = "offline"
    (before, now), _ = lines("github", "attention")
    assert before["early"] and not before["stale"] and now["stale"] and now["error"]["code"] == "offline"
    bench.server.mode = "ok"
    # Only for a window: in a terminal it would be the same table twice.
    assert bench.raw("home", "--early").stdout == bench.raw("home").stdout
    # What was read before a write is known to be old.
    time.sleep(1.1)
    words = ["tasks", "done", "hoy", "--list", "lista"]
    bench.center(*words, "--apply", bench.center(*words)["data"]["plan"]["token"])
    assert len(lines("tasks", "lists")[0]) == 1 and len(lines("home")[0]) == 1
    bench.preferences()
    assert [line["error"]["code"] for line in lines("github", "attention", code=4)[0]] == ["disabled"]


def switched_off(bench):
    bench.preferences()
    assert bench.center("home")["data"] == {"items": [], "sources": []}
    assert bench.center("search", "openssl")["data"] == {"results": []}
    assert not bench.launched.read_text() and not bench.server.seen and not (bench.home / ".cache/cortetsu").exists()
    bench.preferences("INT-DEV-04")
    items, sources = bench.home_()
    assert list(sources) == ["news"] and {i["section"] for i in items} == {"news"} and not bench.server.seen, sources


def search(bench):
    bench.server.tasks["lista"] += [{"id": f"m{n}", "title": f"Montón {n}", "status": "needsAction", "position": f"9{n:02}", "updated": "1"}
                                    for n in range(50)]
    assert bench.center("search", "openssl")["data"] == {"results": []}, "nothing read, nothing found"
    bench.home_()
    bench.center("github", "repos")
    bench.center("vercel", "projects")
    seen, ran = len(bench.server.seen), bench.launched.read_text()

    def find(*words):
        return bench.center("search", *words)["data"]["results"]

    (study, event) = sorted(find("EXAMEN redes"), key=lambda r: r["title"])
    assert event["title"] == "Exámen de redes" and event["kind"] == "Evento" and event["ref"]["view"] == "event", event
    assert study["title"].startswith("Estudiar:")
    assert {r["kind"] for r in find("o/r")} >= {"Repositorio", "PR", "Ejecución", "Proyecto"}, find("o/r")
    assert {r["kind"] for r in find("openssl")} == {"Aviso", "Noticia"}, find("openssl")
    assert [r["kind"] for r in find("sombras", "informe")] == ["Tarea"]
    assert {r["kind"] for r in find("web")} == {"Proyecto", "Despliegue"}, find("web")
    many = find("monton")
    assert len(many) == 40 and len({json.dumps(r["ref"], sort_keys=True) for r in many}) == 40
    assert all(set(r) == {"section", "kind", "title", "detail", "ref", "action"} for r in many)
    assert many[0]["action"]["args"][:2] == ["tasks", "done"], many[0]
    again = find("reintentar")
    assert again and all(r["kind"] == "Ejecución" and r["action"]["args"][:2] == ["github", "rerun"] for r in again), again
    assert find("sombras xyz") == []
    assert len(bench.server.seen) == seen and bench.launched.read_text() == ran, "a search asks nobody"
    bench.preferences("INT-PROD-01")
    assert find("o/r") == [] and find("openssl") == [] and find("monton") == [] and find("redes")
    for text in ("x", "x" * 101):
        bench.center("search", text, code=2, error="failed")


def pulls(bench):
    """A red pull request offers its retry only when there is one run to repeat."""
    old = H.run(17, created=H.OLD)
    for why, runs, push in (("two workflows failed", [H.run(17), H.run(18, workflow=2)], True),
                            ("it failed outside Actions", [H.run(17, "success")], True),
                            ("its last attempt went well", [H.run(17, "success"), H.run(16)], True),
                            ("GitHub no longer repeats it", [old], True),
                            ("it is running again", [H.run(17) | {"status": "in_progress", "conclusion": None}, H.run(16)], True),
                            ("the repository is not yours", [H.run(17)], False)):
        bench.server.pull_runs, bench.server.push = runs, push
        bench.age()
        items, sources = bench.home_()
        found = {i["id"]: i for i in items}["github-pr-o/r-2"]
        assert found["action"] is None and sources["github"]["ok"], (why, found)
    assert all(path == "/token" for _, path, _ in bench.server.writes), "a read never writes"


CASES = {"read": (read,), "pulls": (pulls,), "failures": (failures,), "offline": (offline,), "never": (never_read,), "late": (late,), "early": (early,), "off": (switched_off,), "search": (search,)}
H.CASES, H.Bench = CASES, Bench

if __name__ == "__main__":
    H.main(__file__, lambda name: "vercel" if name != "off" else "", "home and search")
