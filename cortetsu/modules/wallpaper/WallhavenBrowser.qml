pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../../services"
import "WeTheme.js" as We

// Orbital › Wallhaven (INT-PERS-01, opt-in): public SFW search on wallhaven.cc
// through `cortetsu-orbital wallhaven`, no account and no API key. The first
// request happens when this view is first shown; with the integration off the
// view is never created. "Descargar" saves the full image into
// <wallpaperDirectory>/wallhaven and the local library rescans.
// ponytail: deliberate copy of WorkshopBrowser's browse loop; extract a
// shared feed component if a third public source appears.
FocusScope {
    id: root

    signal libraryChanged()
    signal showInLibrary(string location)

    required property string directory
    readonly property string helper: Quickshell.env("HOME") + "/.local/bin/cortetsu-orbital"

    property string search: ""
    property string sort: "toplist"
    property int page: 1
    readonly property var sorts: [
        { key: "toplist", label: qsTr("Mejor valorados") },
        { key: "hot", label: qsTr("Populares") },
        { key: "date_added", label: qsTr("Recientes") },
        { key: "favorites", label: qsTr("Favoritos") },
        { key: "relevance", label: qsTr("Relevancia") }
    ]
    readonly property var requestArgs: ["wallhaven", "browse", "--search", search, "--sort", sort, "--page", String(page)]

    property var items: []
    property var thumbs: ({})
    property int pages: 0
    property bool stale: false
    property string errorCode: ""
    property string errorText: ""
    property bool loading: false
    property bool pending: false
    property string selectedId: ""
    readonly property var selected: items.find(item => item.id === root.selectedId) ?? null
    // id -> absolute path once downloaded in this session.
    property var saved: ({})
    property string downloading: ""
    property string downloadError: ""

    function fileUrl(path: string): string {
        return path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : "";
    }
    function size(bytes: real): string {
        if (!(bytes > 0)) return "—";
        return bytes >= 1048576 ? `${(bytes / 1048576).toFixed(1)} MB` : `${Math.round(bytes / 1024)} KB`;
    }
    function refresh(): void {
        if (browse.running) { pending = true; browse.running = false; return; }
        pending = false;
        loading = true;
        errorCode = "";
        errorText = "";
        browse.command = [root.helper].concat(root.requestArgs);
        browse.running = true;
    }
    function download(item: var): void {
        if (fetch.running || !item || !root.directory || root.saved[item.id]) return;
        root.downloading = item.id;
        root.downloadError = "";
        fetch.command = [root.helper, "wallhaven", "download", item.id, "--dir", root.directory + "/wallhaven"];
        fetch.running = true;
    }

    onRequestArgsChanged: if (visible) debounce.restart()
    onVisibleChanged: if (visible && items.length === 0 && !loading) refresh()
    Component.onCompleted: if (visible) refresh()
    Timer { id: debounce; interval: 450; onTriggered: root.refresh() }

    // startup inventory: cortetsu:orbital-wallhaven-browse (on open only)
    Process {
        id: browse
        stdout: SplitParser {
            onRead: line => {
                // Stopped for another one: what it still had to say is not the answer.
                if (root.pending) return;
                let message;
                try { message = JSON.parse(line); } catch (_) { return; }
                if (message.event === "page") {
                    root.items = message.items || [];
                    root.pages = message.pages || 0;
                    root.stale = message.stale === true;
                    const thumbs = {};
                    for (const item of root.items) if (item.thumbnail) thumbs[item.id] = item.thumbnail;
                    root.thumbs = thumbs;
                    if (!root.items.some(item => item.id === root.selectedId))
                        root.selectedId = root.items[0]?.id ?? "";
                    root.loading = false;
                    grid.positionViewAtBeginning();
                } else if (message.event === "thumb") {
                    const thumbs = Object.assign({}, root.thumbs);
                    thumbs[message.id] = message.path;
                    root.thumbs = thumbs;
                } else if (message.event === "error") {
                    root.errorCode = message.code;
                    root.errorText = message.message;
                    root.loading = false;
                }
            }
        }
        onExited: code => {
            if (root.pending) { Qt.callLater(root.refresh); return; }
            root.loading = false;
            if (code !== 0 && !root.errorCode) {
                root.errorCode = "runtime";
                root.errorText = qsTr("El runtime de Orbital no respondió");
            }
        }
    }

    // startup inventory: cortetsu:orbital-wallhaven-download (user action only)
    Process {
        id: fetch
        stdout: SplitParser {
            onRead: line => {
                let message;
                try { message = JSON.parse(line); } catch (_) { return; }
                if (message.event === "downloaded") {
                    const saved = Object.assign({}, root.saved);
                    saved[message.id] = message.path;
                    root.saved = saved;
                    root.libraryChanged();
                } else if (message.event === "error") {
                    root.downloadError = message.message;
                }
            }
        }
        onExited: code => {
            if (code !== 0 && !root.downloadError) root.downloadError = qsTr("No se pudo descargar el fondo");
            root.downloading = "";
        }
    }

    Row {
        id: bar
        width: parent.width
        spacing: CortetsuDesign.spacingCompact
        WeSearch {
            id: searchField
            objectName: "wallhavenSearch"
            width: Math.max(160, Math.min(420, root.width - 740))
            placeholderText: qsTr("Buscar en Wallhaven")
            onTextChanged: { root.search = text; root.page = 1; }
            onAccepted: { debounce.stop(); root.refresh(); }
        }
        Repeater {
            model: root.sorts
            delegate: WeButton {
                required property var modelData
                label: modelData.label
                active: root.sort === modelData.key
                onClicked: { root.sort = modelData.key; root.page = 1; }
            }
        }
        WeButton {
            objectName: "wallhavenDisable"
            icon: "toggle_off"
            label: qsTr("Apagar")
            tooltipText: qsTr("Dejar de consultar Wallhaven. Lo descargado se queda")
            onClicked: CortetsuConfig.setIntegrationEnabled("INT-PERS-01", false)
        }
        WeButton { icon: "refresh"; label: qsTr("Reintentar"); visible: root.stale && root.items.length > 0; onClicked: root.refresh() }
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.stale && root.items.length > 0
            text: qsTr("Sin conexión: copia guardada")
            color: We.textSecondary
        }
    }

    GridView {
        id: grid
        objectName: "wallhavenGrid"
        anchors.top: bar.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.left: parent.left
        anchors.right: inspector.left
        anchors.rightMargin: CortetsuDesign.spacingStandard
        anchors.bottom: pager.top
        clip: true
        cellWidth: width / Math.max(1, Math.floor(width / 232))
        cellHeight: cellWidth * 0.62
        model: root.items
        reuseItems: true
        activeFocusOnTab: true
        keyNavigationEnabled: true
        opacity: root.loading && root.items.length > 0 ? 0.55 : 1
        Behavior on opacity { NumberAnimation { duration: CortetsuDesign.motionFastMs } }
        onCurrentIndexChanged: if (activeFocus && currentItem) root.selectedId = currentItem.modelData.id
        Keys.onReturnPressed: root.download(root.selected)
        Keys.onEnterPressed: root.download(root.selected)
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            width: grid.cellWidth
            height: grid.cellHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: qsTr("Fondo %1").arg(modelData.id)
            Accessible.selected: root.selectedId === modelData.id
            Accessible.onPressAction: root.selectedId = modelData.id
            Item {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingCompact
                CortetsuRoundedImage {
                    id: picture
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    cache: true
                    source: root.fileUrl(root.thumbs[cell.modelData.id] ?? "")
                }
                Rectangle {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    visible: picture.status !== Image.Ready
                    color: We.control
                }
                Rectangle {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    color: "transparent"
                    border.width: root.selectedId === cell.modelData.id || (grid.activeFocus && cell.GridView.isCurrentItem) ? 3 : mouse.containsMouse ? 1.5 : 0
                    border.color: root.selectedId === cell.modelData.id ? We.accent : We.hoverBorder
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { grid.currentIndex = cell.index; root.selectedId = cell.modelData.id; }
                    onDoubleClicked: root.download(cell.modelData)
                }
            }
        }

        WeState {
            anchors.centerIn: parent
            width: Math.min(420, parent.width - 32)
            visible: root.items.length === 0
            kind: root.loading ? "loading" : root.errorCode ? "error" : "empty"
            title: root.loading ? qsTr("Consultando Wallhaven…")
                : root.errorCode === "offline" ? qsTr("Sin conexión con Wallhaven")
                : root.errorCode ? qsTr("No se pudo leer Wallhaven")
                : qsTr("Ningún fondo coincide")
            detail: root.loading ? "" : root.errorCode ? root.errorText : qsTr("Prueba con otra búsqueda u orden.")
            actionLabel: root.errorCode ? qsTr("Reintentar") : qsTr("Quitar la búsqueda")
            actionIcon: root.errorCode ? "refresh" : "filter_alt_off"
            onActivated: root.errorCode ? root.refresh() : searchField.clear()
        }
    }

    Row {
        id: pager
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: grid.horizontalCenter
        spacing: CortetsuDesign.spacingCompact
        height: visible ? implicitHeight : 0
        visible: root.pages > 1
        WeButton { icon: "chevron_left"; label: qsTr("Anterior"); disabled: root.page <= 1 || root.loading; onClicked: root.page-- }
        CortetsuText { anchors.verticalCenter: parent.verticalCenter; color: We.text; text: qsTr("%1 / %2").arg(root.page).arg(root.pages); leftPadding: 8; rightPadding: 8 }
        WeButton { icon: "chevron_right"; label: qsTr("Siguiente"); disabled: root.page >= root.pages || root.loading; onClicked: root.page++ }
    }

    Column {
        id: inspector
        objectName: "wallhavenInspector"
        anchors.top: bar.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.right: parent.right
        width: Math.min(300, root.width * 0.32)
        spacing: CortetsuDesign.spacingCompact
        visible: !!root.selected
        readonly property var item: root.selected
        readonly property string path: item ? (root.saved[item.id] ?? "") : ""
        CortetsuRoundedImage {
            width: parent.width
            height: width * 0.62
            radius: CortetsuDesign.radiusMedium
            source: inspector.item ? root.fileUrl(root.thumbs[inspector.item.id] ?? "") : ""
        }
        CortetsuText {
            width: parent.width
            text: inspector.item ? `${inspector.item.resolution} · ${root.size(inspector.item.fileSize)}` : ""
            color: We.textSecondary
            textSize: CortetsuTypography.labelSmallPx
        }
        // The reason to download one: no trip through Instalados.
        WeButton {
            objectName: "wallhavenApply"
            width: parent.width
            visible: !!inspector.path
            tone: "accent"
            icon: "wallpaper"
            label: qsTr("Poner de fondo")
            onClicked: CortetsuWallpapers.apply(inspector.path)
        }
        WeButton {
            objectName: "wallhavenDownload"
            width: parent.width
            icon: inspector.path ? "photo_library" : "download"
            label: inspector.path ? qsTr("Ver en la biblioteca")
                : root.downloading === inspector.item?.id ? qsTr("Descargando…")
                : qsTr("Descargar a la biblioteca")
            disabled: !inspector.path && !!root.downloading
            onClicked: inspector.path ? root.showInLibrary(inspector.path) : root.download(inspector.item)
        }
        WeButton {
            width: parent.width
            icon: "open_in_new"
            label: qsTr("Abrir en wallhaven.cc")
            onClicked: if (inspector.item) CortetsuProcessLauncher.openUri(inspector.item.pageUrl)
        }
        CortetsuText {
            width: parent.width
            visible: !!root.downloadError
            text: root.downloadError
            color: We.danger
            wrapMode: Text.Wrap
        }
    }
}
