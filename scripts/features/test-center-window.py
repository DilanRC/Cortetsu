#!/usr/bin/env python3
"""The Integrations Center as it is used: with the keyboard and the mouse, from
one section to another and back, and with everything that can go wrong. The
helper is a double (center_harness.py): nothing here has a network or an account.

`--out DIR` also draws each view, in every theme with `--themes` and on a
screen of `--size`.
"""
import argparse
import json
import concurrent.futures
import copy
import http.server
import sys
import tempfile
import threading
from pathlib import Path

from center_fixtures import EVENTS, ORBITAL, TABLE, ambient, picture
from center_harness import ALL, Center

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

GITHUB = [
    'open()', 'wait(600)', 'check(content && content.place.section === "home", "it opens at home")',
    'go("github")', 'wait(900)', 'check(sees("taller/faro") && sees("Te piden revisión"), "repositories and what waits")', 'shot("github")',
    # A list, a filter, an item and back: everything is where it was.
    'go({ section: "github", view: "repo", repo: "taller/faro", tab: "issues" })', 'wait(700)',
    'check(sees("Las sombras parpadean"), "the issues of the repository")', 'key(Qt.Key_J)', 'check(page.list.currentIndex === 1, "J goes down")',
    'key(Qt.Key_K)', 'shot("github-issues")', 'key(Qt.Key_Return)', 'wait(700)', 'check(content.place.view === "item" && content.place.number === 14, "Enter opens the issue")',
    'check(sees("Empezar a trabajar") && sees("Abrir escena.blend") === false, "the issue and its actions")', 'shot("github-issue")',
    'key(Qt.Key_Escape)', 'wait(500)', 'check(content.place.view === "repo" && content.place.tab === "issues", "Escape goes back to the list")',
    # A failed run: the log opens at its error and the retry asks first.
    'go({ section: "github", view: "run", repo: "taller/faro", run: 71 })', 'wait(900)',
    'check(sees("sombra fuera de rango"), "the log shows its error")', 'shot("github-run")', 'click("githubRerunFailed")', 'wait(500)',
    'check(sees("Reintentar la ejecución CI #11") && sees("ana") && sees("No se puede deshacer"), "the plan says what, who and whether it can be undone")', 'shot("plan")',
    'key(Qt.Key_Escape)', 'check(content.place.view === "run" && !sees("No se puede deshacer"), "Escape only closes the dialog")',
    'click("githubRerunFailed")', 'wait(500)', 'click("planApply")', 'wait(700)', 'check(sees("Reintento pedido a GitHub"), "the notice says it was done")',
    'key(Qt.Key_G)', 'key(Qt.Key_I)', 'check(content.place.section === "home", "G and a letter go to a section")',
    'key(Qt.Key_Left, Qt.AltModifier)', 'wait(500)', 'check(content.place.view === "run", "Alt+Left goes back")',
    'key(Qt.Key_Escape)', 'key(Qt.Key_Escape)', 'key(Qt.Key_Escape)', 'key(Qt.Key_Escape)', 'wait(500)',
]


