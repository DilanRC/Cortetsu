#!/usr/bin/env python3
"""`cortetsu-center` sync, weather, map and climate. It reuses the bench of
test-center-helper.py: a network namespace with no way out and a HOME of its
own. Open-Meteo and OpenStreetMap are one local server;
cortetsu-config-sync is the real script, `qs` and `gio` are doubles.

Covered: every verb, no network (with and without a saved answer), a broken
answer, the integrations off (no process, no connection), the limit of one
order of tiles, the cap of the tile cache, the pace of Nominatim, links and
«..» in paths, a stale plan and undo.

Usage: test-center-ambient.py NATIVE_DIR [CASE ...]
"""
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import parse_qs

_spec = importlib.util.spec_from_file_location("helper", Path(__file__).with_name("test-center-helper.py"))
H = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(H)

REPO = H.SIM.REPO
PNG = H.SIM.PNG
BASE = "http://127.0.0.1:8080"
HOUR = int(time.time()) // 3600 * 3600
OFFSET = -21600


def forecast(sky=61, day=0):
    hours = [HOUR + n * 3600 for n in range(-3, 80)]
    days = [HOUR - HOUR % 86400 - OFFSET + n * 86400 for n in range(10)]
    return {"utc_offset_seconds": OFFSET,
            "current": {"time": HOUR, "temperature_2m": 20.5, "apparent_temperature": 21, "relative_humidity_2m": 60,
                        "weather_code": sky, "wind_speed_10m": 7.2, "is_day": day},
            "hourly": {"time": hours, "temperature_2m": [20] * 83, "weather_code": [sky] * 83, "precipitation_probability": [40] * 83,
                       "wind_speed_10m": [5] * 83, "is_day": [day] * 83},
            "daily": {"time": days, "weather_code": [sky] * 10, "temperature_2m_max": [25] * 10, "temperature_2m_min": [15] * 10,
                      "precipitation_probability_max": [70] * 10, "sunrise": [d + 21600 for d in days], "sunset": [d + 64800 for d in days]}}


class Server(H.Server):
    def __init__(self, folder):
        super().__init__(folder)
        self.paced, self.broken_tiles = [], set()

    def answer(self, host, url, form):
        path, query = url.path, parse_qs(url.query)
        if self.mode == "limit":
            return 429, {}, {"error": True}
        if self.mode == "malformed":
            return 200, {"Content-Type": "text/html"}, "<html>mantenimiento"
        if path == "/v1/forecast":
            return 200, {}, forecast()
        if path == "/v1/search":
            found = [] if query["name"] == ["Nada"] else [{"latitude": 9.86, "longitude": -83.92, "name": "Cartago"}]
            return 200, {}, {"results": found}
        if path in ("/search", "/reverse"):
            self.paced.append(time.monotonic())
            if path == "/reverse":
                return 200, {}, {"features": [{"properties": {"geocoding": {"type": "street", "city": "Alajuela"}}}]}
            return 200, {}, [{"lat": "9.9", "lon": "-84.1", "name": "San José", "addresstype": "city",
                              "display_name": "San José, Costa Rica\x1b[31m"}]
        if path.endswith(".png"):
            if path in self.broken_tiles:
                return 200, {"Content-Type": "text/html"}, "<html>"
            return 200, {"Content-Type": "image/png"}, PNG
        self.unknown.append(path)
        return 404, {}, {}


H.SIM.Server = Server


