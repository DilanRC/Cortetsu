pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"
import "CenterNav.js" as Nav

// The search of the whole Center: sections by name at once, and what the
// sections already read (`cortetsu-center search`, no network).
Item {
    id: root

    required property var center
    property string query: ""
    property string asked: ""
    readonly property var places: Nav.matching(query).map(entry => ({
        section: entry.id, kind: qsTr("Sección"), title: entry.title, detail: entry.group, ref: { section: entry.id } }))
    readonly property var rows: places.concat(client.data?.results ?? [])

    function openFirst(): void { if (rows.length > 0) root.center.go(rows[Math.max(0, list.currentIndex)].ref); }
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
        emptyDetail: qsTr("Se busca en lo que cada sección ya leyó. Abre una para leerla.")
        emptyAction: qsTr("Volver")
        emptyActionIcon: "arrow_back"
        onEmptyActivated: root.center.arrive()
        onOpened: item => root.center.go(item.ref)
        delegate: CenterRow {
            required property var modelData
            icon: Nav.find(modelData.section)?.icon ?? "search"
            title: modelData.title
            detail: modelData.detail ?? ""
            meta: modelData.kind
            onClicked: root.center.go(modelData.ref)
        }
    }
}
