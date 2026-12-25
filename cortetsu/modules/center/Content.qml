pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../../components"
import "../../services"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../settings" as Settings
import "../CortetsuOverlayPolicy.js" as OverlayPolicy
import "CenterNav.js" as Nav

// The Integrations Center (docs/INTEGRATIONS_CENTER.md): a menu, one section at
// a time and the way back. Sections are loaded by URL and destroyed when left;
// what they read this visit stays in `answers` so going back shows it at once.
FocusScope {
    id: root

    required property var screenState
    readonly property string helper: `${Quickshell.env("HOME")}/.local/bin/cortetsu-center`

    property var history: Nav.resume(CortetsuShellState.centerHistory)
    readonly property var place: Nav.current(root.history).ref
    readonly property var section: Nav.find(root.place.section) ?? Nav.find("home")
    readonly property bool enabledHere: root.sectionOn(root.section.id)
    readonly property var page: pageLoader.item
    readonly property Item activeItem: Window.activeFocusItem

    // Answers of this visit by their command, and what the menu says of each
    // section: { section: { code, count } }.
    property var answers: ({})
    property var states: ({})

    property bool goPending: false
    property bool optionsOpen: false
    readonly property bool searching: sidebar.query.trim().length > 0
    readonly property bool collapsed: panel.width < 1040

    // ---- Going somewhere ----------------------------------------------------

    function openSurface(): void {
        root.takeWanted();
        Qt.callLater(root.focusPage);
    }
    function takeWanted(): void {
        const wanted = CortetsuShellState.centerWanted;
        if (!wanted) return;
        CortetsuShellState.centerWanted = null;
        root.go(wanted);
    }
    function leave(): void { root.history = Nav.remember(root.history, root.page?.snapshot() ?? Nav.current(root.history).state); }
    function go(ref: var): void {
        root.leave();
        root.history = Nav.visit(root.history, ref);
        root.arrive();
    }
    function step(delta: int): void {
        root.leave();
        root.history = Nav.step(root.history, delta);
        root.arrive();
    }
    function replace(ref: var): void {
        root.history = Nav.replace(root.history, ref);
        if (root.page) root.page.ref = root.place;
    }
    function up(): void {
        const parent = Nav.parent(root.place);
        if (root.optionsOpen) root.optionsOpen = false;
        else if (parent && Nav.canBack(root.history)) root.step(-1);
        else if (parent) root.go(parent);
        else root.close();
    }
    function arrive(): void {
        sidebar.clearQuery();
        root.optionsOpen = false;
        root.goPending = false;
        if (root.page && pageLoader.sectionId === root.section.id) {
            root.page.ref = root.place;
            root.page.restore(Nav.current(root.history).state);
        }
        Qt.callLater(root.focusPage);
    }
    function focusPage(): void {
        if (dialog.open) return;
        if (root.page?.creates && root.place.create) {
            // Asked once: coming back here later is not asking again.
            const place = Object.assign({}, root.place);
            delete place.create;
            root.replace(place);
            root.page.create();
        }
        else if (root.page) root.page.focusFirst();
        else (offState.visible ? offState : root).forceActiveFocus();
    }
    function close(): void { root.screenState?.cortetsuState?.setRetained("center", false); }

    onPlaceChanged: CortetsuShellState.centerPlace = JSON.stringify(root.place)
    Component.onDestruction: {
        CortetsuShellState.centerHistory = root.history;
        CortetsuShellState.centerPlace = "";
    }
    Connections {
        target: CortetsuShellState
        function onCenterWantedChanged(): void { root.takeWanted(); }
    }

    // ---- What a section can ask of the window ---------------------------------

    function sectionOn(id: string): bool {
        const ids = Nav.find(id)?.ids ?? [];
        return ids.length === 0 || CortetsuConfig.integrationEnabled(ids[0]);
    }
    function turnOn(id: string): void {
        const parent = CortetsuConfig.integrationParents[id];
        if (parent) CortetsuConfig.setIntegrationEnabled(parent, true);
        CortetsuConfig.setIntegrationEnabled(id, true);
    }
    function keep(key: string, answer: var): void {
        const next = Object.assign({}, root.answers);
        next[key] = Object.assign({}, answer, { askedAt: Date.now() / 1000 });
        // ponytail: 60 answers of one visit; a visit that reads more drops the oldest.
        const keys = Object.keys(next);
        for (const old of keys.slice(0, Math.max(0, keys.length - 60))) delete next[old];
        root.answers = next;
    }
    function drop(key: string): void {
        const next = Object.assign({}, root.answers);
        delete next[key];
        root.answers = next;
    }
    // After a write, what was read of that section no longer counts.
    function forget(section: string): void {
        const next = {};
        for (const key in root.answers)
            if (JSON.parse(key)[0] !== section) next[key] = root.answers[key];
        root.answers = next;
    }
    function heard(section: string, answer: var): void {
        if (!section) return;
        root.report(section, answer.ok && !answer.stale ? "" : answer.error?.code ?? "", undefined);
    }
    function report(section: string, code: string, count: var): void {
        const next = Object.assign({}, root.states);
        next[section] = { code, count: count ?? next[section]?.count ?? 0 };
        root.states = next;
    }
    function plan(args: var, options: var): void { dialog.ask(args, options); }
    readonly property bool deciding: dialog.open
    function copy(text: string, what: string): void {
        Quickshell.clipboardText = text;
        notice.say(qsTr("%1: copiado").arg(what), null, "");
    }
    // The browser opens under this window, so the window goes; it keeps its place.
    function openUrl(url: string): void {
        if (!/^https:\/\//.test(url)) return;
        CortetsuProcessLauncher.openUri(url);
        root.close();
    }
    // Only what the helper can ask for, as an argument list: a login, or the
    // service it needs, whose password is asked by sudo in that terminal.
    // Anything else is copied, never run.
    function login(line: string): void {
        const known = ["gh auth login", "vercel login", "tailscale up", "warp-cli registration new", "sudo systemctl start tailscaled", "sudo systemctl start warp-svc", "sudo tailscale set --operator=$USER"];
        if (!known.includes(line)) return root.copy(line, qsTr("La orden"));
        CortetsuProcessLauncher.launchPersistent([...CortetsuConfig.terminalCommand, ...line.replace("$USER", Quickshell.env("USER")).split(" ")], "", line);
        root.close();
    }
    // yay shows the PKGBUILD and asks for everything itself: this only opens it.
    function install(name: string): void {
        if (!/^[a-z0-9@_+][a-z0-9@._+-]*$/.test(name)) return;
        CortetsuProcessLauncher.launchPersistent([...CortetsuConfig.terminalCommand, "yay", "-S", name], "", `yay -S ${name}`);
        root.close();
    }
    // The next step an answer offers (`error.next.action`).
    function follow(action: string, client: var): void {
        const at = action.indexOf(":");
        const verb = at < 0 ? action : action.slice(0, at);
        const rest = at < 0 ? "" : action.slice(at + 1);
        if (verb === "enable") root.turnOn(rest);
        else if (verb === "url") root.openUrl(rest);
        else if (verb === "terminal") root.login(rest);
        else if (verb === "install") root.copy(rest, rest);
        else if (verb === "authorize") root.authorize(rest === "write");
        else if (verb === "choose-path") root.page?.choosePath?.();
        else if (client) client.reload();
        else root.page?.reload();
    }
    // Google's consent, in the browser, for up to five minutes. This window
    // would cover it: it closes, and says how it went when it is over.
    signal authorized()
    function authorize(write: bool): void {
        google.ask(["calendar", "authorize"].concat(write ? ["--write"] : []), true);
        root.close();
        root.tellClosed(qsTr("Sigue en el navegador: elige la cuenta y acepta"), false);
    }
    function signOut(): void { google.ask(["calendar", "logout"], true); }
    CenterTask {
        id: google
        center: root
        onAnswered: answer => {
            root.forget("calendar");
            root.forget("tasks");
            const text = !answer.ok ? answer.error?.message ?? qsTr("No se pudo") : answer.data?.signedIn ? qsTr("Sesión de Google lista") : qsTr("Sesión de Google cerrada");
            notice.say(text, null, "");
            root.tellClosed(text, !answer.ok);
            root.authorized();
            root.page?.reload();
        }
    }

    // What the user asked to be done is finished before the window goes
    // (Wrapper), and its end is said outside when there is no window to say it.
    readonly property bool writing: dialog.writing || notice.writing || google.writing
    function tellClosed(text: string, failed: bool): void {
        if (root.screenState?.cortetsuState?.center) return;
        CortetsuToaster.toast(qsTr("Centro de Integraciones"), text, failed ? "error" : "hub", failed ? 2 : 0);
    }

    // Something was written: say it, offer to undo it and read again.
    function finished(text: string, undo: var, section: string, warned: bool): void {
        root.forget(section || root.section.id);
        notice.say(text, undo, section || root.section.id, warned);
        root.tellClosed(text, false);
        root.page?.reload();
    }

    // ---- Keys -----------------------------------------------------------------

    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
    Keys.onPressed: event => {
        event.accepted = true;
        const control = event.modifiers & Qt.ControlModifier;
        const alt = event.modifiers & Qt.AltModifier;
        if (root.goPending && event.text) {
            root.goPending = false;
            const id = Nav.sectionForLetter(event.text);
            if (id) root.go(id);
            return;
        }
        if (event.key === Qt.Key_Escape) root.up();
        else if (alt && event.key === Qt.Key_Left) root.step(-1);
        else if (alt && event.key === Qt.Key_Right) root.step(1);
        else if (event.key === Qt.Key_Slash || (control && event.key === Qt.Key_K)) sidebar.focusSearch();
        else if (control && event.key === Qt.Key_Z) notice.undoLast();
        else if (control || alt) event.accepted = false;
        else if (event.key === Qt.Key_G) { root.goPending = true; goTimeout.restart(); }
        else if (event.key === Qt.Key_R) root.page?.reload();
        else if (event.key === Qt.Key_C && root.page?.creates) root.page.create();
        else if (event.key === Qt.Key_J) root.page?.list?.move(1);
        else if (event.key === Qt.Key_K) root.page?.list?.move(-1);
        else event.accepted = false;
    }
    Timer { id: goTimeout; interval: 1500; onTriggered: root.goPending = false }

    // design-lint: allow a11y-unnamed-control: only closes; the close button and Escape do the same
    MouseArea { anchors.fill: parent; onClicked: root.close() }

    CortetsuInkPanel {
        id: panel
        objectName: "centerPanel"
        width: Math.min(1520, root.width - 64)
        height: Math.min(960, root.height - 56)
        anchors.centerIn: parent
        radius: CortetsuDesign.radiusSurface
        // design-lint: allow a11y-unnamed-control: keeps a press on the panel from closing it
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                if (mouse.button === Qt.BackButton) root.step(-1);
                else if (mouse.button === Qt.ForwardButton) root.step(1);
            }
        }

        CenterSidebar {
            id: sidebar
            center: root
            collapsed: root.collapsed
            width: collapsed ? 72 : 244
            anchors { top: parent.top; bottom: parent.bottom; left: parent.left; margins: CortetsuDesign.spacingSection; leftMargin: CortetsuDesign.spacingStandard }
        }
        CortetsuDivider {
            id: divider
            vertical: true
            anchors { top: parent.top; bottom: parent.bottom; left: sidebar.right; leftMargin: CortetsuDesign.spacingStandard; topMargin: CortetsuDesign.spacingSection; bottomMargin: CortetsuDesign.spacingSection }
        }

        FocusScope {
            id: stage
            anchors { top: parent.top; bottom: parent.bottom; left: divider.right; right: parent.right; margins: CortetsuDesign.spacingSection }

            CenterHeader {
                id: header
                center: root
                width: parent.width
            }

            Loader {
                id: pageLoader
                objectName: "centerPage"
                property string sectionId: ""
                // By URL and by section: another section, or this one switched
                // off, destroys the page with its processes and timers.
                readonly property string wanted: root.enabledHere ? root.section.id : ""
                anchors { top: header.bottom; topMargin: CortetsuDesign.spacingComfortable; left: parent.left; right: options.active ? options.left : parent.right; rightMargin: options.active ? CortetsuDesign.spacingSection : 0; bottom: parent.bottom }
                visible: !root.searching
                focus: true
                function fill(): void {
                    sectionId = wanted;
                    if (wanted === "") { source = ""; return; }
                    setSource(Qt.resolvedUrl(`sections/${Nav.find(wanted).file}.qml`), { center: root, ref: root.place });
                }
                onWantedChanged: fill()
                // `wanted` may have filled it already: a second page would ask everything twice.
                Component.onCompleted: if (!item) fill()
                onLoaded: {
                    item.restore(Nav.current(root.history).state);
                    Qt.callLater(root.focusPage);
                }
            }
            CenterOff {
                id: offState
                anchors.fill: pageLoader
                center: root
                section: root.section
                visible: !root.enabledHere && !root.searching
            }
            // A section whose file does not load is not a blank window.
            CortetsuStateMessage {
                anchors.centerIn: pageLoader
                width: Math.min(420, pageLoader.width - 32)
                visible: pageLoader.status === Loader.Error && !root.searching
                kind: "error"
                title: qsTr("No se pudo abrir %1").arg(root.section.title)
                detail: qsTr("El resto del Centro sigue funcionando.")
                actionLabel: qsTr("Volver a Inicio")
                actionIcon: "home"
                onActivated: root.go("home")
            }
            Loader {
                id: results
                objectName: "centerSearch"
                anchors.fill: pageLoader
                active: root.searching
                sourceComponent: CenterSearch { center: root; query: sidebar.query }
            }
            Loader {
                id: options
                objectName: "centerOptions"
                active: root.optionsOpen && !root.searching
                width: Math.min(340, stage.width * 0.4)
                anchors { top: pageLoader.top; bottom: parent.bottom; right: parent.right }
                sourceComponent: CenterOptions { center: root; section: root.section }
            }
        }

        CenterNotice {
            id: notice
            center: root
            anchors { bottom: parent.bottom; bottomMargin: CortetsuDesign.spacingSection; horizontalCenter: stage.horizontalCenter }
        }
        PlanDialog {
            id: dialog
            objectName: "planDialog"
            anchors.fill: parent
            center: root
        }
    }

    // For the search pane: Enter in the field opens its first result.
    readonly property var resultsItem: results.item
    // Ajustes keeps what is not of one integration (alerts, providers).
    function openSettings(page: string, setting: string): void {
        Settings.SettingsController.openResult(page, setting);
        OverlayPolicy.open(CortetsuShellState.allStates(), root.screenState, "settings");
    }
    // Another surface of the shell; the Center keeps its place for the way back.
    function show(surface: string): void { OverlayPolicy.open(CortetsuShellState.allStates(), root.screenState, surface); }
}