class Bench(H.Bench):
    def __init__(self, folder, native):
        super().__init__(folder, native)
        self.walls = self.home / "Imágenes/Wallpapers"
        self.walls.mkdir(parents=True)
        current = self.home / "runtime/current"
        current.mkdir(parents=True)
        (current / "shell.qml").write_text("")
        (folder / "trash").mkdir()
        for name, body in {"cortetsu-config-sync": f'exec bash {REPO}/cortetsu/bin/cortetsu-config-sync "$@"',
                           "qs": "echo true", "gio": f'[ "$1 $2" = "trash --" ] && mv -- "$3" {folder}/trash/'}.items():
            tool = folder / "bin" / name
            tool.write_text(f'#!/bin/sh\necho {name} "$@" >> {self.launched}\n{body}\n')
            tool.chmod(0o755)
        self.env["CORTETSU_RUNTIME_ROOT"] = str(self.home / "runtime")
        self.enabled = ("INT-INFO-01", "INT-INFO-02", "INT-PERS-03", "INT-PERS-04")
        self.preferences(*self.enabled)

    def network(self):
        """Offline is a port nobody answers: a link that is down would make every request wait its whole timeout."""
        super().network()
        subprocess.run(["ip", "link", "set", "lo", "up"], check=True)
        base = "http://127.0.0.1:9" if self.server.mode == "offline" else BASE
        self.env |= {"CORTETSU_WEATHER_BASE": base, "CORTETSU_OSM_BASE": base}

    def preferences(self, *enabled, **more):
        self.stored = self.home / ".config/cortetsu/preferences.json"
        self.stored.write_text(json.dumps({"schema": 1, "integrationsRevision": 2, "enabledIntegrations": list(enabled)} | more))

    def apply(self, *words):
        token = self.center(*words)["data"]["plan"]["token"]
        return self.center(*words, "--apply", token)["data"]

    def age(self, seconds=8 * 86400):
        for saved in (self.home / ".cache/cortetsu/center").glob("*.json"):
            entry = json.loads(saved.read_text())
            entry["fetchedAt"] -= seconds
            saved.write_text(json.dumps(entry))

    def paths(self):
        return [path for _, path, _ in self.server.seen]


OFF = (("sync", "files"), ("sync", "diff", "/x"), ("sync", "export", "/x"), ("sync", "import", "/x"), ("sync", "backups"),
       ("sync", "restore", "20260101T000000Z"), ("weather", "forecast"), ("map", "search", "san"), ("map", "tiles", "2", "0", "0", "0", "0"),
       ("climate", "list"), ("climate", "add", "lluvia", "/x.png"), ("climate", "remove", "lluvia", "x.png"))


def switched_off(bench):
    # The children are off with their parent off, whatever their own switch says.
    for enabled in ((), ("INT-INFO-02", "INT-PERS-03")):
        bench.preferences(*enabled)
        for one in OFF:
            off = bench.center(*one, code=4, error="disabled")
            assert off["error"]["next"]["action"].startswith("enable:INT-"), off
    bench.preferences("INT-INFO-01")
    for one, wanted in ((("map", "search", "san"), "INT-INFO-02"), (("climate", "list"), "INT-PERS-03")):
        assert bench.center(*one, code=4, error="disabled")["error"]["next"]["action"] == f"enable:{wanted}"
    assert not bench.launched.read_text() and not bench.server.seen and not (bench.home / ".cache/cortetsu").exists()


def weather(bench):
    bench.preferences("INT-INFO-01", weatherLocation="9.93, -84.08")
    data = bench.center("weather", "forecast")["data"]
    assert data["place"] is None and (data["lat"], data["lon"]) == (9.93, -84.08), "no names without the map"
    assert len(data["hourly"]) == 48 and len(data["daily"]) == 10 and data["units"]["temperature"] == "°C", data
    assert data["current"]["time"].endswith("-06:00") and data["current"]["isDay"] is False and data["current"]["condition"] == "Light rain"
    assert data["hourly"][0]["isDay"] is False and data["hourly"][0]["rain"] == 40 and len(data["daily"][0]["date"]) == 10, data
    assert [p.split("?")[0] for p in bench.paths()] == ["/v1/forecast"], bench.paths()
    assert "forecast_days=10" in bench.paths()[0] and "fahrenheit" not in bench.paths()[0]
    bench.center("weather", "forecast")
    assert len(bench.server.seen) == 1, "fifteen minutes without asking again"
    # Another place is another answer, a negative coordinate included.
    other = bench.center("weather", "forecast", "--lat", "-33.4", "--lon", "-70.6")["data"]
    assert other["lat"] == -33.4 and len(bench.server.seen) == 2, other
    for words in (("--lat", "91", "--lon", "0"), ("--lat", "1"), ("--lat", "x", "--lon", "1")):
        bench.center("weather", "forecast", *words, code=2, error="failed")
    bench.preferences("INT-INFO-01", weatherLocation="Cartago")
    assert bench.center("weather", "forecast")["data"]["place"] == "Cartago"
    bench.preferences("INT-INFO-01", weatherLocation="Nada")
    bench.center("weather", "forecast", code=1, error="not_found")
    bench.preferences("INT-INFO-01")
    # With no place chosen it is the city of the time zone, and only the
    # forecast is asked: nobody is told where this machine is by its address.
    before = len(bench.paths())
    for zone, place in (("America/Costa_Rica", "Costa Rica"), ("Asia/Calcutta", "Calcutta")):
        bench.env["TZ"] = zone
        data = bench.center("weather", "forecast")["data"]
        assert data["place"] == place and data["fromZone"] is True, data
    assert [p.split("?")[0] for p in bench.paths()[before:]] == ["/v1/forecast"] * 2, bench.paths()[before:]
    bench.env["TZ"] = "UTC"
    bench.center("weather", "forecast", code=1, error="not_found")
    bench.preferences("INT-INFO-01", "INT-INFO-02", weatherLocation="9.93,-84.08")
    assert bench.center("weather", "forecast")["data"]["place"] == "Alajuela"
    good = bench.center("weather", "forecast")
    bench.age(1000)
    bench.server.mode = "offline"
    stale = bench.center("weather", "forecast", error="offline")
    assert stale["stale"] and stale["data"] == good["data"], stale
    never = bench.center("weather", "forecast", "--lat", "1", "--lon", "2", code=1, error="offline")
    assert never["data"] == {} and "1" not in never["error"]["message"], never
    for mode, code in (("malformed", "bad_response"), ("limit", "rate_limited")):
        bench.server.mode = mode
        bench.center("weather", "forecast", code=1, error=code)