HOME = [
    'open()', 'wait(700)', 'check(sees("Corrige el cálculo de sombras") && sees("Noticias de Arch no respondió"), "what waits, and who did not answer")', 'check(find(window.contentItem, "centerSearchField").font.pixelSize === CortetsuConfig.textPx(13), "the text of a field follows the size one chose")', 'shot("home")',
    'key(Qt.Key_J)', 'key(Qt.Key_Return)', 'wait(600)', 'check(content.place.view === "deployment", "Enter opens the second thing")', 'key(Qt.Key_Escape)', 'wait(400)',
    'check(content.place.section === "home" && page.list.currentIndex === 1, "back at the same row")',
    'key(Qt.Key_Slash)', 'type("sombras")', 'wait(700)', 'check(sees("taller/faro #14"), "the search finds what was read")', 'shot("search")',
    'key(Qt.Key_Return)', 'wait(600)', 'check(content.place.number === 14, "Enter opens the first result")',
    # What can be done is found as well, and says its plan before it does anything.
    'key(Qt.Key_Slash)', 'type("desconectar tail")', 'wait(500)', 'check(sees("Desconectar Tailscale") && sees("Acción"), "the search finds what can be done")', 'shot("search-action")',
    'key(Qt.Key_Return)', 'wait(500)', 'check(sees("tailscale down"), "with its plan first")', 'key(Qt.Key_Escape)', 'wait(300)', 'check(sees("Desconectar Tailscale"), "without it, back at the search")', 'key(Qt.Key_Escape)', 'wait(200)',
    'key(Qt.Key_Slash)', 'type("crear una tarea")', 'wait(500)', 'key(Qt.Key_Return)', 'wait(700)', 'check(content.place.section === "tasks" && window.activeFocusItem && "cursorPosition" in window.activeFocusItem, "to create is to be writing it")', 'check(content.place.create === undefined, "asked once: coming back does not ask again")',
]
VERCEL = [
    'open()', 'wait(500)', 'go("vercel")', 'wait(700)', 'check(sees("portafolio") && sees("Todavía no hay nada en producción"), "the projects")', 'shot("vercel")',
    'key(Qt.Key_Return)', 'wait(600)', 'check(content.place.project === "faro-web", "Enter opens the project")', 'shot("vercel-project")',
    'key(Qt.Key_Return)', 'wait(900)', 'check(sees("Error: no existe el módulo") && sees("terminó con 1"), "why it failed")', 'shot("vercel-deployment")',
    'click("vercelRedeploy")', 'wait(400)', 'check(sees("Volver a desplegar faro-web"), "the plan")', 'key(Qt.Key_Return)', 'wait(600)', 'check(sees("Despliegue pedido a Vercel"), "done")',
    # From a repository of GitHub to its deployments: same project, by its repository.
    'go({ section: "vercel", view: "project", repo: "taller/faro", branch: "sombras" })', 'wait(600)', 'check(sees("faro-web") && sees("Rama sombras"), "found by its repository")',
]
CALENDAR = [
    'open()', 'wait(500)', 'go("calendar")', 'wait(900)', 'check(sees("Tutoría") && sees("Días festivos"), "the week and the calendars")', 'shot("calendar")',
    'key(Qt.Key_C)', 'type("Tutoria manana a las 10")', 'wait(900)', 'check(sees("10:00 – 11:00"), "what it understood")', 'shot("quick-add")', 'key(Qt.Key_Return)', 'wait(500)',
    'check(sees("Crear «Tutoría»") && sees("borrar el evento"), "the plan, and how it is undone")', 'key(Qt.Key_Return)', 'wait(600)', 'check(sees("Evento creado"), "created")',
    'click("noticeUndo")', 'wait(700)', 'check(sees("Deshecho"), "undone")',
    'go({ section: "calendar", view: "event", id: "Entrega del proyecto", calendarId: "personal", date: "%s" })', 'wait(500)', 'click("eventStudy")', 'wait(600)', 'check(find(window.contentItem, "studySlot0"), "a free gap")', 'shot("study")',
    'click("studySlot0")', 'wait(500)', 'check(content.place.view === "event" && find(window.contentItem, "planDialog").open, "the block asks first")', 'key(Qt.Key_Escape)',
    'key(Qt.Key_Escape)', 'wait(300)', 'content.page.mode = "agenda"', 'wait(400)', 'shot("agenda")', 'click("centerOptionsButton")', 'wait(500)', 'check(sees("ana@example.invalid"), "the account in the options")', 'shot("options")',
]
TASKS = [
    'open()', 'wait(500)', 'go("tasks")', 'wait(800)', 'check(sees("Videojuego") && !sees("Grabar pasos"), "a column for each list, without the done ones")', 'shot("tasks")',
    'key(Qt.Key_Space)', 'wait(500)', 'check(sees("Completar «Entregar"), "Space completes, with its plan")', 'key(Qt.Key_Return)', 'wait(600)', 'check(sees("Tarea completada"), "done")',
    'key(Qt.Key_Z, Qt.ControlModifier)', 'wait(700)', 'check(sees("Deshecho"), "Ctrl+Z undoes")', 'key(Qt.Key_Return)', 'wait(400)', 'check(content.place.view === "task" && sees("taller/faro #14"), "the task leads to its issue")', 'shot("task")',
]


