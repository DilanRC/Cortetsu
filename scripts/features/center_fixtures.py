"""Answers of `cortetsu-center` for the window tests: one invented account whose
sections point at each other as the real ones do."""
import datetime
import struct
import zlib

NOW = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)


def at(**delta):
    return (NOW + datetime.timedelta(**delta)).isoformat().replace("+00:00", "Z")


def repo(name, **more):
    owner, short = name.split("/")
    return {"fullName": name, "name": short, "owner": owner, "description": "Repositorio de prueba", "private": False, "fork": False,
            "archived": False, "defaultBranch": "main", "stars": 12, "openIssuesAndPulls": 3, "pushedAt": at(hours=-2),
            "url": f"https://github.com/{name}"} | more


def item(number, kind="issue", **more):
    return {"repo": "taller/faro", "number": number, "title": f"Elemento {number}", "kind": kind, "state": "open", "author": "ana",
            "labels": [], "draft": False, "comments": 2, "createdAt": at(days=-3), "updatedAt": at(hours=-1),
            "url": f"https://github.com/taller/faro/issues/{number}"} | more


def run(identifier=71, **more):
    return {"id": identifier, "number": identifier - 60, "attempt": 1, "workflow": "CI", "title": "Corrige el cálculo de sombras",
            "branch": "sombras", "sha": "a1b2c3d4e5f6", "event": "push", "status": "completed", "conclusion": "failure",
            "createdAt": at(minutes=-50), "updatedAt": at(minutes=-42), "url": f"https://github.com/taller/faro/actions/runs/{identifier}",
            "rerunnable": True} | more


ISSUE = item(14, title="Las sombras parpadean al rotar la cámara", labels=[{"name": "render", "color": "aa0000"}, {"name": "error", "color": "00aa00"}],
             body="Al girar la cámara **más de 90°** las sombras parpadean.\n\n1. Abrir `escena.blend`\n2. Rotar la vista\n\n- [x] Reproducido en GPU\n- [ ] En CPU\n\n![captura](https://example.invalid/x.png)",
             bodyTruncated=False, head=None, base=None, checks=[], checksState="none")
PULL = item(15, "pr", title="Corrige el cálculo de sombras", body="Cierra #14.", bodyTruncated=False,
            head={"ref": "sombras", "sha": "a1b2c3d4", "repo": "taller/faro"}, base="main", checksState="failure",
            checks=[{"name": "pruebas", "kind": "check", "status": "completed", "conclusion": "failure", "url": "https://github.com/x", "runId": 71},
                    {"name": "formato", "kind": "check", "status": "completed", "conclusion": "success", "url": "https://github.com/y", "runId": 71}])
STEP = {"number": 1, "name": "Compilar", "status": "completed", "conclusion": "success", "durationSeconds": 40}

