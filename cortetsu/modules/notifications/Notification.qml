import QtQuick
import QtQuick.Layouts
import "../"
import "../../components"
import "../../services"
import "../../utils"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "NotificationKind.js" as NotificationKind

CortetsuSurface {
    id: root

    required property var modelData
    required property var props
    required property bool expanded
    required property var screenState
    property bool hovered: false
    // Kept open from outside: a card of an open group does not expire while
    // the pointer or the keyboard is on another card of the group.
    property bool held: false
    // The front card of a group shows how many are behind it and opens them.
    property int groupCount: 1
    property bool groupOpen: false
    signal groupToggled()
    // The compact popup (SurfaceRegistry.js, components: notifications): one
    // line for the title and one for the sender and the message, the picture
    // and the actions left for when it is opened, hovered or focused. Opening
    // it shows the full card. The history always lists the full card.
    property bool compact: false
    // A critical notification is always the full card: its actions show.
    readonly property bool dense: compact && !expanded && !urgent
    // The keyboard is on the card or on one of its buttons: the action row
    // stays while Tab walks it, and the popup does not expire under it.
    // ponytail: walks up from the focused item, so it assumes the buttons stay
    // children of the card; Tab onto an action is covered in
    // test-cortetsu-notice-cards-runtime.py.
    readonly property bool focusInside: {
        for (let item = Window.activeFocusItem; item; item = item.parent)
            if (item === root)
                return true;
        return false;
    }
    // What the density changes, in one place; the children read these.
    readonly property real padding: dense ? CortetsuDesign.spacingStandard : CortetsuDesign.spacingComfortable
    readonly property real headerSpacing: dense ? CortetsuDesign.spacingCompact : CortetsuDesign.spacingStandard
    // The badge as tall as the two compact lines; the full card's own size.
    readonly property int badgeSide: dense ? 32 : 40
    readonly property int badgeIconPx: dense ? CortetsuTypography.iconSmallPx : CortetsuTypography.iconMediumPx
    readonly property int summaryPx: dense ? CortetsuTypography.bodyPx : CortetsuTypography.bodyLargePx
    readonly property int summaryLines: dense ? 1 : 2
    readonly property int senderPx: dense ? CortetsuTypography.bodySmallPx : CortetsuTypography.labelSmallPx
    // The urgency mark's shortest length, a little under the card's text.
    readonly property int accentMin: dense ? 20 : 28
    readonly property bool hasModelData: modelData !== null && modelData !== undefined
    readonly property bool closed: !hasModelData || modelData.closed
    readonly property int urgency: hasModelData ? modelData.urgency : 0
    readonly property string summary: hasModelData ? modelData.summary : ""
    readonly property string appName: hasModelData ? modelData.appName : ""
    readonly property string timeLabel: hasModelData ? modelData.timeStr : ""
    readonly property string imagePath: hasModelData ? modelData.image : ""
    readonly property string bodyText: hasModelData ? modelData.body : ""
    readonly property var notificationActions: !hidden && hasModelData && modelData.actions
        ? NotificationKind.buttons(modelData.actions, qsTr("Abrir")) : []
    readonly property bool urgent: urgency >= 2
    // The card's shape follows what the sender declares (NotificationKind.js).
    readonly property var players: Players.list
    readonly property string kind: hasModelData
        ? NotificationKind.classify(modelData, players.map(player => player.desktopEntry)) : "general"
    readonly property int progress: hasModelData ? NotificationKind.progress(modelData) : -1
    // The player that sent a media notification, for its real controls.
    readonly property var player: kind === "media"
        ? players.find(player => String(player.desktopEntry).toLowerCase()
            === String(modelData?.hints?.["desktop-entry"] ?? "").toLowerCase()) ?? null
        : null
    // Private mode shows who sent it, never what it says: no body, no
    // picture and no title, here, in the history and on the lock screen.
    readonly property bool hidden: CortetsuConfig.notificationPrivate
    readonly property string shownSummary: hidden ? qsTr("Contenido oculto") : summary
    readonly property bool showPicture: !hidden && imagePath.length > 0
    readonly property real nonAnimHeight: contentLayout.implicitHeight + root.padding * 2

    property var lockedData: null
    property bool readyToLock: false

    function syncInteraction(): void {
        if (root.lockedData)
            root.lockedData.setInteracting(root, root.hovered || root.focusInside || root.held);
    }

    function lockFor(next: var): void {
        const previous = root.lockedData;
        if (previous === next) return;
        root.lockedData = next;
        if (next) next.lock(root);
        if (previous) {
            previous.setInteracting(root, false);
            previous.unlock(root);
        }
        root.syncInteraction();
    }

    implicitHeight: nonAnimHeight
    radiusValue: CortetsuDesign.radiusMedium
    outlined: true
    focus: false
    activeFocusOnTab: true
    focused: root.activeFocus
    Accessible.role: Accessible.Notification
    Accessible.name: `${root.appName}: ${root.shownSummary}`
    Accessible.focusable: true
    Accessible.onPressAction: root.expanded = !root.expanded
    // Opaque: a popup sits over windows, and their text showed through.
    baseColor: root.urgent
        ? Qt.tint(CortetsuDesign.colorSurfaceHigh, Qt.alpha(CortetsuDesign.colorVermillion, 0.10))
        : root.hovered
            ? Qt.tint(CortetsuDesign.colorSurfaceHigh, Qt.alpha(CortetsuDesign.colorOnSurface, 0.04))
            : CortetsuDesign.colorSurfaceHigh
    outlineColor: root.activeFocus
        ? Qt.alpha(CortetsuDesign.colorWashi, 0.82)
        : root.urgent
            ? Qt.alpha(CortetsuDesign.colorVermillion, 0.48)
            : Qt.alpha(CortetsuDesign.colorOutlineVariant, root.hovered ? 0.40 : 0.22)
    opacity: root.closed ? 0 : 1
    scale: root.closed ? 0.985 : 1

    Behavior on opacity {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: CortetsuDesign.motionFastMs
            easing.type: Easing.BezierSpline
            easing.bezierCurve: CortetsuDesign.easeOut
        }
    }

    onHoveredChanged: root.syncInteraction()
    onFocusInsideChanged: root.syncInteraction()
    onHeldChanged: root.syncInteraction()

    onModelDataChanged: if (root.readyToLock) root.lockFor(root.modelData ?? null)
    Component.onCompleted: {
        root.readyToLock = true;
        root.lockFor(root.modelData ?? null);
    }
    Component.onDestruction: {
        root.readyToLock = false;
        root.lockFor(null);
    }

    // The card and its action row are one hover island. A child action can
    // receive the pointer while the card remains hovered, keeping Dismiss and
    // notification actions visible during the handoff.
    HoverHandler {
        id: notificationHover
        onHoveredChanged: root.hovered = hovered
    }

    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 3
        anchors.verticalCenter: parent.verticalCenter
        visible: root.urgent
        width: 2
        height: Math.max(root.accentMin, parent.height - root.padding * 2)
        color: CortetsuDesign.colorVermillion
        opacity: 0.88
    }

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: root.forceActiveFocus()
        onClicked: root.expanded = !root.expanded
    }

    Keys.onEnterPressed: root.expanded = !root.expanded
    Keys.onReturnPressed: root.expanded = !root.expanded
    Keys.onSpacePressed: root.expanded = !root.expanded
    Keys.onEscapePressed: if (root.hasModelData) root.modelData.close()

    ColumnLayout {
        id: contentLayout
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: root.padding
        spacing: CortetsuDesign.spacingCompact

        RowLayout {
            Layout.fillWidth: true
            spacing: root.headerSpacing

            // Same badge as the hub popouts; colorIndicator keeps 3:1 (H-37).
            CortetsuIconBadge {
                objectName: "notificationBadge"
                Layout.preferredWidth: root.badgeSide
                Layout.preferredHeight: root.badgeSide
                Layout.alignment: root.dense ? Qt.AlignVCenter : Qt.AlignTop
                icon: root.hidden ? "notifications" : NotificationKind.icon(root.kind, root.modelData)
                iconSize: root.badgeIconPx
                tone: root.urgent ? CortetsuDesign.colorVermillion : CortetsuDesign.colorIndicator
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                CortetsuText {
                    objectName: "notificationSummary"
                    Layout.fillWidth: true
                    text: root.shownSummary
                    textSize: root.summaryPx
                    wrapMode: Text.Wrap
                    maximumLineCount: root.summaryLines
                    elide: Text.ElideRight
                    font.weight: Font.DemiBold
                    color: CortetsuDesign.colorOnSurface
                }

                CortetsuText {
                    objectName: "notificationSender"
                    readonly property string sender: root.appName || qsTr("Notificación del sistema")
                    Layout.fillWidth: true
                    visible: text.length > 0
                    // Compact: the message follows the sender on this line.
                    text: root.dense && !root.hidden && root.bodyText.length > 0
                        ? `${sender} · ${root.bodyText.replace(/\s+/g, " ")}` : sender
                    textSize: root.senderPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            CortetsuButton {
                objectName: "notificationGroupToggle"
                visible: root.groupCount > 1
                Layout.alignment: root.dense ? Qt.AlignVCenter : Qt.AlignTop
                compact: true
                pill: true
                icon: root.groupOpen ? "expand_less" : "expand_more"
                label: `+${root.groupCount - 1}`
                tooltipText: root.groupOpen ? qsTr("Plegar los avisos de %1").arg(root.appName)
                    : root.groupCount === 2 ? qsTr("Ver 1 aviso más de %1").arg(root.appName)
                    : qsTr("Ver %1 avisos más de %2").arg(root.groupCount - 1).arg(root.appName)
                onClicked: root.groupToggled()
            }

            CortetsuText {
                Layout.alignment: Qt.AlignTop
                text: root.timeLabel
                textSize: CortetsuTypography.labelSmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }

        RowLayout {
            objectName: "notificationBody"
            Layout.fillWidth: true
            visible: !root.dense && !root.hidden && (root.showPicture || root.bodyText.length > 0)
            spacing: CortetsuDesign.spacingStandard

            // A message's picture is its sender: a round avatar. A capture
            // or a cover is the content: a larger tile.
            Rectangle {
                objectName: "notificationPicture"
                visible: root.showPicture && image.status !== Image.Error
                readonly property int side: root.kind === "image" ? 96 : root.kind === "message" ? 40 : 58
                Layout.preferredWidth: visible ? side : 0
                Layout.preferredHeight: visible ? (root.kind === "image" ? 64 : side) : 0
                Layout.alignment: Qt.AlignTop
                radius: root.kind === "message" ? width / 2 : CortetsuDesign.radiusSmall
                color: CortetsuDesign.colorSurfaceGlass
                clip: true

                Image {
                    id: image
                    anchors.fill: parent
                    // A picture from a file or a URL (a capture, a cover) is
                    // decoded off the GUI thread: a 4K capture used to stall the
                    // toast's arrival. Anything on an image:// provider (the
                    // icon theme, raw image data) stays synchronous, because
                    // KIconLoader is not thread-safe. The mode is set while the
                    // source is empty, in this order, never by two bindings that
                    // could settle in the other one.
                    readonly property string wanted: root.showPicture ? root.imagePath : ""
                    function load(): void {
                        source = "";
                        asynchronous = !wanted.startsWith("image://");
                        source = wanted;
                    }
                    onWantedChanged: load()
                    Component.onCompleted: load()
                    sourceSize.width: 192
                    sourceSize.height: 192
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    mipmap: true
                }
            }

            CortetsuText {
                id: body
                Layout.fillWidth: true
                text: root.hidden ? "" : root.bodyText
                textSize: CortetsuTypography.bodyPx
                maximumLineCount: root.expanded ? 8 : root.kind === "message" ? 3 : 2
                elide: Text.ElideRight
                wrapMode: Text.WordWrap
                visible: text.length > 0
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }

        // Progress the sender reports, updated in place when it replaces
        // this notification with a new value.
        RowLayout {
            objectName: "notificationProgress"
            Layout.fillWidth: true
            visible: !root.hidden && root.kind === "progress" && root.progress >= 0
            spacing: CortetsuDesign.spacingStandard
            CortetsuProgressBar {
                Layout.fillWidth: true
                value: Math.max(0, root.progress) / 100
            }
            CortetsuText {
                text: `${Math.max(0, root.progress)} %`
                textSize: CortetsuTypography.labelSmallPx
                font.features: { "tnum": 1 }
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }

        // A player's notification: its controls, through MPRIS, only for
        // what the player says it can do.
        CortetsuMediaTransport {
            objectName: "notificationMediaControls"
            Layout.fillWidth: true
            visible: !root.hidden && !!root.player
            player: root.player
            emphasised: true
        }

        RowLayout {
            Layout.fillWidth: true
            objectName: "notificationActions"
            visible: root.hovered || root.expanded || root.focusInside
                || (!root.dense && root.notificationActions.length > 0)
            spacing: CortetsuDesign.spacingCompact

            Repeater {
                model: root.notificationActions
                delegate: CortetsuButton {
                    required property int index
                    Layout.fillWidth: false
                    compact: true
                    label: root.notificationActions[index] ? root.notificationActions[index].text : ""
                    onClicked: if (root.notificationActions[index]) root.notificationActions[index].invoke()
                }
            }

            Item { Layout.fillWidth: true }

            CortetsuButton {
                compact: true
                label: qsTr("Descartar")
                danger: root.urgent
                onClicked: if (root.hasModelData) root.modelData.close()
            }
        }
    }
}