def places(bench):
    found = bench.center("map", "search", "San José")["data"]["places"]
    assert found == [{"name": "San José", "detail": "Costa Rica", "lat": 9.9, "lon": -84.1, "kind": "city",
                      "ref": {"section": "weather", "lat": 9.9, "lon": -84.1, "name": "San José"}}], found
    bench.center("map", "search", "San José")
    assert len(bench.server.seen) == 1, "a week without asking again"
    bench.center("map", "search", "otro")
    bench.network()
    both = [subprocess.Popen([str(bench.native), "cortetsu-center", "map", "search", name, "--json"], env=bench.env,
                             stdout=subprocess.DEVNULL) for name in ("uno", "dos")]
    assert [one.wait(timeout=30) for one in both] == [0, 0]
    gaps = [b - a for a, b in zip(bench.server.paced, bench.server.paced[1:])]
    assert len(gaps) == 3 and min(gaps) >= 1.0, gaps
    bench.center("map", "search", "x", code=2, error="failed")
    bench.server.mode = "offline"
    bench.age()
    assert bench.center("map", "search", "otro", error="offline")["stale"]
    bench.center("map", "search", "nuevo", code=1, error="offline")
    bench.server.mode = "malformed"
    bench.center("map", "search", "roto", code=1, error="bad_response")


def tiles(bench):
    root = bench.home / ".cache/cortetsu/center/tiles"
    for words in (("2", "0", "0", "4", "0"), ("18", "0", "0", "0", "0"), ("1", "0", "0", "0", "0"), ("9", "0", "0", "30", "0"),
                  ("9", "0", "0", "5", "5"), ("9", "1", "0", "0", "0")):
        bench.center("map", "tiles", *words, code=2, error="failed")
    assert not bench.server.seen
    data = bench.center("map", "tiles", "9", "0", "0", "5", "4")["data"]
    assert len(data["tiles"]) == 30 and len(bench.server.seen) == 30 and "OpenStreetMap" in data["attribution"], data
    assert Path(data["tiles"][0]["path"]).read_bytes() == PNG and Path(data["tiles"][0]["path"]).is_relative_to(root)
    bench.center("map", "tiles", "9", "0", "0", "5", "4")
    assert len(bench.server.seen) == 30, "kept on disk"
    bench.server.broken_tiles = {"/9/7/1.png"}
    partial = bench.center("map", "tiles", "9", "7", "0", "7", "1")["data"]["tiles"]
    assert [(t["x"], t["y"]) for t in partial] == [(7, 0)] and not (root / "9/7/1.png").exists(), partial
    bench.server.broken_tiles = {"/9/8/0.png"}
    bench.center("map", "tiles", "9", "8", "0", "8", "0", code=1, error="bad_response")
    # A week old: asked again, and the old one stays when it cannot be.
    old = root / "9/0/0.png"
    os.utime(old, (time.time() - 9 * 86400,) * 2)
    bench.server.mode = "offline"
    assert len(bench.center("map", "tiles", "9", "0", "0", "0", "1")["data"]["tiles"]) == 2
    bench.center("map", "tiles", "9", "20", "0", "20", "0", code=1, error="offline")
    bench.server.mode = "ok"
    # Over 200 MB the least used go; nothing outside the folder is touched.
    outside = bench.home / "fuera"
    outside.mkdir()
    (outside / "grande.png").write_bytes(b"x")
    (root / "9/enlace").symlink_to(outside)
    filler = [root / f"9/0/{n}.png" for n in (100, 101, 102)]
    for age, path in enumerate(filler):
        with path.open("wb") as handle:
            handle.truncate(90 << 20)
        os.utime(path, (time.time() - 3600 + age,) * 2)
    bench.center("map", "tiles", "9", "30", "0", "30", "0")
    assert not filler[0].exists() and filler[2].exists() and (root / "9/30/0.png").exists() and (outside / "grande.png").exists()
    assert sum(p.lstat().st_size for p in root.rglob("*.png") if p.is_file()) <= 200 << 20
    shutil.rmtree(root / "3", ignore_errors=True)
    (root / "3").symlink_to(outside)
    bench.center("map", "tiles", "3", "0", "0", "0", "0", code=1, error="failed")
    assert list(outside.iterdir()) == [outside / "grande.png"]