SYSTEM = [
    'open()', 'wait(500)', 'go("aur")', 'wait(700)', 'check(page.shown[0].name === "openssl", "the updates first, when there are")', 'page.tab = 0', 'page.focusFirst()', 'check(sees("Busca en el AUR"), "the search asks for nothing by itself")', 'type("texturas")', 'key(Qt.Key_Return)', 'wait(600)',
    'check(sees("material-maker") && sees("Desactualizado"), "the table")', 'shot("aur")', 'key(Qt.Key_Return)', 'wait(600)', 'check(content.place.name === "material-maker" && sees("Reinstalar en la terminal"), "the package")', 'shot("aur-package")',
    'key(Qt.Key_Escape)', 'wait(500)', 'check(sees("Desactualizado"), "the search is still there")', 'go({ section: "aur", tab: "updates" })', 'wait(600)',
    'check(page.shown[0].name === "openssl" && sees("Sin contar: noticias"), "the risky one first, and what was not counted")', 'shot("updates")',
    'key(Qt.Key_Return)', 'wait(700)', 'check(content.place.id === "AVG-1" && sees("CVE-2026-1002"), "from the update to its advisory")', 'shot("advisory")',
    'go({ section: "security", view: "cve", id: "CVE-2026-1001", from: "AVG-1" })', 'wait(600)', 'check(sees("Lectura fuera de límites"), "from the advisory to its CVE")', 'shot("cve")',
    'go("security")', 'wait(600)', 'check(page.shown[0].id === "AVG-1", "the critical one first")', 'check(sees("ejecución de código") && !sees("arbitrary code"), "the type of an advisory is in Spanish")', 'check(sees("Se arregla actualizando · 1") && sees("Sin arreglo todavía · 1"), "what can be done apart from what cannot")', 'shot("security")',
    'go("news")', 'wait(600)', 'check(sees("Tienes openssl"), "the news that name something installed")', 'shot("news")', 'key(Qt.Key_Return)', 'wait(400)', 'check(sees("Borra /etc/ssl/viejo"), "the whole text")', 'shot("news-item")',
]
NETWORK = [
    'open()', 'wait(500)', 'go("tailscale")', 'wait(700)', 'check(sees("servidor") && sees("2 en línea de 3"), "the machines")', 'key(Qt.Key_Return)', 'wait(400)',
    'check(content.place.id === "2" && sees("servidor.red.example.invalid"), "the machine")', 'shot("tailscale")', 'click("tailscaleToggle")', 'wait(500)', 'check(sees("tailscale down"), "it says what it would run")', 'key(Qt.Key_Escape)', 'wait(300)',
    'go("warp")', 'wait(600)', 'check(sees("Desconectado") && sees("Pulsa para conectar"), "the state and what pressing does")', 'shot("warp")', 'key(Qt.Key_Return)', 'wait(500)', 'check(sees("warp-cli connect"), "the plan")', 'key(Qt.Key_Escape)',
]


