#!/usr/bin/env python3
"""Mixed scale: the Hub, the OSD, the launcher and the Overview fit each monitor's logical size.

Two headless outputs run at different scales (CORTETSU_TEST_SCALES, default
"1,1.5"; see Session.apply_scales). On each one the test opens the launcher
and the Overview, shows the OSD, and compares what Hyprland reports
(`hyprctl -j layers`) and what the shell reports (`miniOsd placement`,
`overview inspect`) with the output's logical size, physical size / scale:

- every Cortetsu layer of the output lies inside it, with nothing past an edge;
- the launcher and the Overview cover it exactly;
- the Hub keeps clear of the sides and rests on the bottom edge;
- the OSD's area is the logical size and its rectangle stays inside it, clear of the Hub;
- the Overview's cards fit its width;
- Ajustes (a floating window), the wallpaper manager and the hardware page lie inside it.

Control rojo: the same comparison made against the physical size (what a width
in physical pixels would assume) must fail on the scaled output, or the test
could not tell the two apart.

    python3 scripts/verification/nested-regressions.py   # first free eDP-1 workspace, never 2
    python3 scripts/integration/ws2_run.py --workspace N LOG -- python3 scripts/features/test-mixed-scale-nested.py
    CORTETSU_TEST_SCALES=1.25,2 ... (any pair; Hyprland moves a scale that leaves a fractional logical size and the harness stops)
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

FAILURES = ("TypeError", "ReferenceError", "Unable to assign", "is not a type")
# Not a failure of this test: an Overview with a window in it already logs these
# at scale 1 (WindowCard.qml sourceSize.height, F4 triage "Estado de los incrementos").
KNOWN = "WindowCard.qml"
# Layers that do not draw a surface: a 1 px marker that keeps the border exclusion alive.
MARKERS = {"cortetsu-border-exclusion"}
# The drawers area is one logical pixel short of the output on each axis (frame rounding).
SLACK = 2


class GeometryMismatch(AssertionError):
    """A surface does not match the expected output size (the only failure the red control accepts)."""


def require(condition: bool, message: str) -> None:
    if not condition:
        raise GeometryMismatch(message)


def natural(name: str) -> tuple[str, int]:
    """HEADLESS-2 before HEADLESS-10."""
    prefix, _, number = name.rpartition("-")
    return prefix, int(number) if number.isdigit() else 0


def extent(m: dict, physical: bool = False) -> tuple[int, int]:
    """Width and height the output is expected to have: logical, or physical for the control."""
    if physical:
        return m["width"], m["height"]
    return round(m["width"] / m["scale"]), round(m["height"] / m["scale"])


def layers_of(session: H.Session, name: str) -> dict[str, list[dict]]:
    found: dict[str, list[dict]] = {}
    for level in ((session.hjson("layers") or {}).get(name) or {}).get("levels", {}).values():
        for layer in level:
            if layer["namespace"].startswith("cortetsu-") and layer["namespace"] not in MARKERS:
                found.setdefault(layer["namespace"], []).append(layer)
    return found


def check_layers(session: H.Session, m: dict, opened: str, covers: str | None, physical: bool = False) -> None:
    """Every Cortetsu layer inside the output; `covers` (a namespace) fills it."""
    width, height = extent(m, physical)
    layers = layers_of(session, m["name"])
    for namespace, entries in layers.items():
        for layer in entries:
            require(layer["x"] >= m["x"] and layer["y"] >= m["y"]
                    and layer["x"] + layer["w"] <= m["x"] + width and layer["y"] + layer["h"] <= m["y"] + height,
                    f"{opened}: {namespace} {layer['x']},{layer['y']} {layer['w']}x{layer['h']} sale de {m['name']} ({width}x{height} en {m['x']},{m['y']})")
    if covers:
        assert covers in layers, f"{opened}: sin capa {covers} en {m['name']}: {sorted(layers)}"
        layer = layers[covers][0]
        require((layer["x"], layer["y"], layer["w"], layer["h"]) == (m["x"], m["y"], width, height),
                f"{opened}: {covers} {layer['w']}x{layer['h']} no cubre {m['name']} ({width}x{height})")
    hubs = layers.get("cortetsu-bottom-hub", [])
    assert hubs, f"{opened}: sin Hub en {m['name']}"
    hub = hubs[0]
    require(hub["x"] > m["x"] and hub["x"] + hub["w"] < m["x"] + width, f"{opened}: el Hub toca un lado de {m['name']}: {hub}")
    require(m["y"] + height - (hub["y"] + hub["h"]) <= 8 and hub["y"] + hub["h"] <= m["y"] + height,
            f"{opened}: el Hub no descansa en el borde inferior de {m['name']}: {hub}")


def check_osd(session: H.Session, m: dict, physical: bool = False) -> None:
    width, height = extent(m, physical)
    session.focus_monitor(m["name"])
    assert session.ipc("miniOsd", "preview", "volume").stdout.strip() == "shown"
    H.wait_for(lambda: session.ipc("miniOsd", "isShown").stdout.strip() == "true", f"OSD en {m['name']}")
    placement = json.loads(session.ipc("miniOsd", "placement").stdout)
    area_w, area_h = placement["area"]
    x, y, w, h = placement["rect"]
    require(abs(area_w - width) <= SLACK and abs(area_h - height) <= SLACK,
            f"OSD de {m['name']}: area {area_w}x{area_h}, tamaño esperado {width}x{height}")
    require(x >= 0 and y >= 0 and x + w <= area_w and y + h <= area_h, f"OSD de {m['name']} fuera de su área: {placement}")
    require(placement["clearOfHub"], f"OSD de {m['name']} sobre el Hub: {placement}")


def check_overview(session: H.Session, m: dict) -> None:
    width, _ = extent(m)
    entry = next(e for e in json.loads(session.ipc("overview", "inspect").stdout) if e["screen"] == m["name"])
    assert entry["open"] and entry["cards"] >= 1, f"Overview de {m['name']}: {entry}"
    require(entry["columns"] * entry["cardWidth"] <= width, f"Overview de {m['name']}: {entry['columns']} x {entry['cardWidth']} no cabe en {width}")


def settings_window(session: H.Session, name: str) -> dict | None:
    return next((c for c in session.hjson("clients") or []
                 if c["title"] == "Ajustes de Cortetsu" and c["monitor"] == next(
                     (m["id"] for m in session.monitors() if m["name"] == name), None)), None)


def check_settings(session: H.Session, m: dict) -> None:
    """Ajustes is a floating window: its rectangle (logical, global) lies inside the output's logical rectangle."""
    width, height = extent(m)
    name = m["name"]
    session.focus_monitor(name)
    session.ipc("drawers", "toggle", "settings")
    H.wait_for(lambda: settings_window(session, name), f"ventana de Ajustes en {name}")
    window = H.settled(lambda: json.dumps(settings_window(session, name)["size"] + settings_window(session, name)["at"]),
                       f"tamaño de Ajustes en {name}")
    window = settings_window(session, name)
    (x, y), (w, h) = window["at"], window["size"]
    try:
        require(x >= m["x"] and y >= m["y"] and x + w <= m["x"] + width and y + h <= m["y"] + height,
                f"Ajustes {x},{y} {w}x{h} sale de {name} ({width}x{height} en {m['x']},{m['y']})")
    finally:
        session.ipc("drawers", "toggle", "settings")
        H.wait_for(lambda: not settings_window(session, name), f"Ajustes cerrado en {name}")


