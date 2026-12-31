#!/usr/bin/env python3
"""The Alt+Tab switcher (docs/SWITCHER.md) in a nested Hyprland with the real shell.

The composed runtime and the repository's Lua keybinds run in a private
Hyprland (own HOME, runtime dir, D-Bus; virtual keyboard through
launcher_harness.py), so nothing reaches the desktop. Five terminal clients,
two of the same class, sit on five workspaces, one of them on the second
monitor, with one focused. Real Alt, Tab,
Shift, Q, ` and digit presses drive the global shortcut path, and the release of
Alt reaches the switcher's own surface. Each step reads `switcher inspect`
(state, selection, badges) and `hyprctl activewindow`; typing afterwards proves
the keyboard went back to the focused client and nothing invisible holds it.

    python3 scripts/features/test-cortetsu-switcher-runtime.py [--variant icons]
    python3 scripts/integration/ws2_run.py --workspace 3 --timeout 600 LOG -- \\
        python3 scripts/features/test-cortetsu-switcher-runtime.py
"""
from __future__ import annotations

import argparse
import json
import os
import signal
from pathlib import Path
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

KEY_B, KEY_C = 48, 46
KEY_5 = 6
ALPHA, BRAVO, CHARLIE, ECHO = "alpha-sw", "bravo-sw", "charlie-sw", "echo-sw"


class Switcher:
    def __init__(self, session: H.Session):
        self.s = session
        self.sinks: dict[str, Path] = {}  # by window address
        self.checks = 0

    # reading ------------------------------------------------------------
    def inspect(self) -> dict:
        out = self.s.ipc("switcher", "inspect").stdout.strip()
        try:
            return json.loads(out)
        except ValueError:
            raise AssertionError(f"switcher inspect no devolvió JSON: {out!r}") from None

    def active(self) -> dict:
        return self.s.hjson("activewindow") or {}

    def classes(self) -> list[str]:
        return [e["class"] for e in self.inspect()["entries"]]

    def clients(self) -> list[dict]:
        return self.s.hjson("clients") or []

    def check(self, condition, message: str) -> None:
        self.checks += 1
        assert condition, message

    def wait_active(self, cls: str, address: str | None = None, what: str = "") -> None:
        try:
            H.wait_for(lambda: self.active().get("class") == cls
                       and (address is None or self.active().get("address") == address), f"{what}: foco en {cls}", timeout=5)
        except AssertionError:
            raise AssertionError(f"{what}: activewindow={self.active().get('class')} esperaba {cls}; "
                                 f"switcher={self.inspect()}") from None
        self.checks += 1

    def wait_closed(self, what: str) -> None:
        H.wait_for(lambda: not self.inspect()["open"], f"{what}: switcher cerrado", timeout=5)
        self.checks += 1

    def wait_visible(self, what: str) -> dict:
        H.wait_for(lambda: self.inspect()["visible"], f"{what}: tira visible", timeout=5)
        return self.inspect()

    # keys ---------------------------------------------------------------
    def alt_down(self) -> None:
        self.s.send(f"key {H.KEY_LEFTALT} 1")

    def alt_up(self) -> None:
        self.s.send(f"key {H.KEY_LEFTALT} 0")

    def tab(self, shift: bool = False, hold: float = 0.03) -> None:
        if shift:
            self.s.send(f"key {H.KEY_LEFTSHIFT} 1")
        self.s.tap(H.KEY_TAB, hold)
        if shift:
            self.s.send(f"key {H.KEY_LEFTSHIFT} 0")

    def typed_reaches_active(self, what: str) -> None:
        """A key typed now lands in the focused client's own file."""
        address = self.active().get("address")
        sink = self.sinks[address]
        before = sink.read_text()
        self.s.tap(H.KEY_A)
        H.wait_for(lambda: len(sink.read_text()) > len(before), f"{what}: la tecla llegó a {self.active().get('class')}", timeout=3)
        self.checks += 1

    def settle(self) -> None:
        time.sleep(0.4)