def climate(bench):
    listing = bench.center("climate", "list")["data"]
    assert len(listing["conditions"]) == 12 and listing["current"] is None and listing["folder"] == str(bench.walls / "clima"), listing
    assert listing["conditions"][1] == {"key": "despejado-noche", "label": "Despejado, de noche", "night": True, "files": []}
    bench.preferences(*bench.enabled, weatherLocation="9,-84")
    bench.center("weather", "forecast")
    seen = len(bench.server.seen)
    assert bench.center("climate", "list")["data"]["current"] == "lluvia-noche" and len(bench.server.seen) == seen
    source = bench.walls / "gota.png"
    source.write_bytes(PNG)
    plan = bench.center("climate", "add", "lluvia", str(source))["data"]["plan"]
    target = bench.walls / "clima/lluvia/gota.png"
    assert not target.parent.exists() and plan["undo"]["args"] == ["climate", "remove", "lluvia", "gota.png"], plan
    source.write_bytes(PNG + b"otra")
    bench.center("climate", "add", "lluvia", str(source), "--apply", plan["token"], code=1, error="plan_stale")
    assert not target.exists()
    bench.apply("climate", "add", "lluvia", str(source))
    again = bench.apply("climate", "add", "lluvia", str(source))
    assert target.read_bytes() == PNG + b"otra" and again["plan"]["undo"]["args"][-1] == "gota-2.png", again
    files = bench.center("climate", "list")["data"]["conditions"][6]
    assert files["key"] == "lluvia" and [Path(f).name for f in files["files"]] == ["gota-2.png", "gota.png"], files
    undone = bench.apply(*again["plan"]["undo"]["args"])
    assert undone["result"] == {"removed": True} and undone["plan"]["undo"] is None
    assert not (target.parent / "gota-2.png").exists() and (bench.folder / "trash/gota-2.png").exists() and target.exists()
    link = bench.walls / "enlace.png"
    link.symlink_to(source)
    fake = bench.walls / "falso.png"
    fake.write_text("no soy una imagen")
    big = bench.walls / "grande.png"
    with big.open("wb") as handle:
        handle.write(PNG)
        handle.truncate((100 << 20) + 1)
    for path in (link, fake, big, bench.walls / "clima"):
        bench.center("climate", "add", "lluvia", str(path), code=1, error="failed")
    bench.center("climate", "add", "lluvia", str(bench.walls / "no.png"), code=1, error="not_found")
    for words in (("add", "granizo", str(source)), ("add", "lluvia", "gota.png"), ("remove", "lluvia", "../../gota.png"),
                  ("remove", "lluvia", ".."), ("remove", "..", "gota.png")):
        bench.center("climate", *words, code=2, error="failed")
    (target.parent / "mira.png").symlink_to(source)
    bench.center("climate", "remove", "lluvia", "mira.png", code=1, error="not_found")
    (bench.walls / "clima/nieve").symlink_to(bench.walls)
    bench.center("climate", "add", "nieve", str(source), code=1, error="failed")
    bench.center("climate", "remove", "nieve", "gota.png", code=1, error="failed")
    assert source.exists()


