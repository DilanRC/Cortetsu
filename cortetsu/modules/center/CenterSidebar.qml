pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "CenterNav.js" as Nav

// The menu: the search, then the sections by group with the state of each.
Item {
    id: root

    required property var center
    property bool collapsed: false
    readonly property alias query: search.text

    function clearQuery(): void { if (search.text) search.clear(); }
    function focusSearch(): void { search.forceActiveFocus(); search.selectAll(); }

    CortetsuSearchBar {
        id: search
        objectName: "centerSearchField"
        width: root.collapsed && !activeFocus && text === "" ? root.width : Math.max(root.width, root.collapsed ? 320 : 0)
        z: 3
        compact: true
        placeholderText: root.collapsed && !activeFocus ? "" : qsTr("Buscar en todo ( / )")
        Accessible.name: qsTr("Buscar en todas las secciones")
        Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
        Keys.onEscapePressed: { clear(); root.center.focusPage(); }
        Keys.onDownPressed: root.center.resultsItem?.focusFirst()
        onAccepted: root.center.resultsItem?.openFirst()
    }

    Flickable {
        id: flick
        anchors { top: search.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: parent.right }
        contentHeight: menu.implicitHeight
        clip: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: menu
            width: parent.width
            spacing: 2
            Accessible.role: Accessible.PageTabList
            Accessible.name: qsTr("Secciones")

            Repeater {
                model: Nav.groups()
                Column {
                    id: group
                    required property var modelData
                    width: menu.width
                    spacing: 2
                    CortetsuText {
                        visible: !root.collapsed && text.length > 0
                        text: group.modelData.title
                        leftPadding: CortetsuDesign.spacingStandard
                        topPadding: CortetsuDesign.spacingStandard
                        bottomPadding: CortetsuDesign.spacingUnit
                        textSize: CortetsuTypography.labelMediumPx
                        color: CortetsuDesign.colorOnSurfaceVariant
                    }
                    CortetsuDivider { visible: root.collapsed && group.modelData.title.length > 0; width: parent.width }
                    Repeater {
                        model: group.modelData.sections
                        Item {
                            id: row
                            required property var modelData
                            readonly property bool selected: root.center.section.id === modelData.id && !root.center.searching
                            readonly property var said: root.center.states[modelData.id]
                            readonly property var status: Nav.status(root.center.sectionOn(modelData.id), said?.code ?? "", said?.count ?? 0)
                            objectName: `centerMenu-${modelData.id}`
                            width: menu.width
                            height: 40
                            activeFocusOnTab: true
                            // On a low screen the menu follows the section and the keyboard.
                            readonly property bool wanted: selected || activeFocus
                            onWantedChanged: if (wanted) Qt.callLater(row.reveal)
                            function reveal(): void {
                                const top = row.mapToItem(menu, 0, 0).y;
                                flick.contentY = Math.max(0, Math.min(Math.max(flick.contentY, top + height - flick.height), top));
                            }
                            Accessible.role: Accessible.PageTab
                            Accessible.name: `${modelData.title}, ${status.text}`
                            Accessible.selected: selected
                            Accessible.onPressAction: root.center.go(modelData.id)
                            Keys.onReturnPressed: root.center.go(modelData.id)
                            Keys.onEnterPressed: root.center.go(modelData.id)
                            Keys.onSpacePressed: root.center.go(modelData.id)
                            Keys.onRightPressed: root.center.focusPage()
                            Keys.onUpPressed: nextItemInFocusChain(false).forceActiveFocus()
                            Keys.onDownPressed: nextItemInFocusChain(true).forceActiveFocus()

                            CortetsuSurface {
                                anchors.fill: parent
                                radiusValue: CortetsuDesign.radiusMedium
                                active: row.selected
                                focused: row.activeFocus
                                hovered: mouse.containsMouse
                                pressed: mouse.pressed
                                baseColor: "transparent"
                                hoverColor: Qt.alpha(CortetsuDesign.colorOnSurface, 0.06)
                                activeColor: CortetsuDesign.colorPrimaryContainer
                                outlined: false
                            }
                            CortetsuIcon {
                                id: glyph
                                x: root.collapsed ? (row.width - width) / 2 : CortetsuDesign.spacingStandard
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.icon
                                fill: row.selected ? 1 : 0
                                iconSize: CortetsuTypography.iconSmallPx
                                color: row.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurfaceVariant
                            }
                            CortetsuText {
                                visible: !root.collapsed
                                anchors { left: glyph.right; leftMargin: CortetsuDesign.spacingStandard; right: state.left; rightMargin: CortetsuDesign.spacingCompact; verticalCenter: parent.verticalCenter }
                                text: row.modelData.title
                                font.weight: row.selected ? Font.DemiBold : Font.Normal
                                color: row.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurface
                                elide: Text.ElideRight
                            }
                            // Active and quiet says nothing: the menu points at what needs it.
                            Row {
                                id: state
                                anchors { right: parent.right; rightMargin: root.collapsed ? 6 : CortetsuDesign.spacingStandard; verticalCenter: parent.verticalCenter }
                                spacing: CortetsuDesign.spacingUnit
                                CortetsuIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: row.status.icon.length > 0
                                    text: row.status.icon
                                    iconSize: 16
                                    color: row.status.tone === "bad" ? CortetsuDesign.colorVermillion : CortetsuDesign.colorWarning
                                }
                                CortetsuText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !root.collapsed && text.length > 0
                                    text: row.modelData.id === "home" ? "" : row.status.tone === "off" ? row.status.text : row.status.tone === "count" ? String(row.said.count) : ""
                                    textSize: CortetsuTypography.labelMediumPx
                                    color: row.selected ? CortetsuDesign.colorOnPrimaryContainer : CortetsuDesign.colorOnSurfaceVariant
                                }
                            }
                            MouseArea {
                                id: mouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                Accessible.ignored: true
                                onClicked: root.center.go(row.modelData.id)
                            }
                            CortetsuTooltip {
                                target: mouse.containsMouse ? row : null
                                placement: "right"
                                text: qsTr("%1 · %2 · G %3").arg(row.modelData.title).arg(row.status.text).arg(row.modelData.letter)
                            }
                        }
                    }
                }
            }
        }
    }
}
