#!/usr/bin/env python3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODULES = ROOT / "cortetsu/modules"
HUB = (MODULES / "BottomHub.qml").read_text()
IPC = (MODULES / "HubIpc.qml").read_text()
RESOLVER = (MODULES / "BottomHubResolver.js").read_text()
VIEW = (MODULES / "CortetsuBottomHubView.qml").read_text()
TRAY = (MODULES / "CortetsuTraySegment.qml").read_text()
TRAY_MENU = (MODULES / "bar/popouts/CortetsuTrayMenu.qml").read_text()
ICONS = (ROOT / "cortetsu/utils/Icons.qml").read_text()
REFERENCE = ROOT / "tests/reference/python-runtime"
MIGRATOR = (REFERENCE / "cortetsu/bin/migrate-bottom-hub-from-main.py").read_text()
CHECKER = (REFERENCE / "cortetsu/bin/check-bottom-hub-target.py").read_text()
HYPR = (ROOT / "config/hypr-user.lua").read_text()
MANIFEST = (ROOT / "cortetsu/contracts/patch-debt.tsv").read_text()
SHORTCUTS = (MODULES / "Shortcuts.qml").read_text()
REGISTRY = (MODULES / "SurfaceRegistry.js").read_text()
PANELS = (MODULES / "drawers/Panels.qml").read_text()
POPOUT = (MODULES / "bar/popouts/ClipWrapper.qml").read_text()
WINDOW_CARD = (MODULES / "overview/WindowCard.qml").read_text()
BAR = (MODULES / "bar/BarWrapper.qml").read_text()


def require(text: str, needle: str, label: str) -> None:
    if needle not in text:
        raise SystemExit(f"FAIL: falta {label}: {needle}")


def forbid(text: str, needle: str, label: str) -> None:
    if needle in text:
        raise SystemExit(f"FAIL: queda {label}: {needle}")


