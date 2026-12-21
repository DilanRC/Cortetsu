pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../../services"
import "../CortetsuNotificationModel.js" as NotificationModel

Item {
    id: root

    required property var screenState
    // False on a screen that turned popups off; the notification still
    // goes to the history and to the popups of the other screens.
    property bool popupsHere: true
    // This screen shows a fullscreen window.
    property bool fullscreen: false
    readonly property bool suppressed: CortetsuConfig.suppressNotificationsInFullscreen
    onFullscreenChanged: refreshSlots()
    onSuppressedChanged: refreshSlots()
    required property Item sidebarPanel
    property Item osdPanel
    property Item sessionPanel

    // One slot per app, or per notification when it cannot group
    // (NotificationModel.popupSlots). Each notification keeps its own expiry.
    property var slots: []
    // Keys of the slots the user opened.
    property var opened: []
    // An open slot shows this many cards; the rest wait in the centre.
    readonly property int openLimit: 5

    function refreshSlots(): void {
        const next = NotificationModel.popupSlots(NotificationModel.popupsOn(Notifs.popups(), fullscreen, suppressed));
        // A group that shrank to one card starts closed the next time.
        const kept = opened.filter(key => next.some(slot => slot.key === key && slot.items.length > 1));
        if (kept.length !== opened.length)
            opened = kept;
        slots = next;
    }
    function toggle(key: string): void {
        opened = opened.includes(key) ? opened.filter(other => other !== key) : [...opened, key];
    }

    Component.onCompleted: refreshSlots()

    Connections {
        target: Notifs
        // Deferred: a card destroyed by the model change unlocks its item,
        // which can bump `revision` again while the model is being applied.
        function onRevisionChanged(): void { Qt.callLater(root.refreshSlots); }
    }

    implicitWidth: 320
    implicitHeight: list.implicitHeight
    // With the sidebar open the same notification is listed there; a popup
    // on top of it would cover its header (clear all, DND).
    visible: popupsHere && slots.length > 0 && !(screenState?.sidebar ?? false)

    Column {
        id: list
        anchors.fill: parent
        spacing: CortetsuDesign.spacingCompact

        // A card that moves while it is still fading in loses its `add`
        // transition, so this one finishes the fade as well.
        move: Transition {
            NumberAnimation {
                property: "opacity"
                to: 1
                duration: CortetsuDesign.motionStandardMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
            NumberAnimation {
                properties: "y"
                duration: CortetsuDesign.motionStandardMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }

        add: Transition {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: CortetsuDesign.motionStandardMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: CortetsuDesign.easeOut
            }
        }

        Repeater {
            // Keyed: a slot keeps its card while notifications join or leave it.
            model: ScriptModel { values: root.slots.map(slot => slot.key) }

            delegate: Column {
                id: slot
                objectName: "notificationSlot"
                required property int index
                required property string modelData
                readonly property string key: modelData
                readonly property var items: root.slots.find(entry => entry.key === key)?.items ?? []
                readonly property bool open: items.length > 1 && root.opened.includes(key)
                // The first card takes focus by itself, so the keyboard counts
                // once it is on one of its buttons or on another card.
                readonly property bool focusInside: {
                    for (let item = Window.activeFocusItem; item; item = item.parent)
                        if (item === slot)
                            return true;
                    return false;
                }
                readonly property bool engaged: slotHover.hovered || (focusInside && !head.activeFocus)
                // Newest first. While the pointer or the keyboard is here the
                // order stays put and newcomers go last: a newer notification
                // must not slide under a click aimed at another one's actions.
                property var order: []
                readonly property var front: order[0] ?? null
                function sync(): void {
                    order = engaged
                        ? order.filter(item => items.includes(item)).concat(items.filter(item => !order.includes(item)))
                        : [...items];
                }

                Component.onCompleted: sync()
                onEngagedChanged: sync()
                onItemsChanged: sync()
                onFrontChanged: head.expanded = CortetsuConfig.notificationOpenExpanded

                width: list.width
                spacing: CortetsuDesign.spacingCompact

                HoverHandler { id: slotHover }

                Notification {
                    id: head
                    focus: slot.index === 0
                    width: slot.width
                    modelData: slot.front
                    props: ({})
                    expanded: CortetsuConfig.notificationOpenExpanded
                    compact: CortetsuConfig.variantFor("notifications") === "compact"
                    screenState: root.screenState
                    groupCount: slot.items.length
                    groupOpen: slot.open
                    held: slot.open && slot.engaged
                    onGroupToggled: root.toggle(slot.key)
                }

                Column {
                    id: rest
                    readonly property var others: slot.open ? slot.order.slice(1) : []
                    visible: others.length > 0
                    x: CortetsuDesign.spacingStandard
                    width: slot.width - x
                    spacing: CortetsuDesign.spacingCompact

                    Repeater {
                        // By count: the card declares its own required modelData.
                        model: Math.min(rest.others.length, root.openLimit - 1)

                        delegate: Notification {
                            required property int index
                            width: rest.width
                            modelData: rest.others[index] ?? null
                            // Reused by index: another notification starts closed.
                            onModelDataChanged: expanded = CortetsuConfig.notificationOpenExpanded
                            props: ({})
                            expanded: CortetsuConfig.notificationOpenExpanded
                            compact: CortetsuConfig.variantFor("notifications") === "compact"
                            screenState: root.screenState
                            held: slot.engaged
                        }
                    }

                    CortetsuText {
                        objectName: "notificationGroupOverflow"
                        readonly property int hidden: rest.others.length - (root.openLimit - 1)
                        visible: hidden > 0
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("y %1 más en el centro de notificaciones").arg(hidden)
                        textSize: CortetsuTypography.labelSmallPx
                        color: CortetsuDesign.colorOnSurfaceVariant
                    }
                }
            }
        }
    }
}
