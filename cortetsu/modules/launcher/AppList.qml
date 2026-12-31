pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import "../../utils"
import ".."
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../../services"
import "services"
import "../../components" as Components
import "services/LauncherProviders.js" as Providers
import "services/TextCase.js" as TextCase

GridView {
    id: root

    required property TextField search
    required property var screenState
    // Browse mode narrows the empty search to one category ("home" is
    // favourites, recent, then everything).
    property string category: "home"
    // «Clásico»: rows in one column, favourites first.
    property bool classic: false
    // The selection of one layout may be out of view in the other, so a
    // switch starts at the top. One event-loop turn later: the results are
    // recomputed for the new layout and would move the selection again.
    onClassicChanged: resetAfterLayout.restart()
    readonly property Timer resetAfterLayout: Timer {
        interval: 0
        onTriggered: root.resetView()
    }

    /*
     * IMPORTANT:
     * This grid uses the live search text directly.
     *
     * Upstream keeps a separate displayText because its ListView transition
     * swaps the delegate first, updates displayText in a ScriptAction, and
     * then restores the delegate. Our grid does not use that transition.
     * Keeping that split without the transition can pair an "actions"
     * delegate with an old "apps" model (or vice versa).
     */
    readonly property string requestedState: stateForText(search.text)

    readonly property int columns: {
        switch (state) {
        case "actions":
        case "palette":
        case "files":
        case "proy":
        case "tmux":
            return root.classic ? 1 : 2;
        case "caso":
            return 1;
        case "calc":
            return 1;
        case "emoji":
            return 8;
        case "scheme":
        case "variant":
            return 3;
        default:
            return root.classic ? 1 : root.listView ? 2 : width >= 700 ? 6 : width >= 570 ? 5 : 4;
        }
    }

    // List view (03-launcher's «Ver»): two columns of rows, icon beside name.
    readonly property bool listView: (classic || CortetsuConfig.launcherListView) && state !== "actions" && state !== "palette" && state !== "files" && state !== "proy" && state !== "tmux"
        && state !== "calc" && state !== "caso" && state !== "emoji" && state !== "scheme" && state !== "variant"
    // The rows that are an icon and two lines: actions, palette, files, projects and tmux.
    readonly property bool commandRows: state === "actions" || state === "palette" || state === "files" || state === "proy" || state === "tmux"
    // «calc » with nothing typed lists the saved calculations.
    function historyFor(text: string): bool {
        return Calc.history.length > 0 && stateForText(text) === "calc"
            && text.slice(`${CortetsuConfig.actionPrefix}calc `.length).trim() === "";
    }
    readonly property bool calcHistoryShown: historyFor(search.text)
    readonly property int visibleRows: {
        if (calcHistoryShown)
            return 5;
        if (state === "calc" || state === "caso")
            return state === "caso" ? 5 : 1;
        if (root.listView)
            return root.classic ? 10 : 8;
        return root.classic && commandRows ? 5 : 4;
    }

    function stateForText(text: string): string {
        const prefix = CortetsuConfig.actionPrefix;
        if (Providers.blocked(text, prefix, CortetsuConfig.launcherProvidersOff))
            return "off";

        if (text.startsWith(prefix)) {
            if (text.startsWith(`${prefix}paleta `))
                return "palette";
            for (const action of ["calc", "caso", "emoji", "scheme", "variant", "files", "proy", "tmux"])
                if (text.startsWith(`${prefix}${action} `))
                    return action;

            return "actions";
        }

        // Nothing installed is called that: an action, a page or a window may be.
        if (text.trim().length > 1 && Apps.search(text).length === 0 && Actions.palette(text).length > 0)
            return "palette";
        return "apps";
    }

    function resultsForText(text: string): var {
        switch (stateForText(text)) {
        case "off":
            return [];
        case "actions":
            return Actions.query(text);
        case "palette":
            return Actions.palette(text.startsWith(CortetsuConfig.actionPrefix) ? text.slice(CortetsuConfig.actionPrefix.length + "paleta ".length) : text);
        case "calc":
            return historyFor(text) ? Calc.history.map(entry => ({
                id: entry.expression,
                name: entry.result,
                desc: entry.expression,
                icon: "history",
                dangerous: false,
                result: entry.result,
                onClicked: list => { list.search.text = `${CortetsuConfig.actionPrefix}calc ${entry.expression}`; }
            })) : [0];
        case "caso":
            return TextCase.variants(text.slice(`${CortetsuConfig.actionPrefix}caso `.length)).map(row => ({
                id: row.id,
                name: row.value,
                desc: row.label,
                icon: "match_case",
                dangerous: false,
                onClicked: list => list.copyAndClose(row.value)
            }));
        case "files":
            return Files.results;
        case "proy":
            return Projects.results;
        case "tmux":
            return TmuxSessions.results;
        case "emoji":
            return Emojis.query(text);
        case "scheme":
            return Schemes.query(text);
        case "variant":
            if (!M3Variants.variantAvailable)
                return [];
            return M3Variants.query(text);
        default:
            if (text.length > 0)
                return Apps.search(text);
            // Clásico has no favourites row: they lead the list itself.
            return root.classic ? Apps.favourites().concat(sorted(Apps.browse("homeRest"))) : sorted(Apps.browse(root.category));
        }
    }

    // «Ordenar»: by name, or what was opened recently first.
    function sorted(apps: var): var {
        if (CortetsuConfig.launcherSort === "recent")
            return Apps.recentFirst(apps);
        const byName = apps.slice().sort((a, b) => String(a.name).localeCompare(String(b.name), undefined, { sensitivity: "base" }) || String(a.id).localeCompare(String(b.id)));
        return CortetsuConfig.launcherSort === "name-desc" ? byName.reverse() : byName;
    }

    // After closing (Content.qml) or a layout switch the list starts at the
    // top with the first result selected, not where it was left.
    function resetView(): void {
        currentIndex = count > 0 ? 0 : -1;
        noteSelection();
        positionViewAtBeginning();
    }

    function moveGridLeft(): void {
        if (count <= 0 || resumeSelection())
            return;
        claimSelection();
        currentIndex = currentIndex <= 0 ? count - 1 : currentIndex - 1;
        noteSelection();
        positionViewAtIndex(currentIndex, GridView.Contain);
    }

    function moveGridRight(): void {
        if (count <= 0 || resumeSelection())
            return;
        claimSelection();
        currentIndex = currentIndex >= count - 1 ? 0 : currentIndex + 1;
        noteSelection();
        positionViewAtIndex(currentIndex, GridView.Contain);
    }

    function moveGridUp(): void {
        if (count <= 0 || resumeSelection())
            return;
        claimSelection();

        let next = currentIndex - columns;
        if (next < 0) {
            const col = currentIndex % columns;
            const lastRowStart = Math.floor((count - 1) / columns) * columns;
            next = Math.min(lastRowStart + col, count - 1);
        }

        currentIndex = next;
        noteSelection();
        positionViewAtIndex(currentIndex, GridView.Contain);
    }

    function moveGridDown(): void {
        if (count <= 0 || resumeSelection())
            return;
        claimSelection();

        let next = currentIndex + columns;
        if (next >= count)
            next = currentIndex % columns;

        currentIndex = Math.min(next, count - 1);
        noteSelection();
        positionViewAtIndex(currentIndex, GridView.Contain);
    }

    // Content.qml usa estas para Tab / Ctrl+J / Ctrl+K.
    function incrementCurrentIndex(): void {
        moveGridRight();
    }

    function decrementCurrentIndex(): void {
        moveGridLeft();
    }

    // The pointer chose it.
    function point(index: int): void {
        currentIndex = index;
        noteSelection();
    }

    function toggleFavourite(entry): void {
        if (!entry)
            return;

        const apps = CortetsuConfig.favouriteApps;
        const id = entry.id;

        if (apps.includes(id))
            CortetsuConfig.setFavouriteApps(apps.filter(a => a !== id));
        else if (!Strings.testRegexList(apps, id))
            CortetsuConfig.setFavouriteApps([...apps, id]);
    }

    // File search runs in its own owner; it hears every edit and acts only
    // on ">files texto".
    Connections {
        target: root.search
        function onTextChanged(): void {
            Actions.armed = "";
            root.updateProbes();
        }
    }
    onCurrentIndexChanged: Actions.armed = ""
    // What opening the selected project would do, said on its row.
    onCurrentItemChanged: considerProject()
    onCountChanged: considerProject()
    function considerProject(): void {
        if (state === "proy")
            Projects.consider(currentItem?.modelData?.id ?? "");
    }
    // A switched-off provider hears an empty query: its program never starts.
    readonly property var providersOff: CortetsuConfig.launcherProvidersOff
    onProvidersOffChanged: updateProbes()
    function updateProbes(): void {
        Files.update(Providers.on(providersOff, "files") ? search.text : "");
        Projects.update(Providers.on(providersOff, "files") ? search.text : "");
        TmuxSessions.update(Providers.on(providersOff, "windows") ? search.text : "");
        Calc.update(Providers.on(providersOff, "calc") ? search.text : "");
    }

    // wl-copy by argv (no shell), then the launcher closes.
    function copyAndClose(value: string): void {
        Quickshell.execDetached(["wl-copy", "--", value]);
        root.screenState.launcher = false;
    }

    // The one secondary action of a result (Mayús+Intro): { label, run },
    // or null when the selection has none.
    readonly property var secondary: {
        const item = currentItem?.modelData;
        if (item === undefined || item === null)
            return null;
        const copy = (label, text) => ({ label, run: () => {
            Quickshell.clipboardText = text;
            root.screenState.launcher = false;
        } });
        switch (state) {
        case "apps":
            return { label: Apps.newWindowAction(item).label, run: () => Apps.newWindowAction(item).run(root) };
        case "caso":
            return null;
        case "calc":
            if (calcHistoryShown)
                return copy(qsTr("Copiar resultado"), item.result);
            return Calc.expression ? { label: qsTr("Abrir en qalc"), run: () => currentItem.openTerminal() } : null;
        case "scheme":
            return copy(qsTr("Copiar nombre"), `${item.name} ${item.flavour}`);
        case "variant":
            return copy(qsTr("Copiar identificador"), item.variant);
        default:
            return item.secondary ? { label: item.secondary.label, run: () => item.secondary.run(root) }
                : copy(qsTr("Copiar nombre"), item.name);
        }
    }
    function runSecondary(): bool {
        const action = secondary;
        if (!action)
            return false;
        action.run();
        return true;
    }

    // Query the selection was last reset for. Moving it by hand claims it for
    // this query, so results that arrive later do not take Enter elsewhere.
    property string selectionQuery: ""
    function claimSelection(): void {
        selectionQuery = question();
    }
    // Another category or order asks for another list, as another text does.
    function question(): string {
        return [search.text, category, CortetsuConfig.launcherSort, classic].join("\n");
    }
    // What the selection is, not where: results that change under it (an
    // application uninstalled, an action renamed) must not leave Enter on the
    // row that took its place. Then nothing is selected, and the first arrow
    // starts from there.
    property string selectedKey: ""
    property int vacated: -1
    function keyOf(item: var): string {
        return String(item?.id ?? [item?.name, item?.flavour].filter(Boolean).join(" "));
    }
    function noteSelection(): void {
        selectedKey = keyOf(model.values[currentIndex]);
        vacated = -1;
    }
    function resumeSelection(): bool {
        if (currentIndex >= 0 || vacated < 0)
            return false;
        currentIndex = Math.min(vacated, count - 1);
        claimSelection();
        noteSelection();
        positionViewAtIndex(currentIndex, GridView.Contain);
        return true;
    }

    model: ScriptModel {
        // A rescan returns a new object for an entry it read again. Keyed by
        // id, the cell stays and only its data changes.
        objectProp: "id"
        values: root.resultsForText(root.search.text)

        // A new query selects the first result. A refresh of the same query
        // (a rescan, a hidden app) leaves the selection to the view, which
        // follows the selected application through row changes.
        onValuesChanged: {
            const refreshed = root.question() === root.selectionQuery;
            root.claimSelection();
            if (refreshed && root.selectedKey.length > 0 && root.count > 0) {
                const at = values.findIndex(item => root.keyOf(item) === root.selectedKey);
                if (at < 0 && root.vacated < 0)
                    root.vacated = Math.max(0, root.currentIndex);
                root.currentIndex = at;
                if (at >= 0)
                    root.vacated = -1;
                return;
            }
            root.currentIndex = root.count > 0 ? 0 : -1;
            root.selectedKey = root.keyOf(values[0]);
            root.vacated = -1;
        }
    }

    // Model and delegate/state always describe the SAME type of objects.
    state: requestedState

    onStateChanged: {
        if (state === "scheme" || state === "variant")
            Schemes.reload();

        currentIndex = count > 0 ? 0 : -1;
    }

    cellWidth: width / Math.max(1, columns)

    cellHeight: {
        if (calcHistoryShown)
            return root.classic ? 56 : 88;
        switch (state) {
        case "caso":
            return root.classic ? 56 : 88;
        case "actions":
        case "palette":
        case "files":
        case "proy":
        case "tmux":
            return root.classic ? 56 : 88;
        case "calc":
            return 118;
        case "emoji":
            return 88;
        case "scheme":
            return 154;
        case "variant":
            return 116;
        default:
            // The icon and two lines of name; a row in the list view.
            return root.classic ? 44 : root.listView ? 56 : 116;
        }
    }

    implicitWidth: 760
    implicitHeight: {
        if (count <= 0)
            return 0;

        const rows = Math.ceil(count / Math.max(1, columns));
        return Math.min(rows, visibleRows) * cellHeight;
    }

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationWraps: true

    // Cells are recycled when they leave the view or the results change.
    // The delegates keep no state of their own: every property is a binding
    // on modelData, GridView.isCurrentItem or the live list settings.
    reuseItems: true

    delegate: root.commandRows || root.state === "caso" || root.calcHistoryShown
        ? actionDelegate
        : root.state === "calc"
            ? calcDelegate
            : root.state === "emoji"
                ? emojiDelegate
                : root.state === "scheme"
                ? schemeDelegate
                : root.state === "variant"
                    ? variantDelegate
                    : appDelegate

    ScrollBar.vertical: ScrollBar {
    }

    function openAppMenu(app, x: real, y: real): void {
        if (!app)
            return;
        appMenu.entry = app;
        appMenu.appId = app.id;
        appMenu.appName = app.name;
        appMenu.appComment = app.comment || "";
        appMenu.details = [];
        if (!appLookup.running)
            appLookup.lookup(app.id);
        appMenu.popupAt(x, y);
    }

    // startup inventory: cortetsu:launcher-app-info (on demand)
    Process {
        id: appLookup
        property string desktopId: ""
        function lookup(id: string): void {
            desktopId = id;
            command = ["cortetsu-launcher-app-info", id];
            running = true;
        }
        stdout: StdioCollector { id: appInfo }
        onExited: code => {
            if (desktopId !== appMenu.appId) {
                if (appMenu.visible && appMenu.appId)
                    Qt.callLater(lookup, appMenu.appId);
            } else if (code === 0) {
                appMenu.details = appInfo.text.split("\n");
            }
        }
    }

    Components.CortetsuContextMenu {
        id: appMenu
        objectName: "launcherAppMenu"
        // Escape goes on to the window, which closes the launcher in one press.
        closePolicy: Popup.CloseOnPressOutside
        heading: appName
        subheading: appComment
        property var entry: null
        property string appId: ""
        property string appName: ""
        property string appComment: ""
        property var details: []
        readonly property string path: details[0] || ""
        readonly property string backend: details[1] || ""
        readonly property string packageId: details[2] || ""
        readonly property bool canUninstall: !!packageId && ["pacman", "user", "system", "steam", "shortcut"].includes(backend)
        readonly property bool lookedUp: details.length > 0

        Components.CortetsuMenuItem {
            text: qsTr("Abrir")
            iconName: "open_in_new"
            enabled: !!appMenu.entry
            onTriggered: {
                Apps.launch(appMenu.entry);
                root.screenState.launcher = false;
            }
        }
        Components.CortetsuMenuItem {
            readonly property bool isFavourite: CortetsuConfig.favouriteApps.includes(appMenu.appId)
            text: isFavourite ? qsTr("Quitar de favoritos") : qsTr("Añadir a favoritos")
            iconName: isFavourite ? "heart_minus" : "favorite"
            enabled: !!appMenu.entry
            onTriggered: root.toggleFavourite(appMenu.entry)
        }
        Components.CortetsuMenuItem {
            text: qsTr("Abrir carpeta del acceso directo")
            iconName: "folder_open"
            enabled: !!appMenu.path
            onTriggered: CortetsuProcessLauncher.openUri(appMenu.path.slice(0, appMenu.path.lastIndexOf("/")))
        }
        Components.CortetsuMenuItem {
            text: qsTr("Copiar identificador")
            iconName: "content_copy"
            onTriggered: Quickshell.clipboardText = appMenu.appId
        }
        Components.CortetsuMenuItem {
            text: qsTr("Propiedades")
            iconName: "info"
            onTriggered: appProperties.open()
        }
        MenuSeparator {
            contentItem: Components.CortetsuDivider {}
        }
        Components.CortetsuMenuItem {
            text: appMenu.backend === "shortcut" ? qsTr("Eliminar acceso directo…")
                : appMenu.backend === "steam" ? qsTr("Desinstalar desde Steam…")
                : appMenu.canUninstall ? qsTr("Desinstalar…")
                : !appMenu.lookedUp ? qsTr("Desinstalar (comprobando…)")
                : qsTr("Desinstalar: ningún paquete lo instala")
            iconName: appMenu.backend === "shortcut" ? "link_off" : "delete"
            danger: true
            enabled: appMenu.canUninstall
            onTriggered: {
                uninstallApp.title = appMenu.backend === "shortcut"
                    ? qsTr("Eliminar el acceso directo de %1").arg(appMenu.appName)
                    : qsTr("Desinstalar %1").arg(appMenu.appName);
                uninstallApp.packageId = appMenu.packageId;
                uninstallApp.backend = appMenu.backend;
                uninstallApp.open();
            }
        }
    }

    // They are drawn over the window, not inside the panel, and the window
    // outlives it: left open they would stay on the desktop.
    Connections {
        target: root.screenState
        function onLauncherChanged(): void {
            if (root.screenState.launcher)
                return;
            appMenu.close();
            appProperties.close();
            uninstallApp.close();
        }
    }

    LauncherAppDialog {
        id: appProperties
        title: appMenu.appName
        standardButtons: Dialog.Close
        contentItem: Label {
            color: CortetsuDesign.colorOnSurface
            text: [
                qsTr("Identificador: %1").arg(appMenu.appId),
                appMenu.appComment,
                appMenu.path,
                appMenu.packageId ? qsTr("Paquete: %1").arg(appMenu.packageId) : ""
            ].filter(Boolean).join("\n")
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
        }
    }

    LauncherAppDialog {
        id: uninstallApp
        property string packageId: ""
        property string backend: ""
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: Label {
            color: CortetsuDesign.colorOnSurface
            text: uninstallApp.backend === "shortcut"
                ? qsTr("El archivo %1 irá a la papelera; el programa al que apunta no se toca.").arg(uninstallApp.packageId)
                : uninstallApp.backend === "steam"
                ? qsTr("Steam pedirá confirmación para desinstalar el juego %1.").arg(uninstallApp.packageId)
                : qsTr("Se abrirá una terminal para revisar y confirmar la eliminación de %1. El gestor de paquetes mostrará los cambios antes de aplicarlos.").arg(uninstallApp.packageId)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        onAccepted: {
            if (backend === "shortcut") {
                Quickshell.execDetached(["gio", "trash", "--", packageId]);
            } else if (backend === "steam") {
                CortetsuProcessLauncher.openUri(`steam://uninstall/${packageId}`);
            } else {
                const command = backend === "pacman"
                    ? ["sudo", "pacman", "-R", "--", packageId]
                    : ["flatpak", "uninstall", backend === "user" ? "--user" : "--system", "--", packageId];
                CortetsuProcessLauncher.launchPersistent([
                    ...CortetsuConfig.terminalCommand,
                    `${Quickshell.shellDir}/assets/wrap_term_launch.sh`, ...command
                ], "", qsTr("Desinstalar aplicación"));
            }
            root.screenState.launcher = false;
        }
    }

    Component {
        id: appDelegate

        Item {
            id: app

            required property DesktopEntry modelData
            required property int index

            width: root.cellWidth
            height: root.cellHeight

            readonly property bool selected: GridView.isCurrentItem
            readonly property bool favourite:
                modelData &&
                Strings.testRegexList(
                    CortetsuConfig.favouriteApps,
                    modelData.id
                )

            CortetsuSurface {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radiusValue: CortetsuDesign.radiusLarge
                // Clásico is a plain list: only the selected row has a ground.
                baseColor: root.classic ? "transparent" : Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.74)
                outlined: !root.classic || app.selected
                active: app.selected
                activeColor: CortetsuDesign.colorSecondaryContainer
                focused: app.activeFocus
            }

            CortetsuStateLayer {
                id: appState

                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge

                onEntered: root.point(index)

                onClicked: {
                    Apps.launch(app.modelData);
                    root.screenState.launcher = false;
                }
            }

            IconImage {
                id: appIcon
                width: root.classic ? 26 : root.listView ? 34 : 52
                height: width
                x: root.listView ? 16 : (parent.width - width) / 2
                y: root.listView ? (parent.height - height) / 2 : 13

                source: Quickshell.iconPath(
                    app.modelData?.icon,
                    "application-x-executable"
                )
            }

            // A pinned app shows a marker in its corner.
            CortetsuIcon {
                visible: app.favourite
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: root.classic ? (parent.height - height) / 2 : CortetsuDesign.spacingStandard
                anchors.rightMargin: CortetsuDesign.spacingStandard
                text: "keep"
                iconSize: CortetsuTypography.labelMediumPx
                color: app.selected ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
                Accessible.ignored: true
            }

            CortetsuText {
                x: root.listView ? appIcon.x + appIcon.width + 12 : 9
                y: root.listView ? 0 : parent.height - height - 6
                width: parent.width - x - (root.listView ? 36 : 9)

                objectName: "appName"
                text: app.modelData?.name ?? ""
                font.pixelSize: root.listView ? CortetsuTypography.bodySmallPx : CortetsuTypography.labelSmallPx

                // A long name takes a second line before it is cut short; a
                // row keeps it on one.
                horizontalAlignment: root.listView ? Text.AlignLeft : Text.AlignHCenter
                verticalAlignment: root.listView ? Text.AlignVCenter : Text.AlignTop
                height: root.listView ? parent.height : Math.ceil(font.pixelSize * 2.6)
                wrapMode: root.listView ? Text.NoWrap : Text.WordWrap
                elide: Text.ElideRight
                maximumLineCount: root.listView ? 1 : 2
            }

            // One MouseArea owns both buttons so the state layer cannot intercept the menu click.
            MouseArea {
                id: appMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor

                onEntered: root.point(index)

                onClicked: event => {
                    root.point(index);

                    if (event.button === Qt.RightButton) {
                        const point = appMouse.mapToItem(root, event.x, event.y);
                        root.openAppMenu(app.modelData, point.x, point.y);
                        event.accepted = true;
                        return;
                    }

                    Apps.launch(app.modelData);
                    root.screenState.launcher = false;
                    event.accepted = true;
                }
            }
        }
    }

    Component {
        id: actionDelegate

        Item {
            id: action

            required property var modelData
            required property int index

            width: root.cellWidth
            height: root.cellHeight

            readonly property bool selected: GridView.isCurrentItem

            CortetsuSurface {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge
                color: action.selected
                    ? CortetsuDesign.colorSecondaryContainer
                    : "transparent"
                // Premium sobria: a cell has an edge only while it is the selection.
                outlined: action.selected
            }

            CortetsuStateLayer {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge

                onEntered: root.point(index)
                onClicked: {
                    if (typeof action.modelData?.onClicked === "function")
                        action.modelData.onClicked(root);
                }
            }

            CortetsuIcon {
                id: actionIcon

                anchors.left: parent.left
                anchors.leftMargin: CortetsuDesign.spacingComfortable
                anchors.verticalCenter: parent.verticalCenter

                text: action.modelData?.icon ?? "help_outline"
                color: action.modelData?.disabled
                    ? CortetsuDesign.colorOutline
                    : action.modelData?.dangerous
                    ? CortetsuDesign.colorVermillion
                    : CortetsuDesign.colorOnSurfaceVariant

                iconSize: CortetsuTypography.iconLargePx * 1.3
            }

            Column {
                anchors.left: actionIcon.right
                anchors.right: parent.right
                anchors.leftMargin: CortetsuDesign.spacingStandard
                anchors.rightMargin: CortetsuDesign.spacingStandard
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                CortetsuText {
                    width: parent.width
                    text: action.modelData?.name ?? ""
                    color: action.modelData?.disabled ? CortetsuDesign.colorOnSurfaceVariant : CortetsuDesign.colorOnSurface
                    font.pixelSize: CortetsuTypography.bodyPx
                    elide: Text.ElideRight
                }

                CortetsuText {
                    width: parent.width
                    text: action.modelData?.desc ?? ""
                    font.pixelSize: CortetsuTypography.labelSmallPx
                    color: CortetsuDesign.colorOutline
                    elide: Text.ElideRight
                }
            }
        }
    }

    Component {
        id: calcDelegate

        Item {
            id: calc

            required property var modelData
            required property int index

            width: root.cellWidth
            height: root.cellHeight

            readonly property string math: Calc.expression

            function openTerminal(): void {
                CortetsuProcessLauncher.launchPersistent([
                    ...CortetsuConfig.terminalCommand,
                    "qalc",
                    "-i",
                    calc.math
                ], "", "qalc");
                root.screenState.launcher = false;
            }

            function onClicked(): void {
                if (calc.math.length > 0 && (!Calc.result || Calc.failed))
                    return;
                if (calc.math.length > 0) {
                    // Before closing: the launcher's close clears the expression.
                    Calc.remember();
                    root.copyAndClose(Calc.result);
                    return;
                }

                root.screenState.launcher = false;
            }

            CortetsuStateLayer {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge

                onEntered: root.point(index)
                onClicked: calc.onClicked()
            }

            CortetsuIcon {
                id: calcIcon

                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter

                text: "function"
                iconSize: CortetsuTypography.iconLargePx
            }

            Column {
                anchors.left: calcIcon.right
                anchors.right: openCalc.left
                anchors.leftMargin: CortetsuDesign.spacingComfortable
                anchors.rightMargin: CortetsuDesign.spacingComfortable
                anchors.verticalCenter: parent.verticalCenter

                CortetsuText {
                    width: parent.width

                    text: calc.math.length > 0
                        ? (Calc.result || qsTr("Calculando…"))
                        : qsTr("Escribe una expresión para calcular")

                    color: Calc.failed || text.includes("error: ") ||
                        text.includes("warning: ")
                        ? CortetsuDesign.colorVermillion
                        : calc.math
                            ? CortetsuDesign.colorOnSurface
                            : CortetsuDesign.colorOnSurfaceVariant

                    font.pixelSize: CortetsuTypography.bodyPx
                    elide: Text.ElideLeft
                }

                CortetsuText {
                    width: parent.width
                    text: qsTr("Enter: copiar resultado")
                    color: CortetsuDesign.colorOutline
                    font.pixelSize: CortetsuTypography.labelSmallPx
                }
            }

            CortetsuSurface {
                id: openCalc

                anchors.right: parent.right
                anchors.rightMargin: CortetsuDesign.spacingComfortable
                anchors.verticalCenter: parent.verticalCenter

                visible: calc.math.length > 0

                implicitWidth: 46
                implicitHeight: 46
                radius: CortetsuDesign.radiusLarge
                color: CortetsuDesign.colorPrimaryContainer

                CortetsuStateLayer {
                    radius: parent.radius

                    onClicked: calc.openTerminal()
                }

                CortetsuIcon {
                    anchors.centerIn: parent
                    text: "open_in_new"
                iconSize: CortetsuTypography.iconMediumPx
                }
            }
        }
    }

    Component {
        id: emojiDelegate

        Item {
            id: emoji

            required property var modelData
            required property int index

            width: root.cellWidth
            height: root.cellHeight

            readonly property bool selected: GridView.isCurrentItem

            CortetsuSurface {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge
                color: emoji.selected
                    ? CortetsuDesign.colorSecondaryContainer
                    : "transparent"
                // Premium sobria: a cell has an edge only while it is the selection.
                outlined: emoji.selected
            }

            CortetsuStateLayer {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge

                onEntered: root.point(index)
                onClicked: emoji.modelData?.onClicked(root)
            }

            // Kaomoji and glyph runs are wider than one emoji: they shrink
            // to the cell instead of spilling into the next one.
            CortetsuText {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: CortetsuDesign.spacingCompact
                anchors.rightMargin: CortetsuDesign.spacingCompact
                anchors.topMargin: CortetsuDesign.spacingStandard
                height: 42

                text: emoji.modelData?.glyph ?? ""
                font.pixelSize: 34
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 12
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                maximumLineCount: 1
            }

            CortetsuText {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: CortetsuDesign.spacingCompact
                anchors.rightMargin: CortetsuDesign.spacingCompact
                anchors.bottomMargin: CortetsuDesign.spacingCompact

                text: emoji.modelData?.name ?? ""
                color: CortetsuDesign.colorOutline
                font.pixelSize: CortetsuTypography.labelSmallPx
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }

    Component {
        id: schemeDelegate

        Item {
            id: scheme

            required property var modelData
            required property int index

            width: root.cellWidth
            height: root.cellHeight

            readonly property bool selected: GridView.isCurrentItem
            readonly property bool current:
                `${modelData?.name} ${modelData?.flavour}` === Schemes.currentScheme

            readonly property var previewSwatches: [
                modelData?.colours?.surface,
                modelData?.colours?.primary,
                modelData?.colours?.secondary,
                modelData?.colours?.tertiary,
                modelData?.colours?.error,
                modelData?.colours?.onSurface
            ]

            readonly property bool previewLight: {
                const raw = String(modelData?.colours?.surface ?? "").replace("#", "");
                if (raw.length !== 6)
                    return false;
                const r = parseInt(raw.slice(0, 2), 16);
                const g = parseInt(raw.slice(2, 4), 16);
                const b = parseInt(raw.slice(4, 6), 16);
                return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255 > 0.56;
            }

            CortetsuSurface {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge
                color: scheme.selected
                    ? CortetsuDesign.colorSecondaryContainer
                    : CortetsuDesign.colorSurface
                border.width: scheme.current ? 1 : 0
                border.color: CortetsuDesign.colorPrimary
            }

            CortetsuStateLayer {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge
                onEntered: root.point(index)
                onClicked: scheme.modelData?.onClicked(root)
            }

            Row {
                id: swatches
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: CortetsuDesign.spacingComfortable
                anchors.rightMargin: CortetsuDesign.spacingComfortable
                anchors.topMargin: CortetsuDesign.spacingComfortable
                spacing: CortetsuDesign.spacingCompact

                Repeater {
                    model: scheme.previewSwatches

                    delegate: Rectangle {
                        required property var modelData
                        width: Math.max(15, (swatches.width - 30) / 6)
                        height: 24
                        radius: CortetsuDesign.radiusSmall
                        color: modelData
                            ? `#${modelData}`
                            : CortetsuDesign.colorSurfaceHigh
                        border.width: 1
                        border.color: Qt.alpha(CortetsuDesign.colorOutline, 0.34)
                    }
                }
            }

            CortetsuText {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: swatches.bottom
                anchors.topMargin: CortetsuDesign.spacingStandard
                anchors.leftMargin: CortetsuDesign.spacingComfortable
                anchors.rightMargin: CortetsuDesign.spacingComfortable

                text: scheme.modelData?.name ?? ""
                    font.pixelSize: CortetsuTypography.bodyPx
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            CortetsuText {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 102
                anchors.leftMargin: CortetsuDesign.spacingStandard
                anchors.rightMargin: CortetsuDesign.spacingStandard

                        text: `${scheme.modelData?.flavour ?? "predeterminado"} · ${scheme.previewLight ? qsTr("Claro") : qsTr("Oscuro")}`
                color: CortetsuDesign.colorOnSurfaceVariant
                    font.pixelSize: CortetsuTypography.labelSmallPx
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            CortetsuIcon {
                visible: scheme.current
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: CortetsuDesign.spacingCompact
                anchors.rightMargin: CortetsuDesign.spacingStandard
                text: "check_circle"
                color: CortetsuDesign.colorPrimary
                iconSize: CortetsuTypography.iconSmallPx
            }
        }
    }

    Component {
        id: variantDelegate

        Item {
            id: variant

            required property var modelData
            required property int index

            width: root.cellWidth
            height: root.cellHeight

            readonly property bool selected: GridView.isCurrentItem

            CortetsuSurface {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge
                color: variant.selected
                    ? CortetsuDesign.colorSecondaryContainer
                    : "transparent"
                // Premium sobria: a cell has an edge only while it is the selection.
                outlined: variant.selected
            }

            CortetsuStateLayer {
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingUnit
                radius: CortetsuDesign.radiusLarge

                onEntered: root.point(index)
                onClicked: variant.modelData?.onClicked(root)
            }

            CortetsuIcon {
                id: variantIcon

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: CortetsuDesign.spacingStandard

                text: variant.modelData?.icon ?? ""
                iconSize: CortetsuTypography.iconLargePx
            }

            CortetsuText {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: variantIcon.bottom
                anchors.topMargin: CortetsuDesign.spacingUnit
                anchors.leftMargin: CortetsuDesign.spacingCompact
                anchors.rightMargin: CortetsuDesign.spacingCompact

                text: variant.modelData?.name ?? ""
                    font.pixelSize: CortetsuTypography.labelSmallPx
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            CortetsuText {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: CortetsuDesign.spacingCompact
                anchors.leftMargin: CortetsuDesign.spacingCompact
                anchors.rightMargin: CortetsuDesign.spacingCompact

                text: variant.modelData?.description ?? ""
                color: CortetsuDesign.colorOutline
                font.pixelSize: CortetsuTypography.labelSmallPx
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            CortetsuIcon {
                visible:
                    variant.modelData?.variant ===
                    Schemes.currentVariant

                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: CortetsuDesign.spacingCompact
                anchors.rightMargin: CortetsuDesign.spacingCompact

                text: "check"
                color: CortetsuDesign.colorPrimary
            }
        }
    }

}
