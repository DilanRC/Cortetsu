pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "PreferenceDefault.js" as PreferenceDefault

// The shared anatomy of a settings row: what it is, what it does, and on the
// right the control or the value. A row that reports a failure says so in
// place of its description.
Item {
    id: root

    property string title: ""
    property string detail: ""
    // "" | "busy" | "error"
    property string status: ""
    property string statusText: ""
    // Set by the rows that react to a click anywhere on them.
    property bool interactive: false
    property bool disabled: false
    // A glyph before the labels, in a small tile, for rows that lead
    // somewhere or name a device.
    property string leadingIcon: ""
    readonly property bool hovered: hover.hovered
    // Back to default: `preference` names a CortetsuConfig path, or the
    // caller sets `defaultValue`. Subtypes bind `resetCurrent` to what they
    // show and answer `resetRequested` through their own change signal.
    property string preference: ""
    property var defaultValue: preference.length > 0 ? CortetsuConfig.defaultOf(preference) : undefined
    property var resetCurrent
    property string defaultText: ""
    readonly property alias modified: resetButton.modified
    property alias overridden: resetButton.overridden
    property alias resetAction: resetButton.action
    property alias resetHint: resetButton.hint
    signal resetRequested(var value)
    // Children of a row go to its right-hand slot, so the handlers for the
    // row as a whole live here and report through this signal.
    signal clicked()
    default property alias trailing: trailingSlot.data

    Layout.fillWidth: true
    implicitHeight: Math.max(CortetsuDesign.rowHeight, labels.implicitHeight + CortetsuDesign.spacingStandard * 2)

    HoverHandler {
        id: hover
        enabled: root.interactive && !root.disabled
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: root.interactive && !root.disabled
        onTapped: root.clicked()
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: CortetsuDesign.radiusSmall
        color: CortetsuDesign.colorOnSurface
        opacity: root.hovered ? 0.05 : 0
        Behavior on opacity {
            NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
        }
    }

    // The first row of a group sits at y 0 and needs no line above it.
    CortetsuDivider {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: CortetsuDesign.spacingStandard
        anchors.rightMargin: CortetsuDesign.spacingStandard
        visible: root.y > 0
    }

    Rectangle {
        objectName: "focusRing"
        anchors.fill: parent
        anchors.margins: 2
        radius: CortetsuDesign.radiusSmall
        visible: root.activeFocus
        color: "transparent"
        border.width: 2
        border.color: Qt.alpha(CortetsuDesign.colorWashi, 0.82)
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: CortetsuDesign.spacingStandard
        anchors.rightMargin: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingStandard
        opacity: root.disabled ? 0.52 : 1

        Rectangle {
            visible: root.leadingIcon.length > 0
            implicitWidth: 32
            implicitHeight: 32
            radius: CortetsuDesign.materialStyle === 2 ? CortetsuDesign.radiusSmall : CortetsuDesign.radiusSmall + 2
            color: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.7)

            CortetsuIcon {
                anchors.centerIn: parent
                text: root.leadingIcon
                iconSize: CortetsuTypography.iconSmallPx
                color: CortetsuDesign.colorOnPrimaryContainer
            }
        }

        ColumnLayout {
            id: labels
            Layout.fillWidth: true
            spacing: 1

            CortetsuText {
                Layout.fillWidth: true
                text: root.title
                textSize: CortetsuTypography.bodyLargePx
                elide: Text.ElideRight
            }

            CortetsuText {
                objectName: "rowDetail"
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.status === "error" && root.statusText.length > 0
                    ? root.statusText
                    : root.status === "busy" && root.statusText.length > 0
                        ? root.statusText
                        : root.detail
                textSize: CortetsuTypography.bodySmallPx
                color: root.status === "error"
                    ? CortetsuDesign.colorVermillion
                    : CortetsuDesign.colorOnSurfaceVariant
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        ResetButton {
            id: resetButton
            preference: ""
            defaultValue: root.defaultValue
            currentValue: root.resetCurrent
            settingTitle: root.title
            defaultText: root.defaultText.length > 0 ? root.defaultText : PreferenceDefault.describe(root.defaultValue)
            enabled: !root.disabled
            onReset: value => root.resetRequested(value)
        }

        RowLayout {
            id: trailingSlot
            Layout.alignment: Qt.AlignVCenter
            spacing: CortetsuDesign.spacingCompact
        }
    }
}