GITHUB = {
    "github repos": {"data": {"repos": [repo("taller/faro", description="Motor de escenas para la clase de gráficos"),
                                        repo("taller/apuntes", private=True, description="Apuntes del semestre", openIssuesAndPulls=0),
                                        repo("ana/puntos", fork=True, description=None, pushedAt=at(days=-40))]}},
    "github attention": {"data": {"notifications": [], "reviewRequests": [item(16, "pr", title="Sube la versión del exportador")],
                                  "failingPulls": [], "failingRuns": [run() | {"repo": "taller/faro"}]}},
    "github repo taller/faro": {"data": repo("taller/faro", description="Motor de escenas para la clase de gráficos") | {"openIssues": 2, "openPulls": 2}},
    "github items taller/faro --kind pr": {"data": {"repo": "taller/faro", "kind": "pr", "state": "open", "total": 2,
                                                    "items": [item(15, "pr", title=PULL["title"]), item(16, "pr", title="Sube la versión del exportador", draft=True)]}},
    "github items taller/faro --kind issue": {"data": {"repo": "taller/faro", "kind": "issue", "state": "open", "total": 2,
                                                       "items": [item(14, title=ISSUE["title"], labels=ISSUE["labels"]), item(12, title="Exportar a glTF")]}},
    "github item taller/faro 14": {"data": ISSUE},
    "github item taller/faro 15": {"data": PULL},
    "github runs taller/faro": {"data": {"repo": "taller/faro", "runs": [run(), run(70, conclusion="success", title="Añade luces de área", branch="main"),
                                                                         run(69, status="in_progress", conclusion=None, title="Prueba de humo")]}},
    "github run taller/faro 71": {"data": run() | {"repo": "taller/faro", "jobs": [
        {"id": 1, "name": "pruebas", "status": "completed", "conclusion": "failure", "url": "https://github.com/x", "startedAt": at(minutes=-50),
         "durationSeconds": 312, "steps": [STEP, STEP | {"number": 2, "name": "Probar sombras", "conclusion": "failure"}]},
        {"id": 2, "name": "formato", "status": "completed", "conclusion": "success", "url": "https://github.com/y", "startedAt": at(minutes=-50),
         "durationSeconds": 21, "steps": [STEP]}]}},
    "github log taller/faro 71": {"data": {"repo": "taller/faro", "runId": 71, "total": 60, "truncated": False, "firstError": 41, "lines": [
        {"source": "pruebas · Probar sombras", "text": "error: sombra fuera de rango en render/sombras.rs:88" if index == 41 else f"prueba {index} ... ok"}
        for index in range(60)]}},
    "github rerun taller/faro 71": {"plan": {"title": "Reintentar la ejecución CI #11", "account": "ana", "target": "taller/faro",
                                             "why": "pruebas · Probar sombras: error: sombra fuera de rango en render/sombras.rs:88",
                                             "steps": ["GitHub repite los trabajos que fallaron en la rama sombras"]}, "result": {"runId": 71, "failedOnly": True}},
    "github clones taller/faro": {"data": {"repo": "taller/faro", "clones": [{"path": "/home/prueba/faro", "branch": "main"}]}},
    "github start taller/faro 14": {"plan": {"title": "Empezar la issue #14", "account": "ana", "target": "/home/prueba/faro",
                                             "steps": ["Crear la rama 14-las-sombras-parpadean desde main", "Cambiar a ella"],
                                             "undo": {"label": "volver a main y borrar la rama", "args": ["github", "start-undo", "taller/faro", "14", "--path", "/home/prueba/faro"]}},
                                    "result": {"branch": "14-las-sombras-parpadean", "path": "/home/prueba/faro", "created": True, "previous": "main"}},
    "github start-undo taller/faro 14": {"plan": {"title": "Volver a main", "account": "local", "target": "/home/prueba/faro", "steps": ["Volver a main", "Borrar la rama"]}},
}


def deployment(identifier, state="READY", **more):
    return {"id": identifier, "name": "faro-web", "projectId": "p1", "state": state, "target": "production", "url": "https://faro.example.invalid",
            "branch": "main", "commit": "a1b2c3d4e5", "commitMessage": "Página de la escena", "repo": "taller/faro", "createdAt": at(hours=-3),
            "inspectorUrl": "https://vercel.com/x"} | more