def main() -> None:
    require(HUB, "CortetsuBottomHubView {", "frontera first-party")
    require(VIEW, "id: appSegment", "isla central")
    require(VIEW, "id: traySegment", "isla tray")
    require(VIEW, "id: statusSegment", "isla sistema")
    if not (VIEW.index("id: appSegment") < VIEW.index("id: traySegment") < VIEW.index("id: statusSegment")):
        raise SystemExit("FAIL: orden visual esperado center -> tray -> system")
    # Hub 2.0 places islands by group: the system status follows the tray
    # only when the tray has room, so a hidden tray leaves no gap.
    require(
        VIEW,
        "readonly property real statusAt: trayAt + (trayLength > 0 ? trayLength + pairGap : 0)",
        "tray separado de sistema y adaptable al segmento oculto",
    )
    require(HUB, "iconSource: Icons.getTrayIcon(item.id, item.icon, [item.tooltipTitle, item.title])", "icono SNI resuelto por tema, carpeta de la app y entrada")
    require(HUB, 'Icons.getAppIcon(item.entry?.icon || item.className, "application-x-executable")', "iconos de entradas desktop y clase")
    require(HUB, "function desktopEntryForClient(client): var", "asociación de ventanas con entradas desktop")
    require(VIEW, "readonly property var dockDelegateModel: ScriptModel", "modelo persistente del dock")
    require(VIEW, 'objectProp: "key"', "identidad de delegate del dock")
    require(VIEW, "readonly property var trayDelegateModel: ScriptModel", "modelo persistente del tray")
    require(VIEW, 'objectProp: "key"', "identidad de instancia del tray")
    require(VIEW, "delegateModel: root.dockDelegateModel", "Repeater del dock conectado al modelo persistente")
    require(VIEW, "delegateModel: root.trayDelegateModel", "Repeater del tray conectado al modelo persistente")
    require(HUB, "BottomHubResolver.desktopEntryForWindow(", "resolver compartido y comprobable")
    require(RESOLVER, "window.initialClass, window.class", "clase inicial y actual de la ventana")
    require(RESOLVER, "steam://rungameid/${steamAppId}", "asociación de juegos Steam por app id")
    require(RESOLVER, "function groupKeyForWindow(window, entry, anonymousIndex, address, client)", "identidad estable de la ventana")
    require(RESOLVER, 'String(window.address ?? "").trim()', "dirección vacía tratada como identidad anónima")
    require(RESOLVER, "const anonymousWindowIds = new WeakMap()", "identidad temporal ligada a la vida de cada toplevel")
    require(RESOLVER, 'return `window:anonymous:${identity}`', "clave anónima estable antes de reportar address")
    require(RESOLVER, "window:${anonymousIndex}", "fallback de identidad para llamadas sin cliente")
    require(RESOLVER, "const executableMatches = entries.filter(candidate =>", "resolución por ejecutable desktop")
    if not (
        RESOLVER.index("const entry = byId(identity)")
        < RESOLVER.index("const matches = entries.filter(candidate =>")
        < RESOLVER.index("const steamAppId = identities")
        < RESOLVER.index("const executableMatches = entries.filter(candidate =>")
    ):
        raise SystemExit("FAIL: el resolver debe probar IDs, clases, Steam y ejecutables en ese orden")
    require(RESOLVER, "if (matches.length === 1)", "coincidencias normalizadas no ambiguas")
    forbid(RESOLVER, "heuristicLookup", "búsqueda aproximada como identidad de ventana")
    forbid(RESOLVER, 'replace(/[^a-z0-9]/g', "normalización de identidad con colisiones por puntuación")
    require(VIEW, "visible: root.trayVisible && root.trayItems.length > 0", "tray oculto cuando no contiene iconos")
    require(ICONS, 'if (value.startsWith("file://") || value.startsWith("/"))', "iconos desktop con ruta absoluta")
    require(ICONS, "value.match(/^(?:steam_app|steam_icon)_([0-9]+)$/i)", "icono cache de Steam desde la entrada desktop")
    require(HUB, "toggleUtilitiesFor", "botón de ajustes rápidos")
    forbid(TRAY, "SystemTray", "backend SNI dentro de la vista")
    require(TRAY_MENU, "enabled: (modelData?.enabled ?? false) && !separator", "el menú excluye separadores y entradas deshabilitadas del foco")
    require(TRAY_MENU, "activeFocusOnTab: enabled", "el menú mantiene separadores fuera de la cadena de tabulación")
    require(TRAY_MENU, "focusedEntry: null", "el menú conserva la identidad de foco al reordenar filas")
    require(TRAY_MENU, "BottomHubTray.indexOfEntry", "el menú restaura foco por identidad tras cambios del modelo")
    require(HUB, "BottomHubTray.menuName(itemKey)", "identidad estable del popup DBusMenu")
    require(HUB, "trayItemForKey(key)", "resolución del SNI por identidad de instancia")
    forbid(HUB, "sourceIndex", "identidad posicional del popup DBusMenu")

    require(MIGRATOR, "def qml_block(", "migración QML por bloque")
    require(MIGRATOR, 'qml_block(after, "Launcher.Wrapper", "launcher")', "launcher localizado por id")
    forbid(MIGRATOR, '"anchors.horizontalCenter: parent.horizontalCenter\\n        anchors.bottom: parent.bottom\\n",', "reemplazo global ambiguo")
    require(CHECKER, 'qml_block(text, "Launcher.Wrapper", "launcher")', "validación scoped del launcher")
    require(BAR, "readonly property bool disabled: true", "retiro de barra nativa")
    require(BAR, "implicitWidth: 0", "ancho de barra retirada")

    # First-party entry points are owned once by the canonical Hyprland module.
    CANONICAL_HYPR = (ROOT / "dotfiles/home/.config/hypr/hyprland/keybinds.lua").read_text()
    require(CANONICAL_HYPR, 'create_bind("SUPER + I", hl.dsp.global("cortetsu:settings"))', "SUPER+I a Settings")
    require(CANONICAL_HYPR, 'create_bind(vars.kbShowSidebar, hl.dsp.global("cortetsu:sidebar"))', "SUPER+N a notificaciones")
    require(CANONICAL_HYPR, 'create_bind(\n    { "SUPER + SLASH", "SUPER + SHIFT + 7" },\n    hl.dsp.global("cortetsu:osd")\n)', "SUPER+/ a OSD")
    require(HYPR, 'move_key = "SUPER + SHIFT + F7"', "workspace 7 sin colisión")
    forbid(HYPR, '"SUPER + I",\n    hl.dsp.global("cortetsu:settings")', "SUPER+I duplicado")
    forbid(HYPR, '"SUPER + Slash",\n    hl.dsp.global("cortetsu:qsd")', "SUPER+/ duplicado")
    forbid(HYPR, '"SUPER + I",\n    hl.dsp.global("cortetsu:utilities")', "SUPER+I legacy Utilities")
    require(HYPR, '"SUPER + H",\n    hl.dsp.global("cortetsu:hardware")', "SUPER+H a Hardware Center")

    require(IPC, "CortetsuShellState.toggleLauncher(null);", "SUPER alterna el launcher")
    forbid(HUB, "state.launcher = !wasOpen;\n        shown = true;", "launcher resucitando BottomHub")
    require(SHORTCUTS, 'name: "sidebar"', "atajo del centro lateral")
    require(SHORTCUTS, "OverlayPolicy.toggleGuarded(CortetsuShellState.allStates(), state, flag, root.hasFullscreen)", "exclusividad de superficies")
    require(SHORTCUTS, 'onPressed: root.toggleSurface(CortetsuShellState.forActive(), "sidebar")', "sidebar solo abre notificaciones")
    require(REGISTRY, '{ name: "sidebar", kind: "transient", exclusive: true', "notificaciones como superficie propia")
    require(REGISTRY, '{ name: "osd", kind: "transient"', "ajustes rápidos separados de notificaciones")
    require(HUB, 'toggleSurfaceOn(screen, "sidebar");', "botón de notificaciones independiente")
    require(SHORTCUTS, "CortetsuShellState.toggleLauncher(null);", "SUPER sin programa intermedio")
    forbid(SHORTCUTS, "/quickshell/caelestia/current", "ruta legacy del launcher")
    # The Hub can sit on any edge (Hub 2.0): OSD clearance comes from the
    # reserved Hub band, not a fixed bottom height. The old "adjacent
    # centres" anchor went away when notifications and quick settings
    # became separate surfaces with their own placement.
    require(PANELS, "anchors.bottomMargin: root.hubReserved.bottom + CortetsuDesign.spacingStandard", "OSD sobre BottomHub")
    require(POPOUT, "content.bottomAnchorCenter - (hubPlace.vertical ? parent.y : parent.x)", "popup centrado en su icono")
    require(POPOUT, "ClipWrapper owns the screen-space placement", "una sola autoridad de geometría")
    require(POPOUT, "width: implicitWidth", "bounds visibles del popup")
    require(POPOUT, "height: implicitHeight", "bounds interactivos del popup")
    require(POPOUT, "        x: 0\n        opacity: 1 - root.offsetScale", "contenido local al ancla")
    require(WINDOW_CARD, 'import "../../utils"', "Overview resuelve Icons sin ReferenceError")
    forbid(POPOUT, "caelestia", "dependencia Caelestia en el wrapper de popup")

    print("BottomHub v4 architecture tests: OK")


if __name__ == "__main__":
    main()