AMBIENT = [
    'open()', 'wait(500)', 'go("weather")', 'wait(1000)', 'check(find(window.contentItem, "centerMenu-weather").mapToItem(window.contentItem, 0, 40).y < window.height - 20, "the menu shows where one is")', 'check(sees("San José") && sees("Próximos días") && sees("5:00 – 17:00"), "the forecast, in the hours of the place")', 'check(page.width > 0 && find(window.contentItem, "map").tiles && Object.keys(find(window.contentItem, "map").tiles).length > 4, "the map has its tiles")', 'shot("weather")',
    'key(Qt.Key_Slash)', 'key(Qt.Key_Escape)', 'click("mapSearch")', 'type("Liberia")', 'key(Qt.Key_Return)', 'wait(500)', 'check(sees("Guanacaste"), "the places found")', 'click("mapPlace0")', 'wait(700)',
    'check(content.place.lat === 10.63 && sees("Usar como mi lugar"), "its forecast, not yet mine")', 'click("weatherKeep")', 'wait(500)', 'check(CortetsuConfig.weatherLocation === "10.63,-85.44", "now it is mine")',
    'go("climate")', 'wait(600)', 'check(sees("Ahora") && sees("Sin fondo: no cambia nada"), "a card for each sky")', 'shot("climate")', 'go({ section: "climate", sky: "lluvia" })', 'wait(500)', 'check(sees("Tu biblioteca"), "choosing from the library")', 'shot("climate-sky")',
    'go("sync")', 'wait(600)', 'check(sees("preferences.json") && sees("lleva órdenes"), "what goes and what stays")', 'click(texts(window.contentItem) && "syncGo")', 'wait(400)', 'check(sees("Escribir un archivo"), "exporting asks")', 'key(Qt.Key_Escape)', 'wait(200)',
    'page.tab = 1', 'wait(100)', 'find(window.contentItem, "syncPath").text = "/tmp/paquete.json"', 'click("syncGo")', 'wait(600)', 'check(sees("Simulacro") && sees("washi"), "the difference before anything")', 'shot("sync")',
    'click("syncGo")', 'wait(500)', 'check(sees("Guardar una copia"), "importing asks")', 'key(Qt.Key_Return)', 'wait(600)', 'check(sees("Configuración importada. El shell no releyó"), "done, and what is left to do")', 'shot("sync-done")',
]
WORKSHOP = [
    'open()', 'wait(500)', 'go("workshop")', 'wait(1500)', 'check(sees("Faro 0"), "discover")', 'shot("workshop-discover")', 'page.tab = "workshop"', 'wait(1500)', 'check(find(window.contentItem, "workshopGrid").count > 0, "the grid")', 'shot("workshop")',
    'check(sees("Suscribirse"), "the way to subscribe")', 'click("workshopSubscribe")', 'wait(400)',
]


HURRY = [
    'open()', 'wait(600)', 'content.plan(["probe", "slow"], {})', 'wait(200)', 'find(window.contentItem, "planDialog").close(); content.plan(["probe", "write"], { text: "Escrito" })', 'wait(900)',
    'check(sees("Plan de escribir") && !sees("No se pudo"), "asking again after cancelling shows the second plan")',
    'find(window.contentItem, "planDialog").accept({ isAutoRepeat: true })', 'check(find(window.contentItem, "planDialog").phase === "ready", "the Enter that opened it, still down, accepts nothing")',
    'key(Qt.Key_Return)', 'content.close()', 'wait(450)', 'check(content && !cortetsuState.center, "closed, it still waits for what was asked")', 'wait(1500)',
    'check(!content && CortetsuToaster.toasts[0].message === "Escrito", "then it goes, and the end is said outside")',
    # What the notice says changes while it is being undone.
    'open()', 'wait(500)', 'content.finished("Hecho", { label: "x", args: ["probe", "undo"] }, "", false)', 'click("noticeUndo")', 'content.copy("a", "Enlace")', 'wait(1500)', 'check(sees("Deshecho. Reinicia el shell"), "undone, with what is left to do")',
    'content.authorize(false)', 'wait(400)', 'check(!cortetsuState.center && CortetsuToaster.toasts[0].message.includes("navegador"), "out of the way of the browser")', 'wait(1300)',
    'check(!content && CortetsuToaster.toasts[0].message === "Sesión de Google lista", "the session is said outside")',
    'open()', 'wait(500)', 'content.plan(["probe", "slow"], {})', 'wait(200)', 'content.close()', 'wait(700)', 'check(!content, "a plan nobody accepted does not hold it")',
]


def hurry(center, options):
    """Nobody waits for the window: cancelling, asking again, closing half way."""
    plan = {"account": "ana", "target": "prueba", "steps": ["Escribir"]}
    table = TABLE | {"probe slow": {"sleep": 1.5, "plan": plan | {"title": "Plan lento"}},
                     "probe write": {"lasts": 1.8, "plan": plan | {"title": "Plan de escribir"}},
                     "probe undo": {"sleep": 0.4, "plan": plan | {"title": "Deshacer"}, "result": {"warning": "Reinicia el shell"}},
                     "calendar authorize": {"lasts": 1.2, "data": {"signedIn": True}}}
    said = center.play("hurry", HURRY, table, **options)
    assert [words[:2] for words in said if "--apply" in words] == [["probe", "write"], ["probe", "undo"]], said
    assert [words[1:3] for words in said if words[0] == "finished"] == [["probe", "write"], ["calendar", "authorize"]], said