BROKEN = deployment("d2", "ERROR", target="preview", branch="sombras", commitMessage="Corrige el cálculo de sombras", createdAt=at(minutes=-40))
VERCEL = {
    "vercel projects": {"data": {"projects": [
        {"id": "p1", "name": "faro-web", "framework": "nextjs", "repo": "taller/faro", "production": {k: deployment("d1")[k] for k in ("id", "state", "url", "branch", "commit", "commitMessage", "createdAt")}},
        {"id": "p2", "name": "portafolio", "framework": "astro", "repo": None, "production": None}]}},
    "vercel attention": {"data": {"deployments": [BROKEN | {"project": "faro-web"}]}},
    "vercel deployments --project faro-web": {"data": {"deployments": [BROKEN, deployment("d1"), deployment("d0", "BUILDING", target="preview", branch="luces")]}},
    "vercel deployment d2": {"data": BROKEN | {"errorCode": "BUILD_FAILED", "errorMessage": "La orden «npm run build» terminó con 1", "errorLink": None, "buildingAt": at(minutes=-40),
                                               "readyAt": None, "durationSeconds": 48, "aliases": [], "creator": "ana"}},
    "vercel log d2": {"data": {"deploymentId": "d2", "total": 30, "truncated": False, "firstError": 22,
                               "lines": [{"source": "stderr" if n == 22 else "stdout", "text": "Error: no existe el módulo ./sombras" if n == 22 else f"paso {n}"} for n in range(30)]}},
    "vercel redeploy d2": {"plan": {"title": "Volver a desplegar faro-web", "account": "ana", "target": "faro-web · vista previa", "why": "La orden «npm run build» terminó con 1", "steps": ["Vercel construye de nuevo a1b2c3d en la rama sombras"]},
                           "result": {"id": "d1", "url": "https://x", "state": "QUEUED", "target": "preview", "inspectorUrl": "https://vercel.com/x"}},
}

LOCAL = datetime.datetime.now().astimezone().replace(minute=0, second=0, microsecond=0)
DAY = LOCAL.date()


def event(identifier, day, hour, hours, **more):
    begin = LOCAL.replace(hour=int(hour), minute=int(hour % 1 * 60)) + datetime.timedelta(days=day)
    return {"id": identifier, "calendarId": "personal", "calendarName": "Personal", "color": "#4f8cff", "title": identifier, "start": begin.isoformat(),
            "end": (begin + datetime.timedelta(hours=hours)).isoformat(), "allDay": False, "location": "", "description": "", "url": "https://calendar.google.com/x",
            "writable": True, "ref": {"section": "calendar", "view": "event", "id": identifier, "calendarId": "personal", "date": begin.date().isoformat()}} | more


WEEK = -DAY.weekday()
EVENTS = [event("Gráficos por computadora", WEEK, 9, 2, calendarName="Clases", color="#e0a030"), event("Tutoría", WEEK + 1, 10, 1), event("Revisión del faro", WEEK + 1, 10.5, 1.5, description="https://github.com/taller/faro/issues/14"),
          event("Gráficos por computadora 2", WEEK + 2, 9, 2, calendarName="Clases", color="#e0a030"), event("Entrega del proyecto", 1, 17, 1, calendarName="Clases", color="#e0a030"),
          event("Feria de videojuegos", WEEK + 4, 0, 24, allDay=True, start=(DAY + datetime.timedelta(WEEK + 4)).isoformat(), end=(DAY + datetime.timedelta(WEEK + 6)).isoformat())]


def task(identifier, title, due=None, **more):
    return {"id": identifier, "listId": "l1", "title": title, "notes": "", "due": due, "done": False, "completedAt": None, "parent": None, "link": None,
            "ref": {"section": "tasks", "view": "task", "id": identifier, "listId": "l1"}} | more


