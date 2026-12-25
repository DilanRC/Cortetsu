pragma ComponentBehavior: Bound

import QtQuick
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// F5 H-2: the failed systemd units behind the "N servicios fallidos" row.
// Each row can only be read: copy its name or open its journal in a terminal.
// Nothing here restarts or stops a unit. The caller decides what copying and
// opening mean; this list only names the unit and its scope.
Column {
    id: root

    property var units: []
    // Past this many rows the rest is a count: the strip never grows into the
    // meters below it. The banner lowers it in a small window.
    property int visibleLimit: 4
    readonly property int shown: Math.min(root.units.length, root.visibleLimit)
    // The unit whose name was just copied, for the check mark.
    property string copiedUnit: ""

    signal copyRequested(string unit)
    signal logRequested(string unit, string scope)

    function noteCopied(unit): void {
        root.copiedUnit = unit;
        copiedReset.restart();
    }

    spacing: 0

    Timer {
        id: copiedReset
        interval: 2000
        onTriggered: root.copiedUnit = ""
    }

    Repeater {
        objectName: "failedUnitRows"
        model: root.shown

        delegate: Item {
            id: row
            required property int index
            readonly property var unit: root.units[row.index] ?? ({})
            readonly property bool userScope: row.unit.scope === "user"

            width: root.width
            height: CortetsuDesign.tabHeight

            // Under the banner's own icon; the name keeps its column.
            CortetsuAppIcon {
                objectName: "failedUnitIcon"
                anchors.right: nameText.left
                anchors.rightMargin: CortetsuDesign.spacingStandard
                anchors.verticalCenter: parent.verticalCenter
                size: CortetsuTypography.iconSmallPx
                source: ProcessIcons.unitSource(row.unit.unit ?? "", "")
                glyph: ProcessIcons.unitGlyph(row.unit.unit ?? "", "")
            }

            CortetsuText {
                id: nameText
                objectName: "failedUnitName"
                anchors.left: parent.left
                anchors.leftMargin: CortetsuDesign.spacingComfortable + CortetsuTypography.iconMediumPx + CortetsuDesign.spacingStandard + 3
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, row.width * 0.4)
                text: row.unit.unit ?? ""
                textSize: CortetsuTypography.bodyPx
                font.weight: Font.DemiBold
                elide: Text.ElideMiddle
            }

            CortetsuText {
                anchors.left: nameText.right
                anchors.leftMargin: CortetsuDesign.spacingStandard
                anchors.right: logButton.left
                anchors.rightMargin: CortetsuDesign.spacingStandard
                anchors.verticalCenter: parent.verticalCenter
                text: row.userScope
                    ? (row.unit.description ? qsTr("Usuario · %1").arg(row.unit.description) : qsTr("Usuario"))
                    : (row.unit.description ?? "")
                color: CortetsuDesign.colorOnSurfaceMuted
                textSize: CortetsuTypography.bodySmallPx
                elide: Text.ElideRight
            }

            CortetsuButton {
                id: logButton
                objectName: "failedUnitLog"
                anchors.right: copyButton.left
                anchors.rightMargin: CortetsuDesign.spacingUnit
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                icon: "terminal"
                tooltipText: qsTr("Ver el registro de %1 en una terminal").arg(row.unit.unit ?? "")
                onClicked: root.logRequested(row.unit.unit ?? "", row.unit.scope ?? "system")
            }

            CortetsuButton {
                id: copyButton
                objectName: "failedUnitCopy"
                anchors.right: parent.right
                anchors.rightMargin: CortetsuDesign.spacingComfortable
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                icon: root.copiedUnit === row.unit.unit ? "check" : "content_copy"
                tooltipText: qsTr("Copiar el nombre %1").arg(row.unit.unit ?? "")
                onClicked: root.copyRequested(row.unit.unit ?? "")
            }
        }
    }

    CortetsuText {
        objectName: "failedUnitsMore"
        visible: root.units.length > root.shown
        leftPadding: CortetsuDesign.spacingComfortable + CortetsuTypography.iconMediumPx + CortetsuDesign.spacingStandard + 3
        text: qsTr("y %1 más · systemctl --failed los lista todos").arg(root.units.length - root.shown)
        color: CortetsuDesign.colorOnSurfaceMuted
        textSize: CortetsuTypography.bodySmallPx
    }
}