def github(center, options):
    said = center.play("github", GITHUB, TABLE, **options)
    writes = [words for words in said if "--apply" in words]
    assert len(writes) == 1 and writes[0][:4] == ["github", "rerun", "taller/faro", "71"], writes


def last_visit(center, options):
    """What the last visit read shows at once, says when it was read and is replaced without moving the hands."""
    now = TABLE["github repos"]["data"]
    # Then the second was the first: its row is another now.
    before = {**now, "repos": [{**one, "description": "Lo de la última visita"} for one in now["repos"][1:]]}
    lists = TABLE["tasks lists"]["data"]
    old = {**lists, "lists": [{**one, "tasks": [{**task, "title": f"Antes: {task['title']}"} for task in one["tasks"]]} for one in lists["lists"]]}
    failing = {"error": {"code": "rate_limited", "message": "GitHub pide esperar", "next": {"label": "Reintentar", "action": "retry"}}, "early": TABLE["vercel projects"]["data"]}
    center.play("last_visit", ['open()', 'wait(500)', 'go("github")', 'wait(250)', 'check(sees("Lo de la última visita") && sees("Actualizando · leído"), "the last visit, and its hour")', 'shot("last-visit")',
                               'page.list.currentIndex = 1', 'wait(1500)', 'check(!sees("Lo de la última visita") && sees("Leído a las"), "then what there is now")',
                               'check(page.list.currentIndex === 2 && page.list.currentItem.title === "ana/puntos", "at the same row, wherever it is")',
                               'go("tasks")', 'wait(300)', 'check(sees("Antes: "), "the tasks of the last visit")', 'first = window.activeFocusItem.title.replace("Antes: ", "")', 'key(Qt.Key_Down)', 'second = window.activeFocusItem.title.replace("Antes: ", ""); check(second !== first, "down goes to the second")', 'wait(1300)',
                               'check(!sees("Antes: ") && window.activeFocusItem?.title === second, "the keyboard is still at the second task")', 'go("vercel")', 'wait(700)', 'check(sees("portafolio") && sees("No se pudo actualizar · leído"), "a failure leaves it, and says so")', 'shot("last-visit-failed")'],
                TABLE | {"github repos": {"early": before, "sleep": 1.2, "data": now}, "tasks lists": {"early": old, "sleep": 1.2, "data": lists}, "vercel projects": failing}, **options)


def signed_out(center, options):
    """What a session read goes with the session, and the way back in shows."""
    gone = {"error": {"code": "auth_required", "message": "No has iniciado sesión en GitHub", "next": {"label": "Iniciar sesión", "action": "terminal:gh auth login"}}, "early": TABLE["github repos"]["data"], "sleep": 0.6}
    center.play("signed_out", ['open()', 'wait(500)', 'go("github")', 'wait(300)', 'check(sees("ana/puntos"), "the last visit")', 'wait(900)',
                               'check(!sees("ana/puntos") && sees("Iniciar sesión"), "nothing of the session that is gone")', 'shot("signed-out")'],
                TABLE | {"github repos": gone}, **options)


