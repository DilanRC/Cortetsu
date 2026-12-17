pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../../services"
import "WallpaperKind.js" as WallpaperKind

// Orbital › Descubrir: the public Steam Workshop for Wallpaper Engine.
// Reads through `cortetsu-orbital workshop` (no account, no API key); the
// first request happens when this view is first shown, never at shell start
// or when the local library opens. Subscribing and downloading happen in the
// official Steam client: this view opens the item there and then reports
// only what Steam writes to disk.
FocusScope {
    id: root

    // The local library rescans when Steam finishes an item.
    signal libraryChanged()
    signal showInLibrary(string location)

    readonly property string helper: Quickshell.env("HOME") + "/.local/bin/cortetsu-orbital"
    readonly property bool wide: width >= 1040
    // Height of a compact CortetsuButton (fixed in that component).
    readonly property real compactControlHeight: 32

    // Query. Defaults mirror Wallpaper Engine: trending this week, everyone.
    property string search: ""
    property string sort: "trend"
    property int days: 7
    property int page: 1
    property string kind: ""          // "", "Scene", "Video"
    property string category: ""      // one genre tag
    property bool compatibleOnly: true
    property bool mature: false

    readonly property var sorts: [
        { key: "trend:1", label: qsTr("Tendencia hoy") },
        { key: "trend:7", label: qsTr("Tendencia semana") },
        { key: "trend:30", label: qsTr("Tendencia mes") },
        { key: "trend:365", label: qsTr("Popular este año") },
        { key: "toprated", label: qsTr("Mejor valorados") },
        { key: "totaluniquesubscribers", label: qsTr("Más suscritos") },
        { key: "mostrecent", label: qsTr("Más nuevos") },
        { key: "lastupdated", label: qsTr("Actualizados") }
    ]
    readonly property var categories: ["Abstract", "Anime", "Animal", "Cyberpunk", "Fantasy", "Game", "Landscape", "Nature",
        "Pixel art", "Relaxing", "Retro", "Sci-Fi", "Technology", "Vehicle"]
    readonly property var categoryLabels: ({ "Abstract": qsTr("Abstracto"), "Anime": "Anime", "Animal": qsTr("Animales"),
        "Cyberpunk": "Cyberpunk", "Fantasy": qsTr("Fantasía"), "Game": qsTr("Videojuegos"), "Landscape": qsTr("Paisajes"),
        "Nature": qsTr("Naturaleza"), "Pixel art": "Pixel art", "Relaxing": qsTr("Relajante"), "Retro": "Retro",
        "Sci-Fi": qsTr("Ciencia ficción"), "Technology": qsTr("Tecnología"), "Vehicle": qsTr("Vehículos") })

    readonly property string sortKey: sort === "trend" ? `trend:${days}` : sort
    readonly property var requestArgs: {
        const args = ["workshop", "browse", "--sort", root.search.trim() && root.sort === "trend" ? "textsearch" : root.sort,
            "--days", String(root.days), "--page", String(root.page)];
        if (root.search.trim()) args.push("--search", root.search.trim());
        if (root.kind) args.push("--tag", root.kind);
        if (root.category) args.push("--tag", root.category);
        const excluded = ["Application", "Asset"];
        if (root.compatibleOnly) excluded.push("Web", "Preset");
        if (!root.mature) excluded.push("Mature", "Questionable");
        for (const tag of excluded) args.push("--exclude", tag);
        return args;
    }

    // Result.
    property var items: []
    property var thumbs: ({})
    property int pages: 0
    property real total: 0
    property bool stale: false
    property string errorCode: ""
    property string errorText: ""
    property bool loading: false
    property string selectedId: ""
    readonly property var selected: items.find(item => item.id === root.selectedId) ?? null

    // Download watch: ids the user sent to Steam, and what Steam wrote.
    property var watched: ({})
    property var disk: ({})

    function size(bytes: real): string {
        if (!(bytes > 0)) return "—";
        const units = ["B", "KB", "MB", "GB"];
        let i = 0;
        while (bytes >= 1024 && i < units.length - 1) { bytes /= 1024; i++; }
        return `${bytes.toFixed(i > 1 ? 1 : 0)} ${units[i]}`;
    }
    function fileUrl(path: string): string {
        return path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : "";
    }

    function refresh(): void {
        if (browse.running) {
            pending = true;
            browse.running = false;
            return;
        }
        pending = false;
        loading = true;
        errorCode = "";
        errorText = "";
        browse.command = [root.helper].concat(root.requestArgs);
        browse.running = true;
    }
    property bool pending: false
    // Typing coalesces; any other change asks at once.
    onRequestArgsChanged: if (visible) debounce.restart()
    onVisibleChanged: if (visible && items.length === 0 && !loading) refresh()
    Component.onCompleted: if (visible) refresh()
    Timer { id: debounce; interval: 450; onTriggered: root.refresh() }

    function setFilter(apply: var): void {
        apply();
        root.page = 1;
    }

    function subscribe(item: var): void {
        CortetsuProcessLauncher.openUri(`steam://url/CommunityFilePage/${item.id}`);
        const next = Object.assign({}, root.watched);
        next[item.id] = item.fileSize || 0;
        root.watched = next;
        poll.restart();
    }

    // startup inventory: cortetsu:orbital-workshop-browse (on open only)
    Process {
        id: browse
        stdout: SplitParser {
            onRead: line => {
                let message;
                try { message = JSON.parse(line); } catch (_) { return; }
                if (message.event === "page") {
                    root.items = message.items || [];
                    root.pages = message.pages || 0;
                    root.total = message.total || 0;
                    root.stale = message.stale === true;
                    const thumbs = {};
                    for (const item of root.items) if (item.thumbnail) thumbs[item.id] = item.thumbnail;
                    root.thumbs = thumbs;
                    if (!root.items.some(item => item.id === root.selectedId))
                        root.selectedId = root.items[0]?.id ?? "";
                    root.loading = false;
                    grid.positionViewAtBeginning();
                    if (message.warning) { root.errorCode = message.warning.code; root.errorText = message.warning.message; }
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

    // What Steam wrote for the items sent to it; stops once all are installed.
    Timer {
        id: poll
        interval: 2500
        repeat: true
        running: root.visible && Object.keys(root.watched).length > 0
        triggeredOnStart: true
        onTriggered: if (!status.running) {
            status.command = [root.helper, "workshop", "status"].concat(Object.keys(root.watched).map(id => `${id}:${root.watched[id]}`));
            status.running = true;
        }
    }
    // startup inventory: cortetsu:orbital-workshop-status (subscriptions only)
    Process {
        id: status
        stdout: StdioCollector {
            onStreamFinished: {
                let message;
                try { message = JSON.parse(text); } catch (_) { return; }
                root.disk = Object.assign({}, root.disk, message.items || {});
                const watched = Object.assign({}, root.watched);
                let finished = false;
                for (const id of Object.keys(watched)) {
                    if (root.disk[id]?.state === "installed") { delete watched[id]; finished = true; }
                }
                root.watched = watched;
                if (finished) root.libraryChanged();
            }
        }
    }

    // ---- layout ----------------------------------------------------------

    Row {
        id: bar
        width: parent.width
        spacing: CortetsuDesign.spacingCompact
        CortetsuSearchBar {
            id: field
            objectName: "workshopSearch"
            width: Math.max(160, Math.min(520, root.width - 420))
            compact: true
            placeholderText: qsTr("Buscar en Steam Workshop")
            onTextChanged: root.setFilter(() => root.search = text)
            onAccepted: { debounce.stop(); root.refresh(); }
        }
        CortetsuButton {
            compact: true; icon: "refresh"; label: qsTr("Reintentar")
            visible: !!root.errorCode
            onClicked: root.refresh()
        }
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            color: CortetsuDesign.colorOnSurfaceVariant
            text: root.loading && root.items.length === 0 ? qsTr("Consultando el Workshop…")
                : root.total > 0 ? qsTr("%1 resultados · página %2 de %3").arg(Math.round(root.total).toLocaleString(Qt.locale(), "f", 0)).arg(root.page).arg(root.pages)
                : ""
        }
    }

    // Offline or Steam busy with a saved copy: say so above the grid.
    Rectangle {
        id: banner
        anchors.top: bar.bottom
        anchors.topMargin: visible ? CortetsuDesign.spacingCompact : 0
        width: parent.width
        height: visible ? bannerText.implicitHeight + 16 : 0
        visible: root.items.length > 0 && (root.stale || !!root.errorCode)
        radius: CortetsuDesign.radiusSmall
        color: Qt.alpha(CortetsuDesign.colorWarning, 0.16)
        CortetsuText {
            id: bannerText
            anchors.verticalCenter: parent.verticalCenter
            x: 12
            width: parent.width - 24
            wrapMode: Text.Wrap
            text: root.stale ? qsTr("Sin conexión con Steam: se muestra la copia guardada de esta página.")
                : root.errorText
        }
    }

    Flickable {
        id: filters
        anchors.top: banner.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.bottom: pager.top
        width: Math.min(240, root.width * 0.22)
        clip: true
        contentHeight: filterColumn.implicitHeight
        Column {
            id: filterColumn
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CortetsuSectionHeader { title: qsTr("Orden") }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                Repeater {
                    model: root.sorts
                    delegate: CortetsuButton {
                        required property var modelData
                        compact: true
                        label: modelData.label
                        active: root.sortKey === modelData.key
                        onClicked: root.setFilter(() => {
                            const [sort, days] = modelData.key.split(":");
                            root.sort = sort;
                            if (days) root.days = Number(days);
                        })
                    }
                }
            }
            CortetsuSectionHeader { title: qsTr("Tipo") }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                Repeater {
                    model: [{ key: "", label: qsTr("Todos") }, { key: "Scene", label: qsTr("Escenas") }, { key: "Video", label: qsTr("Vídeos") }]
                    delegate: CortetsuButton {
                        required property var modelData
                        compact: true
                        label: modelData.label
                        active: root.kind === modelData.key
                        onClicked: root.setFilter(() => root.kind = modelData.key)
                    }
                }
            }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                CortetsuButton {
                    compact: true; icon: "verified"; label: qsTr("Solo reproducibles")
                    active: root.compatibleOnly
                    tooltipText: qsTr("Oculta Web, preajustes y aplicaciones, que el motor de Linux no reproduce")
                    onClicked: root.setFilter(() => root.compatibleOnly = !root.compatibleOnly)
                }
                CortetsuButton {
                    compact: true; icon: "visibility"; label: qsTr("Contenido adulto")
                    active: root.mature
                    onClicked: root.setFilter(() => root.mature = !root.mature)
                }
            }
            CortetsuSectionHeader { title: qsTr("Categoría") }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                Repeater {
                    model: [""].concat(root.categories)
                    delegate: CortetsuButton {
                        required property string modelData
                        compact: true
                        label: modelData ? root.categoryLabels[modelData] : qsTr("Todas")
                        active: root.category === modelData
                        onClicked: root.setFilter(() => root.category = modelData)
                    }
                }
            }
        }
    }

    GridView {
        id: grid
        objectName: "workshopGrid"
        anchors.top: filters.top
        anchors.left: filters.right
        anchors.leftMargin: CortetsuDesign.spacingStandard
        anchors.right: inspector.left
        anchors.rightMargin: CortetsuDesign.spacingStandard
        anchors.bottom: pager.top
        clip: true
        cellWidth: width / Math.max(1, Math.floor(width / 232))
        cellHeight: cellWidth * 0.68
        model: root.items
        reuseItems: true
        cacheBuffer: cellHeight
        activeFocusOnTab: true
        keyNavigationEnabled: true
        opacity: root.loading && root.items.length > 0 ? 0.55 : 1
        Behavior on opacity { NumberAnimation { duration: CortetsuDesign.motionFastMs } }
        onCurrentIndexChanged: if (activeFocus && currentItem) root.selectedId = currentItem.modelData.id
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property string thumb: root.thumbs[modelData.id] ?? ""
            readonly property var disk: root.disk[modelData.id]
            readonly property bool installed: modelData.installed === true || disk?.state === "installed"
            width: grid.cellWidth
            height: grid.cellHeight
            Item {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingCompact
                scale: mouse.pressed ? 0.98 : 1
                Behavior on scale { NumberAnimation { duration: CortetsuDesign.motionFastMs } }
                CortetsuRoundedImage {
                    id: picture
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    decodeScale: Math.max(1, Math.min(2, Screen.devicePixelRatio))
                    cache: true
                    source: root.fileUrl(cell.thumb)
                }
                Rectangle {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    visible: picture.status !== Image.Ready
                    color: CortetsuDesign.colorSurfaceHigh
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 64
                    radius: CortetsuDesign.radiusMedium
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: CortetsuDesign.colorSurfaceHigh }
                    }
                }
                CortetsuText {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: CortetsuDesign.spacingStandard
                    text: cell.modelData.title || qsTr("Sin título")
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                WallpaperKindPill {
                    type: cell.modelData.type
                    tint: cell.modelData.compatibility === "unsupported" ? Qt.alpha(CortetsuDesign.colorVermillion, 0.85) : CortetsuDesign.colorSurfaceHigh
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.margins: CortetsuDesign.spacingStandard
                }
                Rectangle {
                    visible: cell.installed
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: CortetsuDesign.spacingStandard
                    height: 22
                    width: installedText.implicitWidth + 16
                    radius: height / 2
                    color: CortetsuDesign.colorSurfaceHigh
                    CortetsuText { id: installedText; anchors.centerIn: parent; text: qsTr("En tu biblioteca"); textSize: CortetsuTypography.labelSmallPx; color: CortetsuDesign.colorSuccess }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    color: "transparent"
                    border.width: root.selectedId === cell.modelData.id || (grid.activeFocus && cell.GridView.isCurrentItem) ? 3 : mouse.containsMouse ? 1.5 : 0
                    border.color: root.selectedId === cell.modelData.id ? CortetsuDesign.colorPrimary : Qt.alpha(CortetsuDesign.colorWashi, 0.5)
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { grid.currentIndex = cell.index; root.selectedId = cell.modelData.id; }
                }
            }
        }

        CortetsuStateMessage {
            anchors.centerIn: parent
            width: Math.min(420, parent.width - 32)
            visible: root.items.length === 0
            kind: root.loading ? "loading" : root.errorCode ? "error" : "empty"
            title: root.loading ? qsTr("Consultando el Workshop…")
                : root.errorCode === "offline" ? qsTr("Sin conexión con Steam")
                : root.errorCode === "busy" ? qsTr("Steam está saturado")
                : root.errorCode === "layout-changed" ? qsTr("Steam cambió su página pública")
                : root.errorCode ? qsTr("No se pudo leer el Workshop")
                : qsTr("Ningún fondo coincide")
            detail: root.loading ? ""
                : root.errorCode === "offline" ? qsTr("Tu biblioteca local sigue disponible. Reintenta cuando vuelva la red.")
                : root.errorCode === "layout-changed" ? qsTr("Orbital no pudo reconocer la lista. Mientras tanto puedes abrir el Workshop en Steam.")
                : root.errorCode ? root.errorText
                : qsTr("Prueba con otra búsqueda o quita filtros.")
        }
    }

    Row {
        id: pager
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: grid.horizontalCenter
        spacing: CortetsuDesign.spacingCompact
        height: visible ? implicitHeight : 0
        visible: root.pages > 1
        CortetsuButton { compact: true; icon: "first_page"; tooltipText: qsTr("Primera página"); disabled: root.page <= 1 || root.loading; onClicked: root.page = 1 }
        CortetsuButton { compact: true; icon: "chevron_left"; label: qsTr("Anterior"); disabled: root.page <= 1 || root.loading; onClicked: root.page-- }
        CortetsuText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("%1 / %2").arg(root.page).arg(root.pages); leftPadding: 8; rightPadding: 8 }
        CortetsuButton { compact: true; icon: "chevron_right"; label: qsTr("Siguiente"); disabled: root.page >= root.pages || root.loading; onClicked: root.page++ }
    }

    Flickable {
        id: inspector
        objectName: "workshopInspector"
        anchors.top: filters.top
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: root.selected ? Math.min(360, root.width * 0.28) : 0
        visible: width > 0
        clip: true
        contentHeight: info.implicitHeight
        Column {
            id: info
            width: parent.width
            spacing: CortetsuDesign.spacingStandard
            readonly property var item: root.selected
            readonly property var disk: item ? root.disk[item.id] : null
            readonly property bool installed: !!item && (item.installed === true || disk?.state === "installed")
            readonly property bool sent: !!item && root.watched[item.id] !== undefined

            CortetsuRoundedImage {
                width: parent.width
                height: width * 9 / 16
                radius: CortetsuDesign.radiusMedium
                source: info.item ? root.fileUrl(root.thumbs[info.item.id] ?? "") : ""
            }
            CortetsuText { width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: info.item?.title || ""; textSize: CortetsuTypography.titleSmallPx; font.weight: Font.DemiBold }
            // Metadata as rows. The public API has no vote score, so there is
            // no rating: subscribers, favourites and the update date are real.
            Column {
                objectName: "workshopMeta"
                width: parent.width
                spacing: CortetsuDesign.spacingUnit
                CortetsuText {
                    objectName: "workshopMetaKind"
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: CortetsuDesign.colorOnSurfaceVariant
                    text: info.item ? qsTr("%1 · %2").arg(WallpaperKind.info(info.item.type).label).arg(root.size(info.item.fileSize)) : ""
                }
                CortetsuText {
                    objectName: "workshopMetaCommunity"
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: CortetsuDesign.colorOnSurfaceVariant
                    text: info.item ? qsTr("%L1 suscriptores · %L2 favoritos").arg(info.item.subscriptions ?? 0).arg(info.item.favorited ?? 0) : ""
                }
                CortetsuText {
                    objectName: "workshopMetaUpdated"
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: Number(info.item?.timeUpdated) > 0
                    color: CortetsuDesign.colorOnSurfaceVariant
                    // formatDate(date, pattern, heading): heading=false keeps the lower case of a date inside a sentence.
                    text: visible ? qsTr("Actualizado %1").arg(CortetsuRegional.formatDate(new Date(info.item.timeUpdated * 1000), "shortDate", false)) : ""
                }
            }
            // Real compatibility before anything is downloaded.
            Rectangle {
                width: parent.width
                height: compat.implicitHeight + 16
                radius: CortetsuDesign.radiusSmall
                color: Qt.alpha(info.item?.compatibility === "unsupported" ? CortetsuDesign.colorVermillion
                    : info.item?.compatibility === "supported" ? CortetsuDesign.colorSuccess : CortetsuDesign.colorWarning, 0.14)
                CortetsuText { id: compat; x: 10; y: 8; width: parent.width - 20; wrapMode: Text.Wrap; text: info.item?.reason || "" }
            }
            // Tags as chips; one that is also a category filters by it.
            Flow {
                objectName: "workshopTags"
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                visible: (info.item?.tags || []).length > 0
                Repeater {
                    model: info.item?.tags || []
                    delegate: Loader {
                        id: tagCell
                        required property string modelData
                        readonly property bool filterable: root.categories.includes(modelData)
                        objectName: filterable ? "workshopTagFilter" : "workshopTagChip"
                        sourceComponent: filterable ? filterTag : plainTag
                        // Both kinds share the row height of a compact button, so a
                        // passive chip centres against the filter buttons.
                        // A Loader resizes its item to its own size, so follow implicit sizes.
                        width: item ? item.implicitWidth : 0
                        height: root.compactControlHeight
                        Component {
                            id: filterTag
                            CortetsuButton {
                                compact: true
                                label: root.categoryLabels[tagCell.modelData]
                                active: root.category === tagCell.modelData
                                tooltipText: qsTr("Filtrar por esta categoría")
                                onClicked: root.setFilter(() => root.category = tagCell.modelData)
                            }
                        }
                        Component {
                            id: plainTag
                            Item {
                                implicitWidth: tagBox.width
                                Rectangle {
                                    id: tagBox
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: CortetsuTypography.labelSmallPx + CortetsuDesign.spacingStandard
                                    width: tagText.implicitWidth + CortetsuDesign.spacingStandard * 1.5
                                    radius: height / 2
                                    color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.22)
                                    CortetsuText {
                                        id: tagText
                                        anchors.centerIn: parent
                                        text: tagCell.modelData
                                        textFormat: Text.PlainText
                                        textSize: CortetsuTypography.labelSmallPx
                                    }
                                }
                            }
                        }
                    }
                }
            }

            CortetsuButton {
                objectName: "workshopSubscribe"
                visible: !info.installed
                label: info.sent ? qsTr("Volver a abrir en Steam") : qsTr("Suscribirse en Steam")
                icon: "download"
                active: true
                disabled: info.item?.compatibility === "unsupported"
                tooltipText: qsTr("Abre el fondo en el cliente de Steam. Suscríbete allí: Steam descarga con tu cuenta y Orbital lo añade al terminar.")
                onClicked: root.subscribe(info.item)
            }
            CortetsuButton {
                visible: info.installed
                label: qsTr("Ver en la biblioteca")
                icon: "photo_library"
                active: true
                onClicked: root.showInLibrary(info.disk?.location || "")
            }
            // Only what Steam wrote: no invented percentage, no fake cancel.
            Column {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                visible: info.sent && !info.installed
                CortetsuText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: info.disk?.state === "downloading"
                        ? qsTr("Steam está descargando: %1 escritos de %2").arg(root.size(info.disk.bytes)).arg(root.size(info.disk.total))
                        : qsTr("Esperando a Steam. Confirma la suscripción en el cliente; Steam no avisa hasta que empieza la descarga.")
                }
                CortetsuProgressBar {
                    width: parent.width
                    visible: info.disk?.state === "downloading" && info.disk.total > 0
                    value: visible ? Math.min(1, info.disk.bytes / info.disk.total) : 0
                }
                CortetsuText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: CortetsuDesign.colorOnSurfaceVariant
                    textSize: CortetsuTypography.labelSmallPx
                    text: qsTr("Para cancelar, anula la suscripción en Steam.")
                }
            }
            CortetsuText {
                width: parent.width
                wrapMode: Text.Wrap
                visible: !!info.item?.description
                color: CortetsuDesign.colorOnSurfaceVariant
                text: info.item?.description || ""
                textFormat: Text.PlainText
                maximumLineCount: 8
                elide: Text.ElideRight
            }
        }
    }
}
