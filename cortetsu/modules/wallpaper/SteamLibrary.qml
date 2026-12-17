pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../../components"
import "../../theme"
import "../../services"
import "../CortetsuTypography.js" as CortetsuTypography
import "WallpaperKind.js" as WallpaperKind

FocusScope {
    id: root
    required property string initialMonitor
    signal applyStatic(string path, string monitor)
    signal back()
    signal closeRequested()
    readonly property string rootsKey: JSON.stringify(Orbital.preferences.libraryRoots || [])
    readonly property var catalog: Orbital.libraryCatalog?.key === root.rootsKey ? Orbital.libraryCatalog : null
    readonly property var entries: root.catalog?.entries || []
    // One library: the static images of the wallpaper folder next to the
    // Steam Workshop projects, filtered and searched together.
    readonly property var staticEntries: CortetsuWallpapers.list.map(item => ({
        title: item.name.replace(/\.[^.]+$/, ""), type: "image", source: "static",
        location: item.path, preview: item.path }))
    readonly property var allEntries: root.staticEntries.concat(root.entries)
    readonly property var assets: root.catalog?.assets || []
    readonly property bool wide: width >= 1040
    property bool ready: false
    property bool navigationOpen: false
    property bool inspectorOpen: false
    property bool animatePreview: false
    // Card width per density; the header button toggles between them.
    readonly property int cardCompact: 224
    readonly property int cardLarge: 288
    property int cardSize: Orbital.libraryView.cardSize === root.cardLarge ? root.cardLarge : root.cardCompact
    function toggleDensity(): void {
        root.cardSize = root.cardSize === root.cardCompact ? root.cardLarge : root.cardCompact;
    }
    // "default" keeps catalog order (path); legacy views only stored sortByTitle.
    property string sortMode: ["title", "modified", "type"].includes(Orbital.libraryView.sortMode) ? Orbital.libraryView.sortMode
        : Orbital.libraryView.sortByTitle === true ? "title" : "default"
    readonly property var sortModes: [
        { key: "default", label: qsTr("Biblioteca"), icon: "sort" },
        { key: "title", label: qsTr("Título"), icon: "sort_by_alpha" },
        { key: "modified", label: qsTr("Más recientes"), icon: "schedule" },
        { key: "type", label: qsTr("Tipo"), icon: "category" }
    ]
    property bool recentOnly: Orbital.libraryView.recentOnly === true
    // Biblioteca (local) or Descubrir (public Steam Workshop). Discover is
    // created on first use only, so opening the library never touches the network.
    property bool discover: false
    property bool discoverUsed: false
    // Which public source "Descubrir" shows; Wallhaven only when opted in.
    property string source: "workshop"
    readonly property bool wallhavenEnabled: CortetsuConfig.integrationEnabled("INT-PERS-01")
    property bool wallhavenUsed: false

    function revealInLibrary(location: string): void {
        root.discover = false;
        root.query = "";
        root.selectedPath = location;
    }
    onWallhavenEnabledChanged: if (!wallhavenEnabled) source = "workshop"
    onWallhavenShownChanged: if (wallhavenShown) wallhavenUsed = true
    // A source's view is created the first time it is shown and then kept.
    readonly property bool workshopShown: discover && source === "workshop"
    readonly property bool wallhavenShown: discover && source === "wallhaven"
    onWorkshopShownChanged: if (workshopShown) discoverUsed = true
    property string requestedMonitor: initialMonitor
    readonly property string monitor: Quickshell.screens.some(screen => screen.name === root.requestedMonitor)
        ? root.requestedMonitor : Quickshell.screens[0]?.name || ""
    readonly property var output: Orbital.output(root.monitor)
    property string errorText: ""
    property var scannedRoots: []
    property string query: typeof Orbital.libraryView.query === "string" ? Orbital.libraryView.query.slice(0, 4096) : ""
    property string kind: ["scene", "video", "web", "image"].includes(Orbital.libraryView.kind) ? Orbital.libraryView.kind : "all"
    property bool compatibleOnly: Orbital.libraryView.compatibleOnly === true
    property string folder: typeof Orbital.libraryView.folder === "string" ? Orbital.libraryView.folder : ""
    readonly property bool almamuAvailable: Orbital.backends.some(backend => backend.id === "almamu-wayland" && backend.available) && root.assets.length > 0
    property bool favoritesOnly: Orbital.libraryView.favoritesOnly === true
    property string collection: typeof Orbital.libraryView.collection === "string" ? Orbital.libraryView.collection : ""
    property string selectedPath: typeof Orbital.libraryView.selection === "string" ? Orbital.libraryView.selection : ""
    readonly property var collectionEntries: root.collection
        ? new Set(Orbital.preferences.collections?.[root.collection] || []) : null
    readonly property var rotationCandidates: root.collectionEntries && root.almamuAvailable
        ? root.entries.filter(entry => entry.almamuCandidate === true && root.collectionEntries.has(entry.location))
        : []
    readonly property bool canRotateCollection: Orbital.available && root.output.state === "active"
        && !!root.output.selection && root.rotationCandidates.length >= 2 && root.rotationCandidates.length <= 100
    // Any narrowing of the grid; sort order is a view choice, not a filter.
    readonly property bool hasFilters: root.query.trim() !== "" || root.kind !== "all" || root.folder !== ""
        || root.collection !== "" || root.favoritesOnly || root.recentOnly || root.compatibleOnly
    readonly property var selected: root.allEntries.find(entry => entry.location === root.selectedPath) ?? null
    readonly property var filtered: {
        const needle = root.query.trim().toLocaleLowerCase();
        const favorites = root.favoritesOnly ? new Set(Orbital.preferences.favorites || []) : null;
        const history = Orbital.preferences.history || [];
        const recent = root.recentOnly ? new Map(history.map((path, index) => [path, index])) : null;
        const matching = root.allEntries.filter(entry =>
            (!favorites || favorites.has(entry.location)) &&
            (!recent || recent.has(entry.location)) &&
            (!root.collectionEntries || root.collectionEntries.has(entry.location)) &&
            (!root.folder || entry.libraryRoots?.includes(root.folder)) &&
            (!root.compatibleOnly || entry.source === "static" || (root.almamuAvailable && entry.almamuCandidate === true)) &&
            (root.kind === "all" || entry.type === root.kind) &&
            (!needle || String(entry.title || entry.location || "").toLocaleLowerCase().includes(needle)));
        const byTitle = (a, b) => String(a.title || "").localeCompare(String(b.title || ""));
        if (recent)
            matching.sort((a, b) => recent.get(a.location) - recent.get(b.location));
        else if (root.sortMode === "title")
            matching.sort(byTitle);
        else if (root.sortMode === "modified")
            matching.sort((a, b) => (Number(b.modified) || 0) - (Number(a.modified) || 0) || byTitle(a, b));
        else if (root.sortMode === "type")
            matching.sort((a, b) => String(a.type || "").localeCompare(String(b.type || "")) || byTitle(a, b));
        return matching;
    }

    // Counts per type over the whole library, not over the other active
    // filters: stable numbers that say what the library holds, so a chip never
    // jumps while typing a search. The grid's own count (header) reflects
    // the filters.
    readonly property var kindCounts: {
        const counts = { all: root.allEntries.length, scene: 0, video: 0, web: 0, image: 0 };
        for (const entry of root.allEntries)
            if (entry.type in counts) counts[entry.type]++;
        return counts;
    }

    function previewUrl(path: string): string {
        if (!path) return "";
        const encoded = path.split("/").map(encodeURIComponent).join("/");
        return `file://${encoded}?v=${Orbital.libraryPreviewRevision}`;
    }

    function refresh(): void {
        Orbital.libraryPreviewRevision++;
        CortetsuWallpapers.reload();
        root.reload();
    }

    function rotateCollection(): void {
        if (!root.canRotateCollection)
            return;
        Orbital.send({ op: "playlist-collection", monitor: root.monitor,
            name: root.collection, assets: root.assets[0] });
    }

    function resetFilters(): void {
        root.query = "";
        root.kind = "all";
        root.folder = "";
        root.collection = "";
        root.favoritesOnly = false;
        root.recentOnly = false;
        root.compatibleOnly = false;
    }

    function showFavorites(selection = ""): void {
        root.query = "";
        root.kind = "all";
        root.folder = "";
        root.collection = "";
        root.compatibleOnly = false;
        root.recentOnly = false;
        root.favoritesOnly = true;
        const favorites = Orbital.preferences.favorites || [];
        if (selection && favorites.includes(selection))
            root.selectedPath = selection;
        else if (!favorites.includes(root.selectedPath))
            root.selectedPath = "";
    }

    function focusSearch(): void { search.forceActiveFocus(); }

    function selectEntry(entry: var): void {
        root.selectedPath = entry.location;
    }

    function reload(): void {
        if (scan.running) return;
        errorText = "";
        scannedRoots = (Orbital.preferences.libraryRoots || []).slice();
        scan.running = true;
    }

    function restoreScroll(): void {
        grid.forceLayout();
        const travel = Math.max(0, grid.contentHeight - grid.height);
        const saved = Orbital.libraryView.scroll;
        grid.contentY = grid.originY + Math.max(0, Math.min(Number.isFinite(saved) ? saved : 0, travel));
    }

    Component.onCompleted: {
        root.ready = true;
        Orbital.retainLibrary();
        if (!root.catalog) root.reload();
        root.focusSearch();
        if (root.catalog) Qt.callLater(root.restoreScroll);
    }
    Component.onDestruction: {
        if (root.animatePreview)
            Orbital.clearPreview();
        Orbital.saveLibraryView({
            query: root.query, kind: root.kind, collection: root.collection,
            favoritesOnly: root.favoritesOnly, compatibleOnly: root.compatibleOnly,
            folder: root.folder, selection: root.selectedPath,
            scroll: Math.max(0, grid.contentY - grid.originY), cardSize: root.cardSize, sortMode: root.sortMode, recentOnly: root.recentOnly
        });
        Orbital.releaseLibrary();
    }
    onAnimatePreviewChanged: {
        if (animatePreview) {
            if (!Orbital.requestPreview(root.selectedPath))
                animatePreview = false;
        } else {
            Orbital.clearPreview();
        }
    }
    Timer {
        interval: 15000
        running: root.animatePreview
        onTriggered: root.animatePreview = false
    }
    onSelectedPathChanged: root.animatePreview = false
    onVisibleChanged: if (!visible) root.animatePreview = false
    onRootsKeyChanged: {
        if (root.folder && !(Orbital.preferences.libraryRoots || []).includes(root.folder))
            root.folder = "";
        if (root.ready && !root.catalog) root.reload();
    }
    // The retained-surface host closes everything on Escape through a
    // window Shortcut, which runs before key events: claim the key while a
    // narrow panel is open so the first Escape only closes that panel.
    // Descubrir hides both panels, so its Escape goes to the host.
    readonly property bool narrowPanelOpen: !root.wide && !root.discover && (root.inspectorOpen || root.navigationOpen)
    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape && root.narrowPanelOpen
    Keys.onEscapePressed: {
        if (root.narrowPanelOpen) {
            root.inspectorOpen = false;
            root.navigationOpen = false;
            grid.forceActiveFocus();
        } else {
            root.closeRequested();
        }
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
            search.forceActiveFocus();
            search.selectAll();
            event.accepted = true;
        }
    }

    // startup inventory: cortetsu:orbital-steam-catalog (on open only)
    Process {
        id: scan
        command: [Quickshell.env("HOME") + "/.local/bin/cortetsu-orbital", "catalog"].concat(root.scannedRoots)
        stdout: StdioCollector { id: output }
        stderr: StdioCollector { id: errors }
        onExited: code => {
            // Folders changed while this scan ran: read the catalog again.
            if (root.rootsKey !== JSON.stringify(root.scannedRoots)) {
                Qt.callLater(root.reload);
                return;
            }
            if (code !== 0) {
                root.errorText = errors.text.trim() || qsTr("No se pudo leer el catálogo Steam. Comprueba que el runtime de Orbital esté instalado.");
                return;
            }
            try {
                const result = JSON.parse(output.text);
                if (!Array.isArray(result.entries)) throw new Error("entries");
                Orbital.libraryCatalog = {
                    key: root.rootsKey,
                    entries: result.entries,
                    assets: result.assets || [],
                    errors: (result.errors || []).map(item => item.path + ": " + item.error).join("\n")
                };
            } catch (_) {
                root.errorText = qsTr("El runtime devolvió un catálogo no válido.");
            }
        }
    }

    Row {
        id: toolbar
        spacing: CortetsuDesign.spacingCompact
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Fondos")
            textSize: CortetsuTypography.titleMediumPx
            font.weight: Font.DemiBold
            rightPadding: CortetsuDesign.spacingStandard
        }
        // Wallpaper Engine's split: what you have, and what you can find.
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingUnit
            rightPadding: CortetsuDesign.spacingStandard
            CortetsuButton {
                objectName: "libraryInstalled"
                compact: true
                icon: "photo_library"
                label: qsTr("Instalados")
                active: !root.discover
                onClicked: root.discover = false
            }
            CortetsuButton {
                objectName: "steamWorkshop"
                compact: true
                icon: "travel_explore"
                label: qsTr("Descubrir")
                active: root.workshopShown
                tooltipText: qsTr("Steam Workshop, sin salir de Orbital")
                onClicked: { root.source = "workshop"; root.discover = true; }
            }
            CortetsuButton {
                objectName: "wallhaven"
                visible: root.wallhavenEnabled
                compact: true
                icon: "image_search"
                label: "Wallhaven"
                active: root.wallhavenShown
                tooltipText: qsTr("Fondos públicos de wallhaven.cc (SFW)")
                onClicked: { root.source = "wallhaven"; root.discover = true; }
            }
        }
        // Density lives with the header, next to the other view controls.
        CortetsuButton {
            objectName: "libraryDensity"
            visible: !root.discover
            compact: true
            icon: "grid_view"
            active: root.cardSize === root.cardLarge
            tooltipText: root.cardSize === root.cardCompact ? qsTr("Tarjetas grandes") : qsTr("Tarjetas pequeñas")
            onClicked: root.toggleDensity()
        }
        CortetsuButton { visible: !root.discover; compact: true; label: qsTr("Actualizar"); icon: "refresh"; disabled: scan.running; onClicked: root.refresh() }
        CortetsuButton { visible: !root.wide && !root.discover; compact: true; icon: "filter_list"; tooltipText: qsTr("Filtros y carpetas"); active: root.navigationOpen; onClicked: { root.navigationOpen = !root.navigationOpen; root.inspectorOpen = false; } }
        CortetsuButton { visible: !root.wide && !root.discover && (!!root.selected || Quickshell.screens.length > 1); compact: true; icon: "tune"; tooltipText: qsTr("Propiedades"); onClicked: { root.inspectorOpen = !root.inspectorOpen; root.navigationOpen = false; if (root.inspectorOpen) inspector.forceActiveFocus(); else grid.forceActiveFocus(); } }
        CortetsuButton { compact: true; label: root.wide ? qsTr("Vista compacta") : ""; tooltipText: qsTr("Vista compacta"); icon: "close_fullscreen"; onClicked: root.back() }
        CortetsuButton { compact: true; label: ""; icon: "close"; tooltipText: qsTr("Cerrar"); onClicked: root.closeRequested() }
    }

    Flickable {
        id: navigation
        anchors.top: libraryBar.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.bottom: parent.bottom
        width: !root.discover && (root.wide || root.navigationOpen) ? Math.min(190, root.width * 0.4) : 0
        visible: width > 0
        clip: true
        contentHeight: navigationItems.implicitHeight
        Column {
            id: navigationItems
            width: parent.width
            spacing: CortetsuDesign.spacingStandard
            CortetsuButton {
                visible: !root.wide
                compact: true
                label: qsTr("Steam Workshop")
                icon: "storefront"
                onClicked: CortetsuProcessLauncher.openUri("steam://url/SteamWorkshopPage/431960")
            }
            CortetsuButton {
                objectName: "resetFilters"
                visible: root.hasFilters
                compact: true
                icon: "filter_alt_off"
                label: qsTr("Restablecer filtros")
                onClicked: root.resetFilters()
            }
            CortetsuSectionHeader { title: qsTr("Orden") }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                Repeater {
                    model: root.sortModes
                    delegate: CortetsuButton {
                        required property var modelData
                        compact: true
                        label: modelData.label
                        active: root.sortMode === modelData.key
                        onClicked: root.sortMode = modelData.key
                    }
                }
            }
            CortetsuSectionHeader { title: qsTr("Tipo") }
            Flow {
                id: filters
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                Repeater {
                    model: [{ key: "all", label: qsTr("Todos") }, { key: "scene", label: qsTr("Escenas") }, { key: "video", label: qsTr("Vídeos") }, { key: "web", label: qsTr("Web") }, { key: "image", label: qsTr("Imágenes") }]
                    delegate: CortetsuButton {
                        required property var modelData
                        compact: true
                        label: `${modelData.label} ${root.kindCounts[modelData.key] ?? 0}`
                        active: root.kind === modelData.key
                        onClicked: root.kind = modelData.key
                    }
                }
            }

            CortetsuSectionHeader { title: qsTr("Colecciones y carpetas") }
            Column {
                id: libraryTools
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                CortetsuButton { compact: true; icon: "star"; label: qsTr("Favoritos"); active: root.favoritesOnly; onClicked: root.favoritesOnly = !root.favoritesOnly }
                CortetsuButton { compact: true; icon: "history"; label: qsTr("Recientes"); active: root.recentOnly; tooltipText: qsTr("Fondos animados aplicados hace poco, el último primero"); onClicked: root.recentOnly = !root.recentOnly }
                CortetsuButton { compact: true; icon: "collections_bookmark"; label: root.collection || qsTr("Colecciones"); tooltipText: qsTr("Cambia de colección; la última vuelve a mostrar todo"); onClicked: { const names = [""].concat(Object.keys(Orbital.preferences.collections || {})); root.collection = names[(names.indexOf(root.collection) + 1) % names.length]; } }
                CortetsuButton {
                    visible: !!root.collection
                    compact: true
                    icon: "autorenew"
                    label: qsTr("Rotar colección")
                    disabled: !root.canRotateCollection
                    tooltipText: qsTr("Reemplaza la rotación del monitor. Requiere un fondo animado activo y entre 2 y 100 proyectos compatibles.")
                    onClicked: root.rotateCollection()
                }
                CortetsuButton {
                    objectName: "orbitalCompatibleFilter"
                    compact: true
                    icon: "verified"
                    label: qsTr("Compatibles")
                    tooltipText: qsTr("Muestra imágenes y proyectos que cumplen los requisitos iniciales de Almamu")
                    active: root.compatibleOnly
                    onClicked: root.compatibleOnly = !root.compatibleOnly
                }
                OrbitalField { id: libraryPath; width: parent.width; placeholderText: qsTr("Ruta de carpeta"); maximumLength: 4096 }
                CortetsuButton { compact: true; icon: "create_new_folder"; label: qsTr("Añadir carpeta"); disabled: !libraryPath.text.startsWith("/") || !Orbital.available; onClicked: { Orbital.send({op: "library", roots: [...new Set((Orbital.preferences.libraryRoots || []).concat([libraryPath.text]))]}); libraryPath.text = ""; } }
                Repeater {
                    model: Orbital.preferences.libraryRoots || []
                    delegate: Row {
                        id: folderRow
                        required property string modelData
                        width: libraryTools.width
                        spacing: CortetsuDesign.spacingCompact

                        CortetsuButton {
                            compact: true
                            icon: "folder"
                            label: folderLabel.elidedText
                            tooltipText: folderRow.modelData
                            TextMetrics {
                                id: folderLabel
                                text: folderRow.modelData.split("/").filter(Boolean).pop() || "/"
                                font.family: CortetsuDesign.fontUi
                                font.pixelSize: CortetsuTypography.labelMediumPx
                                font.weight: root.folder === folderRow.modelData ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                                elideWidth: Math.max(0, folderRow.width - removeFolder.width - folderRow.spacing
                                    - CortetsuDesign.spacingStandard * 2 - CortetsuTypography.iconSmallPx
                                    - CortetsuDesign.spacingCompact)
                            }
                            active: root.folder === folderRow.modelData
                            onClicked: root.folder = active ? "" : folderRow.modelData
                        }
                        CortetsuButton {
                            compact: true
                            id: removeFolder
                            icon: "folder_delete"
                            label: ""
                            tooltipText: qsTr("Quitar carpeta %1").arg(folderRow.modelData)
                            onClicked: Orbital.send({op: "library", roots: Orbital.preferences.libraryRoots.filter(path => path !== folderRow.modelData)})
                        }
                    }
                }
            }

        }
    }

    // Row 2, the same as Descubrir's: search on the left, the count (or the
    // scan and error state) on the right.
    Row {
        id: libraryBar
        visible: !root.discover
        anchors.top: toolbar.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        width: parent.width
        spacing: CortetsuDesign.spacingCompact
        CortetsuSearchBar {
            id: search
            // Same box as Descubrir's search (WorkshopBrowser): 420 px stay
            // free for the count, so switching tabs never moves the field.
            width: Math.max(160, Math.min(520, root.width - 420))
            compact: true
            text: root.query
            placeholderText: qsTr("Buscar fondos")
            onTextChanged: root.query = text
        }
        CortetsuText {
            id: summary
            objectName: "librarySummary"
            readonly property string problem: root.errorText || Orbital.error || root.catalog?.errors || ""
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, libraryBar.width - search.width - libraryBar.spacing)
            // A problem is shown whole: its text is how the user fixes it.
            wrapMode: Text.Wrap
            color: !scan.running && problem ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant
            text: scan.running ? qsTr("Leyendo bibliotecas de Steam…")
                : problem ? problem
                : root.hasFilters
                    ? qsTr("%L1 de %L2 fondos").arg(root.filtered.length).arg(root.allEntries.length)
                    : qsTr("%L1 fondos · %L2 imágenes · %L3 de Steam Workshop")
                        .arg(root.allEntries.length).arg(root.staticEntries.length).arg(root.entries.length)
        }
    }

    GridView {
        id: grid
        anchors.top: libraryBar.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.left: navigation.right
        anchors.leftMargin: navigation.visible ? CortetsuDesign.spacingStandard : 0
        anchors.right: root.wide ? inspector.left : parent.right
        anchors.rightMargin: root.wide ? CortetsuDesign.spacingStandard : 0
        anchors.bottom: parent.bottom
        visible: !root.discover && (root.wide || !root.inspectorOpen)
        clip: true
        cellWidth: width / Math.max(1, Math.floor(width / root.cardSize))
        cellHeight: cellWidth * 0.68
        model: root.filtered
        activeFocusOnTab: true
        keyNavigationEnabled: true
        reuseItems: true
        cacheBuffer: cellHeight
        onActiveFocusChanged: if (activeFocus && currentIndex < 0 && count) currentIndex = 0
        Keys.onReturnPressed: {
            if (!currentItem) return;
            root.selectEntry(currentItem.modelData);
            if (!root.wide) {
                root.navigationOpen = false;
                root.inspectorOpen = true;
                inspector.forceActiveFocus();
            }
        }
        // The whole card is the target: picture, title and type together.
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool isStatic: modelData.source === "static"
            readonly property bool current: isStatic
                ? root.output.state !== "active" && modelData.location === CortetsuWallpapers.actualCurrent
                : root.output.state === "active" && modelData.location === root.output.selection?.location
            readonly property bool chosen: root.selectedPath === modelData.location
            width: grid.cellWidth
            height: grid.cellHeight

            Item {
                id: card
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingCompact
                scale: cardMouse.pressed ? 0.98 : 1
                Behavior on scale { NumberAnimation { duration: CortetsuDesign.motionFastMs } }

                CortetsuRoundedImage {
                    id: picture
                    anchors.fill: parent
                    decodeScale: Math.max(1, Math.min(3, Screen.devicePixelRatio))
                    radius: CortetsuDesign.radiusMedium
                    cache: true
                    source: root.previewUrl(cell.modelData.preview ?? "")
                }
                Rectangle {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    visible: picture.status !== Image.Ready
                    color: CortetsuDesign.colorSurfaceHigh
                    CortetsuText { anchors.centerIn: parent; text: picture.status === Image.Loading ? qsTr("Cargando portada…") : qsTr("Sin portada"); color: CortetsuDesign.colorOnSurfaceVariant }
                }
                // The title over a dark fade at the foot of the picture.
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
                    textSize: CortetsuTypography.bodyPx
                    font.weight: Font.DemiBold
                    color: CortetsuDesign.colorOnSurface
                    elide: Text.ElideRight
                }
                // What it is, then the catalog's verdict before any click: Web
                // and broken projects are marked, not hidden.
                WallpaperKindPill {
                    id: kindPill
                    type: cell.modelData.type
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.margins: CortetsuDesign.spacingStandard
                }
                Rectangle {
                    readonly property bool unplayable: !cell.isStatic && (cell.modelData.almamuCandidate === false || cell.modelData.compatibility === "read-error")
                    visible: unplayable || cell.current
                    anchors.left: kindPill.left
                    anchors.top: kindPill.bottom
                    anchors.topMargin: CortetsuDesign.spacingUnit
                    height: kindPill.height
                    width: stateText.implicitWidth + CortetsuDesign.spacingCompact * 2
                    radius: height / 2
                    color: unplayable ? Qt.alpha(CortetsuDesign.colorVermillion, 0.85) : CortetsuDesign.colorSurfaceHigh
                    CortetsuText {
                        id: stateText
                        anchors.centerIn: parent
                        text: parent.unplayable ? qsTr("No reproducible") : qsTr("En pantalla")
                        textSize: CortetsuTypography.labelSmallPx
                        color: parent.unplayable ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorSuccess
                    }
                }
                // Favourite: always shown once set, otherwise on hover.
                // design-lint: allow layout-small-target: starMouse extends 3 px past each edge (36 px)
                Rectangle {
                    objectName: "cardFavorite"
                    z: 3
                    readonly property bool favorite: (Orbital.preferences.favorites || []).includes(cell.modelData.location)
                    visible: favorite || cardMouse.containsMouse || starMouse.containsMouse
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: CortetsuDesign.spacingCompact
                    width: 30
                    height: 30
                    radius: height / 2
                    color: starMouse.containsMouse ? CortetsuDesign.colorSurfaceHigh : Qt.alpha(CortetsuDesign.colorSurfaceHigh, 0.8)
                    CortetsuIcon {
                        anchors.centerIn: parent
                        text: parent.favorite ? "star" : "star_border"
                        color: parent.favorite ? CortetsuDesign.colorWarning : CortetsuDesign.colorOnSurface
                    }
                    MouseArea {
                        id: starMouse
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        enabled: Orbital.available
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Orbital.send({ op: "favorite", location: cell.modelData.location })
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    color: "transparent"
                    border.width: cell.chosen || (grid.activeFocus && cell.GridView.isCurrentItem) ? 3 : cardMouse.containsMouse ? 1.5 : 0
                    border.color: cell.chosen ? CortetsuDesign.colorPrimary : Qt.alpha(CortetsuDesign.colorWashi, 0.5)
                }
                MouseArea {
                    id: cardMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { grid.currentIndex = cell.index; grid.forceActiveFocus(); root.selectEntry(cell.modelData); }
                    // Double click applies: an image as the wallpaper, a Steam
                    // project on this monitor with its saved settings.
                    onDoubleClicked: {
                        if (cell.isStatic)
                            root.applyStatic(cell.modelData.location, root.monitor);
                        else {
                            const path = cell.modelData.location;
                            const monitor = root.monitor;
                            root.selectedPath = path;
                            Qt.callLater(() => {
                                if (playback.item?.entry?.location === path && root.monitor === monitor)
                                    playback.item.applyWhenReady();
                            });
                        }
                    }
                }
            }
        }
        Column {
            anchors.centerIn: parent
            spacing: CortetsuDesign.spacingCompact
            visible: !scan.running && root.entries.length > 0 && root.filtered.length === 0
            CortetsuText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Ningún fondo coincide con los filtros")
            }
            // The sidebar is closed in a narrow window: offer the way out here too.
            CortetsuButton {
                objectName: "emptyResetFilters"
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.hasFilters
                compact: true
                icon: "filter_alt_off"
                label: qsTr("Restablecer filtros")
                onClicked: root.resetFilters()
            }
        }
    }

    // Pinned under the inspector. The order is explicit: where the wallpaper
    // goes, what is on screen there (only when SteamPlayback is not already
    // saying it), then the actions that other items reparent into actionsSlot.
    Column {
        id: inspectorActions
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: inspector.width
        spacing: CortetsuDesign.spacingCompact
        visible: inspector.visible
        Flow {
            objectName: "monitorPicker"
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            visible: Quickshell.screens.length > 1
            Repeater {
                model: Quickshell.screens
                delegate: CortetsuButton {
                    required property var modelData
                    compact: true
                    icon: "monitor"
                    label: modelData.name
                    active: root.monitor === modelData.name
                    onClicked: root.requestedMonitor = modelData.name
                }
            }
        }
        CortetsuText {
            objectName: "outputState"
            width: parent.width
            wrapMode: Text.Wrap
            // A Steam project's playback panel already states this.
            visible: !playback.active
            color: CortetsuDesign.colorOnSurfaceVariant
            text: root.output.state === "active" ? qsTr("Fondo animado activo")
                : root.output.state === "paused" ? qsTr("En pausa · fondo estático")
                : ["preparing", "applying"].includes(root.output.state) ? qsTr("Cambiando fondo…")
                : root.output.state === "error" ? qsTr("Error · fondo estático") : qsTr("Fondo estático")
        }
        Column {
            id: actionsSlot
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
        }
    }

    Flickable {
        id: inspector
        anchors.top: grid.top
        anchors.right: parent.right
        anchors.bottom: inspectorActions.visible ? inspectorActions.top : parent.bottom
        anchors.bottomMargin: inspectorActions.visible ? CortetsuDesign.spacingStandard : 0
        width: root.wide ? Math.min(390, root.width * 0.3) : root.width
        visible: !root.discover && (root.wide || root.inspectorOpen)
        clip: true
        onVisibleChanged: if (!visible) root.animatePreview = false
        contentHeight: details.height
        Column {
            id: details
            width: parent.width
            spacing: CortetsuDesign.spacingStandard
            Item {
                width: parent.width
                height: visible ? width * 9 / 16 : 0
                visible: !!root.selected?.preview

                CortetsuRoundedImage {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    source: parent.visible ? root.previewUrl(root.selected?.preview ?? "") : ""
                    visible: previewAnimation.item?.status !== Image.Ready
                }
                Loader {
                    id: previewAnimation
                    anchors.fill: parent
                    active: root.animatePreview && inspector.visible && !!Orbital.previewData
                        && details.y + parent.y + parent.height > inspector.contentY
                        && details.y + parent.y < inspector.contentY + inspector.height
                    sourceComponent: AnimatedImage {
                        objectName: "orbitalAnimatedPreview"
                        source: Orbital.previewData
                        cache: false
                        fillMode: Image.PreserveAspectFit
                    }
                }
            }
            CortetsuText { width: parent.width; wrapMode: Text.Wrap; text: root.selected?.title || qsTr("Selecciona un fondo"); textFormat: Text.PlainText; textSize: CortetsuTypography.titleSmallPx; font.weight: Font.DemiBold }
            CortetsuText { visible: !!root.selected?.author; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: root.selected?.author || ""; color: CortetsuDesign.colorOnSurfaceVariant }
            // Type, origin and the renderer's real verdict, at a glance.
            Flow {
                objectName: "inspectorChips"
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                visible: !!root.selected
                Repeater {
                    model: {
                        const entry = root.selected;
                        if (!entry) return [];
                        const chips = [{ text: WallpaperKind.info(entry.type).label, tone: "neutral" }];
                        if (entry.source === "static") return chips.concat([{ text: qsTr("Imagen estática"), tone: "good" }]);
                        chips.push({ text: entry.source === "steam" ? "Steam Workshop" : qsTr("Carpeta propia"), tone: "neutral" });
                        const verdict = Orbital.inspections[entry.location];
                        chips.push(entry.compatibility === "read-error" ? { text: qsTr("Error de lectura"), tone: "bad" }
                            : verdict?.supported === true ? { text: qsTr("Reproducible con Almamu Wayland"), tone: "good" }
                            : verdict ? { text: qsTr("No reproducible"), tone: "bad" }
                            : { text: qsTr("Comprobando…"), tone: "neutral" });
                        return chips;
                    }
                    delegate: Rectangle {
                        required property var modelData
                        height: 24
                        width: chipText.implicitWidth + 18
                        radius: height / 2
                        color: Qt.alpha(modelData.tone === "good" ? CortetsuDesign.colorSuccess
                            : modelData.tone === "bad" ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOutlineVariant, 0.22)
                        CortetsuText { id: chipText; anchors.centerIn: parent; text: parent.modelData.text; textSize: CortetsuTypography.labelSmallPx }
                    }
                }
            }
            CortetsuText { visible: text.length > 0; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: (root.selected?.errors || []).join("\n"); color: CortetsuDesign.colorVermillion }
            CortetsuButton {
                visible: root.selected?.animatedPreview === true
                compact: true
                disabled: !Orbital.available
                icon: root.animatePreview ? "pause" : "play_arrow"
                label: root.animatePreview ? qsTr("Detener vista previa") : qsTr("Animar vista previa")
                onClicked: root.animatePreview = !root.animatePreview
            }
            CortetsuButton {
                visible: root.selected?.source === "static"
                compact: true
                active: (Orbital.preferences.favorites || []).includes(root.selected?.location)
                disabled: !Orbital.available
                icon: active ? "star" : "star_border"
                label: active ? qsTr("Quitar de favoritos") : qsTr("Añadir a favoritos")
                onClicked: Orbital.send({ op: "favorite", location: root.selected.location })
            }
            CortetsuButton {
                parent: actionsSlot
                visible: root.selected?.source === "static"
                active: true
                icon: "wallpaper"
                label: root.selected?.location === CortetsuWallpapers.actualCurrent ? qsTr("Es el fondo estático actual") : qsTr("Aplicar imagen estática")
                disabled: CortetsuWallpapers.applying
                    || (root.selected?.location === CortetsuWallpapers.actualCurrent
                        && !["active", "paused"].includes(root.output.state))
                tooltipText: qsTr("Actualiza el fondo estático compartido y devuelve este monitor a la imagen")
                onClicked: root.applyStatic(root.selected.location, root.monitor)
            }
            CortetsuSectionHeader { visible: playback.active; title: qsTr("Ajustes del fondo") }
            Loader {
                id: playback
                width: parent.width
                active: !!root.selected && root.selected.source !== "static"
                visible: active
                sourceComponent: SteamPlayback {
                    entry: root.selected
                    assets: root.assets
                    monitor: root.monitor
                    actionsParent: actionsSlot
                }
            }
        }
    }

    Loader {
        id: discoverView
        anchors.top: toolbar.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        active: root.discoverUsed
        visible: root.workshopShown
        sourceComponent: WorkshopBrowser {
            visible: root.workshopShown
            onLibraryChanged: root.refresh()
            onShowInLibrary: location => root.revealInLibrary(location)
        }
    }

    Loader {
        id: wallhavenView
        anchors.fill: discoverView
        active: root.wallhavenEnabled && root.wallhavenUsed
        visible: root.wallhavenShown
        sourceComponent: WallhavenBrowser {
            directory: CortetsuWallpapers.wallsdir
            visible: root.wallhavenShown
            onLibraryChanged: root.refresh()
            onShowInLibrary: location => root.revealInLibrary(location)
        }
    }
}