def one_expires(center, options):
    """Two accounts and one of them expires: the other goes on, and with the
    session back the filter, the row and the place are the ones that were left,
    though the list has another order by then."""
    now = TABLE["github repos"]["data"]
    gone = {"error": {"code": "auth_required", "message": "La sesión de GitHub caducó", "next": {"label": "Iniciar sesión", "action": "terminal:gh auth login"}}}
    later = {**now, "repos": [{**now["repos"][0], "fullName": "taller/nuevo"}] + now["repos"]}
    mine = 'page.part.filter === "a" && page.list.currentItem?.title === "ana/puntos"'
    said = center.play("one_expires", [
        'open()', 'wait(500)', 'go("github")', 'wait(700)', 'page.part.filter = "a"', 'page.list.currentIndex = 2', f'check({mine}, "a filter and a row")',
        'go("vercel")', 'wait(700)', 'key(Qt.Key_Left, Qt.AltModifier)', 'wait(600)', f'check({mine}, "there and back")',
        'page.reload()', 'wait(700)', 'check(sees("La sesión de GitHub caducó") && sees("Iniciar sesión"), "the one that expired says so")', 'shot("one-expired")',
        'go("vercel")', 'wait(600)', 'check(sees("portafolio") && !sees("caducó"), "the other account goes on")',
        'key(Qt.Key_Left, Qt.AltModifier)', 'wait(600)', 'page.reload()', 'wait(800)', f'check({mine} && page.list.currentIndex === 3, "signed in again, the same row")',
    ], TABLE | {"github repos": {"turns": [{"data": now}, gone, {"data": later}]}}, **options)
    assert not [words for words in said if "--apply" in words], said


def read_again(center, options):
    """The row a plan was asked from is made anew behind it: the keyboard goes back to the list."""
    home = TABLE["home"]["data"]
    before = {**home, "items": [{**one, "detail": f"Antes: {one['detail']}"} for one in home["items"]]}
    center.play("read_again", ['open()', 'wait(400)', 'check(sees("Antes: "), "the last visit")', 'key(Qt.Key_Space)', 'wait(300)', 'check(sees("Cancelar"), "the plan over it")', 'wait(1300)',
                               'key(Qt.Key_Escape)', 'wait(300)', 'check(!sees("Antes: "), "what there is now")', 'const at = page.list.currentIndex; key(Qt.Key_Down); check(page.list.currentIndex !== at, "the list hears the keyboard")'],
                TABLE | {"home": {"early": before, "sleep": 1.2, "data": home}}, **options)


def awaits(center, options):
    """More things waiting than fit at the top, and an answer that never came."""
    many = [{"id": str(n), "title": f"Aviso número {n}", "repo": "taller/faro", "url": "https://github.com/x", "reason": "subscribed", "updatedAt": "2026-12-24T10:00:00Z"} for n in range(9)]
    broken = {"error": {"code": "failed", "message": "La API está apagada", "next": {"label": "Activar la API", "action": "url:https://example.com"}}}
    table = TABLE | {"github attention": {"data": {"notifications": many, "reviewRequests": [], "failingPulls": [], "failingRuns": []}}, "tasks lists": broken}
    center.play("awaits", ['open()', 'wait(500)', 'go("github")', 'wait(700)', 'check(sees("Te espera · 9") && !sees("Aviso número 8") && sees("taller/faro"), "the first few and how many there are")',
                           'click("centerSeeAll")', 'wait(600)', 'check(sees("Aviso número 8") && !sees("Repositorios"), "all of them")', 'key(Qt.Key_J)', 'check(page.list.currentIndex === 1, "J goes down among them")', 'shot("github-awaits")',
                           'key(Qt.Key_Escape)', 'wait(500)', 'check(content.place.view === undefined && sees("Repositorios"), "Escape goes back up")',
                           'go("tasks")', 'wait(700)', 'check(sees("La API está apagada") && !sees("No se pudo actualizar"), "nothing was read: no hour to tell")'], table, **options)


def ways_out(center, options):
    """The button of «No se pudo leer» gets the click, in every view that has one."""
    def broken(name):
        return {"error": {"code": "failed", "message": "Roto", "next": {"label": "Arreglar", "action": f"url:https://example.com/{name}"}}}
    places = {"tasks lists": '"tasks"', "warp status": '"warp"', "climate list": '"climate"', "calendar range": '"calendar"', "weather forecast": '"weather"',
              "tailscale status": '"tailscale"', "news list": '"news"', "security list": '"security"', "aur installed": '{ section: "aur", tab: "installed" }',
              "aur info": '{ section: "aur", view: "package", name: "yay" }', "sync files": '"sync"', "github repos": '"github"', "vercel projects": '"vercel"',
              "github item": '{ section: "github", view: "item", repo: "taller/faro", number: 14, kind: "issue" }', "github run": '{ section: "github", view: "run", repo: "taller/faro", run: 71 }',
              "vercel deployment": '{ section: "vercel", view: "deployment", project: "faro-web", id: "d2" }'}
    names = {verb: verb.replace(" ", "-") for verb in places}
    steps = []
    for verb, place in places.items():
        steps += ['open()', 'wait(300)', f'go({place})', 'wait(600)', f'check(sees("Roto"), "{verb}: it says why")', 'click("stateAction")', 'wait(400)', f'check(!content, "{verb}: the browser opens and the window goes")']
    center.play("ways_out", steps, {key: value for key, value in TABLE.items() if not any(key == verb or key.startswith(verb + " ") for verb in places)} | {verb: broken(names[verb]) for verb in places}, **options)
    missing = [name for name in names.values() if not any(line.endswith(f"https://example.com/{name}") for line in center.opened)]
    assert not missing, (missing, center.opened)