def check_retained(session: H.Session, m: dict, label: str, open_it, close_it) -> None:
    """A retained surface (wallpaper manager, hardware) stays inside the output."""
    name = m["name"]
    session.focus_monitor(name)
    open_it()
    H.wait_for(lambda: "cortetsu-retained-surfaces" in layers_of(session, name), f"capa de {label} en {name}")
    H.settled(lambda: layers_of(session, name)["cortetsu-retained-surfaces"][0]["w"], f"ancho de {label} en {name}")
    try:
        check_layers(session, m, label, "cortetsu-retained-surfaces")
    finally:
        close_it()
        H.wait_for(lambda: "cortetsu-retained-surfaces" not in layers_of(session, name), f"{label} cerrado en {name}")


def surfaces(session: H.Session, name: str, physical: bool = False) -> list[str]:
    """Check Hub, launcher, Overview and OSD of one output.

    Against the logical size a mismatch raises. Against the physical size (the
    red control) it is recorded by surface and returned: a wait that times out
    is not a mismatch and still raises.
    """
    failed: list[str] = []

    def attempt(label: str, check) -> None:
        try:
            check()
        except GeometryMismatch:
            if not physical:
                raise
            failed.append(label)
    m = next(item for item in session.monitors() if item["name"] == name)
    session.focus_monitor(name)
    attempt("Hub", lambda: check_layers(session, m, "reposo", None, physical))
    session.ipc("drawers", "toggle", "launcher")
    H.wait_for(lambda: session.launcher_states().get(name), f"launcher en {name}")
    H.wait_for(lambda: "cortetsu-launcher" in layers_of(session, name), f"capa del launcher en {name}")
    H.settled(lambda: layers_of(session, name)["cortetsu-launcher"][0]["w"], f"ancho del launcher en {name}")
    attempt("launcher", lambda: check_layers(session, m, "launcher", "cortetsu-launcher", physical))
    session.ipc("drawers", "toggle", "launcher")
    H.wait_for(lambda: not session.launcher_states().get(name), f"launcher cerrado en {name}")
    H.wait_for(lambda: "cortetsu-launcher" not in layers_of(session, name), f"capa del launcher cerrada en {name}")
    session.ipc("overview", "open")
    H.wait_for(lambda: any(e["screen"] == name and e["open"] for e in json.loads(session.ipc("overview", "inspect").stdout)),
               f"Overview en {name}")
    H.wait_for(lambda: "cortetsu-retained-surfaces" in layers_of(session, name), f"capa del Overview en {name}")
    attempt("overview", lambda: check_layers(session, m, "overview", "cortetsu-retained-surfaces", physical))
    if not physical:
        check_overview(session, m)
    session.ipc("overview", "close")
    H.wait_for(lambda: "cortetsu-retained-surfaces" not in layers_of(session, name), f"Overview cerrado en {name}")
    attempt("osd", lambda: check_osd(session, m, physical))
    if not physical:
        check_settings(session, m)
        check_retained(session, m, "wallpaperManager",
                       lambda: session.ipc("drawers", "toggle", "wallpaperManager"),
                       lambda: session.ipc("drawers", "toggle", "wallpaperManager"))
        check_retained(session, m, "hardware",
                       lambda: session.ipc("drawers", "toggle", "hardware"),
                       lambda: session.ipc("drawers", "toggle", "hardware"))
    return failed


