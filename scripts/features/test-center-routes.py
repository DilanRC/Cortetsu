#!/usr/bin/env python3
"""The fifteen everyday tasks of docs/INTEGRATIONS_CENTER.md, done in the Integrations
Center with real keys and clicks and counted: a key or chord, a click or a whole
text is one step, and opening the window (SUPER+O) is the first. A task that
starts to need more steps than written here fails, and so does one that no
longer reaches its end. The helper is a double: no network and no account.
"""
import concurrent.futures
import copy
import sys
import tempfile
from pathlib import Path

from center_fixtures import TABLE, ambient, picture
from center_harness import Center

RETURN = 'key(Qt.Key_Return)'
UPDATER = """#!/bin/sh
[ "$1" = setup-state ] && echo '{"ready":false,"installed":false,"self":"/fake/self"}'
"""
# name: (steps before, steps now, windows before, script, the order it must end in)
# «Before» was walked on the real pages on 2026-12-24 (docs/design/AUDITORIA-2026-12-24.md).
ROUTES = {
    "Qué requiere mi atención": (16, 1, 2, ['check(sees("Corrige el cálculo de sombras") && sees("faro-web no se desplegó") && sees("Repasar el tema 4"), "all of it at once")'], ["home"]),
    "Por qué falló una CI y reintentar": (10, 3, 1, ['key(Qt.Key_Space)', 'wait(600)', 'check(sees("sombra fuera de rango"), "the line with the error, in the plan")', RETURN, 'wait(600)', 'check(sees("Reintento pedido a GitHub"), "done")'],
                                          ["github", "rerun", "taller/faro", "71", "--failed", "--why", "--apply"]),
    "Por qué falló un despliegue y repetirlo": (12, 4, 1, ['key(Qt.Key_J)', 'key(Qt.Key_Space)', 'wait(600)', 'check(sees("«npm run build» terminó con 1"), "why, in the plan")', RETURN, 'wait(600)', 'check(sees("Despliegue pedido a Vercel"), "done")'],
                                                ["vercel", "redeploy"]),
    "Empezar un issue": (26, 8, 4, ['key(Qt.Key_Slash)', 'type("sombras")', 'wait(700)', RETURN, 'wait(700)', 'click("githubTask")', 'wait(500)', RETURN, 'wait(600)', 'click("githubStart")', 'wait(1200)', 'check(sees("/home/prueba/faro"), "the plan names the only folder")', RETURN, 'wait(600)'],
                         ["github", "start", "taller/faro", "14"]),
    "Apuntar un evento con fecha y hora": (12, 5, 1, ['key(Qt.Key_C)', 'type("Tutoria manana a las 10")', 'wait(900)', RETURN, 'wait(500)', 'check(sees("Crear «Tutoría»"), "the plan")', RETURN, 'wait(600)', 'check(sees("Evento creado"), "done")'], ["calendar", "create"]),
    "Reservar estudio antes de una entrega": (8, 4, 1, ['clickIn("Entregar el informe de sombras", "Reservar tiempo")', 'wait(900)', 'click("studySlot0")', 'wait(500)', RETURN, 'wait(600)', 'check(sees("Bloque reservado"), "done")'], ["calendar", "create"]),
    "Completar una tarea": (5, 3, 1, ['clickIn("Repasar el tema 4", "Completar")', 'wait(500)', RETURN, 'wait(600)'], ["tasks", "done", "t2"]),
    "Actualizar conociendo los riesgos": (5, 4, 1, ['key(Qt.Key_G)', 'key(Qt.Key_U)', 'wait(800)', 'check(page.shown[0].name === "openssl", "the risky one first")', 'click("updateAll")', 'wait(900)'], ["updates", "risk"]),
    "Encontrar algo sin saber dónde está": (19, 4, 1, ['key(Qt.Key_Slash)', 'type("sombras")', 'wait(700)', RETURN, 'wait(600)', 'check(content.place.number === 14, "there")'], ["github", "item"]),
    "Copiar la IP de una máquina": (5, 4, 1, ['key(Qt.Key_G)', 'key(Qt.Key_L)', 'wait(800)', 'key(Qt.Key_Space)', 'wait(200)', 'check(sees("servidor: copiado"), "copied")'], ["tailscale", "status"]),
    # Of Centro 2.0. «Before» is the Center before it (89ceebbb), walked by this same double.
    "Ver qué hay que actualizar del AUR": (4, 3, 1, ['key(Qt.Key_G)', 'key(Qt.Key_A)', 'wait(900)', 'check(sees("material-maker"), "the updates")'], ["updates", "risk"]),
    "Abrir una máquina por su nombre": (7, 4, 1, ['key(Qt.Key_Slash)', 'type("servidor")', 'wait(700)', RETURN, 'wait(700)', 'check(content.place.id === "2", "there")'], ["tailscale", "status"]),
    "Desconectar Tailscale": (5, 5, 1, ['key(Qt.Key_Slash)', 'type("desconectar tail")', 'wait(700)', RETURN, 'wait(600)', 'check(sees("tailscale down"), "the plan")', RETURN, 'wait(600)'], ["tailscale", "disconnect", "--apply"]),
    "Ir a instalar los arreglos de seguridad": (5, 4, 1, ['key(Qt.Key_G)', 'key(Qt.Key_S)', 'wait(900)', 'check(sees("AVG-1"), "what has a fix")', 'click("securityUpdate")', 'wait(500)'], ["security", "list"]),
    "Poner mi lugar en el tiempo": (8, 8, 1, ['key(Qt.Key_G)', 'key(Qt.Key_E)', 'wait(900)', 'click("mapSearch")', 'type("Liberia")', RETURN, 'wait(600)', 'click("mapPlace0")', 'wait(700)', 'click("weatherKeep")', 'wait(500)', 'check(CortetsuConfig.weatherLocation === "10.63,-85.44", "mine")'], ["map", "search"]),
}


def walk(center, index):
    name = list(ROUTES)[index]
    before, now, windows, script, order = ROUTES[name]
    folder = center.folder / f"pictures{index}"
    folder.mkdir()
    for image in ("tile", "wall", "a", "faro", "montaña"):
        picture(folder / f"{image}.png", 256, [(40, 60, 90), (90, 110, 130)])
    said = center.play(f"route{index}", ['open()', 'wait(900)', *script], TABLE | ambient(folder), env={"CENTER_LIBRARY": str(folder)}, programs={"cortetsu-system-update": UPDATER})
    assert any(words[:len(order)] == order for words in said), f"{name}: never asked for {order}: {said}"
    assert center.presses <= now, f"{name}: {center.presses} steps, it took {now}"
    if name.startswith("Actualizar"):
        assert any("pkexec /fake/self install all" in line for line in center.opened), center.opened
    return f"| {index + 1} | {name} | {before} | {center.presses} | {windows} | 1 |"


def main() -> None:
    with tempfile.TemporaryDirectory(prefix="cortetsu-center-") as temporary:
        base = Center(Path(temporary))
        failed = []
        print("| # | Tarea | Pasos antes | Pasos ahora | Ventanas antes | Ventanas ahora |\n| --- | --- | --- | --- | --- | --- |")
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            for future in [pool.submit(walk, copy.copy(base), index) for index in range(len(ROUTES))]:
                try:
                    print(future.result())
                except AssertionError as error:
                    failed.append(str(error))
    if failed:
        sys.exit("FAIL: center routes\n" + "\n".join(failed))
    print("PASS: the fifteen everyday tasks end where they should, in no more steps than written")


if __name__ == "__main__":
    main()