def closed(center, options):
    """Opened and closed without an integration on: nothing was asked to anyone."""
    said = center.play("closed", ['open()', 'wait(500)', 'go("github")', 'check(sees("GitHub está apagada"), "off says so")', 'shot("off")', 'content.close()', 'wait(700)',
                                  'check(!content, "closing destroys the window")', 'open()', 'wait(500)', 'check(content.place.section === "github", "it opens where it was")'],
                       TABLE, enabled=[], **options)
    assert not [words for words in said if words[0] not in ("home", "search")], said


def pictures(center, options):
    """The text of an issue is somebody else's: showing it asks nobody for anything."""
    asked = []

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            asked.append(self.path)
            self.send_error(404)

        def log_message(self, *_):
            pass

    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        issue = copy.deepcopy(TABLE["github item taller/faro 14"])
        issue["data"]["body"] = f"Vec<String>\n\n![uno]({base}/1)\n\n![dos][r]\n\n![a [b]]({base}/3)\n\n<img src=\"{base}/4\">\n\n[r]: {base}/2"
        center.play("pictures", ['open()', 'wait(500)', 'go({ section: "github", view: "item", repo: "taller/faro", kind: "issue", number: 14 })', 'wait(1500)',
                                 'check(sees("Vec<") && sees("dos"), "the text is there")'], TABLE | {"github item taller/faro 14": issue}, **options)
        server.shutdown()
    assert not asked, asked


def home(center, options):
    said = center.play("home", HOME, TABLE, **options)
    assert not [words for words in said if "--apply" in words], said


def vercel(center, options):
    said = center.play("vercel", VERCEL, TABLE, **options)
    assert ["vercel", "deployments", "--project", "faro-web", "--branch", "sombras"] in said, said


def calendar(center, options):
    said = center.play("calendar", [step.replace("%s", EVENTS[4]["ref"]["date"]) for step in CALENDAR], TABLE, **options)
    writes = [words[:2] for words in said if "--apply" in words]
    assert writes == [["calendar", "create"], ["calendar", "delete"]], writes


def tasks(center, options):
    said = center.play("tasks", TASKS, TABLE, **options)
    assert [words[1] for words in said if "--apply" in words] == ["done", "undone"], said


def system(center, options):
    center.play("system", SYSTEM, TABLE, **options)


def nothing_new(center, options):
    """No updates: the AUR opens at its search. And a choice is never taken back."""
    center.play("nothing_new", ['open()', 'wait(500)', 'go("aur")', 'wait(900)', 'check(sees("Busca en el AUR") && page.tab === 0, "no updates: the search")', 'check(window.activeFocusItem && "cursorPosition" in window.activeFocusItem, "and it is ready to be written in")',
                                'go({ section: "aur", tab: "updates" })', 'wait(700)', 'check(sees("Todo al día") && page.tab === 2, "asked for, they stay")'],
                TABLE | {"updates risk": {"data": {"updates": [], "checkedAt": None, "skipped": [], "failed": []}}}, **options)


def network(center, options):
    said = center.play("network", NETWORK, TABLE, **options)
    assert not [words for words in said if "--apply" in words], said