def main() -> int:
    parser = argparse.ArgumentParser()
    # The view drawn (SurfaceRegistry.js, components: switcher); the keyboard
    # and pointer flow is the same for every one.
    parser.add_argument("--variant", default="strip", choices=("strip", "icons"))
    variant = parser.parse_args().variant
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: requiere una sesión Wayland para anidar Hyprland")
        return 0
    missing = H.missing_tools() + ([] if H.shutil.which("kitty") else ["kitty"])
    if missing:
        print(f"SKIP: faltan {', '.join(missing)}")
        return 0
    with tempfile.TemporaryDirectory(prefix="czs", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        t = Switcher(session)
        try:
            session.start(outputs=3)
            # Echo is private: its title never reaches a card.
            session.rewrite_preferences(lambda data: data.__setitem__("privateApps", [ECHO]))
            t.check(session.ipc("variants", "set", "switcher", variant).stdout.strip() == "ok", f"variante {variant}")
            t.check(session.ipc("variants", "get", "switcher").stdout.strip() == variant, f"variante {variant} activa")
            home, other = session.headless()
            session.focus_monitor(other)
            # Echo sits alone on the second monitor and is the least recently used.
            session.hyprctl("dispatch", "hl.dsp.focus({ workspace = 6 })")
            time.sleep(0.2)
            echo_sink = session.start_client(ECHO, "echo-sw-0.txt", click=False)
            echo = t.active()["address"]
            t.sinks[echo] = echo_sink
            session.focus_monitor(home)
            # Four windows on four workspaces of the first monitor; each new
            # window takes focus, so the use order ends: bravo2, charlie, bravo,
            # alpha, echo.
            plan = [(ALPHA, 1), (BRAVO, 2), (CHARLIE, 3), (BRAVO, 4)]
            addresses: list[str] = []
            for position, (cls, workspace) in enumerate(plan):
                session.hyprctl("dispatch", f"hl.dsp.focus({{ workspace = {workspace} }})")
                time.sleep(0.2)
                sink_name = f"{cls}-{position}.txt"
                sink = session.start_client(cls, sink_name, click=False)
                addresses.append(t.active()["address"])
                t.sinks[addresses[-1]] = sink
            alpha, bravo, charlie, bravo2 = addresses
            by_workspace = {c["address"]: c["workspace"]["id"] for c in t.clients()}
            t.check(len(set(by_workspace.values())) == 5, f"cinco workspaces distintos: {by_workspace}")
            t.check(session.focused_monitor() == home, f"el foco empieza en {home}: {session.focused_monitor()}")
            t.check(not t.inspect()["open"], "cerrado en reposo")

            # 1. Quick tap: the previous window, the strip never drawn.
            t.alt_down()
            time.sleep(0.01)
            t.tab()
            t.alt_up()
            t.wait_active(CHARLIE, charlie, "toque rápido")
            t.wait_closed("toque rápido")
            state = t.inspect()
            t.check(state["stripFrameMs"] == -1 and not state["visible"], f"el toque dibujó la tira: {state}")
            t.typed_reaches_active("tras el toque")
            # Order now: charlie, bravo2, bravo, alpha, echo.

            # 1b. Two taps back to back toggle: the second must see the first's focus.
            for _ in range(2):
                t.alt_down()
                time.sleep(0.01)
                t.tab()
                t.alt_up()
            t.wait_active(CHARLIE, charlie, "dos toques seguidos")
            t.wait_closed("dos toques seguidos")
            # Order still: charlie, bravo2, bravo, alpha, echo.

            # 2. Alt held, Tab twice: strip visible, the 3rd most recent on release.
            t.alt_down()
            t.tab()
            t.tab()
            state = t.wait_visible("Alt+Tab+Tab")
            t.check(state["open"] and state["index"] == 2, f"índice 2 esperado: {state}")
            t.check(len(state["entries"]) == 5, "cinco tarjetas")
            t.check(state["entries"][0]["address"] == charlie and state["entries"][2]["address"] == bravo,
                    f"orden de uso reciente: {[e['class'] for e in state['entries']]}")
            badges = [e["badges"]["workspace"] for e in state["entries"]]
            t.check(badges == [str(by_workspace[a]) for a in (charlie, bravo2, bravo, alpha, echo)], f"insignias de workspace {badges}")
            monitors = [e["badges"]["monitor"] for e in state["entries"]]
            t.check(monitors == ["", "", "", "", other], f"la insignia de monitor solo en la ventana del otro: {monitors}")
            t.check(state["stripFrameMs"] >= 0, f"primer fotograma de la tira sin medir: {state}")
            t.alt_up()
            t.wait_active(BRAVO, bravo, "soltar Alt")
            t.wait_closed("soltar Alt")
            t.typed_reaches_active("tras elegir la 3ª")
            # Order now: bravo, charlie, bravo2, alpha, echo.

            # 3. Shift+Tab goes back (Shift+Alt+Tab is the previous global).
            t.alt_down()
            t.tab()
            t.tab()
            t.tab()
            t.wait_visible("tres Tab")
            t.check(t.inspect()["index"] == 3, f"índice 3 tras tres Tab: {t.inspect()}")
            t.tab(shift=True)
            t.settle()
            state = t.inspect()
            t.check(state["index"] == 2, f"Shift+Tab retrocede a 2: {state}")
            t.alt_up()
            t.wait_active(BRAVO, bravo2, "Shift+Tab")
            t.wait_closed("Shift+Tab")
            # Order now: bravo2, bravo, charlie, alpha, echo.

            # 3b. Alt+Shift+Tab as the first press opens on the oldest window,
            # which is on the other monitor: releasing Alt crosses over to it.
            t.alt_down()
            t.tab(shift=True)
            state = t.wait_visible("Shift+Alt+Tab")
            t.check(state["index"] == 4, f"Shift+Alt+Tab abre en la más antigua: {state}")
            t.alt_up()
            t.wait_active(ECHO, echo, "Shift+Alt+Tab")
            t.wait_closed("Shift+Alt+Tab")
            H.wait_for(lambda: session.focused_monitor() == other, "el foco cruzó al otro monitor", timeout=5)
            t.typed_reaches_active("tras cruzar de monitor")
            # Order now: echo, bravo2, bravo, charlie, alpha.

            # 4. Escape cancels without changing focus.
            t.alt_down()
            t.tab()
            t.wait_visible("antes de Escape")
            session.tap(H.KEY_ESC)
            t.wait_closed("Escape")
            t.alt_up()
            time.sleep(0.2)
            t.check(t.active()["address"] == echo, f"Escape cambió el foco: {t.active()}")
            t.typed_reaches_active("tras Escape")

            # 5. Letter jump: B goes to the next window of an app that starts with b.
            t.alt_down()
            t.tab()
            t.wait_visible("antes de la letra")
            session.tap(KEY_B)
            t.settle()
            state = t.inspect()
            t.check(state["entries"][state["index"]]["class"] == BRAVO and state["index"] == 2,
                    f"la B salta a la siguiente bravo tras el índice 1: {state['index']} {t.classes()}")
            session.tap(KEY_C)
            t.settle()
            state = t.inspect()
            t.check(state["entries"][state["index"]]["class"] == CHARLIE, f"la C salta a charlie: {state['index']}")
            session.tap(KEY_B)
            t.settle()
            t.check(t.inspect()["index"] == 1, "la B vuelve cíclicamente a la primera bravo")

            # 6. Alt+` visits only windows of the selected class.
            session.tap(H.KEY_GRAVE)
            t.settle()
            state = t.inspect()
            t.check(state["index"] == 2 and state["entries"][2]["class"] == BRAVO, f"Alt+` salta a la otra bravo: {state['index']}")
            session.tap(H.KEY_GRAVE)
            t.settle()
            t.check(t.inspect()["index"] == 1, "Alt+` cicla entre las dos bravo")
            t.alt_up()
            t.wait_active(BRAVO, bravo2, "Alt+`")
            t.wait_closed("Alt+`")
            # Order now: bravo2, echo, bravo, charlie, alpha.

            # 6b. The pointer: hover never selects, the wheel moves, a click focuses and closes.
            t.alt_down()
            t.tab()
            state = t.wait_visible("antes del puntero")
            start_index = state["index"]
            t.check(len(state["cards"]) == 5, f"cinco tarjetas dibujadas: {state['cards']}")
            monitor = next(m for m in session.monitors() if m["name"] == state["focusedMonitor"])
            point = lambda card: (monitor["x"] + card["x"], monitor["y"] + card["y"])  # noqa: E731
            session.move(*point(state["cards"][3]))
            time.sleep(0.5)
            t.check(t.inspect()["index"] == start_index, "pasar el puntero por una tarjeta no cambia la selección")
            session.send("scroll 1")
            H.wait_for(lambda: t.inspect()["index"] == start_index + 1, "la rueda baja avanza", timeout=3)
            session.send("scroll -1")
            H.wait_for(lambda: t.inspect()["index"] == start_index, "la rueda sube retrocede", timeout=3)
            clicked = state["entries"][3]["address"]
            session.send(f"button {H.BTN_LEFT} 1")
            time.sleep(0.03)
            session.send(f"button {H.BTN_LEFT} 0")
            t.wait_closed("clic en tarjeta")
            H.wait_for(lambda: t.active().get("address") == clicked, "el clic enfocó la tarjeta", timeout=5)
            t.alt_up()
            t.typed_reaches_active("tras el clic")
            # Order now: charlie, bravo2, echo, bravo, alpha.

            # 6b'. A click outside the strip dismisses it without changing focus.
            keep = t.active()["address"]
            t.alt_down()
            t.tab()
            state = t.wait_visible("antes del clic fuera")
            monitor = next(m for m in session.monitors() if m["name"] == state["focusedMonitor"])
            session.click(monitor["x"] + 8, monitor["y"] + 8)
            t.wait_closed("clic fuera")
            time.sleep(0.3)
            t.check(t.active()["address"] == keep, "el clic fuera no cambió el foco")
            t.alt_up()

            # 6c. Alt release never seen: the strip stays visible and waits for Enter, Escape or a click.
            session.ipc("switcher", "next")
            H.wait_for(lambda: t.inspect()["visible"], "tira visible sin Alt", timeout=3)
            time.sleep(0.5)
            t.check(t.inspect()["open"] and t.inspect()["visible"], "sin la suelta de Alt la tira sigue visible")
            expected = t.inspect()["entries"][t.inspect()["index"]]["address"]
            session.tap(H.KEY_RETURN)
            t.wait_closed("Enter")
            H.wait_for(lambda: t.active().get("address") == expected, "Enter enfocó la elegida", timeout=5)
            session.ipc("switcher", "next")
            H.wait_for(lambda: t.inspect()["visible"], "tira visible otra vez", timeout=3)
            keep = t.active()["address"]
            session.ipc("switcher", "cancel")
            t.wait_closed("cancel por IPC")
            t.check(t.active()["address"] == keep, "cancel no cambia el foco")
            # A key typed with no Alt held means Alt is gone: confirm.
            session.ipc("switcher", "next")
            H.wait_for(lambda: t.inspect()["open"], "abierto para altGone", timeout=3)
            expected = t.inspect()["entries"][t.inspect()["index"]]["address"]
            session.tap(H.KEY_A)
            t.wait_closed("tecla sin Alt")
            H.wait_for(lambda: t.active().get("address") == expected, "la tecla sin Alt confirmó", timeout=5)

            # 7. Alt+number moves the selected window, silently, and the badge follows.
            focus_before = t.active()["address"]
            t.alt_down()
            t.tab()
            t.tab()
            state = t.wait_visible("antes de Alt+número")
            target = state["entries"][state["index"]]
            before_ws = {c["address"]: c["workspace"]["id"] for c in t.clients()}[target["address"]]
            session.tap(KEY_5)
            try:
                H.wait_for(lambda: (t.inspect()["entries"][t.inspect()["index"]]["workspace"] % 10) == 5, "insignia al workspace 5", timeout=5)
            except AssertionError:
                state = t.inspect()
                raise AssertionError(f"insignia al workspace 5: hyprctl={[(c['address'], c['workspace']['id']) for c in t.clients()]} "
                                     f"objetivo={target['address']} antes={before_ws} abierto={state['open']} índice={state['index']} "
                                     f"insignias={[(e['address'], e['workspace']) for e in state['entries']]}") from None
            moved = t.inspect()
            entry = moved["entries"][moved["index"]]
            now = {c["address"]: c["workspace"]["id"] for c in t.clients()}
            t.check(now[entry["address"]] == entry["workspace"] and entry["workspace"] % 10 == 5,
                    f"hyprctl y la insignia coinciden: {now[entry['address']]} / {entry['workspace']}")
            t.check(entry["badges"]["workspace"] == str(entry["workspace"]) and entry["workspace"] != before_ws,
                    f"insignia {entry['badges']}")
            t.check(t.active()["address"] == focus_before, "mover en silencio no cambia el foco")
            t.alt_up()
            t.wait_active(target["class"], target["address"], "tras Alt+número")
            t.wait_closed("Alt+número")
            t.check(t.inspect()["entries"] == [], "cerrado: sin tarjetas retenidas")

            # 8. Alt+Q closes the selected window; the strip stays valid.
            before = len(t.clients())
            t.alt_down()
            t.tab()
            state = t.wait_visible("antes de Alt+Q")
            doomed = state["entries"][state["index"]]["address"]
            session.tap(H.KEY_Q)
            H.wait_for(lambda: len(t.inspect()["entries"]) == before - 1, "una tarjeta menos", timeout=5)
            state = t.inspect()
            t.check(0 <= state["index"] < len(state["entries"]) and doomed not in [e["address"] for e in state["entries"]],
                    f"selección válida tras cerrar: {state['index']}")
            H.wait_for(lambda: len(t.clients()) == before - 1, "la ventana se cerró", timeout=10)
            selected = state["entries"][state["index"]]["address"]
            t.alt_up()
            H.wait_for(lambda: t.active().get("address") == selected, "foco en la tarjeta que quedó", timeout=5)
            t.wait_closed("Alt+Q")
            t.typed_reaches_active("tras Alt+Q")

            # 8b. The private one is chosen, goes to another workspace and closes by
            # itself: its card leaves and letting go lands on a window that exists.
            t.alt_down()
            t.tab()
            t.wait_visible("antes de elegir la privada")
            for _ in range(8):
                state = t.inspect()
                if state["entries"][state["index"]]["class"] == ECHO:
                    break
                t.tab()
                time.sleep(0.1)
            chosen = state["entries"][state["index"]]
            t.check(chosen["class"] == ECHO and chosen["title"] == "Ventana privada", f"título de la privada: {chosen}")
            session.tap(KEY_5)
            H.wait_for(lambda: {c["address"]: c["workspace"]["id"] for c in t.clients()}[chosen["address"]] % 10 == 5, "la privada en el 5", timeout=5)
            os.kill(next(c["pid"] for c in t.clients() if c["address"] == chosen["address"]), signal.SIGTERM)
            H.wait_for(lambda: chosen["address"] not in [e["address"] for e in t.inspect()["entries"]], "su tarjeta se va", timeout=5)
            state = t.inspect()
            t.check(state["open"] and 0 <= state["index"] < len(state["entries"]), f"selección válida: {state['index']}")
            selected = state["entries"][state["index"]]["address"]
            t.alt_up()
            H.wait_for(lambda: t.active().get("address") == selected, "foco en una ventana que existe", timeout=5)
            t.wait_closed("la privada cerrada")

            # 9. Closing the last remaining cards closes the strip.
            remaining = len(t.clients())
            t.alt_down()
            t.tab()
            t.wait_visible("antes de cerrar todo")
            for _ in range(remaining):
                session.tap(H.KEY_Q)
                time.sleep(0.15)
            t.wait_closed("sin ventanas")
            t.alt_up()
            H.wait_for(lambda: not t.clients(), "no quedan ventanas", timeout=10)

            # 10. No window: Alt+Tab does nothing and holds nothing.
            t.alt_down()
            t.tab()
            time.sleep(0.4)
            t.check(not t.inspect()["open"], "sin ventanas no se abre")
            t.alt_up()

            # 11. Never over the lock screen: a lock that engages closes an open
            # strip, and Alt+Tab while locked opens nothing. Last: nothing here
            # unlocks the throwaway compositor (PAM is not exercised).
            session.hyprctl("dispatch", "hl.dsp.focus({ workspace = 1 })")
            time.sleep(0.2)
            lonely = session.start_client(ALPHA, "alpha-lock.txt", click=False)
            t.sinks[t.active()["address"]] = lonely
            session.ipc("switcher", "next")
            H.wait_for(lambda: t.inspect()["open"], "abierto antes del bloqueo", timeout=3)
            session.ipc("lock", "lock")
            H.wait_for(lambda: session.ipc("lock", "isLocked").stdout.strip() == "true", "sesión anidada bloqueada", timeout=20)
            H.wait_for(lambda: (session.hjson("locked") or {}).get("locked") is True, "bloqueo confirmado", timeout=20)
            t.wait_closed("bloqueo con la tira abierta")
            t.alt_down()
            t.tab()
            time.sleep(0.5)
            t.check(not t.inspect()["open"], "bloqueado: Alt+Tab no abre el selector")
            session.ipc("switcher", "next")
            time.sleep(0.3)
            t.check(not t.inspect()["open"], "bloqueado: tampoco por IPC")
            t.alt_up()
        except BaseException:
            log = (Path(tmp) / "logs/qs.log").read_text(errors="replace")
            sys.stderr.write("\n".join(line for line in log.splitlines() if "WARN" in line or "ERROR" in line)[-3000:] + "\n")
            raise
        finally:
            session.stop()
    print(f"PASS: switcher Alt+Tab ({variant}): toque rápido sin tira, 3ª reciente, Shift+Tab, monitor cruzado, Esc, letra, Alt+`, "
          f"puntero (hover, rueda, clic, fuera), Alt+suelta perdida, Alt+número, Alt+Q y bloqueo "
          f"({t.checks} comprobaciones, 5 clientes en 5 workspaces y 2 monitores)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
