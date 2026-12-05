pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../components/containers"
import "../theme"
import "filechooser" as Chooser
import "."

// Dialogs for the portal file chooser (cortetsu-file-chooser,
// desktop-runtime-rs/src/file_chooser.rs; contract in docs/FILE_CHOOSER.md).
// The helper opens a private socket per dialog and calls
// `qs ipc call filechooser request <socket> <token>`. This scope connects,
// reads the request line, shows the dialog, tells the helper it is on screen
// (`shown`) and writes one `done` line. The helper closing the socket means
// "close the dialog, send nothing". Paths only cross that socket.
Scope {
    id: root

    property var queue: []
    property string token: ""
    // The request line, or null between connecting and reading it.
    property var request: null
    property bool shownSent: false
    property bool answered: false
    property var requestScreen: null
    // Fixtures turn the window off and drive the protocol only.
    property bool dialogEnabled: true

    function activeScreen(): var {
        const monitor = CortetsuHypr.focusedMonitor;
        return CortetsuScreens.screens.find(screen => CortetsuHypr.monitorFor(screen) === monitor)
            ?? CortetsuScreens.screens[0] ?? null;
    }

    function enqueue(socketPath: string, requestToken: string): void {
        if (socketPath.length === 0 || requestToken.length === 0)
            return;
        root.queue = root.queue.concat([{ socketPath, token: requestToken }]);
        root.next();
    }

    function next(): void {
        if (root.token.length > 0 || root.queue.length === 0)
            return;
        const item = root.queue[0];
        root.queue = root.queue.slice(1);
        root.token = item.token;
        socket.path = item.socketPath;
        socket.connected = true;
    }

    function received(line: string): void {
        if (root.request)
            return;
        let data = null;
        try {
            data = JSON.parse(line);
        } catch (e) {
            data = null;
        }
        if (!data || data.token !== root.token) {
            root.finish();
            return;
        }
        root.requestScreen = root.activeScreen();
        root.request = data;
        // Without a window there is nothing to wait for.
        if (!root.dialogEnabled)
            root.shown();
    }

    // The dialog is on screen: the helper stops waiting for it.
    function shown(): void {
        if (root.shownSent || !root.request)
            return;
        root.shownSent = true;
        root.send({ token: root.token, event: "shown" });
    }

    function send(message: var): void {
        if (!socket.connected)
            return;
        socket.write(JSON.stringify(message) + "\n");
        socket.flush();
    }

    // One `done`, whatever the dialog or a key does after it.
    function reply(answer: var): void {
        if (!root.request || root.answered)
            return;
        root.answered = true;
        root.send(Object.assign({ token: root.token, event: "done" }, answer));
        root.finish();
    }

    // The helper closed the socket: the call ended (Close, timeout, caller gone).
    function closed(): void {
        root.token = "";
        root.request = null;
        root.shownSent = false;
        root.answered = false;
        Qt.callLater(root.next);
    }

    function finish(): void {
        // Clear the token first, so the disconnect below does not re-enter.
        root.token = "";
        socket.connected = false;
        root.closed();
    }

    Socket {
        id: socket
        parser: SplitParser {
            onRead: line => root.received(line)
        }
        // Never set `connected` from these: Quickshell 0.3.2 crashes in
        // Socket::onSocketError if the error handler disconnects the socket.
        onConnectedChanged: if (!connected && root.token.length > 0) root.closed()
        onError: if (root.token.length > 0) root.closed()
    }

    // Unplugging the dialog's monitor would leave it with no window.
    Connections {
        target: CortetsuScreens
        function onScreensChanged(): void {
            if (root.request && !CortetsuScreens.screens.includes(root.requestScreen))
                root.requestScreen = root.activeScreen();
        }
    }

    // The window exists only while a request is open: no surface at rest.
    LazyLoader {
        active: root.dialogEnabled && !!root.request && !!root.requestScreen

        StyledWindow {
            screen: root.requestScreen
            name: "file-chooser"
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            Rectangle { anchors.fill: parent; color: Qt.alpha(CortetsuDesign.colorScrim, 0.72) }

            Chooser.FileChooserDialog {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 48)
                height: Math.min(implicitHeight, parent.height - 48)
                request: root.request
                focus: true
                onFinished: answer => root.reply(answer)
                Component.onCompleted: Qt.callLater(root.shown)
            }
        }
    }

    IpcHandler {
        target: "filechooser"
        // cortetsu-file-chooser checks this before opening a dialog.
        function ping(): string {
            return "ok";
        }
        function request(socketPath: string, token: string): void {
            root.enqueue(socketPath, token);
        }
    }
}
