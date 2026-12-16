pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../Material.js" as Material

// One subject, as on a Windows 11 settings page: its name as plain text over
// its cards, one card per setting. A collapsible group's header is itself a
// card, and keeps rarely used rows out of the way until asked.
ColumnLayout {
    id: root

    property string title: ""
    property string detail: ""
    property string icon: ""
    property bool collapsible: false
    property bool expanded: !collapsible
    // Without a panel the rows sit straight on the page: for chips, cards
    // and previews that carry their own surface.
    property bool panel: true
    default property alias rows: body.data
    readonly property bool isSettingsGroup: true

    // Settings rows draw their own card. Anything else a page puts in a
    // group (an arrangement, a row of buttons) gets the same card behind it.
    // ponytail: looks three levels deep, and a wrapper that mixes a row with
    // loose buttons gets no card for the buttons. If a page needs either,
    // give the wrapper an explicit opt-out instead of looking deeper.
    function carriesCards(item, depth): bool {
        if (item.settingsCard === true)
            return true;
        if (depth === 0)
            return false;
        const children = item.children ?? [];
        for (let i = 0; i < children.length; ++i)
            if (root.carriesCards(children[i], depth - 1))
                return true;
        return false;
    }

    Layout.fillWidth: true
    spacing: CortetsuDesign.spacingStandard

    Item {
        id: header
        Layout.fillWidth: true
        visible: root.title.length > 0
        implicitHeight: root.collapsible ? Math.max(64, headerColumn.implicitHeight + CortetsuDesign.spacingStandard * 2) : headerColumn.implicitHeight
        // Qt will not drop the flag from the item that holds the focus.
        activeFocusOnTab: root.collapsible || activeFocus
        Accessible.role: root.collapsible ? Accessible.Button : Accessible.Heading
        Accessible.name: root.title
        Accessible.description: root.detail
        Accessible.onPressAction: root.toggle()

        function toggleOrIgnore(): void { if (root.collapsible) root.toggle(); }
        Keys.onSpacePressed: toggleOrIgnore()
        Keys.onReturnPressed: toggleOrIgnore()
        Keys.onEnterPressed: toggleOrIgnore()

        TapHandler {
            enabled: root.collapsible
            onTapped: root.toggle()
        }
        HoverHandler {
            enabled: root.collapsible
            cursorShape: Qt.PointingHandCursor
        }

        SettingsCard {
            anchors.fill: parent
            visible: root.collapsible
        }

        Rectangle {
            anchors.fill: parent
            radius: Material.cardRadius
            visible: header.activeFocus
            color: "transparent"
            border.width: 2
            border.color: Qt.alpha(CortetsuDesign.colorWashi, 0.82)
        }

        ColumnLayout {
            id: headerColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: root.collapsible ? 16 : 2
            anchors.rightMargin: root.collapsible ? 16 : 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingUnit

            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                CortetsuIcon {
                    visible: root.collapsible && root.icon.length > 0
                    text: root.icon
                    iconSize: 16
                    color: CortetsuDesign.colorOnSurface
                }

                CortetsuText {
                    objectName: "groupTitle"
                    Layout.fillWidth: true
                    text: CortetsuDesign.labelCaps ? root.title.toUpperCase() : root.title
                    textSize: CortetsuTypography.bodyLargePx
                    font.family: CortetsuDesign.fontHeading
                    font.weight: CortetsuDesign.headingWeight
                    font.letterSpacing: CortetsuDesign.labelTracking
                    elide: Text.ElideRight
                }

                CortetsuIcon {
                    visible: root.collapsible
                    text: "expand_more"
                    iconSize: CortetsuTypography.iconSmallPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    rotation: root.expanded ? 180 : 0
                    Behavior on rotation {
                        NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
                    }
                }
            }

            CortetsuText {
                Layout.fillWidth: true
                Layout.leftMargin: root.collapsible && root.icon.length > 0 ? 32 : 0
                visible: text.length > 0
                text: root.detail
                textSize: CortetsuTypography.bodySmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
                wrapMode: Text.WordWrap
            }
        }
    }

    function toggle(): void {
        root.expanded = !root.expanded;
    }

    Item {
        Layout.fillWidth: true
        Layout.topMargin: root.title.length > 0 ? (root.collapsible ? 4 : 8) - root.spacing : 0
        visible: root.expanded
        implicitHeight: body.implicitHeight

        Repeater {
            model: root.panel ? body.children.length : 0

            SettingsCard {
                required property int index
                readonly property Item child: body.children[index] ?? null
                // A Repeater among the children has no size and takes no card.
                visible: !!child && child.visible && child.height > 0 && child.width > 0
                    && !root.carriesCards(child, 3)
                x: child ? child.x - child.Layout.leftMargin : 0
                y: child ? child.y - child.Layout.topMargin : 0
                width: body.width
                height: child ? child.height + child.Layout.topMargin + child.Layout.bottomMargin : 0
            }
        }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: root.panel ? 4 : CortetsuDesign.spacingStandard
        }
    }
}