def sync(bench):
    mine = {"reducedMotion": False, "screens": {"eDP-1": 2}, "terminalCommand": ["kitty"], "only": "here"}
    bench.preferences(*bench.enabled, **mine)
    files = bench.center("sync", "files")["data"]
    assert [f["path"] for f in files["files"]] == ["preferences.json"] and files["files"][0]["size"] > 0, files
    assert [e["path"] for e in files["excluded"][:2]] == ["keybinds.json", "power-auto.json"]
    assert "screens" in files["excluded"][2]["path"] and "terminalCommand" in files["excluded"][2]["path"], files
    bundle = bench.home / "paquete.json"
    plan = bench.center("sync", "export", str(bundle))["data"]["plan"]
    assert plan["undo"] is None and not bundle.exists(), plan
    bench.apply("sync", "export", str(bundle))
    assert "screens" not in json.loads(bundle.read_text())["files"]["preferences.json"]
    taken = bench.center("sync", "export", str(bundle), code=1, error="failed")
    assert taken["error"]["next"]["action"] == "choose-path", taken
    (bench.home / "enlace.json").symlink_to(bundle)
    for verb in ("export", "diff", "import"):
        bench.center("sync", verb, str(bench.home / "enlace.json"), code=1, error="failed")
        for bad in ("paquete.json", str(bench.home / "x/../paquete.json")):
            bench.center("sync", verb, bad, code=2, error="failed")
    other = json.loads(bundle.read_text())
    other["files"]["preferences.json"] |= {"reducedMotion": True, "terminalCommand": ["sh"]}
    del other["files"]["preferences.json"]["only"]
    bundle.write_text(json.dumps(other))
    before = bench.stored.read_text()
    shown = bench.center("sync", "diff", str(bundle))["data"]
    (entry,) = shown["files"]
    assert entry["change"] == "modified" and {"screens", "terminalCommand", "enabledIntegrations"} <= set(shown["machine"]), shown
    assert '-  "only": "here"' in entry["diff"] and '+  "reducedMotion": true' in entry["diff"], entry["diff"]
    assert '"sh"' not in entry["diff"] and entry["diff"].startswith("--- preferences.json") and bench.stored.read_text() == before
    assert bench.center("sync", "backups")["data"] == {"backups": []}, "a diff writes nothing"
    plan = bench.center("sync", "import", str(bundle))["data"]["plan"]
    assert "2 clave" in plan["steps"][0] and plan["undo"] is None, plan
    bench.preferences(*bench.enabled, **mine | {"only": "changed"})
    bench.center("sync", "import", str(bundle), "--apply", plan["token"], code=1, error="plan_stale")
    bench.preferences(*bench.enabled, **mine)
    done = bench.apply("sync", "import", str(bundle))
    now = json.loads(bench.stored.read_text())
    assert now["reducedMotion"] is True and now["terminalCommand"] == ["kitty"] and "only" not in now, now
    backup = done["result"]["backup"]
    assert done["plan"]["undo"]["args"] == ["sync", "restore", backup] and "warning" not in done["result"], done
    assert "qs -p" in bench.launched.read_text(), "the shell reads the file again"
    (saved,) = bench.center("sync", "backups")["data"]["backups"]
    assert saved["id"] == backup and saved["files"] == ["preferences.json"] and saved["created"].endswith("Z"), saved
    same = bench.center("sync", "diff", str(bundle))["data"]["files"][0]
    assert same["change"] == "same" and same["diff"] == "", same
    time.sleep(1.1)
    back = bench.apply("sync", "restore", backup)
    assert json.loads(bench.stored.read_text())["only"] == "here" and back["plan"]["undo"]["args"][2] != backup, back
    bench.center("sync", "restore", "20200101T000000Z", code=1, error="not_found")
    bench.center("sync", "restore", "..", code=2, error="failed")
    (bench.home / "roto.json").write_text("{")
    for verb in ("diff", "import"):
        bench.center("sync", verb, str(bench.home / "roto.json"), code=1, error="failed")
    assert not bench.server.seen


CASES = {"apagada": (switched_off,), "weather": (weather,), "places": (places,), "tiles": (tiles,), "climate": (climate,),
         "sync": (sync,)}
H.CASES, H.Bench = CASES, Bench

if __name__ == "__main__":
    H.main(__file__, lambda name: "", "Open-Meteo and OpenStreetMap, and the local sync and wallpapers")