SLOT = LOCAL.replace(hour=15) + datetime.timedelta(days=1)
GOOGLE = {
    "calendar status": {"data": {"signedIn": True, "account": "ana@example.invalid", "canWrite": True, "canReadTasks": True, "canWriteTasks": True}},
    "calendar range": {"data": {"calendars": [{"id": "personal", "name": "Personal", "color": "#4f8cff", "primary": True, "writable": True, "selected": True},
                                              {"id": "clases", "name": "Clases", "color": "#e0a030", "primary": False, "writable": False, "selected": True},
                                              {"id": "fiestas", "name": "Días festivos", "color": "#40a060", "primary": False, "writable": False, "selected": False}],
                                "events": EVENTS, "skipped": [], "truncated": False}},
    "calendar parse": {"data": {"kind": "event", "title": "Tutoría", "date": (DAY + datetime.timedelta(1)).isoformat(), "start": f"{DAY + datetime.timedelta(1)}T10:00:00-06:00",
                                "end": f"{DAY + datetime.timedelta(1)}T11:00:00-06:00", "time": "10:00", "endTime": "11:00", "allDay": False, "understood": [{"text": "mañana", "as": "date"}]}},
    "calendar create": {"plan": {"title": "Crear «Tutoría»", "account": "ana@example.invalid", "target": "Personal", "steps": ["Crear el evento mañana de 10:00 a 11:00"],
                                 "undo": {"label": "borrar el evento", "args": ["calendar", "delete", "x1", "--calendar", "personal"]}}, "result": EVENTS[1]},
    "calendar delete": {"plan": {"title": "Borrar el evento", "account": "ana@example.invalid", "target": "Personal", "steps": ["Borrarlo de Google Calendar"]}, "result": {"deleted": True}},
    "calendar slots": {"data": {"slots": [{"start": SLOT.isoformat(), "end": (SLOT + datetime.timedelta(hours=1)).isoformat()}], "truncated": False}},
    "tasks lists": {"data": {"lists": [
        {"id": "l1", "title": "Mis tareas", "ref": {}, "tasks": [task("t1", "Entregar el informe de sombras", (DAY + datetime.timedelta(2)).isoformat(), notes="Rúbrica en el campus", link="https://github.com/taller/faro/issues/14"),
                                                                  task("t2", "Pagar la matrícula", (DAY - datetime.timedelta(1)).isoformat()), task("t3", "Exportar el rig a glTF")]},
        {"id": "l2", "title": "Videojuego", "ref": {}, "tasks": [task("t4", "Texturizar la nave", listId="l2"), task("t5", "Grabar pasos", listId="l2", done=True, completedAt=at(days=-1))]}], "truncated": False}},
    "tasks done": {"plan": {"title": "Completar «Entregar el informe de sombras»", "account": "ana@example.invalid", "target": "Mis tareas", "steps": ["Marcarla como hecha"],
                            "undo": {"label": "reabrir la tarea", "args": ["tasks", "undone", "t1", "--list", "l1"]}}, "result": {}},
    "tasks undone": {"plan": {"title": "Reabrir", "account": "ana@example.invalid", "target": "Mis tareas", "steps": ["Marcarla como pendiente"]}, "result": {}},
    "tasks add": {"plan": {"title": "Crear la tarea", "account": "ana@example.invalid", "target": "Mis tareas", "steps": ["Crear la tarea"]}, "result": {}},
}


def card(identifier, section, level, title, detail, ref, action=None, when=None, kind=None):
    return {"kind": kind or section, "id": identifier, "section": section, "level": level, "title": title, "detail": detail, "when": when, "ref": ref, "action": action}


RUN = {"section": "github", "view": "run", "repo": "taller/faro", "run": 71}
HOME = {
    "home": {"data": {"items": [
        card("a", "github", "urgent", "Corrige el cálculo de sombras", "CI falló en sombras · taller/faro", RUN,
             {"label": "Reintentar", "args": ["github", "rerun", "taller/faro", "71", "--failed", "--why"], "ref": None}, at(minutes=-42), "run"),
        card("b", "vercel", "urgent", "faro-web no se desplegó", "vista previa · sombras · Suaviza las sombras", {"section": "vercel", "view": "deployment", "project": "faro-web", "id": "d2"},
             {"label": "Repetir", "args": ["vercel", "redeploy", "d2", "--why"], "ref": None}, at(minutes=-40)),
        card("c", "tasks", "today", "Entregar el informe de sombras", "Vence en 2 días y no tiene tiempo reservado", {"section": "tasks", "view": "task", "id": "t1", "listId": "l1"},
             {"label": "Reservar tiempo", "args": None, "ref": {"section": "tasks", "view": "task", "id": "t1", "listId": "l1"}}),
        card("e", "tasks", "today", "Repasar el tema 4", "Vence hoy", {"section": "tasks", "view": "task", "id": "t2", "listId": "l1"},
             {"label": "Completar", "args": ["tasks", "done", "t2", "--list", "l1"], "ref": None}),
        card("d", "security", "info", "openssl tiene un arreglo", "AVG-1 · alta", {"section": "security", "view": "advisory", "id": "AVG-1"})],
        "sources": [{"section": "github", "ok": True, "stale": False, "code": None, "message": None}, {"section": "news", "ok": False, "stale": False, "code": "offline", "message": "Sin conexión."}]}},
    "search": {"data": {"results": [{"section": "github", "kind": "Issue", "title": "Las sombras parpadean al rotar la cámara", "detail": "taller/faro #14",
                                     "ref": {"section": "github", "view": "item", "repo": "taller/faro", "number": 14, "kind": "issue"}}]}},
    "search servidor": {"data": {"results": [{"section": "tailscale", "kind": "Máquina", "title": "servidor", "detail": "Linux · en línea",
                                              "ref": {"section": "tailscale", "view": "machine", "id": "2"}}]}},
}


