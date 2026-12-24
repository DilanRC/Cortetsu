pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../../components"
import "../../services"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// What a build printed, opened at its first error: that line is the reason one
// comes here.
Item {
    id: root

    required property var center
    property var client: null
    property string emptyTitle: qsTr("No imprimió nada")
    property string emptyDetail: ""
    readonly property var lines: client?.data?.lines ?? []
    readonly property int firstError: client?.data?.firstError ?? -1
    property alias list: view

    function toError(): void { if (root.firstError >= 0) { view.currentIndex = root.firstError; view.positionViewAtIndex(root.firstError, ListView.Center); } }
    onFirstErrorChanged: Qt.callLater(root.toError)

    Row {
        id: tools
        anchors.right: parent.right
        spacing: CortetsuDesign.spacingCompact
        CortetsuText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.client?.data?.truncated === true
            text: qsTr("Últimas %1 de %2 líneas").arg(root.lines.length).arg(root.client?.data?.total ?? 0)
            textSize: CortetsuTypography.labelMediumPx
            color: CortetsuDesign.colorOnSurfaceVariant
        }
        CortetsuButton { compact: true; visible: root.firstError >= 0; icon: "error"; label: qsTr("Ir al error"); onClicked: root.toError() }
        CortetsuButton { compact: true; visible: root.lines.length > 0; icon: "content_copy"; label: qsTr("Copiar"); onClicked: root.center.copy(root.lines.map(line => line.text).join("\n"), qsTr("Registro")) }
    }
    Rectangle {
        anchors { top: tools.bottom; topMargin: CortetsuDesign.spacingCompact; left: parent.left; right: parent.right; bottom: parent.bottom }
        radius: CortetsuDesign.radiusMedium
        color: Qt.alpha(CortetsuDesign.colorSurface, 0.6)
        CenterList {
            id: view
            objectName: "centerLog"
            anchors { fill: parent; margins: CortetsuDesign.spacingStandard }
            center: root.center
            client: root.client
            spacing: 0
            model: root.lines
            emptyIcon: "subject"
            emptyTitle: root.emptyTitle
            emptyDetail: root.emptyDetail
            delegate: Rectangle {
                id: line
                required property var modelData
                required property int index
                readonly property bool failed: index === root.firstError
                width: ListView.view.width
                height: text.implicitHeight + 4
                color: failed ? Qt.alpha(CortetsuDesign.colorVermillion, 0.16) : ListView.isCurrentItem ? Qt.alpha(CortetsuDesign.colorOnSurface, 0.06) : "transparent"
                radius: CortetsuDesign.radiusSmall
                CortetsuText {
                    x: 6
                    width: 48
                    anchors.top: text.top
                    text: line.index + 1
                    font.family: CortetsuTokens.font.mono.medium.family
                    textSize: CortetsuTypography.labelMediumPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    horizontalAlignment: Text.AlignRight
                }
                CortetsuText {
                    id: text
                    x: 68
                    y: 2
                    width: parent.width - 76
                    text: line.modelData.text
                    textFormat: Text.PlainText
                    font.family: CortetsuTokens.font.mono.medium.family
                    textSize: CortetsuTypography.labelMediumPx
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }
            }
        }
    }
}
