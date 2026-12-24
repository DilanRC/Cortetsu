pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "../../components"
import "../../theme"
import ".."
import "../CortetsuTypography.js" as CortetsuTypography
import "FileChooserLogic.js" as Logic

// The portal file chooser (cortetsu-file-chooser, desktop-runtime-rs/src/
// file_chooser.rs; contract in docs/FILE_CHOOSER.md). `request` is the line
// the helper sends; `finished` carries what goes back in `done`:
// { accept, paths, filter, choices }. The dialog never touches the socket.
//
// Keyboard: type to jump to a name, "/" or "~" or Ctrl+L to type a path,
// arrows move, Enter opens a folder or accepts, Backspace goes up, Space
// toggles in a multiple selection, Ctrl+H shows hidden files, Tab walks
// places, list, name, filter, choices and buttons, Escape cancels.
CortetsuPopupSurface {
    id: root

    property var request: ({})
    property string home: Quickshell.env("HOME")
    property string dataHome: Quickshell.env("XDG_DATA_HOME") || `${home}/.local/share`
    property string configHome: Quickshell.env("XDG_CONFIG_HOME") || `${home}/.config`
    property string mountsPath: "/proc/self/mounts"
    property string mimeGlobsPath: "/usr/share/mime/globs2"
    signal finished(var answer)

    readonly property string method: request.method ?? "open"
    readonly property bool saving: method === "save"
    readonly property bool savingMany: method === "saveFiles"
    readonly property bool dirOnly: savingMany || !!request.directory
    readonly property bool multiple: method === "open" && !!request.multiple
    readonly property var filters: request.filters ?? []
    readonly property var choices: request.choices ?? []
    readonly property var files: request.files ?? []

    property string folder: ""
    property bool recent: false
    property bool showHidden: false
    property int filterIndex: -1
    property var choiceValues: ({})
    property var selected: ({})
    property string search: ""
    property bool pathEditing: false
    property string notice: ""
    property string confirmPath: ""
    property string selectAfterLoad: ""
    property bool startFolderChecked: false
    property var mimeMap: ({})
    property var places: []
    property var recentEntries: []
    // "loading" | "ready" | "denied" | "missing"
    property string access: "loading"
    property int cursor: fileList.currentIndex
    readonly property int count: recent ? recentModel.count : folderModel.count
    readonly property var activeFilter: filters[filterIndex] ?? null
    readonly property bool needsMime: filters.some(f => (f.patterns ?? []).some(p => p.kind === "mime"))
    readonly property bool mimeMissing: needsMime && Object.keys(mimeMap).length === 0
    readonly property var globs: activeFilter && !mimeMissing ? Logic.filterGlobs(activeFilter, mimeMap) : []
    readonly property var current: root.entry(root.cursor)
    readonly property int selectedCount: Object.keys(selected).length
    readonly property bool canAccept: confirmPath.length === 0 && (savingMany || dirOnly || (saving
        ? nameField.text.length > 0 : selectedCount > 0 || (!!current && !current.isDir)))
    readonly property string title: request.title || (saving ? qsTr("Guardar como") : savingMany ? qsTr("Guardar en")
        : dirOnly ? qsTr("Elegir carpeta") : qsTr("Abrir archivo"))
    readonly property string acceptLabel: request.acceptLabel
        || (saving ? qsTr("Guardar") : savingMany ? qsTr("Guardar aquí") : dirOnly ? qsTr("Elegir") : qsTr("Abrir"))
    readonly property bool wide: width >= 860
    readonly property bool narrow: width < 640
    readonly property var ring: root.focusRing()

    implicitWidth: 940
    implicitHeight: 640
    radiusValue: CortetsuDesign.radiusSurface

    // --- state ---------------------------------------------------------------

    onRequestChanged: root.begin()

    function begin(): void {
        root.selected = ({});
        root.notice = "";
        root.confirmPath = "";
        root.search = "";
        root.pathEditing = false;
        root.recent = false;
        root.startFolderChecked = false;
        // Read the request itself: the bindings derived from it may not have
        // been re-evaluated yet when this runs from onRequestChanged.
        const wanted = request.currentFilter ?? -1;
        const filterCount = (request.filters ?? []).length;
        root.filterIndex = wanted >= 0 && wanted < filterCount ? wanted : filterCount > 0 ? 0 : -1;
        const values = {};
        for (const choice of request.choices ?? [])
            values[choice.id] = choice.initial;
        root.choiceValues = values;
        const file = request.currentFile ?? "";
        root.folder = Logic.normalize(request.currentFolder || (file ? Logic.parentOf(file) : root.home));
        nameField.text = request.currentName || (file ? Logic.baseName(file) : "");
        root.checkAccess();
        Qt.callLater(root.refocus);
    }

    function refocus(): void {
        if (root.confirmPath.length > 0) {
            keepButton.forceActiveFocus();
        } else if (root.saving) {
            nameField.forceActiveFocus();
            nameField.select(0, Logic.stemEnd(nameField.text));
        } else {
            fileList.forceActiveFocus();
        }
    }

    function entry(i: int): var {
        if (i < 0 || i >= root.count)
            return null;
        if (root.recent) {
            const r = recentModel.get(i);
            return { name: r.fileName, path: r.filePath, isDir: false };
        }
        return { name: folderModel.get(i, "fileName"), path: folderModel.get(i, "filePath"),
            isDir: folderModel.get(i, "fileIsDir") };
    }

    function go(path: string): void {
        root.selectAfterLoad = Logic.baseName(root.folder);
        root.recent = false;
        root.folder = Logic.normalize(path);
        root.selected = ({});
        root.search = "";
        root.notice = "";
        root.checkAccess();
    }

    function goUp(): void {
        if (root.recent)
            return;
        if (root.folder !== "/")
            root.go(Logic.parentOf(root.folder));
    }

    function showRecent(): void {
        root.recent = true;
        root.selected = ({});
        root.notice = "";
        root.rebuildRecent();
        fileList.currentIndex = root.count > 0 ? 0 : -1;
    }

    function rebuildRecent(): void {
        recentModel.clear();
        for (const item of root.recentEntries) {
            const name = Logic.baseName(item.path);
            if (root.globs.length > 0 && !Logic.matchesGlobs(name, root.globs))
                continue;
            recentModel.append({ fileName: name, filePath: item.path, fileIsDir: false, fileSize: -1, fileModified: item.modified });
        }
    }

    onGlobsChanged: if (root.recent) root.rebuildRecent()
    onRecentEntriesChanged: if (root.recent) root.rebuildRecent()

    // Runs `test` with the arguments; callback(true) when it succeeds.
    function probe(args: var, done: var): void {
        const proc = probeProcess.createObject(root, { command: ["test", ...args] });
        proc.exited.connect(code => { done(code === 0); proc.destroy(); });
        proc.running = true;
    }

    function checkAccess(): void {
        const folder = root.folder;
        root.access = "loading";
        root.probe(["-d", folder, "-a", "-r", folder, "-a", "-x", folder], ok => {
            if (folder !== root.folder)
                return;
            if (ok) {
                root.access = "ready";
                root.startFolderChecked = true;
                return;
            }
            root.probe(["-e", folder], exists => {
                if (folder !== root.folder)
                    return;
                if (!exists && !root.startFolderChecked) {
                    // The app's suggested folder is gone: start at home.
                    root.startFolderChecked = true;
                    root.folder = Logic.normalize(root.home);
                    root.checkAccess();
                    return;
                }
                root.access = exists ? "denied" : "missing";
            });
        });
    }

    function placeCursor(): void {
        if (root.recent || root.access !== "ready")
            return;
        let at = 0;
        if (root.selectAfterLoad.length > 0) {
            for (let i = 0; i < folderModel.count; i++) {
                if (folderModel.get(i, "fileName") === root.selectAfterLoad) {
                    at = i;
                    break;
                }
            }
            root.selectAfterLoad = "";
        }
        fileList.currentIndex = folderModel.count > 0 ? at : -1;
        fileList.positionViewAtIndex(Math.max(0, at), ListView.Contain);
    }

    // --- actions -------------------------------------------------------------

    function toggle(path: string): void {
        const next = Object.assign({}, root.selected);
        if (next[path])
            delete next[path];
        else
            next[path] = true;
        root.selected = next;
    }

    function select(path: string, on: bool): void {
        if (!!root.selected[path] !== on)
            root.toggle(path);
    }

    function activate(i: int): void {
        const e = root.entry(i);
        if (!e)
            return;
        fileList.currentIndex = i;
        if (e.isDir)
            root.go(e.path);
        else if (root.saving) {
            nameField.text = e.name;
            nameField.forceActiveFocus();
            nameField.select(0, Logic.stemEnd(e.name));
        } else if (!root.dirOnly) {
            root.acceptOpen();
        }
    }

    function picked(paths: var): void {
        root.finished({
            accept: true,
            paths,
            filter: root.filterIndex >= 0 ? root.filterIndex : undefined,
            choices: root.choiceValues
        });
    }

    function cancel(): void {
        root.finished({ accept: false });
    }

    function accept(): void {
        if (!root.canAccept)
            return;
        if (root.savingMany)
            root.picked([root.folder]);
        else if (root.saving)
            root.acceptSave();
        else
            root.acceptOpen();
    }

    function acceptOpen(): void {
        let paths = Object.keys(root.selected);
        if (paths.length === 0 && root.dirOnly)
            paths = [root.folder];
        else if (paths.length === 0 && root.current && !root.current.isDir)
            paths = [root.current.path];
        if (paths.length === 0) {
            root.notice = qsTr("Elige un archivo.");
            return;
        }
        if (!root.recent) {
            root.picked(paths);
            return;
        }
        // A recent entry may have been deleted since it was used.
        const check = i => i >= paths.length ? root.picked(paths)
            : root.probe(["-f", paths[i]], ok => ok ? check(i + 1) : root.missing(paths[i]));
        check(0);
    }

    function missing(path: string): void {
        root.notice = qsTr("«%1» ya no existe.").arg(Logic.baseName(path));
    }

    function acceptSave(): void {
        const name = nameField.text;
        if (!Logic.validName(name)) {
            root.notice = qsTr("El nombre no es válido: no puede estar vacío ni contener «/».");
            return;
        }
        const target = Logic.joinPath(root.folder, name);
        root.probe(["-d", target], isDir => {
            if (isDir) {
                root.go(target);
                nameField.text = "";
                return;
            }
            root.probe(["-e", target], exists => {
                if (exists) {
                    root.confirmPath = target;
                    Qt.callLater(root.refocus);
                } else {
                    root.picked([target]);
                }
            });
        });
    }

    function openPath(initial: string): void {
        root.pathEditing = true;
        pathField.text = initial.length > 0 ? initial : (root.recent ? root.home : root.folder) + "/";
        pathField.forceActiveFocus();
        pathField.cursorPosition = pathField.text.length;
    }

    function commitPath(): void {
        const target = Logic.resolveInput(pathField.text, root.home, root.folder);
        root.probe(["-d", target], isDir => {
            if (isDir) {
                root.pathEditing = false;
                root.go(target);
                fileList.forceActiveFocus();
                return;
            }
            root.probe(["-e", target], exists => {
                const parent = Logic.parentOf(target);
                if (exists && !root.dirOnly && !root.saving) {
                    root.pathEditing = false;
                    root.picked([target]);
                } else if (root.saving) {
                    root.probe(["-d", parent], parentIsDir => {
                        if (!parentIsDir) {
                            root.notice = qsTr("La carpeta no existe.");
                            return;
                        }
                        root.pathEditing = false;
                        root.go(parent);
                        nameField.text = Logic.baseName(target);
                        root.refocus();
                    });
                } else {
                    root.notice = qsTr("No existe: %1").arg(Logic.baseName(target));
                }
            });
        });
    }

    function typeAhead(text: string): void {
        root.search += text;
        searchTimer.restart();
        const names = [];
        for (let i = 0; i < root.count; i++)
            names.push(root.entry(i).name);
        const from = root.search.length === 1 ? root.cursor + 1 : root.cursor;
        const hit = Logic.typeAhead(names, root.search, Math.max(0, from));
        if (hit >= 0)
            fileList.currentIndex = hit;
    }

    function move(to: int, extend: bool): void {
        if (root.count === 0)
            return;
        const target = Math.max(0, Math.min(root.count - 1, to));
        if (extend && root.multiple) {
            for (let i = Math.min(root.cursor, target); i <= Math.max(root.cursor, target); i++) {
                const e = root.entry(i);
                if (e && !e.isDir)
                    root.select(e.path, true);
            }
        }
        fileList.currentIndex = target;
    }

    function listKey(event: var): void {
        const page = Math.max(1, Math.floor(fileList.height / CortetsuDesign.rowHeight) - 1);
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
        event.accepted = true;
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_A && root.multiple) {
            for (let i = 0; i < root.count; i++) {
                const e = root.entry(i);
                if (e && (root.dirOnly ? e.isDir : !e.isDir))
                    root.select(e.path, true);
            }
        } else if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) {
            if (event.key === Qt.Key_Up && (event.modifiers & Qt.AltModifier))
                root.goUp();
            else
                event.accepted = false;
        } else if (event.key === Qt.Key_Down) {
            root.move(root.cursor + 1, shift);
        } else if (event.key === Qt.Key_Up) {
            root.move(root.cursor - 1, shift);
        } else if (event.key === Qt.Key_PageDown) {
            root.move(root.cursor + page, shift);
        } else if (event.key === Qt.Key_PageUp) {
            root.move(root.cursor - page, shift);
        } else if (event.key === Qt.Key_Home) {
            root.move(0, shift);
        } else if (event.key === Qt.Key_End) {
            root.move(root.count - 1, shift);
        } else if (event.key === Qt.Key_Backspace) {
            if (root.search.length > 0)
                root.search = root.search.slice(0, -1);
            else
                root.goUp();
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.search = "";
            const e = root.entry(root.cursor);
            if (e && !e.isDir && root.multiple && Object.keys(root.selected).length === 0)
                root.select(e.path, true);
            root.activate(root.cursor);
        } else if (event.key === Qt.Key_Space && root.search.length === 0) {
            const e = root.entry(root.cursor);
            if (e && root.multiple && (root.dirOnly ? e.isDir : !e.isDir))
                root.toggle(e.path);
        } else if (event.text.length === 1 && event.text >= " ") {
            if (root.search.length === 0 && (event.text === "/" || event.text === "~"))
                root.openPath(event.text);
            else
                root.typeAhead(event.text);
        } else {
            event.accepted = false;
        }
    }

    // --- focus ---------------------------------------------------------------

    function focusRing(): var {
        if (root.confirmPath.length > 0)
            return [keepButton, replaceButton];
        const ring = [];
        if (!root.narrow)
            ring.push(placesList);
        ring.push(fileList);
        if (root.pathEditing)
            ring.push(pathField);
        if (root.saving)
            ring.push(nameField);
        if (root.filters.length > 1)
            ring.push(filterCycle);
        for (let i = 0; i < choiceRepeater.count; i++) {
            const row = choiceRepeater.itemAt(i);
            if (row)
                ring.push(row.control);
        }
        ring.push(cancelButton, acceptButton);
        return ring.filter(item => item.visible && item.enabled);
    }

    function walk(step: int): void {
        const ring = root.focusRing();
        const at = ring.findIndex(item => item.activeFocus);
        const next = ring[(at + step + ring.length) % ring.length];
        if (next)
            next.forceActiveFocus();
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            root.walk(event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1);
        } else if (event.key === Qt.Key_Escape) {
            if (root.confirmPath.length > 0) {
                root.confirmPath = "";
                root.refocus();
            } else if (root.pathEditing) {
                root.pathEditing = false;
                fileList.forceActiveFocus();
            } else if (root.search.length > 0) {
                root.search = "";
            } else {
                root.cancel();
            }
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_L) {
            root.openPath("");
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_H) {
            root.showHidden = !root.showHidden;
        } else {
            return;
        }
        event.accepted = true;
    }

    Timer {
        id: searchTimer
        interval: 1200
        onTriggered: root.search = ""
    }

    // --- data ----------------------------------------------------------------

    Component {
        id: probeProcess
        Process {}
    }

    FolderListModel {
        id: folderModel
        folder: Logic.toUrl(root.folder)
        showDirs: true
        showFiles: !root.dirOnly
        showDirsFirst: true
        showHidden: root.showHidden
        showDotAndDotDot: false
        caseSensitive: false
        sortCaseSensitive: false
        sortField: FolderListModel.Name
        nameFilters: root.globs.length > 0 ? root.globs : ["*"]
        onStatusChanged: if (status === FolderListModel.Ready) Qt.callLater(root.placeCursor)
        onCountChanged: if (status === FolderListModel.Ready && root.cursor >= count) Qt.callLater(root.placeCursor)
    }

    ListModel { id: recentModel }

    FileView {
        path: `${root.configHome}/user-dirs.dirs`
        printErrors: false
        onLoaded: root.places = root.buildPlaces(text())
        onLoadFailed: root.places = root.buildPlaces("")
    }
    FileView {
        path: root.mountsPath
        printErrors: false
        onLoaded: root.mounts = Logic.mountPlaces(text())
    }
    FileView {
        path: `${root.dataHome}/recently-used.xbel`
        printErrors: false
        onLoaded: root.recentEntries = Logic.parseRecent(text(), 50)
    }
    FileView {
        path: root.needsMime ? root.mimeGlobsPath : ""
        printErrors: false
        onLoaded: root.mimeMap = Logic.parseMimeGlobs(text())
    }

    property var mounts: []
    onMountsChanged: root.places = root.buildPlaces(root.placesText)
    property string placesText: ""

    function buildPlaces(text: string): var {
        root.placesText = text;
        const list = Logic.userPlaces(text, root.home).map(p => Object.assign({ kind: "folder" }, p));
        if (!root.dirOnly)
            list.splice(1, 0, { kind: "recent", label: qsTr("Recientes"), icon: "schedule", path: "" });
        return list.concat(root.mounts.map(p => Object.assign({ kind: "folder" }, p)));
    }

    // --- layout --------------------------------------------------------------

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingComfortable
        spacing: CortetsuDesign.spacingStandard

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingStandard
            CortetsuIcon {
                text: root.saving || root.savingMany ? "save" : root.dirOnly ? "folder_open" : "file_open"
                color: CortetsuDesign.colorPrimary
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                CortetsuText {
                    objectName: "heading"
                    Layout.fillWidth: true
                    text: root.title
                    textSize: CortetsuTypography.titleMediumPx
                    color: CortetsuDesign.colorOnSurface
                    elide: Text.ElideRight
                }
                CortetsuText {
                    objectName: "caller"
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.request.appId ?? ""
                    textSize: CortetsuDesign.labelSmallPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideMiddle
                }
            }
        }

        // Location: up, where you are (or the path being typed), hidden files.
        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingCompact

            CortetsuButton {
                objectName: "up"
                Keys.forwardTo: [root]
                compact: true
                icon: "arrow_upward"
                tooltipText: qsTr("Carpeta superior (Retroceso)")
                disabled: root.recent || root.folder === "/"
                onClicked: { root.goUp(); fileList.forceActiveFocus(); }
            }
            Item {
                Layout.fillWidth: true
                implicitHeight: CortetsuDesign.controlHeight

                CortetsuText {
                    objectName: "location"
                    anchors.fill: parent
                    visible: !root.pathEditing
                    verticalAlignment: Text.AlignVCenter
                    text: root.search.length > 0 ? qsTr("Buscar: %1").arg(root.search)
                        : root.recent ? qsTr("Recientes") : root.folder
                    textSize: CortetsuDesign.bodySmallPx
                    color: root.search.length > 0 ? CortetsuDesign.colorPrimary : CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideMiddle
                    Accessible.name: qsTr("Ubicación: %1").arg(text)
                    Accessible.role: Accessible.StaticText
                }
                TextField {
                    id: pathField
                    objectName: "pathField"
                    anchors.fill: parent
                    visible: root.pathEditing
                    font.family: CortetsuDesign.fontUi
                    color: CortetsuDesign.colorOnSurface
                    placeholderText: qsTr("Escribe una ruta")
                    placeholderTextColor: CortetsuDesign.colorOnSurfaceVariant
                    selectByMouse: true
                    Accessible.name: qsTr("Ruta")
                    background: CortetsuSurface {
                        radiusValue: CortetsuDesign.radiusSmall
                        baseColor: CortetsuDesign.colorSurfaceGlassStrong
                        focused: pathField.activeFocus
                    }
                    Keys.onReturnPressed: root.commitPath()
                    Keys.onEnterPressed: root.commitPath()
                }
            }
            CortetsuButton {
                objectName: "pathButton"
                Keys.forwardTo: [root]
                compact: true
                icon: "edit_location"
                tooltipText: qsTr("Escribir una ruta (Ctrl+L)")
                onClicked: root.openPath("")
            }
            CortetsuButton {
                objectName: "hiddenButton"
                Keys.forwardTo: [root]
                compact: true
                icon: root.showHidden ? "visibility" : "visibility_off"
                active: root.showHidden
                tooltipText: qsTr("Archivos ocultos (Ctrl+H)")
                onClicked: root.showHidden = !root.showHidden
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: CortetsuDesign.spacingStandard

            // Places.
            ListView {
                id: placesList
                objectName: "places"
                visible: !root.narrow
                Layout.preferredWidth: root.wide ? 188 : 148
                Layout.fillHeight: true
                clip: true
                model: root.places
                activeFocusOnTab: false
                currentIndex: 0
                spacing: CortetsuDesign.spacingUnit
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Lugares")
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Down)
                        currentIndex = Math.min(count - 1, currentIndex + 1);
                    else if (event.key === Qt.Key_Up)
                        currentIndex = Math.max(0, currentIndex - 1);
                    else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Right].includes(event.key))
                        root.openPlace(root.places[currentIndex]);
                    else
                        return;
                    event.accepted = true;
                }
                delegate: Item {
                    id: place
                    required property var modelData
                    required property int index
                    readonly property bool here: modelData.kind === "recent" ? root.recent : !root.recent && root.folder === modelData.path
                    width: ListView.view.width
                    height: CortetsuDesign.tabHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.label
                    Accessible.selected: here
                    CortetsuSurface {
                        anchors.fill: parent
                        radiusValue: CortetsuDesign.radiusMedium
                        active: place.here
                        focused: placesList.activeFocus && placesList.currentIndex === place.index
                        baseColor: place.here ? Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.62) : "transparent"
                        activeColor: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.72)
                        hoverColor: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.9)
                        outlined: place.here || focused
                        hovered: placeMouse.containsMouse
                    }
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: CortetsuDesign.spacingStandard
                        spacing: CortetsuDesign.spacingStandard
                        CortetsuIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: place.modelData.icon
                            iconSize: CortetsuDesign.iconSmallPx
                            color: place.here ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurfaceVariant
                        }
                        CortetsuText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 36 - CortetsuDesign.spacingStandard
                            text: place.modelData.label
                            textSize: CortetsuDesign.bodySmallPx
                            color: place.here ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurface
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: placeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: { placesList.currentIndex = place.index; root.openPlace(place.modelData); }
                    }
                }
            }

            // The listing.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: fileList
                    objectName: "files"
                    anchors.fill: parent
                    clip: true
                    model: root.recent ? recentModel : folderModel
                    currentIndex: -1
                    spacing: CortetsuDesign.spacingUnit
                    reuseItems: true
                    boundsBehavior: Flickable.StopAtBounds
                    highlightMoveDuration: 0
                    Accessible.role: Accessible.List
                    Accessible.name: qsTr("Archivos")
                    Keys.onPressed: event => root.listKey(event)

                    delegate: FileChooserRow {
                        id: row
                        required property int index
                        required property string fileName
                        required property string filePath
                        required property bool fileIsDir
                        required property real fileSize
                        required property var fileModified
                        width: ListView.view.width
                        entryName: fileName
                        isDir: fileIsDir
                        size: fileSize
                        modified: fileModified
                        current: ListView.isCurrentItem
                        checked: !!root.selected[filePath]
                        listFocused: fileList.activeFocus
                        dimmed: root.dirOnly && !fileIsDir
                        onClicked: modifiers => {
                            fileList.currentIndex = index;
                            fileList.forceActiveFocus();
                            if (root.multiple && !fileIsDir) {
                                if (modifiers & Qt.ControlModifier)
                                    root.toggle(filePath);
                                else if (modifiers & Qt.ShiftModifier)
                                    root.select(filePath, true);
                                else
                                    root.selected = ({ [filePath]: true });
                            }
                        }
                        onActivated: root.activate(index)
                    }
                }

                CortetsuStateMessage {
                    objectName: "state"
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 24, 320)
                    visible: root.access !== "ready" || root.count === 0
                    kind: root.access === "loading" ? "loading" : root.access === "ready" ? "empty" : "error"
                    title: root.access === "loading" ? qsTr("Cargando…")
                        : root.access === "denied" ? qsTr("Sin permiso para leer esta carpeta")
                        : root.access === "missing" ? qsTr("Esta carpeta no existe")
                        : root.recent ? qsTr("No hay archivos recientes")
                        : root.activeFilter ? qsTr("Ningún archivo coincide con «%1»").arg(root.activeFilter.name)
                        : root.dirOnly ? qsTr("No hay carpetas aquí") : qsTr("Carpeta vacía")
                    detail: root.access === "denied" || root.access === "missing" ? qsTr("Retroceso sube a la carpeta superior.") : ""
                    icon: root.access === "denied" ? "lock" : root.access === "missing" ? "folder_off" : ""
                    actionLabel: root.access === "denied" || root.access === "missing" ? qsTr("Subir una carpeta") : ""
                    actionIcon: "arrow_upward"
                    onActivated: root.goUp()
                }
            }

            // Image preview of the cursor entry, only when there is room.
            Item {
                id: previewPane
                objectName: "preview"
                readonly property bool shown: root.wide && !!root.current && !root.current.isDir && Logic.isImage(root.current.name)
                visible: shown
                Layout.preferredWidth: shown ? 220 : 0
                Layout.fillHeight: true
                Accessible.role: Accessible.Graphic
                Accessible.name: qsTr("Vista previa de %1").arg(root.current?.name ?? "")

                CortetsuSurface {
                    anchors.fill: parent
                    radiusValue: CortetsuDesign.radiusMedium
                    baseColor: CortetsuDesign.colorSurfaceGlassStrong
                }
                Image {
                    id: preview
                    anchors.fill: parent
                    anchors.margins: CortetsuDesign.spacingCompact
                    source: previewPane.shown ? Logic.toUrl(root.current.path) : ""
                    asynchronous: true
                    cache: false
                    autoTransform: true
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(440, 440)
                }
                // design-lint: allow state-dead-end: a preview is optional, the file can still be chosen
                CortetsuStateMessage {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    visible: preview.status !== Image.Ready
                    kind: preview.status === Image.Error ? "error" : "loading"
                    title: preview.status === Image.Error ? qsTr("No se pudo leer la imagen") : qsTr("Cargando…")
                }
            }
        }

        // Files that saveFiles will write.
        CortetsuText {
            objectName: "saveList"
            Layout.fillWidth: true
            visible: root.savingMany
            text: root.files.length <= 3 ? qsTr("Se guardará: %1").arg(root.files.join(", "))
                : qsTr("Se guardará: %1 y %2 más").arg(root.files.slice(0, 2).join(", ")).arg(root.files.length - 2)
            textSize: CortetsuDesign.bodySmallPx
            color: CortetsuDesign.colorOnSurfaceVariant
            elide: Text.ElideRight
        }

        // Overwrite confirmation replaces the footer controls until answered.
        CortetsuSurface {
            id: confirm
            objectName: "confirm"
            Layout.fillWidth: true
            visible: root.confirmPath.length > 0
            implicitHeight: confirmRow.implicitHeight + CortetsuDesign.spacingStandard * 2
            radiusValue: CortetsuDesign.radiusMedium
            baseColor: Qt.alpha(CortetsuDesign.colorVermillion, 0.12)
            outlineColor: Qt.alpha(CortetsuDesign.colorVermillion, 0.6)
            Accessible.role: Accessible.AlertMessage
            Accessible.name: confirmText.text

            RowLayout {
                id: confirmRow
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingStandard
                spacing: CortetsuDesign.spacingStandard
                CortetsuIcon { text: "warning"; color: CortetsuDesign.colorVermillion }
                CortetsuText {
                    id: confirmText
                    objectName: "confirmText"
                    Layout.fillWidth: true
                    text: qsTr("«%1» ya existe en esta carpeta. ¿Reemplazarlo?").arg(Logic.baseName(root.confirmPath))
                    textSize: CortetsuDesign.bodySmallPx
                    color: CortetsuDesign.colorOnSurface
                    wrapMode: Text.WordWrap
                }
                CortetsuButton {
                    id: keepButton
                    objectName: "keep"
                    Keys.forwardTo: [root]
                    compact: true
                    label: qsTr("Elegir otro nombre")
                    onClicked: { root.confirmPath = ""; root.refocus(); }
                }
                CortetsuButton {
                    id: replaceButton
                    objectName: "replace"
                    Keys.forwardTo: [root]
                    compact: true
                    danger: true
                    label: qsTr("Reemplazar")
                    onClicked: { const target = root.confirmPath; root.confirmPath = ""; root.picked([target]); }
                }
            }
        }

        CortetsuText {
            objectName: "notice"
            Layout.fillWidth: true
            visible: text.length > 0 && root.confirmPath.length === 0
            text: root.notice.length > 0 ? root.notice
                : root.mimeMissing && root.activeFilter ? qsTr("Sin base de tipos MIME: el filtro muestra todos los archivos.") : ""
            textSize: CortetsuDesign.labelSmallPx
            color: root.notice.length > 0 ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant
            wrapMode: Text.WordWrap
            Accessible.role: Accessible.StaticText
        }

        // Name, filter and the app's own choices.
        Flow {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingStandard
            visible: root.saving || root.filters.length > 0 || root.choices.length > 0

            TextField {
                id: nameField
                objectName: "name"
                visible: root.saving
                // column.width, not parent.width: a Flow is as wide as its children
                // until the layout sizes it, so half of the Flow fed back into the
                // Flow and the first polish never ended (docs/FILE_CHOOSER.md).
                width: root.narrow ? column.width : Math.max(220, column.width * 0.5)
                implicitHeight: CortetsuDesign.controlHeight
                font.family: CortetsuDesign.fontUi
                color: CortetsuDesign.colorOnSurface
                placeholderText: qsTr("Nombre del archivo")
                placeholderTextColor: CortetsuDesign.colorOnSurfaceVariant
                selectByMouse: true
                enabled: root.confirmPath.length === 0
                Accessible.name: qsTr("Nombre del archivo")
                background: CortetsuSurface {
                    radiusValue: CortetsuDesign.radiusSmall
                    baseColor: CortetsuDesign.colorSurfaceGlassStrong
                    focused: nameField.activeFocus
                }
                onTextChanged: root.notice = ""
                Keys.onReturnPressed: root.accept()
                Keys.onEnterPressed: root.accept()
                Keys.onDownPressed: fileList.forceActiveFocus()
            }
            FileChooserCycle {
                id: filterCycle
                objectName: "filter"
                visible: root.filters.length > 0
                caption: qsTr("Filtro")
                options: root.filters.map(f => ({ label: f.name }))
                currentIndex: Math.max(0, root.filterIndex)
                onPicked: index => root.filterIndex = index
            }
            Repeater {
                id: choiceRepeater
                model: root.choices
                delegate: Row {
                    id: choiceRow
                    required property var modelData
                    readonly property Item control: modelData.options.length === 0 ? toggle : cycle
                    spacing: CortetsuDesign.spacingCompact
                    height: CortetsuDesign.controlHeight
                    CortetsuText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: choiceRow.modelData.options.length === 0
                        text: choiceRow.modelData.label
                        textSize: CortetsuDesign.bodySmallPx
                        color: CortetsuDesign.colorOnSurface
                    }
                    CortetsuToggle {
                        id: toggle
                        anchors.verticalCenter: parent.verticalCenter
                        visible: choiceRow.modelData.options.length === 0
                        accessibleName: choiceRow.modelData.label
                        checked: root.choiceValues[choiceRow.modelData.id] === "true"
                        onToggled: checked => root.setChoice(choiceRow.modelData.id, checked ? "true" : "false")
                    }
                    FileChooserCycle {
                        id: cycle
                        visible: choiceRow.modelData.options.length > 0
                        caption: choiceRow.modelData.label
                        options: choiceRow.modelData.options
                        currentIndex: Math.max(0, choiceRow.modelData.options.findIndex(o => o.id === root.choiceValues[choiceRow.modelData.id]))
                        onPicked: index => root.setChoice(choiceRow.modelData.id, choiceRow.modelData.options[index].id)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingStandard
            CortetsuText {
                objectName: "selectionCount"
                Layout.fillWidth: true
                text: root.multiple && root.selectedCount > 0 ? qsTr("%1 seleccionados").arg(root.selectedCount) : ""
                textSize: CortetsuDesign.labelSmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
            }
            CortetsuButton {
                id: cancelButton
                objectName: "cancel"
                Keys.forwardTo: [root]
                compact: true
                label: qsTr("Cancelar")
                onClicked: root.cancel()
            }
            CortetsuButton {
                id: acceptButton
                objectName: "accept"
                Keys.forwardTo: [root]
                compact: true
                active: true
                label: root.acceptLabel
                disabled: !root.canAccept
                onClicked: root.accept()
            }
        }
    }

    function setChoice(id: string, value: string): void {
        const next = Object.assign({}, root.choiceValues);
        next[id] = value;
        root.choiceValues = next;
    }

    function openPlace(place: var): void {
        if (!place)
            return;
        if (place.kind === "recent")
            root.showRecent();
        else
            root.go(place.path);
        fileList.forceActiveFocus();
    }

    Component.onCompleted: if (Object.keys(request).length > 0) root.begin()
}