def package(name, **more):
    return {"name": name, "version": "2.1.0-1", "description": f"{name}, para probar", "votes": 412, "popularity": 3.21, "maintainer": "ana", "outOfDate": None,
            "modified": at(days=-9), "url": f"https://aur.archlinux.org/packages/{name}", "installed": None, "ref": {"section": "aur", "view": "package", "name": name}} | more


def advisory(identifier, name, severity, **more):
    return {"id": identifier, "severity": severity, "status": "Fixed", "type": "arbitrary code execution", "packages": [name], "affected": "3.5.0-1", "fixed": "3.5.1-1", "cves": ["CVE-2026-1001", "CVE-2026-1002"],
            "url": f"https://security.archlinux.org/{identifier}", "installed": "3.5.0-1", "affects": [name], "fixable": True, "ref": {"section": "security", "view": "advisory", "id": identifier}} | more


NEWS = "https://archlinux.org/news/faro/"
SYSTEM = {
    "aur search": {"data": {"results": [package("material-maker", description="Texturas procedurales para 3D", installed="2.0.0-1"), package("blockbench-bin", description="Modelos de baja resolución", outOfDate=at(days=-3), votes=88)], "total": 2}},
    "aur installed": {"data": {"results": [package("material-maker", installed="2.0.0-1")], "notInAur": ["pincel-local"]}},
    "aur info material-maker": {"data": package("material-maker", installed="2.0.0-1") | {"upstream": "https://example.invalid", "license": ["MIT"], "depends": ["godot"], "makeDepends": ["git"], "optDepends": [], "submitted": at(days=-900),
                                                                                       "commentsUrl": "https://aur.archlinux.org/packages/material-maker#comments"}},
    "updates risk": {"data": {"updates": [
        {"name": "blender", "current": "5.0", "next": "5.1", "repo": "extra", "major": False, "advisories": [], "cves": [], "news": [], "level": "none", "reason": ""},
        {"name": "openssl", "current": "3.5.0-1", "next": "3.5.1-1", "repo": "core", "major": False, "advisories": ["AVG-1"], "cves": ["CVE-2026-1001"], "news": [], "level": "high", "reason": "Tiene un aviso de seguridad grave"},
        {"name": "material-maker", "current": "2.0.0-1", "next": "3.0.0-1", "repo": "aur", "major": True, "advisories": [], "cves": [], "news": [], "level": "medium", "reason": "Cambia de versión mayor"}],
        "checkedAt": at(minutes=-1), "skipped": [], "failed": [{"id": "INT-DEV-04", "code": "offline", "message": "Sin conexión"}]}},
    "security list": {"data": {"advisories": [advisory("AVG-2", "curl", "Medium", fixable=False, fixed=None), advisory("AVG-1", "openssl", "Critical")], "checkedAt": at(minutes=-5)}},
    "security cve CVE-2026-1001": {"data": {"id": "CVE-2026-1001", "summary": "Lectura fuera de límites al leer un certificado", "details": "Un certificado preparado provoca una lectura fuera de límites.", "severity": "CVSS:3.1/AV:N", "published": at(days=-20),
                                            "modified": at(days=-2), "aliases": [], "references": ["https://example.invalid/aviso"], "affects": ["openssl"], "ref": {"section": "security", "view": "cve", "id": "CVE-2026-1001"}}},
    "news list": {"data": {"items": [
        {"title": "openssl necesita intervención manual", "url": NEWS, "published": at(days=-1), "summary": "Hay que borrar un archivo antes de actualizar.", "body": "Borra /etc/ssl/viejo antes de actualizar.\n\nDespués, actualiza como siempre.",
         "packages": ["openssl"], "recent": True, "ref": {"section": "news", "view": "item", "url": NEWS}},
        {"title": "Cambios en la lista de correo", "url": NEWS + "2", "published": at(days=-40), "summary": "La lista cambia de sitio.", "body": "La lista cambia de sitio.", "packages": [], "recent": False, "ref": {"section": "news", "view": "item", "url": NEWS + "2"}}]}},
}


