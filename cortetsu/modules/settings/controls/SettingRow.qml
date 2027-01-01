pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../Material.js" as Material
import "PreferenceDefault.js" as PreferenceDefault

// The shared anatomy of a setting: its icon if it has one of its own, what it
// is and what it does, and on the right one control or the value. Alone it is
// a 64 px card; inside a boxed group or an expander it is a 44 px line of the
// group's card. A row that reports a failure says so in place of its
// description.
Item {
    id: root

    property string title: ""
    property string detail: ""
    // "" | "busy" | "error"
    property string status: ""
    property string statusText: ""
    // Set by the rows that react to a click anywhere on them; the keyboard
    // reaches them too, and Enter and Space are the same click.
    property bool interactive: false
    // Qt will not drop the flag from the item that holds the focus.
    activeFocusOnTab: root.interactive && (!root.disabled || root.activeFocus)
    Accessible.role: root.interactive ? Accessible.Button : Accessible.NoRole
    Accessible.name: root.title
    Accessible.description: root.detail
    Accessible.focusable: root.activeFocusOnTab
    Accessible.onPressAction: root.press()
    Keys.onReturnPressed: event => event.accepted = root.press()
    Keys.onEnterPressed: event => event.accepted = root.press()
    Keys.onSpacePressed: event => event.accepted = root.press()
    function press(): bool {
        if (!root.interactive || root.disabled)
            return false;
        root.clicked();
        return true;
    }
    property bool disabled: false
    // The glyph before the labels. Never inherited from the group: a column
    // of the same icon tells nothing apart.
    property string leadingIcon: ""
    property Item group: null
    readonly property string glyph: group?.hidesRowIcons === true ? "" : leadingIcon
    // The group draws one card for all its rows.
    readonly property bool grouped: group?.boxed === true
    property bool compact: grouped
    // A fact to scan: the label steps back and the value leads, in tabular figures.
    property bool propertyStyle: false
    readonly property bool settingsCard: true
    // A row that keeps its own control usable while the rest of it is off.
    property bool dimmed: disabled
    // A failure is always read whole, however long.
    property int detailMaxLines: 2

    function findGroup(): void {
        let item = root.parent;
        while (item && item.isSettingsGroup !== true)
            item = item.parent;
        root.group = item;
    }
    onParentChanged: root.findGroup()
    Component.onCompleted: root.findGroup()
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
    implicitHeight: Math.max(root.compact ? 44 : 64,
                             labels.implicitHeight + (root.compact ? 12 : CortetsuDesign.spacingStandard * 2),
                             trailingSlot.implicitHeight + (root.compact ? 8 : CortetsuDesign.spacingStandard))

    Loader {
        anchors.fill: parent
        active: !root.grouped
        sourceComponent: SettingsCard {}
    }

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
        radius: Material.cardRadius
        color: CortetsuDesign.colorOnSurface
        opacity: root.hovered ? 0.05 : 0
        Behavior on opacity {
            NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
        }
    }

    Rectangle {
        objectName: "focusRing"
        anchors.fill: parent
        radius: Material.cardRadius
        visible: root.activeFocus
        color: "transparent"
        border.width: 2
        border.color: Qt.alpha(CortetsuDesign.colorWashi, 0.82)
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: CortetsuDesign.spacingComfortable
        anchors.rightMargin: CortetsuDesign.spacingComfortable
        spacing: CortetsuDesign.spacingComfortable

        CortetsuIcon {
            objectName: "rowIcon"
            visible: root.glyph.length > 0
            text: root.glyph
            iconSize: 16
            color: CortetsuDesign.colorOnSurface
            opacity: labels.opacity
            Accessible.ignored: true
        }

        ColumnLayout {
            id: labels
            opacity: root.dimmed ? 0.52 : 1
            Layout.fillWidth: true
            spacing: 1

            CortetsuText {
                Layout.fillWidth: true
                text: root.title
                textSize: root.propertyStyle || root.compact ? CortetsuTypography.bodyPx : CortetsuTypography.bodyLargePx
                color: root.propertyStyle ? CortetsuDesign.colorOnSurfaceVariant : CortetsuDesign.colorOnSurface
                // A setting's name is never cut: the card grows.
                wrapMode: Text.WordWrap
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
                    ? CortetsuDesign.dangerText
                    : CortetsuDesign.colorOnSurfaceVariant
                wrapMode: Text.WordWrap
                maximumLineCount: root.status === "error" ? 100 : root.detailMaxLines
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
            // A control that is off dims itself: dimming it a second time left
            // its text under 2:1.
            readonly property bool off: Array.from(children).some(child => (child.item ?? child).disabled === true)
            opacity: root.dimmed && !trailingSlot.off ? labels.opacity : 1
            Layout.alignment: Qt.AlignVCenter
            spacing: CortetsuDesign.spacingCompact
        }
    }
}
