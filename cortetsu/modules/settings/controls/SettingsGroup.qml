pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../Material.js" as Material

// One subject of a settings page, in one of three containers:
// "cards" is its name over one 64 px card per setting; "boxed" is one card
// holding 44 px rows parted by hairlines, for dense lists and facts;
// "expander" is a 64 px header card that keeps secondary rows folded away.
ColumnLayout {
    id: root

    property string title: ""
    property string detail: ""
    property string icon: ""
    // "cards" | "boxed" | "expander"
    property string layoutMode: "cards"
    property bool collapsible: layoutMode === "expander"
    property bool expanded: !collapsible
    readonly property string mode: root.collapsible ? "expander" : root.layoutMode
    readonly property bool boxed: root.mode !== "cards"
    // What an expander holds belongs to its header, icon included.
    readonly property bool hidesRowIcons: root.mode === "expander"
    // Controls on the header itself: the master switch of an expander.
    property alias headerControls: headerSlot.data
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

        Loader {
            anchors.fill: parent
            active: root.collapsible
            sourceComponent: SettingsCard {}
        }

        // Under the header's own controls: a press on the switch is not a fold.
        MouseArea {
            anchors.fill: parent
            enabled: root.collapsible
            cursorShape: root.collapsible ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.toggle()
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
            anchors.rightMargin: root.collapsible ? 16 + 28 + headerSlot.width + (headerSlot.width > 0 ? 12 : 0) : 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingUnit

            RowLayout {
                Layout.fillWidth: true
                spacing: CortetsuDesign.spacingComfortable

                CortetsuIcon {
                    visible: root.boxed && root.icon.length > 0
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
            }

            CortetsuText {
                Layout.fillWidth: true
                Layout.leftMargin: root.boxed && root.icon.length > 0 ? 32 : 0
                visible: text.length > 0
                text: root.detail
                textSize: CortetsuTypography.bodySmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
                wrapMode: Text.WordWrap
            }
        }

        RowLayout {
            id: headerSlot
            anchors.right: chevron.left
            anchors.rightMargin: CortetsuDesign.spacingStandard
            anchors.verticalCenter: parent.verticalCenter
            spacing: CortetsuDesign.spacingCompact
        }

        CortetsuIcon {
            id: chevron
            anchors.right: parent.right
            anchors.rightMargin: CortetsuDesign.spacingComfortable
            anchors.verticalCenter: parent.verticalCenter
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

    function toggle(): void {
        root.expanded = !root.expanded;
    }

    Item {
        // Search looks inside a folded body: the row it names opens the group.
        readonly property bool foldedBody: root.collapsible && !root.expanded
        Layout.fillWidth: true
        Layout.topMargin: root.title.length > 0 ? (root.collapsible ? 4 : 8) - root.spacing : 0
        visible: root.expanded
        implicitHeight: body.implicitHeight

        Loader {
            anchors.fill: parent
            active: root.boxed && root.panel && body.height > 0
            sourceComponent: SettingsCard {}
        }

        Repeater {
            model: root.boxed && root.panel ? body.children.length : 0

            Rectangle {
                required property int index
                readonly property Item child: body.children[index] ?? null
                function shows(item): bool {
                    return !!item && item.visible && item.height > 0 && item.width > 0;
                }
                objectName: "rowDivider"
                visible: {
                    if (!shows(child))
                        return false;
                    for (let i = 0; i < index; ++i)
                        if (shows(body.children[i]))
                            return true;
                    return false;
                }
                x: body.x
                y: child ? child.y - child.Layout.topMargin : 0
                width: body.width
                height: 1
                color: Qt.alpha(CortetsuDesign.colorOnSurface, 0.08)
            }
        }

        Repeater {
            model: root.panel && !root.boxed ? body.children.length : 0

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
            anchors.leftMargin: root.mode === "expander" && root.panel ? 24 : 0
            spacing: root.boxed && root.panel ? 0 : root.panel ? 4 : CortetsuDesign.spacingStandard
        }
    }
}