def machine(identifier, name, **more):
    return {"id": identifier, "name": name, "dnsName": f"{name}.red.example.invalid", "ips": [f"100.64.0.{identifier}", f"fd7a::{identifier}"], "os": "linux", "online": True, "lastSeen": None, "self": False, "exitNode": False, "exitNodeOption": False,
            "relay": "mia", "user": "ana", "active": True, "ref": {"section": "tailscale", "view": "machine", "id": identifier}} | more


ME = machine("1", "portatil", self=True)
NETWORK = {
    "tailscale status": {"data": {"state": "Running", "tailnet": "taller.example.invalid", "self": ME, "machines": [ME, machine("2", "servidor"), machine("3", "telefono", os="android", online=False, lastSeen=at(days=-2))]}},
    "tailscale ping": {"data": {"latencyMs": 12, "via": "directo"}},
    "tailscale disconnect": {"plan": {"title": "Desconectar Tailscale", "account": "ana", "target": "Este equipo", "steps": ["tailscale down"], "undo": {"label": "volver a conectar", "args": ["tailscale", "connect"]}}, "result": {}},
    "warp status": {"data": {"installed": True, "registered": True, "connected": False, "state": "Disconnected", "mode": "warp", "account": "Free"}},
    "warp connect": {"plan": {"title": "Conectar WARP", "account": "Free", "target": "Este equipo", "steps": ["warp-cli connect"], "undo": {"label": "desconectar", "args": ["warp", "disconnect"]}}, "result": {}},
    "warp mode doh": {"plan": {"title": "Cambiar WARP al modo doh", "account": "Free", "target": "Este equipo", "steps": ["warp-cli mode doh"]}, "result": {}},
}

HOURS = [{"time": (LOCAL + datetime.timedelta(hours=n)).isoformat(), "temp": 22 + (n % 7), "rain": (n * 7) % 90, "code": [0, 2, 61, 95][n % 4], "condition": "", "wind": 9, "isDay": n % 24 < 6} for n in range(48)]
DAYS = [{"date": (DAY + datetime.timedelta(n)).isoformat(), "min": 16 + n % 3, "max": 25 + n % 5, "rain": n * 10, "code": [0, 2, 61, 95, 3][n % 5], "condition": "", "sunrise": f"{DAY + datetime.timedelta(n)}T05:00:00+09:00", "sunset": f"{DAY + datetime.timedelta(n)}T17:00:00+09:00"} for n in range(10)]


def forecast(place, lat, lon):
    return {"data": {"place": place, "lat": lat, "lon": lon, "units": {}, "current": {"time": LOCAL.isoformat(), "temp": 24, "feels": 26, "code": 2, "condition": "", "wind": 11, "humidity": 71, "isDay": True}, "hourly": HOURS, "daily": DAYS}}


