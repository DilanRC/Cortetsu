#!/usr/bin/env python3
"""The ten everyday tasks of docs/INTEGRATIONS_CENTER.md, done in the Integrations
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

from center_fixtures import TABLE
from center_harness import Center

RETURN = 'key(Qt.Key_Return)'
UPDATER = """#!/bin/sh
[ "$1" = setup-state ] && echo '{"ready":false,"installed":false,"self":"/fake/self"}'
"""
# name: (steps before, steps now, windows before, script, the order it must end in)
# «Before» was walked on the real pages on 2026-12-24 (docs/design/AUDITORIA-2026-12-24.md).
ROUTES = {
    "Qué requiere mi atención": (16, 1, 2, ['check(sees("Corrige el cálculo de sombras") && sees("faro-web no se desplegó") && sees("Repasar el tema 4"), "all of it at once")'], ["home"]),
    "Por qué falló una CI y reintentar": (10, 4, 1, [RETURN, 'wait(900)', 'check(sees("sombra fuera de rango"), "the line with the error")', 'click("githubRerunFailed")', 'wait(500)', RETURN, 'wait(600)', 'check(sees("Reintento pedido a GitHub"), "done")'],
                                          ["github", "rerun", "taller/faro", "71", "--failed", "--apply"]),
    "Por qué falló un despliegue y repetirlo": (12, 5, 1, ['key(Qt.Key_J)', RETURN, 'wait(900)', 'check(sees("Error: no existe el módulo"), "why")', 'click("vercelRedeploy")', 'wait(400)', RETURN, 'wait(600)', 'check(sees("Despliegue pedido a Vercel"), "done")'],
                                                ["vercel", "redeploy"]),
    "Empezar un issue": (26, 9, 4, ['key(Qt.Key_Slash)', 'type("sombras")', 'wait(700)', RETURN, 'wait(700)', 'click("githubTask")', 'wait(500)', RETURN, 'wait(600)', 'click("githubStart")', 'wait(900)', 'click("startFolder0")', 'wait(500)', RETURN, 'wait(600)'],
                         ["github", "start", "taller/faro", "14"]),
    "Apuntar un evento con fecha y hora": (12, 5, 1, ['key(Qt.Key_C)', 'type("Tutoria manana a las 10")', 'wait(900)', RETURN, 'wait(500)', 'check(sees("Crear «Tutoría»"), "the plan")', RETURN, 'wait(600)', 'check(sees("Evento creado"), "done")'], ["calendar", "create"]),
    "Reservar estudio antes de una entrega": (8, 4, 1, ['clickIn("Entregar el informe de sombras", "Reservar tiempo")', 'wait(900)', 'click("studySlot0")', 'wait(500)', RETURN, 'wait(600)', 'check(sees("Bloque reservado"), "done")'], ["calendar", "create"]),
    "Completar una tarea": (5, 3, 1, ['clickIn("Repasar el tema 4", "Completar")', 'wait(500)', RETURN, 'wait(600)'], ["tasks", "done", "t2"]),
    "Actualizar conociendo los riesgos": (5, 4, 1, ['key(Qt.Key_G)', 'key(Qt.Key_U)', 'wait(800)', 'check(page.shown[0].name === "openssl", "the risky one first")', 'click("updateAll")', 'wait(900)'], ["updates", "risk"]),
    "Encontrar algo sin saber dónde está": (19, 4, 1, ['key(Qt.Key_Slash)', 'type("sombras")', 'wait(700)', RETURN, 'wait(600)', 'check(content.place.number === 14, "there")'], ["github", "item"]),
    "Copiar la IP de una máquina": (5, 4, 1, ['key(Qt.Key_G)', 'key(Qt.Key_L)', 'wait(800)', 'key(Qt.Key_Space)', 'wait(200)', 'check(sees("servidor: copiado"), "copied")'], ["tailscale", "status"]),
}


def walk(center, index):
    name = list(ROUTES)[index]
    before, now, windows, script, order = ROUTES[name]
    said = center.play(f"route{index}", ['open()', 'wait(900)', *script], TABLE, programs={"cortetsu-system-update": UPDATER})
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
    print("PASS: the ten everyday tasks end where they should, in no more steps than written")


if __name__ == "__main__":
    main()