def main() -> int:
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: requiere una sesión Wayland para anidar Hyprland")
        return 0
    if missing := H.missing_tools():
        print(f"SKIP: faltan {', '.join(missing)}")
        return 0
    os.environ.setdefault("CORTETSU_TEST_SCALES", "1,1.5")
    scales = [float(value) for value in os.environ["CORTETSU_TEST_SCALES"].split(",")]
    assert len(set(scales)) == len(scales) and len(scales) >= 2, f"hacen falta escalas distintas: {scales}"
    with tempfile.TemporaryDirectory(prefix="cz4-mixedscale-") as temporary:
        session = H.Session(Path(temporary))
        try:
            session.start(outputs=len(scales) + 1)
            # The harness recorded what it asked for, by output name.
            names = sorted(session.scaled, key=natural)
            session.start_client()
            for name in names:
                m = next(item for item in session.monitors() if item["name"] == name)
                assert m["scale"] == session.scaled[name], (name, m["scale"], session.scaled[name])
                print(f"{name}: {m['width']}x{m['height']} físico, escala {m['scale']}, lógico {extent(m)[0]}x{extent(m)[1]}", flush=True)
            # Each output in turn, then the first again: opening on one must not leave the other's geometry changed.
            for name in [*names, names[0]]:
                surfaces(session, name)
                print(f"ok  {name}: capas, launcher, Overview, OSD, Ajustes, fondos y hardware caben en su tamaño lógico", flush=True)
            scaled = next(n for n in names if session.scaled[n] != 1)
            failed = surfaces(session, scaled, physical=True)
            assert sorted(failed) == ["Hub", "launcher", "osd", "overview"], \
                f"el control rojo no distingue píxeles físicos de lógicos en {scaled}: solo fallan {failed}"
            print(f"ok  control rojo: con el tamaño físico fallan {failed} en {scaled}", flush=True)
            log = (session.logs / "qs.log").read_text(errors="replace")
            lines = log.splitlines()
            loops = [line for line in lines if "Binding loop" in line]
            unknown = [line for line in loops if KNOWN not in line]
            bad = [line for line in lines if any(marker in line for marker in FAILURES)] + unknown
            print(f"aviso: {len(loops) - len(unknown)} «Binding loop» conocidos de WindowCard.qml (también a escala 1)", flush=True)
            assert not bad, "\n".join(bad[:12])
            assert not session.crash_reports(), "Quickshell cayó durante la prueba"
        finally:
            session.stop()
    print(f"PASS: con las escalas {os.environ['CORTETSU_TEST_SCALES']}, el Hub, el OSD, el launcher y el Overview caben en el tamaño lógico de cada pantalla")
    return 0


if __name__ == "__main__":
    sys.exit(main())
