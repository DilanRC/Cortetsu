pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../../services"
import "WallpaperKind.js" as WallpaperKind
import "WeTheme.js" as We

// Orbital › Descubrir and Workshop: the public Steam Workshop for Wallpaper
// Engine, in the colours of the copy (WeTheme.js). Reads through
// `cortetsu-orbital workshop` (no account, no API key); the first request
// happens when a view is first shown, never at shell start or when the local
// library opens. Subscribing and downloading happen in the official Steam
// client: this view opens the item there and then reports only what Steam
// writes to disk.
//
// `view` "discover" shows four rows (WeDiscoverRows, four cached queries);
// "workshop" shows the searchable grid. Both share the selection, which the
// library's right panel draws; the subscribe buttons are parented to it
// through `actionsParent`.
FocusScope {
    id: root

    // The local library rescans when Steam finishes an item.
    signal libraryChanged()
    signal showInLibrary(string location)
    signal menuToggled(string name)
    signal discoverMore(string sort, int days)
    signal searchRequested()

    property string view: "workshop"          // "discover" | "workshop"
    property Item actionsParent: root
    property string openMenu: ""
    readonly property bool shown: root.visible && root.view === "workshop"
    readonly property string helper: Quickshell.env("HOME") + "/.local/bin/cortetsu-orbital"
    readonly property bool wide: width >= 1040
    readonly property real dpr: Math.max(1, Math.min(2, Screen.devicePixelRatio))
    // The Workshop opens with its sidebar, as the original does.
    property bool filtersOpen: root.wide
    readonly property bool narrowPanelOpen: !root.wide && root.view === "workshop" && root.filtersOpen

    // Query. Defaults mirror Wallpaper Engine: trending this week, everyone.
    property string search: ""
    property string sort: "trend"
    property int days: 7
    property int page: 1
    // «Fondos por página» (10, 15 or 30). Steam serves pages of 30, so a page
    // of the grid is a slice of one Steam page: moving inside it asks nothing.
    property int perPage: 15
    signal perPageChosen(int count)
    onPerPageChanged: root.page = 1
    readonly property int steamPageSize: 30
    readonly property int steamPage: Math.floor((root.page - 1) * root.perPage / root.steamPageSize) + 1
    readonly property int sliceStart: (root.page - 1) * root.perPage % root.steamPageSize
    // Filters work as in Wallpaper Engine: every box starts checked except the
    // PG13 and R ratings, an unchecked box excludes its Steam tag, and «Mostrar
    // solo» requires one. Steam ANDs required tags, so a list of checked genres
    // can only be expressed by excluding the unchecked ones.
    property bool compatibleOnly: true
    property var required: []
    property var excluded: root.defaultExcluded
    readonly property var defaultExcluded: ["Questionable", "Mature"]

    readonly property var sorts: [
        { key: "trend:1", label: qsTr("Tendencia hoy") },
        { key: "trend:7", label: qsTr("Tendencia semana") },
        { key: "trend:30", label: qsTr("Tendencia mes") },
        { key: "trend:365", label: qsTr("Popular este año") },
        { key: "toprated", label: qsTr("Mejor calificados") },
        { key: "totaluniquesubscribers", label: qsTr("Más suscritos") },
        { key: "mostrecent", label: qsTr("Más nuevos") },
        { key: "lastupdated", label: qsTr("Actualizados") }
    ]
    // Steam's tag (key) and Wallpaper Engine's Spanish label, per section.
    readonly property var onlyTags: [
        { key: "Audio responsive", label: qsTr("Reactivo al audio") },
        { key: "Customizable", label: qsTr("Personalizable") }
    ]
    readonly property var typeTags: [
        { key: "Scene", label: qsTr("Escena") }, { key: "Video", label: qsTr("Vídeo") },
        { key: "Web", label: "Web" }, { key: "Preset", label: qsTr("Preajuste") }
    ]
    readonly property var ageTags: [
        { key: "Everyone", label: qsTr("G - Todas las edades") },
        { key: "Questionable", label: qsTr("PG13 - Guía parental") },
        { key: "Mature", label: qsTr("R - Para adultos") }
    ]
    readonly property var genreTags: [
        { key: "Abstract", label: qsTr("Abstracto") }, { key: "Animal", label: qsTr("Animales") },
        { key: "Anime", label: "Anime" }, { key: "Cartoon", label: qsTr("Dibujos animados") },
        { key: "CGI", label: "CGI" }, { key: "Cyberpunk", label: qsTr("Ciberpunk") },
        { key: "Fantasy", label: qsTr("Fantasía") }, { key: "Game", label: qsTr("Juegos") },
        { key: "Girls", label: qsTr("Chicas") }, { key: "Guys", label: qsTr("Chicos") },
        { key: "Landscape", label: qsTr("Paisaje") }, { key: "Medieval", label: "Medieval" },
        { key: "Memes", label: "Memes" }, { key: "MMD", label: qsTr("MMD (Miku-Miku Dance)") },
        { key: "Music", label: qsTr("Música") }, { key: "Nature", label: qsTr("Naturaleza") },
        { key: "Pixel art", label: "Pixel art" }, { key: "Relaxing", label: qsTr("Relajante") },
        { key: "Retro", label: "Retro" }, { key: "Sci-Fi", label: qsTr("Ciencia ficción") },
        { key: "Sports", label: qsTr("Deportes") }, { key: "Technology", label: qsTr("Tecnología") },
        { key: "Television", label: qsTr("Televisión") }, { key: "Vehicle", label: qsTr("Vehículos") },
        { key: "Unspecified", label: qsTr("Género sin especificar") }
    ]
    readonly property var resolutionTags: [
        { key: "1280 x 720", label: "1280 x 720" }, { key: "1366 x 768", label: "1366 x 768" },
        { key: "1920 x 1080", label: qsTr("1920 x 1080 - Full HD") }, { key: "2560 x 1440", label: "2560 x 1440" },
        { key: "3840 x 2160", label: qsTr("3840 x 2160 - 4K") }, { key: "1080 x 1920", label: "1080 x 1920" },
        { key: "1440 x 2560", label: "1440 x 2560" }, { key: "2160 x 3840", label: "2160 x 3840" },
        { key: "Other resolution", label: qsTr("Otra resolución") },
        { key: "Dynamic resolution", label: qsTr("Resolución dinámica") }
    ]
    readonly property var tagLabels: {
        const labels = {};
        for (const list of [root.onlyTags, root.typeTags, root.ageTags, root.genreTags, root.resolutionTags])
            for (const tag of list) labels[tag.key] = tag.label;
        return labels;
    }

    readonly property string sortKey: sort === "trend" ? `trend:${days}` : sort
    readonly property var requestArgs: root.argsFor(root.sort, root.days, root.steamPage, root.search, root.compatibleOnly,
        { required: root.required, excluded: root.excluded })
    readonly property bool filtered: !root.compatibleOnly || root.required.length > 0
        || root.excluded.length !== root.defaultExcluded.length
        || root.excluded.some(tag => !root.defaultExcluded.includes(tag))

    // The arguments of one browse request; the rows of Descubrir use it too,
    // without `filters`, so they keep Wallpaper Engine's default rating.
    function argsFor(sort: string, days: int, page: int, search: string, playable: bool, filters: var): var {
        const text = (search || "").trim();
        const args = ["workshop", "browse", "--sort", text && sort === "trend" ? "textsearch" : sort,
            "--days", String(days), "--page", String(page)];
        if (text) args.push("--search", text);
        const excluded = ["Application", "Asset"].concat(filters?.excluded ?? root.defaultExcluded);
        if (playable) excluded.push("Web", "Preset");
        // Excluding the other tags of a section still lets through items that
        // carry none of them (no genre at all): when a section is narrowed to
        // one tag, require it, so «only Anime» lists only Anime.
        const required = (filters?.required || []).slice();
        if (filters)
            for (const section of [root.typeTags, root.ageTags, root.genreTags, root.resolutionTags]) {
                const kept = section.filter(tag => !excluded.includes(tag.key));
                if (kept.length === 1 && kept.length < section.length) required.push(kept[0].key);
            }
        for (const tag of new Set(required)) args.push("--tag", tag);
        for (const tag of new Set(excluded)) args.push("--exclude", tag);
        return args;
    }
    function shows(tag: string): bool { return !root.excluded.includes(tag); }
    function toggleShown(tag: string): void {
        root.setFilter(() => root.excluded = root.shows(tag)
            ? root.excluded.concat([tag]) : root.excluded.filter(item => item !== tag));
    }
    function setShown(tags: var, on: bool): void {
        const keys = tags.map(tag => tag.key);
        root.setFilter(() => root.excluded = on
            ? root.excluded.filter(item => !keys.includes(item))
            : root.excluded.filter(item => !keys.includes(item)).concat(keys));
    }
    function toggleRequired(tag: string): void {
        root.setFilter(() => root.required = root.required.includes(tag)
            ? root.required.filter(item => item !== tag) : root.required.concat([tag]));
    }

    // Result of the grid's query, and every item any view has listed.
    readonly property var items: gridQuery.items.slice(root.sliceStart, root.sliceStart + root.perPage)
    // Steam stops at 1000 of its pages; the total, when given, is exact.
    readonly property int pages: Math.min(Math.ceil((gridQuery.total || gridQuery.pages * root.steamPageSize) / root.perPage),
        Math.floor(Math.min(gridQuery.pages, 1000) * root.steamPageSize / root.perPage))
    readonly property alias total: gridQuery.total
    readonly property alias stale: gridQuery.stale
    readonly property alias errorCode: gridQuery.errorCode
    readonly property alias errorText: gridQuery.errorText
    readonly property alias loading: gridQuery.loading
    property var known: ({})
    property var thumbs: ({})
    property string selectedId: ""
    readonly property var selected: root.known[root.selectedId] ?? null

    // Download watch: ids the user sent to Steam, and what Steam wrote.
    property var watched: ({})
    property var disk: ({})
    readonly property bool selectedInstalled: !!root.selected && (root.selected.installed === true || root.disk[root.selected.id]?.state === "installed")
    readonly property bool selectedSent: !!root.selected && root.watched[root.selected.id] !== undefined

    function remember(list: var): void {
        const next = Object.assign({}, root.known);
        for (const item of list) next[item.id] = item;
        root.known = next;
    }
    function rememberThumbs(map: var): void {
        root.thumbs = Object.assign({}, root.thumbs, map);
    }
    function size(bytes: real): string {
        return We.sizeText(bytes) || "—";
    }
    function fileUrl(path: string): string {
        return path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : "";
    }

    function refresh(): void { gridQuery.run(); }
    // Typing coalesces; any other change asks at once.
    onRequestArgsChanged: if (root.shown) debounce.restart()
    // A new page, from Steam or another slice of the one loaded.
    onItemsChanged: {
        if (!root.items.some(item => item.id === root.selectedId) && root.view === "workshop")
            root.selectedId = root.items[0]?.id ?? "";
        grid.positionViewAtBeginning();
    }
    onShownChanged: if (root.shown && root.items.length === 0 && !root.loading) root.refresh()
    Component.onCompleted: if (root.shown) root.refresh()
    Timer { id: debounce; interval: 450; onTriggered: root.refresh() }

    function setFilter(apply: var): void {
        apply();
        root.page = 1;
    }
    function resetFilters(): void {
        root.setFilter(() => {
            root.compatibleOnly = true;
            root.required = [];
            root.excluded = root.defaultExcluded;
        });
    }
    // A genre chip in the detail panel shows only that genre, as in WE.
    function tagClicked(text: string): void {
        const tag = root.genreTags.find(item => item.label === text || item.key === text);
        if (tag) root.setFilter(() => root.excluded = root.excluded.filter(item => !root.genreTags.some(g => g.key === item))
            .concat(root.genreTags.filter(g => g.key !== tag.key).map(g => g.key)));
    }
    function focusSearch(): void { toolbar.focusSearch(); }

    function subscribe(item: var): void {
        CortetsuProcessLauncher.openUri(`steam://url/CommunityFilePage/${item.id}`);
        const next = Object.assign({}, root.watched);
        next[item.id] = item.fileSize || 0;
        root.watched = next;
        poll.restart();
    }

    // What the right panel shows for the selection (null: nothing selected).
    readonly property var detail: {
        const item = root.selected;
        if (!item) return null;
        const tags = item.tags || [];
        const resolution = tags.find(tag => /^\d+\s*x\s*\d+$/.test(tag)) ?? "";
        const progress = root.disk[item.id];
        const downloading = root.selectedSent && !root.selectedInstalled
            ? (progress?.state === "downloading"
                ? qsTr("Steam está descargando: %1 escritos de %2").arg(root.size(progress.bytes)).arg(root.size(progress.total))
                : qsTr("Esperando a Steam. Confirma la suscripción en el cliente; Steam no avisa hasta que empieza la descarga."))
            : "";
        return {
            title: item.title || "",
            preview: root.fileUrl(root.thumbs[item.id] ?? ""),
            author: "",
            subscribers: Number(item.subscriptions ?? 0),
            type: item.type,
            playable: item.compatibility === "supported",
            meta: [WallpaperKind.info(item.type).label, resolution, root.size(item.fileSize)].filter(part => part).join(" · "),
            extra: [qsTr("%L1 favoritos").arg(item.favorited ?? 0),
                Number(item.timeUpdated) > 0 ? qsTr("Actualizado %1").arg(CortetsuRegional.formatDate(new Date(item.timeUpdated * 1000), "shortDate", false)) : ""]
                .filter(part => part).join(" · "),
            tags: tags.filter(tag => tag !== resolution).map(tag => ({
                text: root.tagLabels[tag] ?? tag, filterable: root.genreTags.some(g => g.key === tag), active: false })),
            notice: [item.reason || "", downloading, root.selectedSent && !root.selectedInstalled ? qsTr("Para cancelar, anula la suscripción en Steam.") : ""]
                .filter(part => part).join("\n"),
            noticeBad: item.compatibility === "unsupported",
            description: item.description || ""
        };
    }

    // The grid's query. Descubrir's rows have their own (WeDiscoverRows).
    WorkshopQuery {
        id: gridQuery
        helper: root.helper
        args: root.requestArgs
        onPageLoaded: root.remember(gridQuery.items)
        onThumbsChanged: root.rememberThumbs(gridQuery.thumbs)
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

    // ---- Descubrir ----------------------------------------------------------

    WeDiscoverRows {
        id: rows
        anchors.fill: parent
        anchors.topMargin: 12
        visible: root.view === "discover"
        active: root.visible && root.view === "discover"
        browser: root
        contentOpen: root.openMenu === "content"
        onContentToggled: root.menuToggled("content")
        onSearchRequested: root.searchRequested()
        onMoreRequested: (sort, days) => root.discoverMore(sort, days)
    }

    // ---- Workshop ------------------------------------------------------------

    Item {
        id: browse
        anchors.fill: parent
        visible: root.view === "workshop"
        readonly property real gridTop: 46 + (banner.visible ? banner.height + 4 : 0)

        WeToolbar {
            id: toolbar
            y: 6
            width: parent.width
            wide: root.wide
            placeholderText: qsTr("Buscar en Steam Workshop")
            filtersOpen: root.filtersOpen
            filtered: root.filtered
            showDirection: false
            sortModel: root.sorts
            sortKey: root.sortKey
            sortOpen: root.openMenu === "sort"
            onTextChanged: root.setFilter(() => root.search = text)
            onAccepted: { debounce.stop(); root.refresh(); }
            onFiltersToggled: root.filtersOpen = !root.filtersOpen
            onSortToggled: root.menuToggled("sort")
            onSortActivated: key => root.setFilter(() => {
                const [sort, days] = key.split(":");
                root.sort = sort;
                if (days) root.days = Number(days);
            })
            Component.onCompleted: searchField.objectName = "workshopSearch"
        }

        // Offline or Steam busy with a saved copy: say so above the grid.
        Rectangle {
            id: banner
            x: We.margin
            y: 44
            width: parent.width - We.margin * 2
            height: visible ? bannerText.implicitHeight + 8 : 0
            visible: root.items.length > 0 && (root.stale || !!root.errorCode)
            color: We.control
            CortetsuText {
                id: bannerText
                anchors.verticalCenter: parent.verticalCenter
                x: 8
                width: parent.width - 16
                wrapMode: Text.Wrap
                textSize: We.fontNormal
                color: We.filtered
                text: root.stale ? qsTr("Sin conexión con Steam: se muestra la copia guardada de esta página.") : root.errorText
            }
        }

        WeFilterSidebar {
            id: sidebar
            visible: root.filtersOpen
            x: We.margin
            y: browse.gridTop
            width: visible ? implicitWidth : 0
            height: pager.y - browse.gridTop
            resetEnabled: root.filtered
            onResetRequested: root.resetFilters()
            WePerPage {
                perPage: root.perPage
                onChosen: count => root.perPageChosen(count)
            }
            WeFieldset {
                title: qsTr("Mostrar solo:")
                WeCheck {
                    objectName: "workshopCompatible"
                    glyph: "emoji_events"
                    glyphColor: We.trophy
                    label: qsTr("Reproducible en Orbital")
                    checked: root.compatibleOnly
                    onToggled: root.setFilter(() => root.compatibleOnly = !root.compatibleOnly)
                }
                Repeater {
                    model: root.onlyTags
                    delegate: WeCheck {
                        required property var modelData
                        objectName: "workshopOnly-" + modelData.key
                        label: modelData.label
                        checked: root.required.includes(modelData.key)
                        onToggled: root.toggleRequired(modelData.key)
                    }
                }
            }
            WeTagSection {
                title: qsTr("Tipo"); idPrefix: "workshopType"; expanded: true
                tags: root.typeTags; excluded: root.excluded
                onToggledTag: key => root.toggleShown(key)
                onAllRequested: on => root.setShown(root.typeTags, on)
            }
            WeTagSection {
                title: qsTr("Clasificación por edades"); idPrefix: "workshopAge"; expanded: true
                tags: root.ageTags; excluded: root.excluded; defaults: root.defaultExcluded
                onToggledTag: key => root.toggleShown(key)
                onAllRequested: on => root.setShown(root.ageTags, on)
            }
            WeTagSection {
                title: qsTr("Resolución"); idPrefix: "workshopResolution"
                tags: root.resolutionTags; excluded: root.excluded
                onToggledTag: key => root.toggleShown(key)
                onAllRequested: on => root.setShown(root.resolutionTags, on)
            }
            WeTagSection {
                title: qsTr("Género"); idPrefix: "workshopGenre"; expanded: true
                tags: root.genreTags; excluded: root.excluded
                onToggledTag: key => root.toggleShown(key)
                onAllRequested: on => root.setShown(root.genreTags, on)
            }
        }

        GridView {
            id: grid
            objectName: "workshopGrid"
            readonly property real available: browse.width - x - 10
            readonly property int columns: We.columns(grid.available)
            x: root.filtersOpen && sidebar.visible ? We.margin + sidebar.implicitWidth + 6 : We.margin
            y: browse.gridTop
            width: grid.available + We.tileGap
            height: pager.y - browse.gridTop
            clip: true
            cellWidth: (grid.available + We.tileGap) / grid.columns
            cellHeight: grid.cellWidth
            model: root.items
            reuseItems: true
            cacheBuffer: cellHeight
            activeFocusOnTab: true
            keyNavigationEnabled: true
            opacity: root.loading && root.items.length > 0 ? 0.55 : 1
            ScrollBar.vertical: WeScrollBar {}
            onCurrentIndexChanged: if (activeFocus && currentItem) root.selectedId = currentItem.modelData.id
            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                width: grid.cellWidth
                height: grid.cellHeight
                WeTile {
                    anchors.fill: parent
                    anchors.rightMargin: We.tileGap
                    anchors.bottomMargin: We.tileGap
                    dpr: root.dpr
                    title: cell.modelData.title
                    source: root.fileUrl(root.thumbs[cell.modelData.id] ?? "")
                    selected: root.selectedId === cell.modelData.id
                    focusRing: grid.activeFocus && cell.GridView.isCurrentItem
                    playable: cell.modelData.compatibility === "supported"
                    owned: cell.modelData.installed === true || root.disk[cell.modelData.id]?.state === "installed"
                    onClicked: { grid.currentIndex = cell.index; root.selectedId = cell.modelData.id; }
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
            WeButton {
                objectName: "workshopRetry"
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height / 2 + 70
                visible: root.items.length === 0 && !!root.errorCode
                icon: "refresh"
                label: qsTr("Reintentar")
                onClicked: root.refresh()
            }
        }

        WePager {
            id: pager
            objectName: "workshopPager"
            x: grid.x + (grid.available - width) / 2
            y: parent.height - We.pagerHeight + 5
            page: root.page
            count: root.pages
            busy: root.loading
            onPageRequested: page => root.page = page
        }
    }

    // ---- Buttons in the right panel ------------------------------------------

    Column {
        id: actions
        parent: root.actionsParent
        width: parent ? parent.width : 0
        spacing: 6
        visible: root.visible && !!root.selected
        WeButton {
            objectName: "workshopSubscribe"
            width: parent.width
            visible: !root.selectedInstalled
            tone: "accent"
            icon: "download"
            label: root.selectedSent ? qsTr("Volver a abrir en Steam") : qsTr("Suscribirse")
            disabled: root.selected?.compatibility === "unsupported"
            tooltipText: qsTr("Abre el fondo en el cliente de Steam. Suscríbete allí: Steam descarga con tu cuenta y Orbital lo añade al terminar.")
            onClicked: root.subscribe(root.selected)
        }
        WeButton {
            objectName: "workshopInstalled"
            width: parent.width
            visible: root.selectedInstalled
            icon: "check"
            label: qsTr("Suscrito")
            tooltipText: qsTr("Ver en la biblioteca")
            onClicked: root.showInLibrary(root.disk[root.selected.id]?.location || "")
        }
        // Only what Steam wrote: no invented percentage.
        Rectangle {
            width: parent.width
            height: 5
            visible: root.disk[root.selected?.id ?? ""]?.state === "downloading" && root.disk[root.selected.id].total > 0 && root.selectedSent && !root.selectedInstalled
            color: We.control
            Rectangle {
                height: parent.height
                width: parent.visible ? parent.width * Math.min(1, root.disk[root.selected.id].bytes / root.disk[root.selected.id].total) : 0
                color: We.accent
            }
        }
    }
}
