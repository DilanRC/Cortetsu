pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../../services"
import "../../components/containers"
import "../../components/misc"

Scope {
    id: root

    property bool active: false
    property bool freeze: false
    property bool closing: false
    property bool clipboardOnly: false
    // Set by pickRegion(): the selection is returned instead of captured.
    property var regionHandler: null
    // "capture" takes a screenshot; "record" starts a region recording.
    property string mode: "capture"
    property bool recordSound: false

    // The session lock: nothing is chosen, captured or begun behind it, and
    // what was captured is not shown until it opens.
    property bool locked: false
    onLockedChanged: {
        if (!locked)
            return;
        pendingCapture = null;
        pendingRecord = "";
        if (active)
            close();
        else
            returnRegion(null);
    }

    onActiveChanged: CortetsuShellState.screenshotActive = active
    Component.onDestruction: {
        CortetsuShellState.screenshotActive = false;
        // A reload while a capture is on screen: it is in no other place.
        if (root.shot && !(actions.running && actions.target === root.shot))
            Quickshell.execDetached(["cortetsu-area-capture", "--save", root.shot]);
    }

    function open(freezeFrame: bool, copyToClipboard: bool): void {
        if (locked)
            return;
        mode = "capture";
        freeze = freezeFrame;
        clipboardOnly = copyToClipboard;
        closing = false;
        active = true;
    }

    function close(): void {
        closing = true;
        active = false;
        // Escape or an empty drag while picking a share region is a cancel.
        root.returnRegion(null);
    }

    // Region tab of the screen share picker: `handler` receives
    // { output, x, y, w, h } in the output's logical coordinates, or null.
    function openRecord(): void {
        if (CortetsuRecorder.running) {
            CortetsuRecorder.stop();
            return;
        }
        open(false, false);
        if (active)
            mode = "record";
    }

    // Same deferral as capture(): the recorder must start after the dimming
    // layer is gone, or its first frames show the picker.
    function record(geometry: string): void {
        pendingRecord = geometry;
        recordTimer.restart();
    }
    property string pendingRecord: ""

    Timer {
        id: recordTimer
        interval: 160
        onTriggered: {
            const region = root.pendingRecord;
            root.pendingRecord = "";
            if (region && !CortetsuRecorder.running)
                CortetsuRecorder.start(["--region", region, ...(root.recordSound ? ["--sound"] : [])]);
        }
    }

    function pickRegion(handler: var): void {
        root.returnRegion(null);
        regionHandler = handler;
        open(false, false);
        if (!active)
            root.returnRegion(null);
    }

    function returnRegion(region: var): void {
        const handler = regionHandler;
        regionHandler = null;
        if (handler)
            handler(region);
    }

    // The capture the preview shows, its screen, and whether it is being drawn on.
    property string shot: ""
    property var shotScreen: null
    property bool editing: false
    // What is drawn, here so that it outlives the window of a screen that goes.
    property var strokes: []
    // What `shot` says, once asked: { text, codes, missing }.
    property var said: null
    property var pendingCapture: null

    // Private to the user: the helper creates it 0700 if missing.
    function shotDir(): string {
        const runtime = Quickshell.env("XDG_RUNTIME_DIR");
        return runtime ? `${runtime}/cortetsu` : `${Quickshell.env("HOME")}/.cache/cortetsu`;
    }

    // Runs after the picker hides, so grim never captures its dimming layer.
    function capture(geometry: string, screen): void {
        pendingCapture = { geometry, screen, clipboard: clipboardOnly };
        captureTimer.restart();
    }

    // An action keeps the file it acts on: a new capture may replace `shot`
    // before it ends.
    function act(flag: string, path: string): void {
        if (!path || actions.running)
            return;
        actions.flag = flag;
        actions.target = path;
        actions.command = ["cortetsu-area-capture", flag, path];
        actions.running = true;
    }

    function finish(flag: string, target: string, code: int, output: string): void {
        const current = target === shot;
        if (code !== 0) {
            CortetsuToaster.toast(qsTr("Captura"), flag === "--read" ? qsTr("No se pudo leer la captura")
                : qsTr("No se pudo completar la acción"), "error", 2);
            // Replaced meanwhile: nothing else on screen can keep it.
            if (!current && flag !== "--discard" && flag !== "--save")
                keeper.keep(target, false);
            return;
        }
        if (flag === "--read") {
            // Nothing is copied yet: the card shows it first.
            if (!current)
                keeper.keep(target, false);
            else
                try { said = JSON.parse(output); } catch (_) {}
            return;
        }
        if (current) {
            shot = "";
            said = null;
        }
        if (flag === "--copy") {
            CortetsuToaster.toast(qsTr("Captura copiada"), qsTr("Está en el portapapeles"), "content_copy");
            // Called from the action's exit: let the process settle first.
            Qt.callLater(() => act("--discard", target));
        } else if (flag === "--save") {
            CortetsuToaster.toast(qsTr("Captura guardada"), output.trim(), "save");
        }
    }

    // The drawn capture is a new file: the one underneath stays whole until
    // the other is written, and only then goes.
    function endEdit(copy: bool, path: string): void {
        const before = shot;
        editing = false;
        strokes = [];
        if (path) {
            shot = path;
            Quickshell.execDetached(["cortetsu-area-capture", "--discard", before]);
        }
        if (copy)
            act("--copy", shot);
    }

    Timer {
        id: captureTimer
        interval: 120
        onTriggered: {
            const request = root.pendingCapture;
            root.pendingCapture = null;
            if (!request || capturer.running)
                return;
            const path = `${root.shotDir()}/cortetsu-shot-${Quickshell.processId}-${Date.now()}.png`;
            capturer.request = { path, screen: request.screen, clipboard: request.clipboard };
            capturer.command = ["cortetsu-area-capture", request.geometry, path, ...(request.clipboard ? ["--clipboard"] : [])];
            capturer.running = true;
        }
    }

    Process {
        id: capturer
        property var request: null
        onExited: code => {
            const request = capturer.request;
            if (code !== 0) {
                CortetsuToaster.toast(qsTr("Captura"), qsTr("No se pudo hacer la captura"), "error", 2);
                return;
            }
            if (request.clipboard)
                return;
            // Taken while drawing on another: kept, and the drawing goes on.
            if (root.editing) {
                keeper.keep(request.path, true);
                return;
            }
            // A capture still on screen is kept, not replaced. One an action
            // holds is left to that action, which saves it when it ends.
            if (root.shot && !(actions.running && actions.target === root.shot))
                keeper.keep(root.shot, false);
            root.said = null;
            root.shot = request.path;
            root.shotScreen = request.screen;
        }
    }

    Process {
        id: actions
        property string flag: ""
        property string target: ""
        stdout: StdioCollector { id: actionOutput }
        onExited: code => root.finish(actions.flag, actions.target, code, actionOutput.text)
    }

    // Saves what is no longer on screen, one after another. A failure is said:
    // the file stays where the session ends with it.
    Process {
        id: keeper
        property var waiting: []
        function keep(path: string, announce: bool): void {
            waiting = waiting.concat([{ path, announce }]);
            next();
        }
        function next(): void {
            if (running || waiting.length === 0) return;
            command = ["cortetsu-area-capture", "--save", waiting[0].path];
            running = true;
        }
        stdout: StdioCollector { id: kept }
        onExited: code => {
            const done = waiting[0];
            waiting = waiting.slice(1);
            if (code !== 0)
                CortetsuToaster.toast(qsTr("Captura"), qsTr("No se pudo guardar la captura: sigue en %1").arg(done.path), "error", 2);
            else if (done.announce)
                CortetsuToaster.toast(qsTr("Captura guardada"), kept.text.trim(), "save");
            Qt.callLater(next);
        }
    }

    // The drawn capture takes the place of the one underneath only once it is
    // known to be the same size.
    Process {
        id: fitter
        property bool copy: false
        property string drawn: ""
        property var refused: null
        function fit(path: string, copyIt: bool, onRefused: var): void {
            copy = copyIt;
            drawn = path;
            refused = onRefused;
            command = ["cortetsu-area-capture", "--fit", path, root.shot];
            running = true;
        }
        onExited: code => {
            const refuse = refused;
            refused = null;
            if (code === 0) {
                root.endEdit(copy, drawn);
                return;
            }
            Quickshell.execDetached(["cortetsu-area-capture", "--discard", drawn]);
            CortetsuToaster.toast(qsTr("Captura"), qsTr("No se pudo guardar lo dibujado"), "error", 2);
            refuse();
        }
    }

    // Unplugging the screen it is on would leave the capture with no card and
    // no editor.
    Connections {
        target: CortetsuScreens
        function onScreensChanged(): void {
            if (root.shot && !CortetsuScreens.screens.includes(root.shotScreen))
                root.shotScreen = CortetsuScreens.screens[0] ?? null;
        }
    }

    // This card never has the keyboard, and Qt only sets the clipboard with it.
    // By its input, so the text is not in the list of processes.
    Process {
        id: copier
        property string text: ""
        function copy(words: string): void {
            if (running) return;
            text = words;
            stdinEnabled = true;
            running = true;
        }
        command: ["wl-copy", "--type", "text/plain;charset=utf-8"]
        onStarted: {
            write(text);
            stdinEnabled = false;
        }
        onExited: code => {
            text = "";
            if (code !== 0) {
                CortetsuToaster.toast(qsTr("Captura"), qsTr("No se pudo copiar el texto"), "error", 2);
                return;
            }
            CortetsuToaster.toast(qsTr("Texto copiado"), qsTr("Está en el portapapeles"), "content_copy");
            // Done with it, as when the image is copied.
            Qt.callLater(() => root.act("--discard", root.shot));
        }
    }

    LazyLoader {
        // Hidden while a new area is chosen and captured, so the old card
        // never ends up inside the new image.
        active: !root.locked && !!root.shot && !root.editing && !!root.shotScreen
            && !root.active && !captureTimer.running && !capturer.running

        StyledWindow {
            screen: root.shotScreen
            name: "screenshot-preview"
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            // Mouse only: the preview never takes the keyboard from the app.
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors.bottom: true
            anchors.right: true
            margins.bottom: 96
            margins.right: 16
            implicitWidth: preview.implicitWidth
            implicitHeight: preview.implicitHeight
            color: "transparent"

            ScreenshotPreview {
                id: preview
                anchors.fill: parent
                source: root.shot ? `file://${root.shot}` : ""
                busy: actions.running
                onCopyRequested: root.act("--copy", root.shot)
                onSaveRequested: root.act("--save", root.shot)
                onEditRequested: root.editing = true
                onDiscardRequested: root.act("--discard", root.shot)
                said: root.said
                onReadRequested: root.act("--read", root.shot)
                onBackRequested: root.said = null
                onTextRequested: text => copier.copy(text)
                onLinkRequested: url => {
                    CortetsuProcessLauncher.openUri(url);
                    root.act("--discard", root.shot);
                }
            }
        }
    }

    LazyLoader {
        active: !root.locked && root.editing && !!root.shotScreen

        StyledWindow {
            id: drawing
            screen: root.shotScreen
            name: "annotation-editor"
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            color: "transparent"

            AnnotationEditor {
                id: editor
                anchors.fill: parent
                ratio: drawing.devicePixelRatio
                Component.onCompleted: shapes = root.strokes
                onShapesChanged: root.strokes = shapes
                source: `file://${root.shot}`
                path: `${root.shotDir()}/cortetsu-shot-${Quickshell.processId}-${Date.now()}-e.png`
                onFinished: (copy, written) => written ? fitter.fit(path, copy, () => { if (editor) editor.saving = false; })
                    : root.endEdit(copy, "")
                onCancelled: root.endEdit(false, "")
                onFailed: CortetsuToaster.toast(qsTr("Captura"), qsTr("No se pudo guardar lo dibujado"), "error", 2)
            }
        }
    }

    Variants {
        model: CortetsuScreens.screens

        StyledWindow {
            id: win
            required property ShellScreen modelData
            screen: modelData
            name: "area-picker"
            visible: root.active
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            Region { id: empty }
            Picker { state: root; screen: win.modelData }
        }
    }

    IpcHandler {
        target: "picker"
        function open(): void { root.open(false, false); }
        function openFreeze(): void { root.open(true, false); }
        function openClip(): void { root.open(false, true); }
        function openFreezeClip(): void { root.open(true, true); }
        function record(): void { root.openRecord(); }
    }

    CustomShortcut { name: "screenshot"; description: "Open screenshot tool"; onPressed: root.open(false, false) }
    CustomShortcut { name: "screenshotFreeze"; description: "Open screenshot tool (freeze mode)"; onPressed: root.open(true, false) }
    CustomShortcut { name: "screenshotClip"; description: "Open screenshot tool (clipboard)"; onPressed: root.open(false, true) }
    CustomShortcut { name: "recordRegion"; description: "Record a screen region (again to stop)"; onPressed: root.openRecord() }
    CustomShortcut { name: "screenshotFreezeClip"; description: "Open screenshot tool (freeze mode, clipboard)"; onPressed: root.open(true, true) }
}
