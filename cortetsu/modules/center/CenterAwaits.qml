pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../theme"

// What waits for the person at the top of a section: the first few, or all of
// them once its view is «waiting», where it takes the whole page.
Item {
    id: root

    required property var page
    required property var client
    // { title, detail, why, icon, tone, meta?, ref | url }
    property var items: []
    property int few: 4
    readonly property bool all: page.view === "waiting"
    readonly property alias list: rows

    readonly property bool some: all || items.length > 0
    visible: some
    height: all ? page.height : some ? rows.y + rows.contentHeight : 0

    CenterHeading {
        id: heading
        anchors { left: parent.left; right: more.left; verticalCenter: more.verticalCenter }
        // The header tells the hour of what is below; this list has its own.
        readonly property bool old: !!root.client.error && root.client.ready && !root.all
        label: qsTr("Te espera")
        text: qsTr("%1 · %2").arg(label).arg(count) + (old ? qsTr(" · sin actualizar") : "")
        count: root.items.length
    }
    CortetsuButton {
        id: more
        objectName: "centerSeeAll"
        anchors.right: parent.right
        visible: !root.all && root.items.length > root.few
        compact: true
        label: qsTr("Ver todo")
        tooltipText: qsTr("Ver las %1 cosas que te esperan").arg(root.items.length)
        onClicked: root.page.go({ section: root.page.ref.section, view: "waiting" })
    }
    CenterList {
        id: rows
        objectName: "centerAwaits"
        anchors { top: more.visible ? more.bottom : heading.bottom; topMargin: CortetsuDesign.spacingStandard; left: parent.left; right: parent.right }
        height: root.all ? root.height - y : contentHeight
        interactive: root.all
        center: root.page.center
        client: root.client
        model: root.all ? root.items : root.items.slice(0, root.few)
        emptyIcon: "task_alt"
        emptyTitle: qsTr("Nada te espera")
        delegate: CenterRow {
            required property var modelData
            icon: modelData.icon
            iconColor: CenterTone.of(modelData.tone)
            title: modelData.title
            detail: modelData.detail
            badge: modelData.why
            badgeColor: CenterTone.of(modelData.tone)
            meta: modelData.meta ?? ""
            onClicked: modelData.ref ? root.page.go(modelData.ref) : root.page.center.openUrl(modelData.url)
        }
    }
}
