pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."
import "../../components"
import "../../services"
import "../../theme"
import "../CortetsuOverlayPolicy.js" as SurfacePolicy
import "../CortetsuTypography.js" as CortetsuTypography
import "services"

Item {
    id: root

    required property var screenState
    required property var panels
    required property real maxHeight
    property string pendingWallpaperPath: ""
    // Browse mode: the empty search shows a category of apps.
    property string category: "home"
    // «Clásico» (SurfaceRegistry.js, components: launcher): one narrow column
    // with the search and a list. No categories or side columns while
    // browsing, so none of them is built; the palette keeps its categories.
    readonly property bool classic: CortetsuConfig.variantFor("launcher") === "classic"
    readonly property bool browsing: search.text.length === 0
    readonly property string palettePrefix: `${CortetsuConfig.actionPrefix}paleta `
    readonly property bool paletteMode: search.text.startsWith(palettePrefix)
    readonly property var paletteQuery: paletteMode ? Actions.parsePaletteQuery(search.text.slice(palettePrefix.length)) : null
    readonly property bool showCategories: paletteMode || (!classic && browsing && Apps.categories.length > 2)
    readonly property var visibleCategories: paletteMode ? Actions.paletteCategories : Apps.categories
    readonly property string currentCategory: paletteMode ? paletteQuery.category : category
    // The side column (commands, recent apps) while browsing, and only where
    // the grid and the column fit side by side. Its rows are shortcuts with
    // keyboard equivalents: the prefix for commands, and the recent apps
    // lead the browse grid, so Tab keeps moving through the results.
    readonly property bool showSide: !classic && browsing && !list.showWallpapers && (QsWindow.window?.width ?? 0) >= 1360
    readonly property int sideWidth: 280
    // Expanded launcher (03-launcher): a navigation column on the left and,
    // on the home view, the favourites as a row of their own above the grid.
    readonly property int navWidth: 212
    readonly property real navInset: showSide ? navWidth + CortetsuDesign.spacingStandard : 0
    readonly property var favouriteApps: Apps.favourites()
    readonly property bool showFavourites: showSide && category === "home" && favouriteApps.length > 0

    // Mayús+Intro: the selected result's one secondary action.
    readonly property var secondary: {
        if (!list.showWallpapers)
            return list.currentList?.secondary ?? null;
        const path = String(list.currentList?.currentItem?.modelData?.path ?? "");
        return path ? { label: qsTr("Abrir la carpeta"), run: () => {
            root.screenState.launcher = false;
            CortetsuProcessLauncher.openUri(path.slice(0, path.lastIndexOf("/")));
        } } : null;
    }
    // The chosen result left: Enter waits until another one is chosen.
    readonly property bool lost: !list.showWallpapers && (list.currentList?.vacated ?? -1) >= 0 && list.currentList.count > 0
    readonly property bool showSecondary: lost || !browsing && secondary !== null
    function runSecondary(): void {
        root.secondary?.run();
    }

    function selectCategory(id: string): void {
        if (root.paletteMode)
            search.text = root.palettePrefix + (id ? id + ": " : "") + root.paletteQuery.query;
        else
            root.category = id;
    }

    function cycleCategory(step: int): void {
        const ids = root.visibleCategories.map(item => item.id);
        const at = Math.max(0, ids.indexOf(root.currentCategory));
        root.selectCategory(ids[(at + step + ids.length) % ids.length]);
    }

    readonly property int padding: CortetsuDesign.spacingStandard
    readonly property int rounding: CortetsuDesign.radiusLarge
    function focusSearch(): void {
        if (SurfacePolicy.isPreview(root.screenState, "launcher"))
            return;
        if (root.screenState?.launcher && CortetsuShellState.launcherQuery) {
            search.text = CortetsuShellState.launcherQuery;
            CortetsuShellState.launcherQuery = "";
        }
        search.forceActiveFocus();
        search.cursorPosition = search.text.length;
    }

    function requestWallpaper(path: string): void {
        const target = String(path ?? "").trim();
        if (!target || CortetsuWallpapers.applying)
            return;
        if (target === CortetsuWallpapers.actualCurrent) {
            pendingWallpaperPath = "";
            SurfacePolicy.closeOn(root.screenState, "launcher");
            return;
        }
        if (CortetsuWallpapers.apply(target))
            pendingWallpaperPath = target;
    }

    implicitWidth: listWrapper.width + padding * 2 + navInset + (showSide ? sideWidth + CortetsuDesign.spacingStandard : 0)
    implicitHeight: Math.max(showSide ? side.implicitHeight + padding * 2 : 0,
        padding +
        search.implicitHeight +
        CortetsuDesign.spacingStandard +
        (root.showCategories ? categoryRow.implicitHeight + CortetsuDesign.spacingCompact : 0) +
        (root.showFavourites ? favourites.implicitHeight + CortetsuDesign.spacingStandard : 0) +
        (root.showSide ? listHeader.implicitHeight + CortetsuDesign.spacingCompact : 0) +
        listWrapper.implicitHeight +
        (root.showSecondary ? secondaryHint.implicitHeight + CortetsuDesign.spacingCompact : 0) +
        padding)

    CortetsuPopupSurface {
        anchors.fill: parent
        baseColor: Qt.alpha(CortetsuDesign.colorTetsu, 0.94)
        outlineColor: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.16)
    }

    CortetsuSearchBar {
        id: search
        objectName: "launcherSearch"
        onActiveFocusChanged: {
            if (activeFocus && SurfacePolicy.isPreview(root.screenState, "launcher"))
                SurfacePolicy.promotePreview(CortetsuShellState.allStates(), root.screenState, "launcher");
        }
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: root.padding
        anchors.leftMargin: root.padding + root.navInset
        anchors.rightMargin: root.padding + (root.showSide ? root.sideWidth + CortetsuDesign.spacingStandard : 0)
        placeholderText: qsTr("Buscar aplicaciones o comandos…")

        onAccepted: {
            const currentItem = list.currentList?.currentItem;
            if (currentItem) {
                if (list.showWallpapers) {
                    root.requestWallpaper(currentItem.modelData.path);
                } else if (text.startsWith(CortetsuConfig.actionPrefix)) {
                    if (text.startsWith(`${CortetsuConfig.actionPrefix}calc `) && !list.currentList?.calcHistoryShown)
                        currentItem.onClicked();
                    else
                        currentItem.modelData.onClicked(list.currentList);
                } else {
                    Apps.launch(currentItem.modelData);
                    SurfacePolicy.closeOn(root.screenState, "launcher");
                }
            }
        }

        Keys.onUpPressed: {
            if (list.showWallpapers)
                list.currentList?.decrementCurrentIndex();
            else
                list.currentList?.moveGridUp();
        }

        Keys.onDownPressed: {
            if (list.showWallpapers)
                list.currentList?.incrementCurrentIndex();
            else
                list.currentList?.moveGridDown();
        }

        Keys.onLeftPressed: event => {
            if (root.showCategories && (event.modifiers & Qt.ControlModifier)) {
                root.cycleCategory(-1);
                event.accepted = true;
                return;
            }
            if (list.showWallpapers)
                list.currentList?.decrementCurrentIndex();
            else
                list.currentList?.moveGridLeft();
            event.accepted = true;
        }

        Keys.onRightPressed: event => {
            if (root.showCategories && (event.modifiers & Qt.ControlModifier)) {
                root.cycleCategory(1);
                event.accepted = true;
                return;
            }
            if (list.showWallpapers)
                list.currentList?.incrementCurrentIndex();
            else
                list.currentList?.moveGridRight();
            event.accepted = true;
        }

        Keys.onEscapePressed: root.screenState.launcher = false

        Keys.onPressed: event => {
            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ShiftModifier)) {
                root.runSecondary();
                event.accepted = true;
                return;
            }
            if (!list.showWallpapers && (event.key === Qt.Key_Menu
                    || (event.key === Qt.Key_F10 && event.modifiers === Qt.ShiftModifier))) {
                const grid = list.currentList;
                const cell = grid?.currentItem;
                if (cell?.modelData?.id && !text.startsWith(CortetsuConfig.actionPrefix)) {
                    const point = cell.mapToItem(grid, cell.width / 2, cell.height);
                    grid.openAppMenu(cell.modelData, point.x, point.y);
                    event.accepted = true;
                    return;
                }
            }
            if (CortetsuConfig.vimKeybinds && (event.modifiers & Qt.ControlModifier)) {
                if (event.key === Qt.Key_J || event.key === Qt.Key_N) {
                    list.currentList?.incrementCurrentIndex();
                    event.accepted = true;
                    return;
                } else if (event.key === Qt.Key_K || event.key === Qt.Key_P) {
                    list.currentList?.decrementCurrentIndex();
                    event.accepted = true;
                    return;
                }
            }

            if (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier)) {
                list.currentList?.incrementCurrentIndex();
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab ||
                    (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                list.currentList?.decrementCurrentIndex();
                event.accepted = true;
            }
        }

        Component.onCompleted: root.focusSearch()

        Connections {
            function onLauncherChanged(): void {
                if (root.screenState.launcher)
                    Qt.callLater(root.focusSearch);
                else {
                    search.text = "";
                    root.category = "home";
                    list.resetApps();
                }
            }

            function onSessionChanged(): void {
                if (!root.screenState.session)
                    root.focusSearch();
            }

            target: root.screenState
        }
    }

    Connections {
        target: CortetsuWallpapers
        function onWallpaperApplySucceeded(path: string, generation: int): void {
            if (path === root.pendingWallpaperPath) {
                root.pendingWallpaperPath = "";
                root.screenState.launcher = false;
            }
        }
        function onWallpaperApplyFailed(path: string, generation: int): void {
            if (path === root.pendingWallpaperPath)
                root.pendingWallpaperPath = path;
        }
    }

    // Categories, only while browsing and only those with an installed
    // app. Not Tab stops: Tab moves through the results, Ctrl+Left and
    // Ctrl+Right move through these.
    Flow {
        id: categoryRow
        objectName: "launcherCategories"
        visible: root.showCategories
        anchors.top: search.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.padding + root.navInset
        anchors.rightMargin: root.padding + (root.showSide ? root.sideWidth + CortetsuDesign.spacingStandard : 0)
        spacing: CortetsuDesign.spacingUnit

        Repeater {
            model: root.showCategories ? root.visibleCategories : []
            delegate: CortetsuButton {
                required property var modelData
                compact: true
                pill: true
                activeFocusOnTab: false
                active: root.currentCategory === modelData.id
                label: modelData.label
                onClicked: {
                    root.selectCategory(modelData.id);
                    search.forceActiveFocus();
                }
            }
        }
    }

    Loader {
        active: !root.classic
        visible: root.showSide
        width: root.navWidth
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: root.padding
        sourceComponent: LauncherNav {
            objectName: "launcherNav"
            view: root.category
            onViewRequested: view => {
                root.category = view;
                search.forceActiveFocus();
            }
            onSettingsRequested: {
                SurfacePolicy.closeOn(root.screenState, "launcher");
                SurfacePolicy.open(CortetsuShellState.allStates(), root.screenState, "settings");
            }
        }
    }

    Loader {
        id: favourites
        active: !root.classic
        visible: root.showFavourites
        anchors.top: root.showCategories ? categoryRow.bottom : search.bottom
        anchors.topMargin: CortetsuDesign.spacingStandard
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.padding + root.navInset
        anchors.rightMargin: root.padding + (root.showSide ? root.sideWidth + CortetsuDesign.spacingStandard : 0)
        sourceComponent: LauncherFavourites {
            objectName: "launcherFavourites"
            apps: root.favouriteApps
            onLaunched: entry => {
                Apps.launch(entry);
                SurfacePolicy.closeOn(root.screenState, "launcher");
            }
            onContextRequested: (entry, item, x, y) => {
                const grid = list.currentList;
                if (grid && !list.showWallpapers) {
                    const point = item.mapToItem(grid, x, y);
                    grid.openAppMenu(entry, point.x, point.y);
                }
            }
            onManageRequested: root.category = "favourites"
        }
    }

    // «Aplicaciones · N», then how they are ordered and shown (03-launcher).
    Loader {
        id: listHeader
        active: !root.classic
        visible: root.showSide
        anchors.top: root.showFavourites ? favourites.bottom : root.showCategories ? categoryRow.bottom : search.bottom
        anchors.topMargin: root.showFavourites ? CortetsuDesign.spacingStandard
            : root.showCategories ? CortetsuDesign.spacingCompact : CortetsuDesign.spacingStandard
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.padding + root.navInset
        anchors.rightMargin: root.padding + (root.showSide ? root.sideWidth + CortetsuDesign.spacingStandard : 0)
        sourceComponent: RowLayout {
            objectName: "launcherListHeader"
            spacing: CortetsuDesign.spacingCompact
            CortetsuIcon {
                text: "apps"
                iconSize: CortetsuTypography.iconSmallPx
                color: CortetsuDesign.colorPrimary
            }
            CortetsuText {
                Layout.fillWidth: true
                text: qsTr("Aplicaciones · %1").arg(list.currentList?.count ?? 0)
                textSize: CortetsuTypography.bodyPx
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            CortetsuButton {
                objectName: "launcherSort"
                compact: true
                pill: true
                activeFocusOnTab: false
                icon: "swap_vert"
                label: CortetsuConfig.launcherSort === "recent" ? qsTr("Recientes primero")
                    : CortetsuConfig.launcherSort === "name-desc" ? qsTr("Nombre (Z‑A)") : qsTr("Nombre (A‑Z)")
                tooltipText: qsTr("Ordenar: A‑Z, Z‑A o recientes primero")
                onClicked: CortetsuConfig.launcherSort = ({ "name": "name-desc", "name-desc": "recent", "recent": "name" })[CortetsuConfig.launcherSort] ?? "name"
            }
            CortetsuButton {
                objectName: "launcherGridView"
                compact: true
                activeFocusOnTab: false
                active: !CortetsuConfig.launcherListView
                icon: "grid_view"
                label: ""
                tooltipText: qsTr("Ver en cuadrícula")
                onClicked: CortetsuConfig.launcherListView = false
            }
            CortetsuButton {
                objectName: "launcherListView"
                compact: true
                activeFocusOnTab: false
                active: CortetsuConfig.launcherListView
                icon: "view_list"
                label: ""
                tooltipText: qsTr("Ver en lista")
                onClicked: CortetsuConfig.launcherListView = true
            }
        }
    }

    Item {
        id: listWrapper
        implicitWidth: list.width
        implicitHeight: list.height
        anchors.top: root.showSide ? listHeader.bottom
            : root.showFavourites ? favourites.bottom : root.showCategories ? categoryRow.bottom : search.bottom
        anchors.topMargin: root.showSide ? CortetsuDesign.spacingCompact
            : root.showFavourites ? CortetsuDesign.spacingStandard
            : root.showCategories ? CortetsuDesign.spacingCompact : CortetsuDesign.spacingStandard
        anchors.left: parent.left
        anchors.leftMargin: root.padding + root.navInset

        ContentList {
            id: list
            content: root
            screenState: root.screenState
            panels: root.panels
            maxHeight:
                root.maxHeight -
                search.implicitHeight -
                root.padding * 3 -
                (root.showCategories ? categoryRow.implicitHeight + CortetsuDesign.spacingCompact : 0) -
                (root.showFavourites ? favourites.implicitHeight + CortetsuDesign.spacingStandard : 0) -
                (root.showSide ? listHeader.implicitHeight + CortetsuDesign.spacingCompact : 0) -
                (root.showSecondary ? secondaryHint.implicitHeight + CortetsuDesign.spacingCompact : 0)
            search: search
            category: root.showFavourites ? "homeRest" : root.category
            padding: root.padding
            rounding: root.rounding
        }
    }

    CortetsuText {
        id: secondaryHint
        objectName: "launcherSecondaryHint"
        visible: root.showSecondary
        anchors.top: listWrapper.bottom
        anchors.topMargin: CortetsuDesign.spacingCompact
        anchors.left: listWrapper.left
        width: listWrapper.width
        horizontalAlignment: Text.AlignRight
        text: root.lost ? qsTr("Lo que habías elegido ya no está. Elige otro con las flechas")
            : root.secondary ? qsTr("Mayús+Intro · %1").arg(root.secondary.label) : ""
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
        Accessible.ignored: !root.lost
        textSize: CortetsuTypography.labelSmallPx
        color: CortetsuDesign.colorOnSurfaceVariant
        elide: Text.ElideRight
    }

    Loader {
        id: side
        active: !root.classic
        visible: root.showSide
        width: root.sideWidth
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: root.padding
        sourceComponent: LauncherSide {
            objectName: "launcherSide"
            screenState: root.screenState
            onQuery: text => {
                search.text = text;
                root.focusSearch();
            }
            onOpenSurface: name => {
                SurfacePolicy.closeOn(root.screenState, "launcher");
                SurfacePolicy.open(CortetsuShellState.allStates(), root.screenState, name);
            }
        }
    }
}
