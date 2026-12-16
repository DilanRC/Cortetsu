pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../modules"

// Installed icon themes and the one GTK and Qt use. The choice lives in
// preferences.json (iconTheme); `cortetsu-scheme icons apply` writes it to
// the GNOME interface key and to qtengine. An empty choice leaves the
// system's theme alone; going back to it restores what was there before
// Cortetsu first changed it.
Singleton {
    id: root

    // [{ id, name, comment, path, samples: [path|null] }]
    property var themes: []
    // { gtk, qt }: what the toolkits use now.
    property var current: ({})
    property bool loaded: false
    // idle | listing | applying | applied | failed
    property string state: "idle"
    property string error: ""
    // Per toolkit, from the last apply: applied | reopen | unavailable.
    property var result: ({})
    property string wantedApplied: ""
    // «Conseguir más»: [{ package, name, license, url, installed }].
    property var sources: []
    property bool canInstall: false
    property string installing: ""
    property string installError: ""
    property string catalogError: ""

    readonly property string wanted: CortetsuConfig.loaded ? CortetsuConfig.iconTheme : ""
    readonly property string activeId: current.gtk ?? ""

    function refresh(): void {
        if (lister.running)
            return;
        // A refresh after an apply keeps its outcome on screen.
        if (root.state === "idle")
            root.state = "listing";
        lister.running = true;
    }

    function refreshSources(): void {
        if (!cataloguer.running)
            cataloguer.running = true;
    }

    function install(name: string): void {
        if (installer.running)
            return;
        root.installing = name;
        root.installError = "";
        installer.command = ["cortetsu-scheme", "icons", "install", name];
        installer.running = true;
    }

    function choose(id: string): void {
        CortetsuConfig.setIconTheme(id);
    }

    function settle(): void {
        if (!root.loaded || applier.running)
            return;
        const target = root.wanted;
        if (target === root.wantedApplied)
            return;
        if (target === "") {
            // Back to the system's own theme.
            applier.target = "";
            applier.command = ["cortetsu-scheme", "icons", "restore"];
        } else {
            if (!root.themes.some(theme => theme.id === target)) {
                root.state = "failed";
                root.error = qsTr("El tema «%1» ya no está instalado; se mantiene el actual").arg(target);
                root.wantedApplied = target;
                return;
            }
            applier.target = target;
            applier.command = ["cortetsu-scheme", "icons", "apply", target];
        }
        root.state = "applying";
        root.error = "";
        applier.running = true;
    }

    onWantedChanged: Qt.callLater(root.settle)

    // startup inventory: cortetsu:icon-themes-list
    Process {
        id: lister
        command: ["cortetsu-scheme", "icons", "list"]
        stdout: StdioCollector { id: listOut }
        stderr: StdioCollector { id: listErr }
        onExited: code => {
            if (code === 0) {
                try {
                    const data = JSON.parse(listOut.text);
                    root.themes = Array.isArray(data.themes) ? data.themes : [];
                    root.current = data.current ?? {};
                    if (!root.loaded) {
                        // At start the toolkits already hold the saved choice
                        // unless something else changed them meanwhile.
                        // Both toolkits must hold it; Qt counts as held when
                        // qtengine is not in use (null).
                        const held = root.activeId === root.wanted
                            && (root.current.qt === null || root.current.qt === undefined || root.current.qt === root.wanted);
                        root.wantedApplied = root.wanted !== "" && !held ? "\u0000" : root.wanted;
                        root.loaded = true;
                    }
                    if (root.state === "listing")
                        root.state = "idle";
                } catch (e) {
                    root.state = "failed";
                    root.error = qsTr("No se pudo leer la lista de temas");
                }
            } else {
                root.state = "failed";
                root.error = listErr.text.trim() || qsTr("cortetsu-scheme terminó con código %1").arg(code);
            }
            Qt.callLater(root.settle);
        }
    }

    // startup inventory: cortetsu:icon-themes-apply
    Process {
        id: applier
        property string target: ""
        stdout: StdioCollector { id: applyOut }
        stderr: StdioCollector { id: applyErr }
        onExited: code => {
            root.wantedApplied = applier.target;
            if (code === 0) {
                try {
                    root.result = JSON.parse(applyOut.text);
                } catch (e) {
                    root.result = {};
                }
                root.state = "applied";
            } else {
                root.state = "failed";
                root.error = applyErr.text.trim() || qsTr("cortetsu-scheme terminó con código %1").arg(code);
            }
            root.refresh();
        }
    }

    // startup inventory: cortetsu:icon-themes-catalog
    Process {
        id: cataloguer
        command: ["cortetsu-scheme", "icons", "catalog"]
        stdout: StdioCollector { id: catalogOut }
        stderr: StdioCollector { id: catalogErr }
        onExited: code => {
            if (code !== 0) {
                root.catalogError = catalogErr.text.trim() || qsTr("cortetsu-scheme terminó con código %1").arg(code);
                return;
            }
            try {
                const data = JSON.parse(catalogOut.text);
                root.sources = Array.isArray(data.packages) ? data.packages : [];
                root.canInstall = data.canInstall === true;
                root.catalogError = "";
            } catch (e) {
                root.catalogError = qsTr("No se pudo leer el catálogo de iconos");
            }
        }
    }

    // startup inventory: cortetsu:icon-themes-install
    Process {
        id: installer
        stderr: StdioCollector { id: installErr }
        onExited: code => {
            if (code !== 0)
                root.installError = installErr.text.trim() || qsTr("cortetsu-scheme terminó con código %1").arg(code);
            root.installing = "";
            root.refreshSources();
            root.refresh();
        }
    }

    // Listed once with the shell, and again when Settings asks.
    Connections {
        target: CortetsuConfig
        function onLoadedChanged(): void {
            if (CortetsuConfig.loaded && !root.loaded)
                root.refresh();
        }
    }
    Component.onCompleted: if (CortetsuConfig.loaded) root.refresh()
}
