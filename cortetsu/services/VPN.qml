pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../modules"

// VPN provider control: one selected provider is driven through its own CLI,
// and its state is read back by polling. No shell is ever involved; every
// command is an argv array.
Singleton {
    id: root

    // ---- Observable state -------------------------------------------------

    property bool connected: false
    property var status: blankStatus
    readonly property bool connecting: connectProc.running || connectPending
    readonly property bool disconnecting: disconnectProc.running || disconnectPending

    // Id (not name) of the selected provider, so renames keep the selection.
    // WARP and Tailscale are integrations: while theirs is off the choice is
    // kept in the preferences but nothing here acts on it.
    readonly property string selectedProvider: {
        const id = CortetsuConfig.vpn.selectedProvider;
        const gate = CortetsuConfig.vpnIntegrations[providerConfigs.find(p => p.id === id)?.name];
        return gate && !CortetsuConfig.integrationEnabled(gate) ? "" : id;
    }

    // Providers as plain data, one entry per configured provider.
    readonly property var providerConfigs: {
        const out = [];
        CortetsuConfig.vpn.providers.forEach((entry, index) => {
            const obj = typeof entry === "object" && entry !== null;
            out.push({
                index: index,
                id: obj ? (entry.id || "") : "",
                name: obj ? (entry.name || "custom") : String(entry),
                displayName: obj ? (entry.displayName || entry.name || "") : String(entry),
                interface: obj ? (entry.interface || "") : "",
                connectCmd: obj && entry.connectCmd ? entry.connectCmd : [],
                disconnectCmd: obj && entry.disconnectCmd ? entry.disconnectCmd : []
            });
        });
        return out;
    }

    // ---- Internal state ---------------------------------------------------

    readonly property var blankStatus: ({
            connected: false,
            state: "disconnected",
            reason: "",
            authUrl: "",
            server: ""
        })

    property bool connectPending: false
    property bool disconnectPending: false
    // Set by the process handlers: false when a command never started.
    property bool connectRan: false
    property bool disconnectRan: false
    property bool autoConnectPending: false

    // What each built-in provider knows about itself. Config values win over
    // these defaults; unknown names fall back to `<name> up|down` and an
    // interface-presence check.
    readonly property var builtins: ({
            wireguard: {
                display: iface => iface,
                connect: iface => ["pkexec", "wg-quick", "up", iface],
                disconnect: iface => ["pkexec", "wg-quick", "down", iface],
                hint: err => /Unknown device type|Protocol not supported/.test(err) ? "WireGuard module not loaded. Run: sudo modprobe wireguard" : ""
            },
            warp: {
                display: () => "Warp",
                iface: "CloudflareWARP",
                service: "warp-svc",
                connect: () => ["warp-cli", "connect"],
                disconnect: () => ["warp-cli", "disconnect"],
                statusCmd: ["warp-cli", "status"],
                parse: out => parseWarp(out),
                registerCmd: ["warp-cli", "registration", "new"]
            },
            netbird: {
                display: () => "NetBird",
                iface: "wt0",
                service: "netbird",
                connect: () => ["netbird", "up", "--no-browser"],
                disconnect: () => ["netbird", "down"],
                statusCmd: ["netbird", "status", "--json"],
                parse: out => parseNetBird(out)
            },
            tailscale: {
                display: () => "Tailscale",
                iface: "tailscale0",
                service: "tailscaled",
                connect: () => ["tailscale", "up"],
                disconnect: () => ["tailscale", "down"],
                statusCmd: ["tailscale", "status", "--json"],
                parse: out => parseTailscale(out),
                hint: err => /Access denied/.test(err) ? "Permission denied. Run in terminal: sudo tailscale set --operator=$USER" : ""
            }
        })

    // The selected provider folded into one uniform description.
    readonly property var active: {
        const entry = CortetsuConfig.vpn.providers.find(p => typeof p === "object" && p?.id === selectedProvider) ?? null;
        const name = entry ? (entry.name || "custom") : "wireguard";
        const known = builtins[name] ?? {};
        const iface = (entry?.interface) || known.iface || (known.connect ? "" : name);
        const pick = (own, builtin, fallback) => own && own.length > 0 ? own : (builtin ? builtin(iface) : fallback);
        return {
            name: name,
            displayName: (entry?.displayName) || (known.display ? known.display(iface) : "") || name,
            interface: iface,
            connectCmd: pick(entry?.connectCmd, known.connect, [name, "up"]),
            disconnectCmd: pick(entry?.disconnectCmd, known.disconnect, [name, "down"]),
            statusCmd: known.statusCmd ?? ["ip", "link", "show"],
            parse: known.parse ?? (out => parseInterface(out, iface)),
            service: known.service ?? `${name}d`,
            hint: known.hint ?? null,
            registerCmd: known.registerCmd ?? null
        };
    }

    // ---- Actions ----------------------------------------------------------

    function connect(): void {
        if (status.state === "needs-auth" && status.authUrl) {
            toastState(status, status.state);
            return;
        }
        if (connected || connecting || selectedProvider.length === 0)
            return;
        connectPending = true;
        connectDropped = false;
        connectProc.exec(active.connectCmd);
    }

    function disconnect(): void {
        if (!connected || connecting)
            return;
        disconnectPending = true;
        disconnectProc.exec(active.disconnectCmd);
    }

    function toggle(): void {
        connected ? disconnect() : connect();
    }

    function checkStatus(): void {
        if (selectedProvider.length > 0)
            statusProc.running = true;
    }

    // ---- Provider selection ----------------------------------------------

    function newId(): string {
        return `vpn-${Date.now().toString(36)}-${Math.floor(Math.random() * 0x1000000).toString(36)}`;
    }

    // While any provider exists the selection points at one of them.
    function ensureSelection(): void {
        const saved = CortetsuConfig.vpn.selectedProvider;
        if (providerConfigs.some(p => p.id === saved))
            return;
        const first = providerConfigs.length > 0 ? providerConfigs[0].id : "";
        if (first !== saved)
            CortetsuConfig.vpn.selectedProvider = first;
    }

    // Gives every entry an object form with an id and folds the legacy
    // per-entry `enabled` flag into the single selection.
    function migrateProviders(): void {
        let changed = false;
        let selected = CortetsuConfig.vpn.selectedProvider;
        const migrated = CortetsuConfig.vpn.providers.map(entry => {
            const obj = typeof entry === "object" && entry !== null ? Object.assign({}, entry) : { name: String(entry) };
            changed = changed || typeof entry !== "object";
            if (!obj.id) {
                obj.id = newId();
                changed = true;
            }
            if (obj.enabled === true && selected.length === 0)
                selected = obj.id;
            if ("enabled" in obj) {
                delete obj.enabled;
                changed = true;
            }
            return obj;
        });
        if (selected !== CortetsuConfig.vpn.selectedProvider)
            CortetsuConfig.vpn.selectedProvider = selected;
        if (changed)
            CortetsuConfig.vpn.providers = migrated;
    }

    // ---- Status parsing ---------------------------------------------------

    function makeStatus(state: string, fields: var): var {
        return Object.assign({}, blankStatus, { state: state }, fields ?? {});
    }

    function parseTailscale(out: string): var {
        if (out.trim().length === 0 || /Logged out|Stopped|not running/.test(out))
            return makeStatus("disconnected");
        let data;
        try {
            data = JSON.parse(out);
        } catch (e) {
            return makeStatus("disconnected", /error|failed/i.test(out) ? { reason: "Tailscale may not be running" } : null);
        }
        switch (data.BackendState) {
        case "Running": {
            // The exit node, when one is in use, is the meaningful server.
            const exit = Object.values(data.Peer ?? {}).find(p => p?.ExitNode);
            return makeStatus("connected", {
                connected: true,
                server: exit ? (exit.DNSName || exit.HostName || "").replace(/\.$/, "") : ""
            });
        }
        case "Starting":
            return makeStatus("connecting");
        case "NeedsLogin":
            return makeStatus("needs-auth", { reason: "Login required", authUrl: data.AuthURL || "" });
        case "NeedsMachineAuth":
            return makeStatus("needs-auth", { reason: "Machine authorization required", authUrl: data.AuthURL || "" });
        default:
            return makeStatus("disconnected");
        }
    }

    function parseNetBird(out: string): var {
        let data;
        try {
            data = JSON.parse(out);
        } catch (e) {
            return makeStatus("error", { reason: "Failed to parse status" });
        }
        const mgmt = data.management;
        if (mgmt?.connected && data.signal?.connected) {
            const url = mgmt.url || mgmt.URL || "";
            return makeStatus("connected", {
                connected: true,
                server: url.replace(/^https?:\/\//, "").replace(/:\d+$/, "")
            });
        }
        const error = mgmt?.error ?? "";
        if (/auth|login/.test(error))
            return makeStatus("needs-auth", { reason: "Authentication required" });
        return makeStatus("disconnected", { reason: error });
    }

    // "Disconnected" contains "Connected": test it before the connected case.
    function parseWarp(out: string): var {
        if (/Registration Missing|registration|register|Unable to connect/.test(out))
            return makeStatus("needs-auth", { reason: "WARP registration required" });
        if (out.includes("Disconnected"))
            return makeStatus("disconnected");
        if (out.includes("Connecting"))
            return makeStatus("connecting");
        if (out.includes("Connected"))
            return makeStatus("connected", { connected: true });
        return makeStatus("error", { reason: "Unknown WARP status" });
    }

    // `ip link show` lists the interface as "N: name:" or "N: name@parent:".
    function parseInterface(out: string, iface: string): var {
        const escaped = iface.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        const present = iface.length > 0 && new RegExp(`^\\d+:\\s*${escaped}[:@]`, "m").test(out);
        return present ? makeStatus("connected", { connected: true }) : makeStatus("disconnected");
    }

    function authUrlIn(text: string): string {
        return (text.match(/https?:\/\/\S+/) ?? [""])[0];
    }

    // ---- State transitions ------------------------------------------------

    function applyStatus(next: var): void {
        const previous = status.state;
        if (next.state === "needs-auth" && !next.authUrl && status.authUrl)
            next.authUrl = status.authUrl;
        status = next;
        connected = next.connected;
        // A fresh status settles any connect/disconnect still being awaited.
        connectPending = false;
        disconnectPending = false;
        if (previous !== next.state)
            toastState(next, previous);
        if (autoConnectPending) {
            autoConnectPending = false;
            if (!next.connected)
                connect();
        }
    }

    function connectFailed(reason: string): void {
        connectPending = false;
        connected = false;
        connectedChanged();
        if (CortetsuConfig.toastVpnChanged)
            CortetsuToaster.toast(qsTr("VPN connection failed"), reason, "vpn_key_alert");
    }

    function disconnectFailed(reason: string): void {
        disconnectPending = false;
        connectedChanged();
        if (CortetsuConfig.toastVpnChanged)
            CortetsuToaster.toast(qsTr("VPN disconnection failed"), reason, "vpn_key_alert");
    }

    function toastState(next: var, prior: string): void {
        if (!CortetsuConfig.toastVpnChanged)
            return;
        const name = active.displayName || "VPN";
        if (next.state === "connected")
            CortetsuToaster.toast(qsTr("VPN connected"), qsTr("Connected to %1").arg(name), "vpn_key");
        else if (next.state === "disconnected")
            CortetsuToaster.toast(qsTr("VPN disconnected"), qsTr("Disconnected from %1").arg(name), "vpn_key_off");
        else if (next.state === "needs-auth")
            CortetsuToaster.toast(qsTr("VPN authentication required"), qsTr("%1: %2").arg(name).arg(next.reason || "Authentication required"), "vpn_lock");
        else if (next.state === "error" && ["connected", "connecting", "needs-auth"].includes(prior))
            CortetsuToaster.toast(qsTr("VPN error"), qsTr("%1: %2").arg(name).arg(next.reason || "Unknown error"), "error");
    }

    onConnectedChanged: {
        // The persisted flag follows the connection.
        if (CortetsuConfig.vpn.enabled !== connected)
            CortetsuConfig.vpn.enabled = connected;
    }

    onStatusChanged: {
        // WARP registers itself on demand.
        if (status.state === "needs-auth" && active.registerCmd)
            registerProc.exec(active.registerCmd);
    }

    onProviderConfigsChanged: ensureSelection()

    // The provider was changed or its integration turned off while its command
    // still ran (tailscale up waits for the login): what it says no longer counts.
    property bool connectDropped: false

    onSelectedProviderChanged: {
        statusProc.running = false;
        connectDropped = connectProc.running;
        connectProc.running = false;
        registerProc.running = false;
        status = blankStatus;
        connected = false;
        connectPending = false;
        disconnectPending = false;
        statusTimer.start();
    }

    Component.onCompleted: {
        migrateProviders();
        ensureSelection();
        if (selectedProvider.length > 0) {
            autoConnectPending = CortetsuConfig.vpn.enabled;
            statusTimer.start();
        }
    }

    // ---- Processes --------------------------------------------------------

    // The network backend changed: whatever the tunnel did, look again.
    Connections {
        target: ConnectivityWifi

        function onBackendEvent() {
            if (root.selectedProvider.length > 0)
                statusTimer.restart();
        }
    }

    Timer {
        id: statusTimer

        interval: 500
        onTriggered: root.checkStatus()
    }

    // startup inventory: cortetsu:vpn-status
    Process {
        id: statusProc

        command: root.active.statusCmd
        // qmllint disable incompatible-type
        environment: ({
                // qmllint enable incompatible-type
                LANG: "C.UTF-8",
                LC_ALL: "C.UTF-8"
            })
        stdout: StdioCollector {
            onStreamFinished: root.applyStatus(root.active.parse(text))
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const service = root.active.service;
                if (service && /doesn't appear to be running|failed to connect|daemon is not running|not running/.test(text))
                    root.applyStatus(root.makeStatus("disconnected", { reason: `Service not running (run: sudo systemctl start ${service})` }));
            }
        }
    }

    Process {
        id: connectProc

        onRunningChanged: {
            if (running) {
                root.connectRan = false;
            } else if (!root.connectRan) {
                console.warn(log, `Could not start '${command.join(" ")}'`);
                root.connectFailed(qsTr("Could not start %1. Is it installed?").arg(root.active.displayName));
            }
        }
        onExited: exitCode => { // qmllint disable signal-handler-parameters
            root.connectRan = true;
            // Deferred so an auth URL printed by the command is applied first.
            Qt.callLater(() => {
                if (root.connectDropped || root.status.state === "needs-auth")
                    return;
                if (exitCode !== 0) {
                    console.warn(log, `'${command.join(" ")}' exited with`, exitCode);
                    root.connectFailed(qsTr("Could not connect to %1").arg(root.active.displayName));
                } else {
                    statusTimer.start();
                }
            });
        }
        stdout: SplitParser {
            onRead: line => {
                const url = root.connectDropped ? "" : root.authUrlIn(line);
                if (url)
                    root.applyStatus(root.makeStatus("needs-auth", { reason: "Authentication required", authUrl: url }));
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (root.connectDropped)
                    return;
                const error = text.trim();
                const hint = root.active.hint ? root.active.hint(error) : "";
                const url = root.authUrlIn(error);
                if (hint)
                    root.applyStatus(root.makeStatus("disconnected", { reason: hint }));
                else if (url)
                    root.applyStatus(root.makeStatus("needs-auth", { reason: "Authentication required", authUrl: url }));
                else if (error.includes("already exists")) {
                    root.connectPending = false;
                    root.connected = true;
                }
            }
        }
    }

    Process {
        id: disconnectProc

        onRunningChanged: {
            if (running) {
                root.disconnectRan = false;
            } else if (!root.disconnectRan) {
                console.warn(log, `Could not start '${command.join(" ")}'`);
                root.disconnectFailed(qsTr("Could not start %1. Is it installed?").arg(root.active.displayName));
            }
        }
        onExited: { // qmllint disable signal-handler-parameters
            root.disconnectRan = true;
            statusTimer.start();
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const error = text.trim();
                if (error && !error.includes("[#]"))
                    console.warn(log, "Disconnect:", error);
            }
        }
    }

    Process {
        id: registerProc

        onExited: exitCode => { // qmllint disable signal-handler-parameters
            if (exitCode === 0)
                statusTimer.start();
        }
    }

    LoggingCategory {
        id: log

        name: "cortetsu.qml.services.vpn"
        defaultLogLevel: LoggingCategory.Info
    }
}
