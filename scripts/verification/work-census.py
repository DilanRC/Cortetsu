#!/usr/bin/env python3
"""Census of the work the shell repeats: every repeating timer and every helper
that prints for as long as someone looks (plan 7.0, P04.01).

Frequency and stop condition come from the QML; the reason comes from REASONS
below, by file and order of appearance. A repetition without a reason, or a
reason without its repetition, fails, so a new poll cannot arrive unnoticed.

    work-census.py            Markdown on stdout
    work-census.py --check F  fail if F differs from the tree
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

# kind: vista (a surface on screen), tarea (something the user started or
# scheduled), reintento (bounded recovery), fondo (runs with nobody looking).
REASONS: dict[str, list[tuple[str, str]]] = {
    "modules/CortetsuPolicyBridge.qml": [
        ("reintento", "Conectar con el coordinador; para al conseguirlo"),
        ("fondo", "Confirmar cada 20 s que el coordinador de automatización sigue vivo"),
        ("tarea", "Releer una acción pedida hasta verla aplicada")],
    "modules/CortetsuRecorder.qml": [("tarea", "Duración de la grabación en marcha")],
    "modules/CortetsuRetryTimer.qml": [("reintento", "Espera creciente de los avisos; para al conseguirlo o al agotar intentos")],
    "modules/alarm/AlarmCard.qml": [("vista", "Minutos que faltan para la alarma")],
    "modules/bar/popouts/CortetsuMediaPopup.qml": [("vista", "Posición de lo que suena")],
    "modules/center/sections/CalendarSection.qml": [("vista", "Cambio de día y de hora")],
    "modules/center/sections/GitHubRun.qml": [("vista", "Ejecución de CI que se está mirando y no ha terminado")],
    "modules/center/sections/VercelDeployment.qml": [("vista", "Despliegue que se está mirando y no ha terminado")],
    "modules/dashboard/DashMediaPlayer.qml": [("vista", "Posición de lo que suena")],
    "modules/dashboard/Today.qml": [("vista", "Hora de los próximos eventos")],
    "modules/desktop/widgets/AgendaWidget.qml": [("vista", "Sincronizar la agenda del widget a la vista")],
    "modules/hardware/EnergyPage.qml": [("vista", "Consumo y batería")],
    "modules/hardware/HardwareHealthProbe.qml": [("vista", "Salud de discos y servicios")],
    "modules/hardware/HardwareTelemetry.qml": [("vista", "Lectura compartida del Centro de Hardware")],
    "modules/hardware/PortsProbe.qml": [("vista", "Puertos en escucha")],
    "modules/hardware/PowerAutomationPage.qml": [("vista", "Estado del servicio de energía")],
    "modules/hardware/PowerPage.qml": [("vista", "Perfil y límites de energía")],
    "modules/hardware/ShellDiagnosis.qml": [("vista", "Diagnóstico de Cortetsu, solo abierto")],
    "modules/keyboards/KeyboardsBackend.qml": [("tarea", "Esperar la respuesta de la prueba de teclado")],
    "modules/lock/LockClock.qml": [("vista", "Movimiento ambiental del bloqueo; para con las pantallas apagadas o movimiento reducido")],
    "modules/lock/LockMusicCard.qml": [("vista", "Posición de lo que suena")],
    "modules/osd/FullContent.qml": [("vista", "Posición de lo que suena")],
    "modules/session/Content.qml": [("tarea", "Cuenta atrás de la acción de sesión elegida")],
    "modules/wallpaper/WallpaperRotation.qml": [("tarea", "Rotación de fondos, si está encendida")],
    "modules/wallpaper/WorkshopBrowser.qml": [("vista", "Descargas del Workshop que se siguen")],
    "services/ConnectivityBluetooth.qml": [("tarea", "Releer BlueZ hasta confirmar el cambio pedido")],
    "services/Cpu.qml": [("vista", "Temperatura del procesador"), ("vista", "Carga del procesador")],
    "services/DisplayTransaction.qml": [("tarea", "Cuenta atrás de la vista previa de pantalla")],
    "services/Gpu.qml": [("vista", "Lectura de las tarjetas; no despierta una suspendida")],
    "services/Lyrics.qml": [("vista", "Línea de la letra que toca")],
    "services/Memory.qml": [("vista", "Memoria usada")],
    "services/NetworkUsage.qml": [("vista", "Tráfico por interfaz")],
    "services/Notifs.qml": [("fondo", "Texto «hace 5 min» de los avisos guardados; un solo reloj para todos")],
    "services/Orbital.qml": [("fondo", "Latido del supervisor de fondos: si el shell muere, el supervisor lo sabe")],
    "services/Storage.qml": [("vista", "Espacio del disco")],
    "services/SystemUpgrade.qml": [("tarea", "Progreso de la actualización del sistema en marcha")],
    "services/integrations/GitHubNotifications.qml": [("fondo", "Avisos de GitHub, solo con la integración encendida")],
    "services/integrations/VercelDeployments.qml": [("fondo", "Despliegues de Vercel, solo con la integración encendida")],
    "services/integrations/WeatherFeed.qml": [("fondo", "Clima, solo con la integración encendida")],
}
# When one started by code stops. Required for those: the rest say it in `running`.
STOPS = {
    "modules/CortetsuRetryTimer.qml": "Lo decide quien lo usa: mientras su archivo no esté listo",
    "modules/keyboards/KeyboardsBackend.qml": "Desde «Probar teclas» hasta terminar la prueba o cerrar la vista",
    "modules/lock/LockClock.qml": "Sesión bloqueada, tarjeta a la vista y movimiento permitido (LockCard)",
    "modules/session/Content.qml": "Desde elegir la acción hasta confirmarla, cancelarla, cerrar el menú o vencer el plazo",
    "services/ConnectivityBluetooth.qml": "Hasta que BlueZ lo confirma, falla o vence el plazo de la operación",
}
KINDS = {"vista": "Con una vista abierta", "tarea": "Por una tarea pedida", "reintento": "Reintento acotado", "fondo": "De fondo"}


def block(source: str, start: int) -> str:
    depth, index = 1, start
    while depth and index < len(source):
        depth += {"{": 1, "}": -1}.get(source[index], 0)
        index += 1
    return source[start:index - 1]


def prop(body: str, name: str) -> str:
    match = re.search(rf"(?:^|[;{{\s]){name}:\s*([^;\n]+)", body)
    return match[1].strip() if match else ""


def census() -> dict[str, list[tuple[str, str, str]]]:
    found: dict[str, list[tuple[str, str, str]]] = {}
    for path in sorted(ROOT.rglob("*.qml")):
        relative = str(path.relative_to(ROOT))
        if "tests" in path.parts or "target" in path.parts or path.name.endswith("Fixture.qml") or relative == "services/WatchProcess.qml":
            continue
        source = re.sub(r"^\s*//.*$", "", path.read_text(), flags=re.M)
        for match in re.finditer(r"\b(Timer|FrameAnimation|WatchProcess)\s*\{", source):
            body = block(source, match.end())
            if match[1] == "Timer" and prop(body, "repeat") != "true":
                continue
            if match[1] == "WatchProcess":
                every = re.search(r'"--watch",\s*"(\d+)"', body)
                item = ("ayudante", f"{int(every[1]) * 1000} ms" if every else "", prop(body, "active"))
            else:
                item = ("temporizador", prop(body, "interval"), prop(body, "running"))
            found.setdefault(relative, []).append(item)
    return found


def render(found: dict[str, list[tuple[str, str, str]]]) -> str:
    lines = ["# Censo de trabajo repetido", "",
             "Generado por `scripts/verification/work-census.py`; no lo edites a mano. Los procesos",
             "del shell están en Hardware → Procesos → Inicio y en `startup-components.json`.", "",
             "El dueño es el archivo. «Mientras» es a la vez lo que lo activa y lo que lo para.", "",
             "El motivo se escribe en ese script. Un temporizador nuevo sin motivo hace fallar la prueba.", ""]
    rows = [(kind, name, why, *item) for name, items in found.items() for (kind, why), item in zip(REASONS[name], items)]
    for kind, title in KINDS.items():
        chosen = [row for row in rows if row[0] == kind]
        lines += [f"## {title} ({len(chosen)})", "", "| Archivo | Motivo | Cada | Mientras |", "| --- | --- | --- | --- |"]
        for _, name, why, _, every, running in chosen:
            every = f"{every} ms" if every.isdigit() else f"`{every}`" if every and not every.endswith(" ms") else every
            running = f"`{running}`".replace("|", "\\|") if running else STOPS[name]
            lines.append(f"| `{name}` | {why} | {every} | {running} |")
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", type=Path)
    options = parser.parse_args()
    found = census()
    problems = [f"{name}: {len(found.get(name, []))} repeticiones y {len(REASONS.get(name, []))} motivos"
                for name in sorted(set(found) | set(REASONS)) if len(found.get(name, [])) != len(REASONS.get(name, []))]
    started = {name for name, items in found.items() for item in items if not item[2]}
    problems += [f"{name}: {'falta decir cuándo para' if name in started else 'sobra en STOPS'} (STOPS)" for name in sorted(started ^ set(STOPS))]
    if problems:
        print("\n".join(["Repeticiones sin motivo o motivos sin repetición (REASONS):", *problems]), file=sys.stderr)
        return 1
    text = render(found)
    if options.check:
        if options.check.read_text() != text:
            print(f"{options.check} no coincide con el árbol", file=sys.stderr)
            return 1
        print(f"OK: {sum(map(len, found.values()))} repeticiones con motivo")
        return 0
    sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