SKIES = [("despejado", "Despejado"), ("nublado", "Nublado"), ("niebla", "Niebla"), ("lluvia", "Lluvia"), ("nieve", "Nieve"), ("tormenta", "Tormenta")]


def picture(path, side, colours):
    """A PNG of `side` pixels in stripes, without any library."""
    rows = b"".join(b"\0" + b"".join(bytes(colours[(x + y) // 32 % len(colours)]) for x in range(side)) for y in range(side))
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
    return path


def ambient(folder):
    """Tiles, wallpapers and packages are files the scene writes in `folder`."""
    return {
        "weather forecast": forecast("San José", 9.93, -84.08),
        "weather forecast --lat 10.63": forecast(None, 10.63, -85.44),
        "map search": {"data": {"places": [{"name": "Liberia", "detail": "Guanacaste, Costa Rica", "lat": 10.63, "lon": -85.44, "kind": "city"}]}},
        "map tiles": {"tiles": str(folder / "tile.png")},
        "climate list": {"data": {"folder": str(folder), "current": "nublado", "conditions": [{"key": key + ("-noche" if night else ""), "label": label + (", de noche" if night else ""), "night": night,
                                  "files": [str(folder / "wall.png")] if key == "nublado" and not night else []} for key, label in SKIES for night in (False, True)]}},
        "climate add": {"plan": {"title": "Añadir a «Lluvia»", "account": "local", "target": "clima/lluvia", "steps": ["Copiar a.jpg"], "undo": {"label": "quitarlo", "args": ["climate", "remove", "lluvia", "a.jpg"]}}, "result": {}},
        "sync files": {"data": {"files": [{"path": "preferences.json", "kind": "Preferencias", "size": 18432, "modified": at(days=-1)}], "excluded": [{"path": "keybinds.json", "why": "lleva órdenes"}]}},
        "sync diff": {"data": {"files": [{"path": "preferences.json", "change": "modified", "diff": '--- actual\n+++ paquete\n@@ -3,2 +3,2 @@\n-  "themeId": "ink",\n+  "themeId": "washi",\n   "schema": 1'}], "machine": ["screens"]}},
        "sync export": {"plan": {"title": "Exportar la configuración", "account": "local", "target": "~/cortetsu.json", "steps": ["Escribir un archivo"]}, "result": {}},
        "sync import": {"plan": {"title": "Importar la configuración", "account": "local", "target": "preferences.json", "steps": ["Guardar una copia", "Cambiar 1 preferencia"], "undo": {"label": "restaurar la copia", "args": ["sync", "restore", "c1"]}}, "result": {"changed": 1, "backup": "c1", "warning": "El shell no releyó las preferencias; reinícialo antes de cambiar ningún ajuste"}},
        "sync restore": {"plan": {"title": "Restaurar la copia", "account": "local", "target": "preferences.json", "steps": ["Volver a la copia"]}, "result": {}},
        "sync backups": {"data": {"backups": [{"id": "c1", "created": at(days=-3), "files": ["preferences.json"]}]}},
    }


ORBITAL = r'''#!/usr/bin/python3 -I
import json, os, sys
with open(os.environ["CENTER_LOG"], "a") as log:
    log.write(json.dumps(["orbital"] + sys.argv[1:]) + "\n")
items = [{"id": str(1000 + n), "title": f"Faro {n}", "type": "scene", "compatibility": "supported", "subscriptions": 900 - n, "favorited": 10, "fileSize": 4000000, "timeUpdated": 1780000000, "tags": ["Nature", "1920 x 1080"], "description": "Un faro.",
          "thumbnail": os.environ.get("CENTER_THUMB", "")} for n in range(30)]
print(json.dumps({"event": "page", "items": items, "pages": 4, "total": 120, "stale": False}))
'''
TABLE = GITHUB | VERCEL | GOOGLE | HOME | SYSTEM | NETWORK
