pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"
import "CenterCommands.js" as Commands
import "CenterNav.js" as Nav

// The search of the whole Center: sections and what can be done, by name at
// once, and what the sections already read (`cortetsu-center search`, no network).
Item {
    id: root

    required property var center
    property string query: ""
    property string asked: ""
    readonly property var places: Nav.matching(query).map(entry => ({
        section: entry.id, kind: qsTr("Sección"), title: entry.title, detail: entry.group, ref: { section: entry.id } }))
    readonly property var deeds: Commands.matching(query, id => root.center.sectionOn(id)).map(entry => ({
        section: entry.section, kind: qsTr("Acción"), title: entry.title, detail: Nav.find(entry.section).title, icon: entry.icon, args: entry.args, ref: entry.ref }))
    readonly property var rows: places.concat(deeds, client.data?.results ?? [])

    // A deed shows its plan first; anything else is a place.
    function open(item: var): void {
        if (item.args) root.center.plan(item.args, { section: item.section });
        else root.center.go(item.ref);
    }
    function openFirst(): void { if (rows.length > 0) root.open(rows[Math.max(0, list.currentIndex)]); }
    function focusFirst(): void { list.forceActiveFocus(); }

    onQueryChanged: wait.restart()
    Component.onCompleted: asked = query.trim()
    Timer { id: wait; interval: 220; onTriggered: root.asked = root.query.trim() }

    CenterClient {
        id: client
        center: root.center
        freshFor: 20
        active: root.asked.length > 1
        args: root.asked.length > 1 ? ["search", root.asked] : []
    }
    CenterList {
        id: list
        objectName: "centerResults"
        anchors.fill: parent
        center: root.center
        model: root.rows
        client: root.asked.length > 1 ? client : null
        emptyIcon: "search_off"
        emptyTitle: qsTr("Nada coincide con «%1»").arg(root.query.trim())
        emptyDetail: qsTr("Se busca en lo que cada sección ya leyó, sin salir a la red. Abre una para leerla.")
        emptyAction: qsTr("Volver")
        emptyActionIcon: "arrow_back"
        onEmptyActivated: root.center.arrive()
        onOpened: item => root.open(item)
        delegate: CenterRow {
            id: row
            required property var modelData
            function act(): void { if (modelData.action) root.center.plan(modelData.action.args, { section: modelData.section }); }
            icon: modelData.icon ?? Nav.find(modelData.section)?.icon ?? "search"
            title: modelData.title
            detail: modelData.detail ?? ""
            meta: modelData.kind
            keepActions: true
            onClicked: root.open(modelData)
            CortetsuButton {
                compact: true
                visible: !!row.modelData.action
                label: row.modelData.action?.label ?? ""
                tooltipText: qsTr("Espacio")
                onClicked: row.act()
            }
        }
    }
}
