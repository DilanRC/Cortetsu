pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtCore
import Quickshell
import Quickshell.Io
import ".."
import "../../theme"
import "../../components"
import "../../services"
import "../CortetsuTypography.js" as CortetsuTypography

FocusScope {
    id: root

    required property ShellScreen screen
    required property var screenState
    required property bool clipboardVisible
    // The Process that copies an image. The caller owns it: this panel is
    // unloaded when it closes, and a copy must finish anyway.
    required property var imageCopy
    // Called with whether it is an image, before closing, to paste after it.
    property var requestPaste: () => {}

    property var history: []
    property string query: ""
    property bool pinnedOnly: false
    property int selectedIndex: -1
    property string statusText: ""
    // «Modo privado» covers this panel too; «Mostrar» lifts it until it closes.
    property bool revealed: false
    readonly property bool concealed: CortetsuConfig.notificationPrivate && !revealed

    readonly property url historyPath:
        StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/clipse/clipboard_history.json"

    // The panel sits on the ink material; these are the cards inside it.
    readonly property color panelSurface: CortetsuDesign.colorSurfaceHigh
    // On Washi's paper a raised or hovered card darkens; on dark grounds it
    // lightens, as CortetsuSurface does.
    readonly property bool lightGround: CortetsuDesign.luminance(CortetsuDesign.colorTetsu) > 0.5
    readonly property color elevatedSurface: lightGround ? Qt.darker(panelSurface, 1.04) : Qt.lighter(panelSurface, 1.08)
    readonly property color cardSurface: CortetsuDesign.colorSurface
    readonly property color textPrimary: CortetsuDesign.colorOnSurface
    readonly property color textMuted: CortetsuDesign.colorOnSurfaceVariant
    readonly property color accent: CortetsuDesign.colorPrimary

    readonly property color accentSoft:
        Qt.alpha(accent, 0.14)

    readonly property var filteredEntries: {
        const needle = query.trim().toLowerCase();
        const output = [];

        for (let i = 0; i < history.length; ++i) {
            const item = history[i];
            if (!item)
                continue;

            if (pinnedOnly && !item.pinned)
                continue;

            const value = String(item.value ?? "");
            const recorded = String(item.recorded ?? "");
            const isImage = item.filePath && item.filePath !== "null";
            // A search that finds hidden text would tell what it says.
            const haystack =
                `${concealed ? "" : value} ${recorded} ${isImage ? "image" : "text"}`.toLowerCase();

            if (needle.length === 0 || haystack.includes(needle))
                output.push({ item: item, originalIndex: i });
        }

        return output;
    }

    readonly property var selectedEntry:
        selectedIndex >= 0 && selectedIndex < filteredEntries.length
            ? filteredEntries[selectedIndex]
            : null

    function reloadHistory(): void {
        if (!historyFile.loaded)
            return;

        try {
            const raw = historyFile.text();

            if (!raw || raw.trim().length === 0) {
                history = [];
                selectedIndex = -1;
                return;
            }

            const parsed = JSON.parse(raw);
            const input = Array.isArray(parsed.clipboardHistory)
                ? parsed.clipboardHistory
                : [];
            const valid = [];

            for (const item of input) {
                if (
                    !item ||
                    typeof item !== "object" ||
                    item.value === undefined ||
                    item.recorded === undefined
                ) {
                    continue;
                }

                valid.push({
                    value: item.value,
                    recorded: item.recorded,
                    pinned: Boolean(item.pinned),
                    filePath:
                        typeof item.filePath === "string"
                            ? item.filePath
                            : null
                });
            }

            valid.sort(
                (a, b) =>
                    String(b.recorded).localeCompare(String(a.recorded))
            );

            history = valid;

            if (filteredEntries.length === 0)
                selectedIndex = -1;
            else if (
                selectedIndex < 0 ||
                selectedIndex >= filteredEntries.length
            )
                selectedIndex = 0;
        } catch (error) {
            statusText = qsTr("No se pudo leer el historial de Clipse");
            console.warn(`Clipboard QML: failed to parse history: ${error}`);
        }
    }

    function saveHistory(): void {
        try {
            historyFile.setText(
                JSON.stringify({ clipboardHistory: history }, null, 2)
            );
        } catch (error) {
            statusText = qsTr("No se pudo guardar el historial del portapapeles");
            console.warn(`Clipboard QML: failed to save history: ${error}`);
        }
    }

    function normalizeSelection(): void {
        if (filteredEntries.length === 0) {
            selectedIndex = -1;
            return;
        }

        selectedIndex = Math.max(
            0,
            Math.min(
                selectedIndex < 0 ? 0 : selectedIndex,
                filteredEntries.length - 1
            )
        );

        Qt.callLater(
            () => list.positionViewAtIndex(selectedIndex, ListView.Contain)
        );
    }

    function moveSelection(delta): void {
        if (filteredEntries.length === 0)
            return;

        let idx = selectedIndex;

        if (idx < 0)
            idx = 0;
        else
            idx =
                (idx + delta + filteredEntries.length) %
                filteredEntries.length;

        selectedIndex = idx;

        Qt.callLater(
            () => list.positionViewAtIndex(selectedIndex, ListView.Contain)
        );
    }

    // Enter copies and then pastes in the window underneath; Shift+Enter only copies.
    property bool pasteAfterCopy: false

    function copyEntry(entry, paste = false): void {
        if (!entry)
            return;
        // One copy at a time, so the last thing reported is what was copied.
        if (imageCopy.running) {
            statusText = copyingImage ? qsTr("Copiando la imagen…") : qsTr("Copiando…");
            return;
        }

        const item = entry.item;
        const path = String(item.filePath ?? "");
        copyingImage = path.length > 0 && path !== "null";
        pasteAfterCopy = paste;

        // wl-copy stays behind to serve the selection: it must not hold this
        // process's output open.
        if (copyingImage) {
            imageCopy.command = [
                "sh",
                "-c",
                'mime="$(file --brief --mime-type -- "$1")"; wl-copy --type "$mime" < "$1" > /dev/null 2>&1',
                "sh",
                path
            ];
            imageCopy.running = true;
            return;
        }

        const value = String(item.value ?? "");
        if (paste) {
            // Through wl-copy too: it ends once the compositor has the text, so
            // the paste cannot arrive first and bring what was there before.
            imageCopy.command = ["sh", "-c", "wl-copy --type text/plain > /dev/null 2>&1"];
            imageCopy.stdinEnabled = true;
            imageCopy.running = true;
            imageCopy.write(value);
            imageCopy.stdinEnabled = false;
            return;
        }
        Quickshell.clipboardText = value;
        copied();
    }

    property bool copyingImage: false

    function copied(): void {
        statusText = qsTr("Copiado");
        if (pasteAfterCopy)
            requestPaste(copyingImage);
        screenState.cortetsuState?.setRetained("clipboard", false);
    }

    // An image is only reported as copied once wl-copy has taken it: the
    // history keeps entries whose file may be gone.
    Connections {
        target: root.imageCopy
        function onExited(code: int): void {
            if (code === 0)
                root.copied();
            else
                root.statusText = root.copyingImage ? qsTr("No se pudo copiar la imagen") : qsTr("No se pudo copiar");
        }
    }

    // Images of removed entries, deleted once the history without them is saved.
    // Only clipse's own copies: the path comes from a file anyone can edit.
    property var forgottenImages: []
    readonly property string imageFolder: String(historyPath).replace(/^file:\/\//, "").replace(/[^/]*$/, "tmp_files/")

    function forgetImages(removed, kept): void {
        const used = kept.map(item => item.filePath);
        forgottenImages = forgottenImages.concat(removed.map(item => String(item.filePath ?? "")).filter(path =>
            path.startsWith(imageFolder) && /^[^/]+$/.test(path.slice(imageFolder.length)) && !used.includes(path)));
    }

    function deleteForgottenImages(): void {
        if (forgottenImages.length > 0)
            Quickshell.execDetached(["rm", "-f", "--", ...forgottenImages]);
        forgottenImages = [];
    }

    function deleteEntry(entry): void {
        if (!entry)
            return;

        const idx = entry.originalIndex;

        if (idx < 0 || idx >= history.length)
            return;

        const next = history.slice();
        forgetImages(next.splice(idx, 1), next);
        history = next;
        saveHistory();
        normalizeSelection();
        statusText = qsTr("Eliminado");
    }

    function togglePin(entry): void {
        if (!entry)
            return;

        const idx = entry.originalIndex;

        if (idx < 0 || idx >= history.length)
            return;

        const next = history.slice();
        const copy = Object.assign({}, next[idx]);
        copy.pinned = !Boolean(copy.pinned);
        next[idx] = copy;
        history = next;
        saveHistory();
        normalizeSelection();
        statusText = copy.pinned ? qsTr("Fijado") : qsTr("Ya no está fijado");
    }

    // Ten minutes: enough to use it, and nobody has to remember it later.
    function toggleExpiry(entry): void {
        if (!entry)
            return;
        const recorded = String(entry.item.recorded ?? "");
        const off = recorded in ClipboardGuard.expiring;
        ClipboardGuard.expire(recorded, off ? 0 : 10);
        statusText = "";
        expiryAsked = { recorded, on: !off };
    }
    property var expiryAsked: null

    // The result is said when it is one; a failure says why in its place.
    Connections {
        target: ClipboardGuard
        function onAnswered(ok: bool): void {
            const asked = root.expiryAsked;
            if (!ok)
                root.statusText = ClipboardGuard.failure;
            else if (asked && (asked.recorded in ClipboardGuard.expiring) === asked.on)
                root.statusText = asked.on ? qsTr("Se borrará en 10 minutos") : qsTr("Ya no se borra solo");
            else
                return;
            root.expiryAsked = null;
        }
    }
    Component.onCompleted: ClipboardGuard.refresh()

    // Clearing is armed by the first press and disarmed after 4 s.
    property bool clearArmed: false
    readonly property int unpinnedCount: history.filter(item => !item.pinned).length

    Timer {
        id: clearDisarm
        interval: 4000
        onTriggered: root.clearArmed = false
    }

    function clearNonPinned(): void {
        const kept = history.filter(item => Boolean(item.pinned));
        forgetImages(history.filter(item => !item.pinned), kept);
        history = kept;
        saveHistory();
        selectedIndex = filteredEntries.length > 0 ? 0 : -1;
        statusText = qsTr("Historial limpiado; los elementos fijados se conservaron");
    }

    // False once this content is on its way out: opened and closed faster than
    // the deferred call, there is nothing left to prepare.
    property bool alive: true
    Component.onDestruction: alive = false

    function openClipboard(): void {
        if (alive !== true)
            return;
        historyFile.reload();
        normalizeSelection();

        Qt.callLater(() => {
            searchInput.forceActiveFocus();
            searchInput.selectAll();
        });
    }

    onClipboardVisibleChanged: {
        if (clipboardVisible)
            Qt.callLater(openClipboard);
    }

    onQueryChanged: {
        selectedIndex = filteredEntries.length > 0 ? 0 : -1;
        normalizeSelection();
    }

    onPinnedOnlyChanged: {
        selectedIndex = filteredEntries.length > 0 ? 0 : -1;
        normalizeSelection();
    }

    FileView {
        id: historyFile

        path: root.historyPath
        watchChanges: true
        atomicWrites: true
        printErrors: true

        onFileChanged: reload()
        onTextChanged: root.reloadHistory()
        onLoaded: root.reloadHistory()

        onSaved: root.deleteForgottenImages()
        onSaveFailed: error => {
            root.forgottenImages = [];
            root.statusText = qsTr("No se pudo guardar el historial");
            console.warn(`Clipboard QML save error: ${error}`);
        }
    }

    Keys.onEscapePressed:
        screenState.cortetsuState?.setRetained("clipboard", false)

    Keys.onUpPressed:
        moveSelection(-1)

    Keys.onDownPressed:
        moveSelection(1)

    Keys.onReturnPressed: event =>
        copyEntry(selectedEntry, !(event.modifiers & Qt.ShiftModifier))

    Keys.onEnterPressed: event =>
        copyEntry(selectedEntry, !(event.modifiers & Qt.ShiftModifier))

    Keys.onDeletePressed:
        deleteEntry(selectedEntry)

    Keys.onPressed: event => {
        if (
            event.key === Qt.Key_F &&
            (event.modifiers & Qt.ControlModifier)
        ) {
            searchInput.forceActiveFocus();
            searchInput.selectAll();
            event.accepted = true;
            return;
        }

        // With Ctrl it also works from the search field, where P is a letter.
        if (event.key === Qt.Key_P) {
            togglePin(selectedEntry);
            event.accepted = true;
        } else if (event.key === Qt.Key_E) {
            toggleExpiry(selectedEntry);
            event.accepted = true;
        }
    }

    /*
     * Clicking the dimmed desktop closes Clipboard. This stays below the real
     * panel so touchpad/mouse interaction inside the panel remains native.
     */
    // design-lint: allow a11y-unnamed-control: a click outside, Escape does the same
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => {
            const outsidePanel =
                mouse.x < panel.x ||
                mouse.x >= panel.x + panel.width ||
                mouse.y < panel.y ||
                mouse.y >= panel.y + panel.height;

            if (outsidePanel)
                root.screenState.cortetsuState?.setRetained("clipboard", false);
        }
    }

    /*
     * One soft shadow under the ink panel.
     */
    Rectangle {
        x: panel.x + 2
        y: panel.y + 12
        width: panel.width
        height: panel.height
        radius: panel.radius
        color: Qt.alpha(CortetsuDesign.colorScrim, 0.44)
    }

    CortetsuInkPanel {
        id: panel

        width: Math.min(910, parent.width - 88)
        height: Math.min(770, parent.height - 96)

        // True monitor center. The host already spans the monitor, so no side offset is needed.
        // ContentWindow already spans the monitor and the previous -105px bias
        // is exactly what pushed Clipboard to the left.
        x: Math.round((parent.width - width) / 2)

        y: Math.max(
            32,
            Math.round((parent.height - height) / 2)
        )

        radius: CortetsuDesign.radiusSurface
        clip: true

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            propagateComposedEvents: false
        }

        Column {
            anchors.fill: parent
            anchors.margins: CortetsuDesign.spacingSpacious
            spacing: CortetsuDesign.spacingStandard

            Row {
                id: header

                width: parent.width
                height: 62
                spacing: CortetsuDesign.spacingComfortable

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 54
                    height: 54
                    radius: CortetsuDesign.radiusLarge
                    color: root.accentSoft
                    border.width: 1
                    border.color: Qt.alpha(root.accent, 0.26)

                    CortetsuIcon {
                        anchors.centerIn: parent
                        text: "content_paste_search"
                        color: root.accent
                        iconSize: CortetsuTypography.iconExtraLargePx
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(
                        180,
                        parent.width -
                        filterBar.width -
                        82
                    )
                    spacing: 0

                    CortetsuText {
                        text: qsTr("Portapapeles")
                        color: root.textPrimary
                        textSize: CortetsuTypography.titleLargePx
                    }

                    CortetsuText {
                        text: ClipboardGuard.paused ? qsTr("En pausa: lo que copies no se guarda") :
                            root.filteredEntries.length === 1 ? qsTr("1 elemento · Clipse")
                                : qsTr("%1 elementos · Clipse").arg(root.filteredEntries.length)
                        color: ClipboardGuard.paused ? CortetsuDesign.colorWarning : root.textMuted
                        textSize: CortetsuTypography.labelMediumPx
                    }
                }

                // Filter and clear, as controls with keys and roles. Clearing
                // asks twice: it removes every item that is not pinned.
                Row {
                    id: filterBar

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: CortetsuDesign.spacingCompact

                    CortetsuTabBar {
                        objectName: "clipboardFilter"
                        width: 220
                        fill: true
                        accessibleName: qsTr("Mostrar")
                        model: [{ label: qsTr("Todo"), icon: "" }, { label: qsTr("Fijados"), icon: "keep" }]
                        currentIndex: root.pinnedOnly ? 1 : 0
                        onSelected: index => root.pinnedOnly = index === 1
                    }

                    CortetsuButton {
                        objectName: "clipboardReveal"
                        anchors.verticalCenter: parent.verticalCenter
                        visible: CortetsuConfig.notificationPrivate
                        compact: true
                        icon: root.concealed ? "visibility" : "visibility_off"
                        label: ""
                        Accessible.name: tooltipText
                        tooltipText: root.concealed ? qsTr("Mostrar el contenido hasta cerrar") : qsTr("Volver a ocultar")
                        onClicked: root.revealed = !root.revealed
                    }

                    CortetsuButton {
                        objectName: "clipboardPause"
                        anchors.verticalCenter: parent.verticalCenter
                        compact: true
                        icon: ClipboardGuard.paused ? "play_arrow" : "pause"
                        label: ""
                        active: ClipboardGuard.paused
                        disabled: ClipboardGuard.status === null || (!ClipboardGuard.paused && ClipboardGuard.status.watcher !== "cortetsu")
                        Accessible.name: tooltipText
                        tooltipText: ClipboardGuard.paused ? qsTr("Volver a guardar lo que copies")
                            : ClipboardGuard.status?.watcher === "clipse" ? qsTr("La pausa funciona desde el próximo inicio de sesión")
                            : qsTr("No guardar lo que copies hasta que lo reanudes")
                        onClicked: ClipboardGuard.paused ? ClipboardGuard.resume() : ClipboardGuard.pause(0)
                    }

                    CortetsuButton {
                        objectName: "clipboardClear"
                        anchors.verticalCenter: parent.verticalCenter
                        compact: true
                        danger: root.clearArmed
                        icon: "delete_sweep"
                        disabled: root.unpinnedCount === 0
                        label: root.clearArmed ? qsTr("Borrar %1").arg(root.unpinnedCount) : qsTr("Limpiar")
                        tooltipText: root.clearArmed ? qsTr("Pulsa otra vez para borrar; los fijados se quedan")
                            : qsTr("Borrar todo lo que no está fijado")
                        onClicked: {
                            if (root.clearArmed) {
                                root.clearArmed = false;
                                root.clearNonPinned();
                            } else {
                                root.clearArmed = true;
                                clearDisarm.restart();
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: searchHost

                width: parent.width
                height: 52
                radius: CortetsuDesign.radiusLarge
                color: root.cardSurface
                border.width: searchInput.activeFocus ? 2 : 1
                border.color:
                    searchInput.activeFocus
                        ? Qt.alpha(root.accent, 0.78)
                        : Qt.alpha(root.textMuted, 0.18)

                Behavior on border.color {
                    ColorAnimation {
                        duration: CortetsuDesign.motionFastMs
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: CortetsuDesign.easeOut
                    }
                }

                CortetsuIcon {
                    id: searchIcon

                    anchors.left: parent.left
                    anchors.leftMargin: CortetsuDesign.spacingComfortable
                    anchors.verticalCenter: parent.verticalCenter
                    text: "search"
                    color:
                        searchInput.activeFocus
                            ? root.accent
                            : root.textMuted
                    iconSize: CortetsuTypography.iconMediumPx
                }

                TextInput {

                    font.family: CortetsuDesign.fontUi
                    id: searchInput

                    anchors.left: searchIcon.right
                    anchors.leftMargin: CortetsuDesign.spacingStandard
                    anchors.right: searchShortcut.left
                    anchors.rightMargin: CortetsuDesign.spacingStandard
                    anchors.verticalCenter: parent.verticalCenter

                    height: 30
                    text: root.query
                    selectByMouse: true
                    clip: true
                    color: root.textPrimary
                    selectionColor: Qt.alpha(root.accent, 0.34)
                    selectedTextColor: root.textPrimary
                    font.pixelSize: CortetsuTypography.bodyLargePx

                    onTextChanged: {
                        if (root.query !== text)
                            root.query = text;
                    }

                    Keys.onUpPressed:
                        root.moveSelection(-1)

                    Keys.onDownPressed:
                        root.moveSelection(1)

                    Keys.onReturnPressed: event =>
                        root.copyEntry(root.selectedEntry, !(event.modifiers & Qt.ShiftModifier))

                    Keys.onEnterPressed: event =>
                        root.copyEntry(root.selectedEntry, !(event.modifiers & Qt.ShiftModifier))

                    Keys.onEscapePressed:
                        root.screenState.cortetsuState?.setRetained("clipboard", false)

                    Keys.onDeletePressed: {
                        if (
                            selectionStart === selectionEnd &&
                            text.length === 0
                        ) {
                            root.deleteEntry(root.selectedEntry);
                        }
                    }
                }

                CortetsuText {
                    visible: searchInput.text.length === 0
                    anchors.left: searchInput.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Buscar en el portapapeles…")
                    color: root.textMuted
                    textSize: CortetsuTypography.bodyLargePx
                }

                Rectangle {
                    id: searchShortcut

                    anchors.right: parent.right
                    anchors.rightMargin: CortetsuDesign.spacingStandard
                    anchors.verticalCenter: parent.verticalCenter
                    width: shortcutLabel.implicitWidth + 18
                    height: 28
                    radius: CortetsuDesign.radiusMedium
                    color: root.elevatedSurface
                    border.width: 1
                    border.color: Qt.alpha(root.textMuted, 0.18)

                    CortetsuText {
                        id: shortcutLabel

                        anchors.centerIn: parent
                        text: "Ctrl+F"
                        color: root.textMuted
                        textSize: CortetsuTypography.labelSmallPx
                    }
                }
            }

            ListView {
                id: list

                width: parent.width
                height:
                    Math.max(
                        180,
                        parent.height -
                        header.height -
                        searchHost.height -
                        footer.height -
                        52
                    )

                model: root.filteredEntries
                clip: true
                spacing: CortetsuDesign.spacingStandard
                boundsBehavior: Flickable.StopAtBounds
                currentIndex: root.selectedIndex

                ScrollBar.vertical: ScrollBar {
                    policy:
                        list.contentHeight > list.height
                            ? ScrollBar.AsNeeded
                            : ScrollBar.AlwaysOff
                }

                delegate: ClipboardItem {
                    required property var modelData
                    required property int index

                    width:
                        list.width -
                        (list.ScrollBar.vertical.visible ? 10 : 0)

                    entry: modelData.item
                    selected: index === root.selectedIndex
                    concealed: root.concealed
                    expiresAt: (ClipboardGuard.expiring[String(modelData.item.recorded)] ?? 0) * 1000

                    onSelectRequested:
                        root.selectedIndex = index

                    onActivateRequested:
                        root.copyEntry(modelData, true)

                    onCopyRequested:
                        root.copyEntry(modelData)

                    onDeleteRequested:
                        root.deleteEntry(modelData)

                    onPinRequested:
                        root.togglePin(modelData)

                    onExpireRequested:
                        root.toggleExpiry(modelData)
                }

                footer:
                    Item {
                        width: 1
                        height: 4
                    }
            }

            Row {
                id: footer

                width: parent.width
                height: 36
                spacing: CortetsuDesign.spacingComfortable

                CortetsuText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.statusText.length > 0
                    width: visible ? Math.min(180, implicitWidth) : 0
                    text: root.statusText
                    color: root.accent
                    textSize: CortetsuTypography.labelMediumPx
                    elide: Text.ElideRight
                }

                Repeater {
                    model: [
                        { key: "↑ ↓", label: qsTr("Navegar") },
                        { key: "Intro", label: qsTr("Pegar") },
                        { key: "Mayús+Intro", label: qsTr("Copiar") },
                        { key: "Supr", label: qsTr("Eliminar") },
                        { key: "Ctrl+P", label: qsTr("Fijar") },
                        { key: "Ctrl+F", label: qsTr("Buscar") }
                    ]

                    Row {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        spacing: CortetsuDesign.spacingCompact

                        Rectangle {
                            width: keyLabel.implicitWidth + 16
                            height: 28
                            radius: CortetsuDesign.radiusMedium
                            color: root.elevatedSurface
                            border.width: 1
                            border.color:
                                Qt.alpha(root.accent, 0.26)

                            CortetsuText {
                                id: keyLabel

                                anchors.centerIn: parent
                                text: modelData.key
                                color: root.accent
                                textSize: CortetsuTypography.labelSmallPx
                            }
                        }

                        CortetsuText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: root.textMuted
                            textSize: CortetsuTypography.labelSmallPx
                        }
                    }
                }
            }
        }

        Item {
            anchors.centerIn: parent
            width: 320
            height: 110
            visible: root.filteredEntries.length === 0

            CortetsuIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                text:
                    root.query.length > 0
                        ? "search_off"
                        : "content_paste_off"
                color: root.accent
                iconSize: CortetsuTypography.iconExtraLargePx
            }

            CortetsuText {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.verticalCenter
                anchors.topMargin: CortetsuDesign.spacingStandard
                text:
                    root.query.length > 0
                        ? qsTr("No hay elementos coincidentes en el portapapeles")
                        : qsTr("El historial del portapapeles está vacío")
                color: root.textMuted
                textSize: CortetsuTypography.bodyPx
            }
        }
    }
}
