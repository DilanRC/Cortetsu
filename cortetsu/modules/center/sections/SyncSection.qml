pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../.."
import "../../../components"
import "../../../theme"
import "../../../services"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// Like a Git client: what changes on the left, the difference on the right, and
// only then the button. Bringing in a package keeps a copy first.
CenterPage {
    id: root

    property int tab: 0
    property string path: ""
    property int chosen: 0
    readonly property var client_: [files, diff, backups][tab]
    readonly property var entries: tab === 0 ? files.data?.files ?? [] : tab === 1 ? diff.data?.files ?? [] : backups.data?.backups ?? []
    readonly property var entry: entries[chosen] ?? null
    readonly property var changes: (diff.data?.files ?? []).filter(one => one.change !== "same")
    readonly property string home: Quickshell.env("HOME")

    client: client_
    list: rows
    function snapshot(): var { return { tab, path, index: rows.currentIndex, y: rows.contentY }; }
    function restore(state: var): void { if (!state) return; root.path = state.path; field.text = state.path; root.tab = state.tab; rows.restore(state); }
    function choosePath(): void { field.forceActiveFocus(); }
    function absolute(text: string): string { return text.trim().replace(/^~(?=\/|$)/, root.home); }

    CenterClient { id: files; center: root.center; section: "sync"; active: root.tab === 0; freshFor: 10; args: ["sync", "files"] }
    CenterClient { id: diff; center: root.center; section: "sync"; active: root.tab === 1 && root.path !== ""; freshFor: 0; args: root.path ? ["sync", "diff", root.path] : [] }
    CenterClient { id: backups; center: root.center; section: "sync"; active: root.tab === 2; freshFor: 5; args: ["sync", "backups"] }

    Column {
        id: top
        width: parent.width
        spacing: CortetsuDesign.spacingStandard
        CenterTabs {
            width: Math.min(480, parent.width)
            accessibleName: qsTr("Sincronización")
            currentIndex: root.tab
            model: [{ label: qsTr("Exportar"), icon: "upload" }, { label: qsTr("Importar"), icon: "download" }, { label: qsTr("Copias"), icon: "history" }]
            onSelected: index => { root.tab = index; root.chosen = 0; field.text = index === 0 ? root.proposal() : root.path; }
        }
        Row {
            visible: root.tab !== 2
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CortetsuSearchBar {
                id: field
                objectName: "syncPath"
                width: Math.min(560, parent.width - go.width - parent.spacing)
                compact: true
                glyph: "description"
                placeholderText: root.tab === 0 ? qsTr("Dónde guardarlo") : qsTr("Paquete que quieres importar (Intro)")
                Accessible.name: placeholderText
                Component.onCompleted: text = root.proposal()
                onAccepted: go.clicked()
            }
            CortetsuButton {
                id: go
                objectName: "syncGo"
                active: true
                disabled: field.text.trim() === ""
                icon: root.tab === 0 ? "upload" : root.path && root.path === root.absolute(field.text) && diff.ready ? "download" : "difference"
                label: root.tab === 0 ? qsTr("Exportar") : icon === "download" ? qsTr("Importar") : qsTr("Ver las diferencias")
                onClicked: {
                    const path = root.absolute(field.text);
                    if (root.tab === 0) root.center.plan(["sync", "export", path], { label, icon, section: "sync", text: qsTr("Configuración exportada") });
                    else if (icon === "download") root.center.plan(["sync", "import", path], { label, icon, section: "sync", text: qsTr("Configuración importada") });
                    else if (root.path === path) diff.reload();
                    else root.path = path;
                }
            }
        }
        CortetsuText {
            width: parent.width
            visible: text.length > 0
            text: root.tab === 0 ? (files.data?.excluded?.length ? qsTr("No sale del equipo: %1").arg(files.data.excluded.map(one => `${one.path} (${one.why})`).join(", ")) : "")
                : root.tab === 1 && diff.ready ? (root.changes.length === 0 ? qsTr("Este paquete no cambia nada.") : qsTr("Simulacro: nada ha cambiado todavía.")) + (diff.data.machine.length ? qsTr(" Se conserva lo propio de este equipo: %1.").arg(diff.data.machine.join(", ")) : "") : ""
            textSize: CortetsuTypography.labelMediumPx
            color: CortetsuDesign.colorOnSurfaceVariant
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
    }
    function proposal(): string { const now = new Date(); return `~/cortetsu-${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, "0")}-${String(now.getDate()).padStart(2, "0")}.json`; }

    CenterList {
        id: rows
        objectName: "syncList"
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left }
        width: root.tab === 1 && diff.ready ? Math.min(340, parent.width * 0.4) : parent.width
        center: root.center
        client: root.tab === 1 && !root.path ? null : root.client_
        model: root.entries
        onCurrentIndexChanged: root.chosen = currentIndex
        emptyIcon: ["settings", "difference", "history"][root.tab]
        emptyTitle: [qsTr("Nada que exportar"), qsTr("Elige un paquete para ver qué cambiaría"), qsTr("Todavía no hay copias")][root.tab]
        emptyDetail: root.tab === 1 ? qsTr("Ver las diferencias no toca nada.") : root.tab === 2 ? qsTr("Se guarda una antes de cada importación.") : ""
        emptyAction: root.tab === 1 ? qsTr("Escribir la ruta") : ""
        onEmptyActivated: field.forceActiveFocus()
        delegate: CenterRow {
            required property var modelData
            required property int index
            readonly property var said: ({ added: { icon: "add_circle", text: qsTr("Nuevo"), tone: "ok" }, modified: { icon: "edit", text: qsTr("Cambia"), tone: "busy" }, removed: { icon: "remove_circle", text: qsTr("Se quita"), tone: "bad" }, same: { icon: "check", text: qsTr("Igual"), tone: "off" } })[modelData.change] ?? null
            selected: root.tab === 1 && index === root.chosen
            icon: said?.icon ?? (root.tab === 2 ? "history" : "description")
            iconColor: said ? CenterTone.of(said.tone) : CortetsuDesign.colorOnSurfaceVariant
            title: root.tab === 2 ? CortetsuRegional.formatDate(new Date(modelData.created), "longDay", true) + ` · ${Qt.formatTime(new Date(modelData.created), CortetsuRegional.clockPattern)}` : modelData.path
            detail: root.tab === 2 ? Words.ago(modelData.created) : root.tab === 0 ? `${modelData.kind} · ${(modelData.size / 1024).toFixed(1)} KiB` : ""
            badge: said?.text ?? ""
            badgeColor: said ? CenterTone.of(said.tone) : CortetsuDesign.colorOnSurfaceVariant
            meta: root.tab === 0 ? Words.ago(modelData.modified) : ""
            keepActions: true
            onClicked: { root.chosen = index; if (root.tab === 2) restore.clicked(); }
            CortetsuButton { id: restore; visible: root.tab === 2; compact: true; icon: "settings_backup_restore"; label: qsTr("Restaurar"); onClicked: root.center.plan(["sync", "restore", modelData.id], { label: qsTr("Restaurar"), icon: "settings_backup_restore", section: "sync", text: qsTr("Copia restaurada") }) }
        }
    }
    CortetsuSurface {
        visible: root.tab === 1 && diff.ready
        anchors { top: rows.top; bottom: parent.bottom; left: rows.right; leftMargin: CortetsuDesign.spacingComfortable; right: parent.right }
        radiusValue: CortetsuDesign.radiusLarge
        outlined: true
        ListView {
            id: lines
            objectName: "syncDiff"
            anchors { fill: parent; margins: 12 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: true
            keyNavigationEnabled: true
            Accessible.role: Accessible.List
            Accessible.name: qsTr("Diferencias de %1").arg(root.entry?.path ?? "")
            model: String(root.entry?.diff ?? "").split("\n").filter((line, index, all) => line !== "" || index < all.length - 1)
            delegate: Rectangle {
                id: line
                required property string modelData
                readonly property string sign: modelData.startsWith("+++") || modelData.startsWith("---") ? "" : modelData.charAt(0)
                width: ListView.view.width
                height: text.implicitHeight + 4
                color: sign === "+" ? Qt.alpha(CortetsuDesign.colorSuccess, 0.14) : sign === "-" ? Qt.alpha(CortetsuDesign.colorVermillion, 0.14) : "transparent"
                CortetsuText { id: text; x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; text: line.modelData; textFormat: Text.PlainText; font.family: CortetsuTokens.font.mono.medium.family; textSize: CortetsuTypography.labelMediumPx; wrapMode: Text.WrapAnywhere }
            }
            CortetsuText { anchors.centerIn: parent; visible: lines.count === 0; text: qsTr("Sin diferencias"); color: CortetsuDesign.colorOnSurfaceVariant }
        }
    }
}
