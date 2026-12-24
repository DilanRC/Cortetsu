pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "CenterNav.js" as Nav

// Where you are, how old what you see is and the window's own buttons.
Item {
    id: root

    required property var center
    readonly property var client: center.page?.client ?? null
    readonly property var crumbs: center.searching ? [] : center.page?.crumbs ?? []

    implicitHeight: 40

    Row {
        id: back
        anchors.verticalCenter: parent.verticalCenter
        spacing: CortetsuDesign.spacingUnit
        CortetsuButton { objectName: "centerBack"; compact: true; icon: "arrow_back"; tooltipText: qsTr("Atrás (Alt+←)"); disabled: !Nav.canBack(root.center.history); onClicked: root.center.step(-1) }
        CortetsuButton { objectName: "centerForward"; compact: true; icon: "arrow_forward"; tooltipText: qsTr("Adelante (Alt+→)"); disabled: !Nav.canForward(root.center.history); onClicked: root.center.step(1) }
    }
    Row {
        id: trail
        anchors { left: back.right; leftMargin: CortetsuDesign.spacingStandard; right: age.left; rightMargin: CortetsuDesign.spacingStandard; verticalCenter: parent.verticalCenter }
        spacing: CortetsuDesign.spacingCompact
        clip: true
        Repeater {
            model: [{ label: root.center.searching ? qsTr("Resultados") : root.center.section.title, ref: { section: root.center.section.id } }].concat(root.crumbs)
            Row {
                id: crumb
                required property var modelData
                required property int index
                readonly property bool last: index === root.crumbs.length
                spacing: CortetsuDesign.spacingCompact
                CortetsuIcon { anchors.verticalCenter: parent.verticalCenter; visible: crumb.index > 0; text: "chevron_right"; iconSize: 16; color: CortetsuDesign.colorOnSurfaceVariant }
                CortetsuText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, trail.width * (crumb.last ? 0.7 : 0.4))
                    text: crumb.modelData.label
                    textFormat: Text.PlainText
                    textSize: CortetsuTypography.titleMediumPx
                    font.weight: crumb.last ? Font.DemiBold : Font.Normal
                    font.underline: link.containsMouse || crumb.activeFocus
                    color: crumb.last ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideRight
                    MouseArea {
                        id: link
                        anchors.fill: parent
                        enabled: !crumb.last
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        Accessible.role: Accessible.Link
                        Accessible.name: crumb.modelData.label
                        Accessible.onPressAction: root.center.go(crumb.modelData.ref)
                        onClicked: root.center.go(crumb.modelData.ref)
                    }
                }
                activeFocusOnTab: !last
                Keys.onReturnPressed: if (!last) root.center.go(modelData.ref)
            }
        }
    }
    CortetsuText {
        id: age
        anchors { right: buttons.left; rightMargin: CortetsuDesign.spacingStandard; verticalCenter: parent.verticalCenter }
        visible: !!root.client && !root.center.searching && text.length > 0
        // The hour of the reading, and whether it is the copy kept from before.
        text: {
            if (!root.client) return "";
            if (root.client.loading) return qsTr("Leyendo…");
            if (!root.client.fetchedAt) return "";
            const when = Qt.formatTime(new Date(root.client.fetchedAt * 1000), CortetsuConfig.useTwelveHourClock ? "h:mm ap" : "hh:mm");
            return root.client.stale ? qsTr("Sin conexión · copia de las %1").arg(when)
                : root.client.error ? qsTr("No se pudo actualizar · de las %1").arg(when) : qsTr("Leído a las %1").arg(when);
        }
        textSize: CortetsuTypography.labelMediumPx
        color: root.client && !root.client.loading && (root.client.stale || root.client.error) ? CortetsuDesign.colorWarning : CortetsuDesign.colorOnSurfaceVariant
    }
    Row {
        id: buttons
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: CortetsuDesign.spacingUnit
        CortetsuButton { objectName: "centerReload"; compact: true; icon: "refresh"; tooltipText: qsTr("Actualizar (R)"); visible: !!root.center.page; onClicked: root.center.page.reload() }
        CortetsuButton {
            objectName: "centerOptionsButton"
            compact: true
            icon: "tune"
            tooltipText: qsTr("Opciones de %1").arg(root.center.section.title)
            visible: root.center.section.ids.length > 0 && !root.center.searching
            active: root.center.optionsOpen
            onClicked: root.center.optionsOpen = !root.center.optionsOpen
        }
        CortetsuButton { objectName: "centerClose"; compact: true; icon: "close"; tooltipText: qsTr("Cerrar (Esc)"); onClicked: root.center.close() }
    }
}