def ambience(center, options):
    folder = center.folder / f"pictures-{options['theme']}{options['tag']}"
    folder.mkdir()
    picture(folder / "tile.png", 256, [(210, 220, 205), (196, 210, 196)])
    for name in ("wall", "a", "faro", "montaña"):
        picture(folder / f"{name}.png", 256, [(40, 60, 90), (90, 110, 130)])
    said = center.play("ambient", AMBIENT, TABLE | ambient(folder), env={"CENTER_LIBRARY": str(folder)}, **options)
    assert [words[:2] for words in said if "--apply" in words] == [["sync", "import"]], "only what was confirmed"
    stored = center.folder / f"home-ambient{options['tag']}-{options['theme']}/.config/cortetsu/preferences.json"
    assert json.loads(stored.read_text())["weatherLocation"] == "10.63,-85.44", "the place is kept in the file"
    assert ["weather", "forecast"] in said[said.index(["weather", "forecast", "--lat", "10.63", "--lon", "-85.44"]):], said
    assert len([words for words in said if words[:2] == ["map", "search"]]) == 1, "one search with Enter, none by letter"


def workshop(center, options):
    folder = center.folder / f"thumbs-{options['theme']}{options['tag']}"
    folder.mkdir()
    picture(folder / "thumb.png", 256, [(60, 90, 120), (120, 140, 90)])
    center.play("workshop", WORKSHOP, TABLE, files={"cortetsu-orbital": ORBITAL}, env={"CENTER_THUMB": str(folder / "thumb.png")}, **options)
    assert any("steam://url/CommunityFilePage/1000" in line for line in center.opened), center.opened


def keyboard(center, options):
    folder = center.folder / f"keyboard-{options['theme']}{options['tag']}"
    folder.mkdir()
    picture(folder / "tile.png", 256, [(210, 220, 205), (196, 210, 196)])
    for name in ("wall", "a", "faro", "montaña"):
        picture(folder / f"{name}.png", 256, [(40, 60, 90), (90, 110, 130)])
    places = ["home", "github", "vercel", "calendar", "tasks", "aur", "security", "news", "sync", "tailscale", "warp", "weather", "climate"]
    steps = ['open()', 'wait(500)']
    for place in places:
        steps += [f'go("{place}")', 'wait(900)', f'reach("{place}")']
    center.play("keyboard", steps, TABLE | ambient(folder), env={"CENTER_LIBRARY": str(folder)}, **options)


SCENES = [home, github, last_visit, signed_out, one_expires, read_again, awaits, ways_out, vercel, calendar, tasks, system, nothing_new, network, ambience, workshop, closed, hurry, pictures, keyboard]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--size", default="1920x1080", help="logical size of the screen")
    parser.add_argument("--themes", action="store_true")
    parser.add_argument("--text", type=float, default=1, help="text size, from 0.85 to 1.25")
    parser.add_argument("scenes", nargs="*")
    args = parser.parse_args()
    if args.out:
        args.out.mkdir(parents=True, exist_ok=True)
    scenes = [scene for scene in SCENES if not args.scenes or scene.__name__ in args.scenes]
    with tempfile.TemporaryDirectory(prefix="cortetsu-center-") as temporary:
        center = Center(Path(temporary))
        size = tuple(map(int, args.size.split("x")))
        jobs = [(scene, theme, size, args.text) for scene in scenes for theme in (json.loads((ROOT / "theme/ThemePalettes.json").read_text()) if args.themes else ("ink",))]
        # The two that lay out the most, on a low screen (1080p at 150 %) and
        # with the largest text; the rest, with it on a screen of any size.
        if not args.scenes:
            jobs += [(scene, "ink", (1280, 720), 1.25) for scene in (calendar, ambience)]
            jobs += [(scene, "ink", size, 1.25) for scene in (home, github, vercel, tasks, system, network, workshop)]
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            futures = {pool.submit(scene, center.sized(text), {"theme": theme, "out": args.out and args.out.resolve(), "size": size, "tag": f"-{size[1]}-{text:g}"}):
                       f"{scene.__name__} {theme} {size[0]}x{size[1]} {text:.0%}" for scene, theme, size, text in jobs}
            failed = 0
            for future in concurrent.futures.as_completed(futures):
                error = future.exception()
                failed += bool(error)
                print("FAIL" if error else "PASS", futures[future], error or "", flush=True)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
