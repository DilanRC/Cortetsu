pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Screencast picker for xdg-desktop-portal-hyprland. `cortetsu-share-picker`
// (desktop-runtime-rs/src/sharepicker.rs) opens a private socket and calls
// `qs ipc call screenshare request <socket> <token>`. This scope connects,
// reads the offered windows, shows ScreenSharePicker and writes one answer
// line back. The helper composes the xdph selection, so a reply can only name
// an output or a window that was offered.
Scope {
    id: root

    // modules/areapicker/AreaPicker.qml, for the Region tab.
    property var areaPicker: null

    // idle -> connecting -> choosing (-> region) -> idle
    property string phase: "idle"
    property string token: ""
    property var windows: []
    property var queue: []

    readonly property bool choosing: phase === "choosing"

    // Nobody chooses behind the session lock: what was asked is refused, and
    // so is what is asked while it is on.
    property bool locked: false
    onLockedChanged: if (locked && phase !== "connecting") cancel()

    // A request that comes while another was answered moments ago: Chrome and
    // Electron ask twice for one share, but so could another application, and
    // the portal does not say which. It is told, and asked, again.
    property bool followsAnother: false
    property real answeredAt: 0

    // Windows and screens offered now. Something that closes while choosing
    // stays in its place, marked `gone`: taking it out would move the others
    // under the digit or the Enter already on its way.
    property var liveWindows: CortetsuHypr.toplevels.values.map(client => root.key(client.address ?? client.lastIpcObject?.address))
    property var liveScreens: CortetsuScreens.screens
    property var screens: []
    property var seen: ({})
    onLiveWindowsChanged: root.reconcile()
    onLiveScreensChanged: root.reconcile()

    function key(address: var): string {
        return String(address ?? "").replace(/^0x/, "").toLowerCase();
    }

    function reconcile(): void {
        if (root.phase !== "choosing" && root.phase !== "region")
            return;
        // Only a window that was seen can be missed: Hyprland may list it late.
        for (const address of root.liveWindows)
            root.seen[address] = true;
        const lost = window => root.seen[root.key(window.address)] === true && !root.liveWindows.includes(root.key(window.address));
        if (root.windows.some(window => !window.gone && lost(window)))
            root.windows = root.windows.map(window => lost(window) ? Object.assign({}, window, { gone: true }) : window);
        const now = Array.from(root.liveScreens);
        const kept = root.screens.map(old => {
            const screen = now.find(item => item.name === old.name) ?? null;
            return { name: old.name, width: screen?.width ?? old.width, height: screen?.height ?? old.height, screen, gone: screen === null };
        });
        root.screens = kept.concat(now.filter(item => !kept.some(old => old.name === item.name))
            .map(screen => ({ name: screen.name, width: screen.width, height: screen.height, screen, gone: false })));
    }

    function request(socketPath: string, requestToken: string): void {
        if (socketPath.length === 0 || requestToken.length === 0)
            return;
        root.queue = root.queue.concat([{ socketPath, token: requestToken }]);
        root.next();
    }

    function next(): void {
        if (root.phase !== "idle" || root.queue.length === 0)
            return;
        const item = root.queue[0];
        root.queue = root.queue.slice(1);
        root.token = item.token;
        root.windows = [];
        root.phase = "connecting";
        socket.path = item.socketPath;
        socket.connected = true;
    }

    function received(line: string): void {
        if (root.phase !== "connecting")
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
        if (root.locked) {
            root.cancel();
            return;
        }
        root.windows = Array.isArray(data.windows) ? data.windows : [];
        root.screens = [];
        root.seen = {};
        root.followsAnother = Date.now() - root.answeredAt < 15000;
        root.phase = "choosing";
        root.reconcile();
    }

    function reply(answer: var): void {
        if (root.phase === "idle")
            return;
        if (socket.connected) {
            socket.write(JSON.stringify(Object.assign({ token: root.token }, answer)) + "\n");
            socket.flush();
        }
        root.finish();
    }

    // Both refuse what is no longer there; the picker stays open to choose again.
    function shareScreen(output: string, remember: bool): void {
        if (!root.screens.some(screen => screen.name === output && !screen.gone))
            return;
        root.answeredAt = Date.now();
        root.reply({ type: "screen", output, remember });
    }

    function shareWindow(handle: int, remember: bool): void {
        if (!root.windows.some(window => window.handle === handle && !window.gone))
            return;
        root.answeredAt = Date.now();
        root.reply({ type: "window", handle, remember });
    }

    function cancel(): void {
        root.reply({ type: "cancel" });
    }

    // Hands the screen over to the area picker; its answer, or a cancel,
    // goes straight back to the helper.
    function pickRegion(remember: bool): void {
        if (!root.areaPicker) {
            root.cancel();
            return;
        }
        root.phase = "region";
        root.areaPicker.pickRegion(region => {
            if (!region || !root.screens.some(screen => screen.name === region.output && !screen.gone)) {
                root.cancel();
                return;
            }
            root.answeredAt = Date.now();
            root.reply({ type: "region", output: region.output, x: region.x, y: region.y,
                    w: region.w, h: region.h, remember });
        });
    }

    function finish(): void {
        // Idle first, so the disconnect below does not re-enter finish().
        root.phase = "idle";
        socket.connected = false;
        root.token = "";
        root.windows = [];
        root.screens = [];
        Qt.callLater(root.next);
    }

    Socket {
        id: socket
        parser: SplitParser {
            onRead: line => root.received(line)
        }
        // The helper gave up (timeout or xdph cancelled the request).
        onConnectedChanged: if (!connected && root.phase !== "idle") root.finish()
        onError: if (root.phase !== "idle") root.finish()
    }

    // The overlay window exists only while a choice is pending: no GL
    // context or capture cost at rest. Fixtures turn it off.
    property bool pickerEnabled: true
    LazyLoader {
        active: root.pickerEnabled && root.choosing
        ScreenSharePicker {
            controller: root
        }
    }

    IpcHandler {
        target: "screenshare"
        function request(socketPath: string, token: string): void {
            root.request(socketPath, token);
        }
    }
}
