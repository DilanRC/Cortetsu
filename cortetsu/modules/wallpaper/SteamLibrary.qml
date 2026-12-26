pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import ".."
import "../../components"
import "../../theme"
import "../../services"
import "WallpaperKind.js" as WallpaperKind
import "WeTheme.js" as We

// SUPER+W's wide library: a copy of Wallpaper Engine's window (WeTheme.js),
// with Instalados (the catalog and the static images) and, while each is
// enabled, Descubrir (four rows of the public Workshop) with Workshop (the
// searchable grid), and Wallhaven. Those are loaded by URL the first time
// they are shown, so opening the library never touches the network.
FocusScope {
    id: root
    required property string initialMonitor
    signal applyStatic(string path, string monitor)
    // The same, and close once it is applied.
    signal acceptStatic(string path, string monitor)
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
    readonly property real dpr: Math.max(1, Math.min(2, Screen.devicePixelRatio))
    property bool ready: false
    property bool animatePreview: false
    // The filter column of Instalados (Workshop keeps its own), and in a narrow
    // window the panel that replaces the grid.
    property bool filtersOpen: false
    property bool inspectorOpen: false
    // The open drop-down ("sort", "content"), so Escape closes it first.
    property string openMenu: ""
    // "screens" (Elegir pantalla), "quality" (Configuración) or "".
    property string dialog: ""
    // «El mismo fondo en todas las pantallas»: Aplicar covers every monitor.
    property bool allMonitors: false
    readonly property var previewsByLocation: {
        const map = {};
        for (const entry of root.catalog?.entries || [])
            if (entry.preview) map[entry.location] = root.previewUrl(entry.preview);
        return map;
    }
    readonly property bool narrowPanelOpen: !root.wide && root.tab !== "wallhaven"
        && (root.inspectorOpen || (root.tab === "installed" && root.filtersOpen) || (root.workshop?.narrowPanelOpen ?? false))

    // "installed" | "discover" | "workshop" | "wallhaven".
    property string tab: "installed"
    readonly property bool discover: root.tab !== "installed"
    property bool workshopUsed: false
    property bool wallhavenUsed: false
    readonly property bool wallhavenEnabled: CortetsuConfig.integrationEnabled("INT-PERS-01")
    readonly property bool workshopEnabled: CortetsuConfig.integrationEnabled("INT-PERS-02")
    readonly property var workshop: workshopLoader.item
    readonly property alias detailPanel: detailPanel
    onTabChanged: {
        root.openMenu = "";
        if (root.tab === "discover" || root.tab === "workshop") root.workshopUsed = true;
        if (root.tab === "wallhaven") root.wallhavenUsed = true;
        if (root.tab !== "installed") root.inspectorOpen = false;
    }
    onWorkshopEnabledChanged: if (!workshopEnabled && (tab === "discover" || tab === "workshop")) tab = "installed"

    // Card width and sort, as before; the sort field in the tool row picks one.
    property string sortMode: ["default", "title", "favorite", "modified", "type"].includes(Orbital.libraryView.sortMode) ? Orbital.libraryView.sortMode : "title"
    property bool sortDescending: Orbital.libraryView.sortDescending === true
    // Only the catalog's real fields: no size or subscription date exists, so those orders are not offered.
    readonly property var sortModes: [
        { key: "title", label: qsTr("Nombre") },
        { key: "favorite", label: qsTr("Favorito") },
        { key: "modified", label: qsTr("Última actualización") },
        { key: "type", label: qsTr("Tipo") },
        { key: "default", label: qsTr("Orden de la biblioteca") }
    ]
    property bool recentOnly: Orbital.libraryView.recentOnly === true

    function revealInLibrary(location: string): void {
        root.tab = "installed";
        root.query = "";
        root.selectedPath = location;
    }
    property string requestedMonitor: initialMonitor
    readonly property string monitor: Quickshell.screens.some(screen => screen.name === root.requestedMonitor)
        ? root.requestedMonitor : Quickshell.screens[0]?.name || ""
    readonly property int monitorIndex: Math.max(0, Quickshell.screens.findIndex(screen => screen.name === root.monitor))
    readonly property var output: Orbital.output(root.monitor)
    property string errorText: ""
    property var scannedRoots: []
    property string query: typeof Orbital.libraryView.query === "string" ? Orbital.libraryView.query.slice(0, 4096) : ""
    readonly property var allKinds: ["scene", "video", "web", "image"]
    readonly property var allOrigins: ["static", "steam", "folder"]
    // Types and origins that are shown; every one ticked means no filter.
    property var kinds: Array.isArray(Orbital.libraryView.kinds) ? root.allKinds.filter(kind => Orbital.libraryView.kinds.includes(kind))
        : root.allKinds.includes(Orbital.libraryView.kind) ? [Orbital.libraryView.kind] : root.allKinds
    property var origins: Array.isArray(Orbital.libraryView.origins) ? root.allOrigins.filter(origin => Orbital.libraryView.origins.includes(origin)) : root.allOrigins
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
    // Detener, for the monitor shown here whatever is selected: the same
    // Orbital.stop() route as Ajustes and `qs ipc call orbital stop`.
    readonly property bool canStop: Orbital.available && Orbital.runningStates.includes(root.output.state)
    // "" idle, "stopping" asked and not yet confirmed by the supervisor, "failed".
    property string stopPhase: ""
    function stopMonitor(): void {
        if (!root.canStop || root.stopPhase === "stopping")
            return;
        root.stopPhase = Orbital.stop(root.monitor) ? "stopping" : "failed";
        if (root.stopPhase === "stopping")
            stopTimeout.restart();
    }
    onCanStopChanged: if (!root.canStop) { root.stopPhase = ""; stopTimeout.stop(); }
    onMonitorChanged: { root.stopPhase = ""; stopTimeout.stop(); }
    Connections {
        target: Orbital
        function onErrorChanged(): void {
            if (root.stopPhase === "stopping" && Orbital.error) {
                root.stopPhase = "failed";
                stopTimeout.stop();
            }
        }
    }
    // The supervisor answers with a snapshot; no answer is a failure to report.
    Timer {
        id: stopTimeout
        interval: 8000
        onTriggered: if (root.stopPhase === "stopping") root.stopPhase = "failed"
    }
    readonly property bool canRotateCollection: Orbital.available && root.output.state === "active"
        && !!root.output.selection && root.rotationCandidates.length >= 2 && root.rotationCandidates.length <= 100
    // Any narrowing of the grid; sort order is a view choice, not a filter.
    readonly property bool hasFilters: root.query.trim() !== "" || root.kinds.length < root.allKinds.length
        || root.origins.length < root.allOrigins.length || root.folder !== ""
        || root.collection !== "" || root.favoritesOnly || root.recentOnly || root.compatibleOnly
    readonly property var selected: root.allEntries.find(entry => entry.location === root.selectedPath) ?? null
    readonly property var filtered: {
        const needle = root.query.trim().toLocaleLowerCase();
        const favoriteSet = new Set(Orbital.preferences.favorites || []);
        const history = Orbital.preferences.history || [];
        const recent = root.recentOnly ? new Map(history.map((path, index) => [path, index])) : null;
        const kindFilter = root.kinds.length < root.allKinds.length;
        const originFilter = root.origins.length < root.allOrigins.length;
        const matching = root.allEntries.filter(entry =>
            (!root.favoritesOnly || favoriteSet.has(entry.location)) &&
            (!recent || recent.has(entry.location)) &&
            (!root.collectionEntries || root.collectionEntries.has(entry.location)) &&
            (!root.folder || entry.libraryRoots?.includes(root.folder)) &&
            (!root.compatibleOnly || entry.source === "static" || (root.almamuAvailable && entry.almamuCandidate === true)) &&
            (!kindFilter || root.kinds.includes(entry.type)) &&
            (!originFilter || root.origins.includes(root.originOf(entry))) &&
            (!needle || String(entry.title || entry.location || "").toLocaleLowerCase().includes(needle)));
        const byTitle = (a, b) => String(a.title || "").localeCompare(String(b.title || ""));
        const sign = root.sortDescending ? -1 : 1;
        if (recent)
            matching.sort((a, b) => recent.get(a.location) - recent.get(b.location));
        else if (root.sortMode === "title")
            matching.sort((a, b) => sign * byTitle(a, b));
        else if (root.sortMode === "favorite")
            matching.sort((a, b) => sign * ((favoriteSet.has(b.location) ? 1 : 0) - (favoriteSet.has(a.location) ? 1 : 0)) || byTitle(a, b));
        else if (root.sortMode === "modified")
            matching.sort((a, b) => sign * ((Number(b.modified) || 0) - (Number(a.modified) || 0)) || byTitle(a, b));
        else if (root.sortMode === "type")
            matching.sort((a, b) => sign * String(a.type || "").localeCompare(String(b.type || "")) || byTitle(a, b));
        else if (root.sortDescending)
            matching.reverse();
        return matching;
    }
    // Wallpapers per page in Instalados and Workshop («Fondos por página»).
    property int perPage: [10, 15, 30].includes(Orbital.libraryView.perPage) ? Orbital.libraryView.perPage : 15
    onPerPageChanged: root.page = 1
    property int page: 1
    readonly property int pageCount: Math.max(1, Math.ceil(root.filtered.length / root.perPage))
    readonly property int pageIndex: Math.min(root.page, root.pageCount)
    readonly property var pageEntries: root.filtered.slice((root.pageIndex - 1) * root.perPage, root.pageIndex * root.perPage)
    onQueryChanged: root.page = 1

    // Counts per type over the whole library, not over the other active filters.
    readonly property var kindCounts: {
        const counts = { all: root.allEntries.length, scene: 0, video: 0, web: 0, image: 0 };
        for (const entry of root.allEntries)
            if (entry.type in counts) counts[entry.type]++;
        return counts;
    }

    function originOf(entry: var): string {
        return entry.source === "static" ? "static" : entry.source === "steam" ? "steam" : "folder";
    }
    function toggleIn(list: var, all: var, key: string): var {
        const next = list.includes(key) ? list.filter(item => item !== key) : all.filter(item => list.includes(item) || item === key);
        return next.length === 0 ? all : next;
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
        root.kinds = root.allKinds;
        root.origins = root.allOrigins;
        root.folder = "";
        root.collection = "";
        root.favoritesOnly = false;
        root.recentOnly = false;
        root.compatibleOnly = false;
    }
    function showFavorites(selection = ""): void {
        root.query = "";
        root.kinds = root.allKinds;
        root.origins = root.allOrigins;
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
    function focusSearch(): void {
        if (root.tab === "workshop" && root.workshop) root.workshop.focusSearch();
        else toolbar.focusSearch();
    }
    function selectEntry(entry: var): void { root.selectedPath = entry.location; }
    // Back to the view under the dialog: the grid of Instalados, else the library.
    function closeDialog(): void {
        root.dialog = "";
        if (root.tab === "installed") grid.forceActiveFocus(); else root.forceActiveFocus();
    }
    function toggleMenu(name: string): void { root.openMenu = root.openMenu === name ? "" : name; }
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
    // Aceptar: apply what is selected and close. The manager closes for a
    // static image once it is applied; an animated project applies through its
    // playback panel, and the manager closes when that request has left.
    property bool closeAfterApply: false
    function accept(): void {
        const entry = root.selected;
        if (!entry) { root.closeRequested(); return; }
        if (entry.source === "static") { root.acceptStatic(entry.location, root.monitor); return; }
        if (!playback.item) { root.closeRequested(); return; }
        playback.item.applyWhenReady();
        if (playback.item.applyPending) root.closeAfterApply = true;
        else root.closeRequested();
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
            query: root.query, kinds: root.kinds, origins: root.origins, collection: root.collection,
            favoritesOnly: root.favoritesOnly, compatibleOnly: root.compatibleOnly,
            folder: root.folder, selection: root.selectedPath,
            scroll: Math.max(0, grid.contentY - grid.originY), sortMode: root.sortMode,
            sortDescending: root.sortDescending, recentOnly: root.recentOnly, perPage: root.perPage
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
    // menu or a narrow panel is open so the first Escape only closes that.
    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape && (root.dialog !== "" || root.narrowPanelOpen || root.openMenu !== "")
    Keys.onEscapePressed: {
        if (root.dialog !== "") {
            root.closeDialog();
        } else if (root.openMenu !== "") {
            root.openMenu = "";
        } else if (root.narrowPanelOpen) {
            root.inspectorOpen = false;
            root.filtersOpen = false;
            if (root.workshop) root.workshop.filtersOpen = false;
            grid.forceActiveFocus();
        } else {
            root.closeRequested();
        }
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
            root.focusSearch();
            toolbar.selectAll();
            event.accepted = true;
        } else if (event.key === Qt.Key_D && (event.modifiers & Qt.ControlModifier) && root.canStop) {
            root.stopMonitor();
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

    // ---- The window --------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        border.width: 1
        border.color: We.accent
        gradient: Gradient {
            GradientStop { position: 0; color: We.bgTop }
            GradientStop { position: 1; color: We.bg }
        }
    }

    readonly property real panelWidth: Math.min(We.detailWidth, root.width * 0.3)
    readonly property real leftWidth: root.wide ? root.width - root.panelWidth - We.margin : root.width
    readonly property real bodyTop: header.implicitHeight
    readonly property real footerTop: root.height - We.footerHeight

    WeHeader {
        id: header
        width: root.leftWidth + We.margin
        monitorTitle: qsTr("Monitor %1").arg(root.monitorIndex + 1)
        tab: root.tab
        workshop: root.workshopEnabled
        wide: root.wide
        showProperties: !root.wide && root.tab === "installed" && (!!root.selected)
        propertiesOpen: root.inspectorOpen
        onTabRequested: tab => root.tab = tab
        onScreensRequested: { root.openMenu = ""; root.dialog = "screens"; }
        onQualityRequested: { root.openMenu = ""; root.dialog = "quality"; }
        onRefreshRequested: root.refresh()
        onCompactRequested: root.back()
        onPropertiesRequested: {
            root.inspectorOpen = !root.inspectorOpen;
            root.filtersOpen = false;
            if (root.inspectorOpen) detailPanel.forceActiveFocus(); else grid.forceActiveFocus();
        }
    }

    // ---- Instalados ----------------------------------------------------------

    Item {
        id: installed
        y: root.bodyTop
        width: root.leftWidth
        height: root.footerTop - root.bodyTop
        visible: root.tab === "installed" && !(root.inspectorOpen && !root.wide)

        WeToolbar {
            id: toolbar
            y: 6
            width: parent.width
            wide: root.wide
            placeholderText: qsTr("Buscar")
            text: root.query
            filtersOpen: root.filtersOpen
            filtered: root.hasFilters
            sortModel: root.sortModes
            sortKey: root.sortMode
            sortOpen: root.openMenu === "sort" && root.tab === "installed"
            descending: root.sortDescending
            onTextChanged: root.query = text
            onFiltersToggled: root.filtersOpen = !root.filtersOpen
            onSortToggled: root.toggleMenu("sort")
            onSortActivated: key => root.sortMode = key
            onDirectionToggled: root.sortDescending = !root.sortDescending
        }
        CortetsuText {
            objectName: "librarySummary"
            readonly property string problem: root.errorText || Orbital.error || root.catalog?.errors || ""
            visible: scan.running || problem !== ""
            x: toolbar.searchField.parent.x
            y: 44
            width: parent.width - We.margin * 2
            textSize: We.fontNormal
            wrapMode: Text.Wrap
            color: !scan.running && problem ? We.danger : We.textSecondary
            text: scan.running ? qsTr("Leyendo bibliotecas de Steam…") : problem
        }

        WeFilterSidebar {
            id: sidebar
            visible: root.filtersOpen
            x: We.margin
            y: 46
            width: visible ? implicitWidth : 0
            height: pager.y - 46
            resetEnabled: root.hasFilters
            onResetRequested: root.resetFilters()
            WePerPage {
                perPage: root.perPage
                onChosen: count => root.perPage = count
            }
            WeFieldset {
                title: qsTr("Mostrar solo:")
                WeCheck {
                    label: qsTr("Mis favoritos")
                    glyph: "favorite"
                    glyphColor: We.heart
                    checked: root.favoritesOnly
                    onToggled: root.favoritesOnly = !root.favoritesOnly
                }
                WeCheck {
                    label: qsTr("Recientes")
                    glyph: "history"
                    checked: root.recentOnly
                    onToggled: root.recentOnly = !root.recentOnly
                }
                WeCheck {
                    objectName: "orbitalCompatibleFilter"
                    label: qsTr("Compatibles")
                    glyph: "emoji_events"
                    glyphColor: We.trophy
                    checked: root.compatibleOnly
                    onToggled: root.compatibleOnly = !root.compatibleOnly
                }
            }
            WeSection {
                title: qsTr("Tipo")
                expanded: true
                Repeater {
                    model: [{ key: "scene", label: qsTr("Escenas") }, { key: "video", label: qsTr("Vídeos") }, { key: "web", label: "Web" }, { key: "image", label: qsTr("Imágenes") }]
                    delegate: WeCheck {
                        required property var modelData
                        objectName: "kind-" + modelData.key
                        label: `${modelData.label} (${root.kindCounts[modelData.key] ?? 0})`
                        checked: root.kinds.includes(modelData.key)
                        onToggled: root.kinds = root.toggleIn(root.kinds, root.allKinds, modelData.key)
                    }
                }
            }
            WeSection {
                title: qsTr("Origen")
                expanded: true
                Repeater {
                    model: [{ key: "static", label: qsTr("Imágenes") }, { key: "steam", label: "Steam Workshop" }, { key: "folder", label: qsTr("Carpetas propias") }]
                    delegate: WeCheck {
                        required property var modelData
                        label: modelData.label
                        checked: root.origins.includes(modelData.key)
                        onToggled: root.origins = root.toggleIn(root.origins, root.allOrigins, modelData.key)
                    }
                }
            }
            WeSection {
                id: foldersSection
                title: qsTr("Carpetas")
                note: root.folder ? qsTr("(Filtrado)") : ""
                Repeater {
                    model: Orbital.preferences.libraryRoots || []
                    delegate: Row {
                        id: folderRow
                        required property string modelData
                        spacing: 4
                        WeCheck {
                            width: foldersSection.width - 40
                            label: folderRow.modelData.split("/").filter(Boolean).pop() || "/"
                            checked: root.folder === folderRow.modelData
                            onToggled: root.folder = checked ? "" : folderRow.modelData
                        }
                        WeButton {
                            width: 24; height: 22
                            tone: "flat"
                            icon: "folder_delete"
                            tooltipText: qsTr("Quitar carpeta %1").arg(folderRow.modelData)
                            onClicked: Orbital.send({ op: "library", roots: Orbital.preferences.libraryRoots.filter(path => path !== folderRow.modelData) })
                        }
                    }
                }
                OrbitalField { id: libraryPath; width: parent.width - 8; placeholderText: qsTr("Ruta de carpeta"); maximumLength: 4096 }
                WeButton {
                    width: parent.width - 8
                    icon: "create_new_folder"
                    label: qsTr("Añadir carpeta")
                    disabled: !libraryPath.text.startsWith("/") || !Orbital.available
                    onClicked: { Orbital.send({ op: "library", roots: [...new Set((Orbital.preferences.libraryRoots || []).concat([libraryPath.text]))] }); libraryPath.text = ""; }
                }
            }
        }

        GridView {
            id: grid
            objectName: "libraryGrid"
            readonly property real available: installed.width - x - 10
            readonly property int columns: We.columns(grid.available)
            x: root.filtersOpen ? We.margin + sidebar.implicitWidth + 6 : We.margin
            y: 46
            width: grid.available + We.tileGap
            height: pager.y - 46
            clip: true
            cellWidth: (grid.available + We.tileGap) / grid.columns
            cellHeight: grid.cellWidth
            model: root.pageEntries
            activeFocusOnTab: true
            keyNavigationEnabled: true
            reuseItems: true
            cacheBuffer: cellHeight
            ScrollBar.vertical: WeScrollBar {}
            onActiveFocusChanged: if (activeFocus && currentIndex < 0 && count) currentIndex = 0
            Keys.onReturnPressed: {
                if (!currentItem) return;
                root.selectEntry(currentItem.modelData);
                if (!root.wide) {
                    root.filtersOpen = false;
                    root.inspectorOpen = true;
                    detailPanel.forceActiveFocus();
                }
            }
            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                readonly property bool isStatic: modelData.source === "static"
                width: grid.cellWidth
                height: grid.cellHeight
                WeTile {
                    anchors.fill: parent
                    anchors.rightMargin: We.tileGap
                    anchors.bottomMargin: We.tileGap
                    dpr: root.dpr
                    title: cell.modelData.title
                    source: root.previewUrl(cell.modelData.preview ?? "")
                    selected: root.selectedPath === cell.modelData.location
                    focusRing: grid.activeFocus && cell.GridView.isCurrentItem
                    playable: cell.isStatic || cell.modelData.almamuCandidate === true
                    favorite: (Orbital.preferences.favorites || []).includes(cell.modelData.location)
                    heartEnabled: Orbital.available
                    onClicked: { grid.currentIndex = cell.index; grid.forceActiveFocus(); root.selectEntry(cell.modelData); }
                    onHeartClicked: Orbital.send({ op: "favorite", location: cell.modelData.location })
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
            WeState {
                objectName: "libraryEmpty"
                anchors.centerIn: parent
                width: Math.min(440, parent.width - 48)
                visible: !scan.running && !CortetsuWallpapers.scanning && root.allEntries.length === 0
                icon: "wallpaper"
                title: qsTr("Todavía no hay fondos")
                detail: qsTr("Se leen de %1, de Steam Workshop y de las carpetas que añadas en «Carpetas»").arg(CortetsuWallpapers.wallsdir)
                actionLabel: qsTr("Buscar en Wallhaven")
                actionIcon: "image_search"
                onActivated: root.tab = "wallhaven"
            }
            Column {
                anchors.centerIn: parent
                spacing: 8
                visible: !scan.running && root.allEntries.length > 0 && root.filtered.length === 0
                CortetsuText { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Ningún fondo coincide con los filtros"); color: We.textSecondary }
                WeButton {
                    objectName: "emptyResetFilters"
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.hasFilters
                    icon: "filter_alt_off"
                    label: qsTr("Restablecer filtros")
                    onClicked: root.resetFilters()
                }
            }
        }

        WePager {
            id: pager
            objectName: "libraryPager"
            x: grid.x + (grid.available - width) / 2
            y: parent.height - We.pagerHeight + 5
            page: root.pageIndex
            count: root.pageCount
            onPageRequested: page => { root.page = page; grid.positionViewAtBeginning(); }
        }
    }

    // ---- Descubrir and Workshop ----------------------------------------------

    Loader {
        id: workshopLoader
        y: root.bodyTop
        width: root.leftWidth
        height: root.footerTop - root.bodyTop
        active: root.workshopEnabled && root.workshopUsed
        visible: (root.tab === "discover" || root.tab === "workshop") && !(root.inspectorOpen && !root.wide)
        Component.onCompleted: setSource(Qt.resolvedUrl("WorkshopTab.qml"), { library: root })
    }

    Loader {
        id: wallhavenView
        y: root.bodyTop
        width: root.width
        height: root.footerTop - root.bodyTop
        active: root.wallhavenEnabled && root.wallhavenUsed
        visible: root.tab === "wallhaven"
        Component.onCompleted: setSource(Qt.resolvedUrl("WallhavenTab.qml"), { library: root })
    }

    // Wallhaven (INT-PERS-01) has its only switch here. Off, this tab is this
    // message: no browser, no process and no request.
    WeState {
        objectName: "wallhavenOff"
        anchors.centerIn: wallhavenView
        width: Math.min(440, wallhavenView.width - 48)
        visible: root.tab === "wallhaven" && !root.wallhavenEnabled
        icon: "image_search"
        title: qsTr("Wallhaven está apagado")
        detail: qsTr("Busca en su catálogo público, solo contenido apto y sin cuenta. Lo que descargues va a %1").arg(`${CortetsuWallpapers.wallsdir}/wallhaven`)
        actionLabel: qsTr("Activar Wallhaven")
        actionIcon: "toggle_on"
        onActivated: CortetsuConfig.setIntegrationEnabled("INT-PERS-01", true)
    }

    // ---- The right panel -----------------------------------------------------

    // What the panel draws: Instalados' selection, or the Workshop's.
    readonly property var installedDetail: {
        const entry = root.selected;
        if (!entry) return null;
        const state = root.output.state;
        const origin = entry.source === "static" ? qsTr("Imagen estática") : entry.source === "steam" ? "Steam Workshop" : qsTr("Carpeta propia");
        const verdict = Orbital.inspections[entry.location];
        const chips = [{ text: WallpaperKind.info(entry.type).label, filterable: false, active: false }, { text: origin, filterable: false, active: false }];
        if (entry.source !== "static")
            chips.push({ text: entry.compatibility === "read-error" ? qsTr("Error de lectura")
                : verdict?.supported === true ? qsTr("Reproducible con Almamu Wayland")
                : verdict ? qsTr("No reproducible") : qsTr("Comprobando…"), filterable: false, active: false });
        return {
            title: entry.title || qsTr("Sin título"),
            preview: root.previewUrl(entry.preview ?? ""),
            author: entry.author || "",
            subscribers: -1,
            type: entry.type,
            playable: entry.source === "static" || entry.almamuCandidate === true,
            meta: [WallpaperKind.info(entry.type).label, origin].join(" · "),
            extra: "",
            tags: chips,
            notice: (entry.errors || []).join("\n") || (entry.source === "static" ? (state === "active" ? qsTr("Fondo animado activo")
                : state === "paused" ? qsTr("En pausa · fondo estático")
                : ["preparing", "applying"].includes(state) ? qsTr("Cambiando fondo…")
                : state === "error" ? qsTr("Error · fondo estático") : qsTr("Fondo estático")) : ""),
            noticeBad: (entry.errors || []).length > 0,
            description: ""
        };
    }
    readonly property var detail: root.tab === "installed" ? root.installedDetail : (root.workshop?.detail ?? null)
    readonly property bool panelShown: root.tab !== "wallhaven" && (root.wide || root.inspectorOpen)

    WeDetailPanel {
        id: detailPanel
        x: root.width - width - We.margin
        y: 32
        width: root.wide ? root.panelWidth : root.width - We.margin * 2
        height: root.footerTop - 32
        visible: root.panelShown
        z: 2
        hasItem: root.detail !== null
        hint: root.tab === "installed" && root.allEntries.length === 0 ? "" : qsTr("Selecciona un fondo")
        title: root.detail?.title ?? ""
        previewSource: root.detail?.preview ?? ""
        author: root.detail?.author ?? ""
        subscribers: root.detail?.subscribers ?? -1
        kindType: root.detail?.type ?? ""
        playable: root.detail?.playable ?? false
        meta: root.detail?.meta ?? ""
        extra: root.detail?.extra ?? ""
        tags: root.detail?.tags ?? []
        notice: root.detail?.notice ?? ""
        noticeBad: root.detail?.noticeBad ?? false
        description: root.detail?.description ?? ""
        devicePixelRatio: root.dpr
        favoriteEnabled: root.tab === "installed" && !!root.selected
        favorite: (Orbital.preferences.favorites || []).includes(root.selected?.location)
        showSettings: root.tab === "installed" && playback.active
        canReset: playback.item?.draftChanged ?? false
        onFavoriteToggled: Orbital.send({ op: "favorite", location: root.selected.location })
        onTagClicked: text => root.workshop?.tagClicked(text)
        onResetRequested: playback.item?.loadPreferences()
        onVisibleChanged: if (!visible) root.animatePreview = false

        Loader {
            id: previewAnimation
            parent: detailPanel.previewSlot
            anchors.fill: parent
            active: root.animatePreview && detailPanel.visible && !!Orbital.previewData && root.tab === "installed"
            sourceComponent: AnimatedImage {
                objectName: "orbitalAnimatedPreview"
                source: Orbital.previewData
                cache: false
                fillMode: Image.PreserveAspectCrop
            }
        }
        WeButton {
            parent: detailPanel.actionsSlot
            objectName: "animatePreview"
            width: parent.width
            visible: root.tab === "installed" && root.selected?.animatedPreview === true
            disabled: !Orbital.available
            icon: root.animatePreview ? "pause" : "play_arrow"
            label: root.animatePreview ? qsTr("Detener vista previa") : qsTr("Animar vista previa")
            onClicked: root.animatePreview = !root.animatePreview
        }
        WeButton {
            parent: detailPanel.actionsSlot
            objectName: "applyStatic"
            width: parent.width
            visible: root.tab === "installed" && root.selected?.source === "static"
            tone: "accent"
            icon: "wallpaper"
            label: root.selected?.location === CortetsuWallpapers.actualCurrent ? qsTr("Es el fondo estático actual") : qsTr("Aplicar")
            disabled: CortetsuWallpapers.applying
                || (root.selected?.location === CortetsuWallpapers.actualCurrent
                    && !["active", "paused"].includes(root.output.state))
            tooltipText: qsTr("Actualiza el fondo estático compartido y devuelve este monitor a la imagen")
            onClicked: root.applyStatic(root.selected.location, root.monitor)
        }
        Loader {
            id: playback
            width: parent.width
            active: root.tab === "installed" && !!root.selected && root.selected.source !== "static"
            visible: active
            sourceComponent: SteamPlayback {
                entry: root.selected
                assets: root.assets
                monitor: root.monitor
                allMonitors: root.allMonitors
                actionsParent: detailPanel.actionsSlot
            }
        }
        Connections {
            target: playback.item
            ignoreUnknownSignals: true
            function onApplyPendingChanged(): void {
                if (root.closeAfterApply && !playback.item.applyPending) {
                    root.closeAfterApply = false;
                    root.closeRequested();
                }
            }
        }
    }

    // ---- Foot ------------------------------------------------------------------

    WeFooter {
        id: footer
        y: root.footerTop
        width: root.width
        z: 3
        readonly property var names: Object.keys(Orbital.preferences.collections || {})
        stopVisible: root.canStop
        stopPhase: root.stopPhase
        stopError: Orbital.error
        onStopRequested: root.stopMonitor()
        hasCollections: names.length > 0
        collection: root.collection
        canAdd: !!root.selected && Orbital.available
        inCollection: !!root.collection && (Orbital.preferences.collections?.[root.collection] || []).includes(root.selectedPath)
        rotateVisible: !!root.collection
        canRotate: root.canRotateCollection
        onLoadRequested: {
            const list = [""].concat(names);
            root.collection = list[(list.indexOf(root.collection) + 1) % list.length];
        }
        onAddRequested: Orbital.send({ op: "collection", name: root.collection, location: root.selectedPath })
        onRotateRequested: root.rotateCollection()
        onAcceptRequested: root.accept()
        onCancelRequested: root.closeRequested()
    }

    // ---- Dialogs ----------------------------------------------------------------

    WeScreenDialog {
        anchors.fill: parent
        z: 20
        visible: root.dialog === "screens"
        monitor: root.monitor
        allMonitors: root.allMonitors
        previews: root.previewsByLocation
        staticPreview: root.previewUrl(CortetsuWallpapers.actualCurrent)
        onMonitorChosen: name => { root.requestedMonitor = name; root.closeDialog(); }
        onAllMonitorsChosen: on => root.allMonitors = on
        onCloseRequested: root.closeDialog()
    }
    WeQualityDialog {
        anchors.fill: parent
        monitor: root.monitor
        z: 20
        visible: root.dialog === "quality"
        onCloseRequested: root.closeDialog()
    }
}
