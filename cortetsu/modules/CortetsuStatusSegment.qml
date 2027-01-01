import QtQuick
import "../components"
import "../services"
import "../theme"
import "CortetsuTypography.js" as CortetsuTypography
import "HubMetrics.js" as HubMetrics

Item {
    id: root

    // A popout or panel opened from this island is showing (CortetsuIsland).
    property bool engaged: false

    required property string volumeIcon
    required property bool volumeMuted
    required property string networkIcon
    required property string networkTooltip
    required property bool networkActive
    required property string bluetoothIcon
    required property bool bluetoothActive
    required property string batteryIcon
    // 0..1, or -1 without a laptop battery (then `batteryIcon` is shown).
    property real batteryLevel: -1
    // CortetsuPower.batteryState: charging | plugged | discharging | none
    property string batteryState: "none"
    // The full glyph a partial network reading is drawn over.
    property string networkTrack: ""
    required property bool batteryCritical
    required property string batteryTooltip
    required property bool audioVisible
    required property bool networkVisible
    required property bool bluetoothVisible
    required property bool batteryVisible
    required property bool statusPopoutsEnabled
    required property int notificationCount
    required property bool sidebarActive
    required property bool recordingActive
    property bool microphoneActive: false
    property bool microphoneMuted: false
    property string microphoneUsers: ""
    property var waiting: null
    required property bool dndActive
    required property bool idleInhibited
    required property date now
    required property bool sessionActive

    signal attachedControlRequested(string mode, real centerX)
    signal attachedControlEntered(string mode, real centerX)
    signal systemControlsEntered()
    signal systemControlsExited()
    signal detachedControlRequested(string mode)
    signal volumeMuteRequested()
    signal volumeWheel(real delta)
    signal notificationsRequested()
    signal stopRecordingRequested()
    signal toggleDndRequested()
    signal toggleMicrophoneRequested()
    signal waitingRequested()
    signal toggleIdleInhibitorRequested()
    signal calendarRequested()
    signal sessionRequested()

    // Read by Bottom Hub to locate the bell for the retained-surfaces scrim.
    readonly property Item notificationsButton: bellButton
    readonly property Item batteryControl: batteryButton
    property alias notificationCountBadge: countBadge

    property bool vertical: false
    // What waits behind «Más» here (HubLayout): the four system controls, and
    // the clock. What each takes, and the whole island, is worked out and not
    // read from what is drawn: folding one cannot ask for it back.
    property bool controlsFolded: false
    property bool dayFolded: false
    readonly property real controlsLength: {
        const sizes = [audioVisible, networkVisible, bluetoothVisible, batteryVisible].filter(shown => shown).map(() => metrics.statusButton);
        if (showValues && networkVisible && networkValue)
            sizes.push(networkText.implicitWidth);
        if (showValues && batteryVisible && batteryValue)
            sizes.push(batteryText.implicitWidth);
        // With the line after them.
        return sizes.length ? sizes.reduce((sum, size) => sum + size, 0) + sizes.length + 2 : 0;
    }
    readonly property real dayLength: (vertical ? metrics.button : metrics.clockWidth) + 1
    readonly property real fullLength: 20 + (controlsLength || 3) + dayLength + metrics.button * 2 + 1 + 2
        + (states.visible ? states.along + 1 : 0)
    // Signal and charge beside their glyphs, where the Hub has the width.
    readonly property bool showValues: !vertical && CortetsuConfig.bottomHub.statusCluster.showValues
    readonly property string networkValue: CortetsuNetwork.active ? `${Math.round(CortetsuNetwork.active.strength ?? 0)}%` : ""
    readonly property string batteryValue: CortetsuPower.hasBattery ? `${CortetsuPower.percent}%` : ""

    property string tooltipPlacement: "above"
    // Settings → Hub → density (SurfaceRegistry: bar); HubMetrics.js sizes.
    property bool compact: false
    // In the Hub's band (SurfaceRegistry: hub); read by CortetsuIsland.
    property bool banded: false
    readonly property var metrics: HubMetrics.of(compact, CortetsuDesign.rowHeight)
    readonly property real thickness: metrics.island

    // The centre of a system control along the Hub, in segment coordinates.
    function centerFor(item): real {
        return root.vertical
            ? statusRow.y + systemControls.y + item.y + item.height / 2
            : statusRow.x + systemControls.x + item.x + item.width / 2;
    }

    implicitWidth: vertical ? thickness : statusRow.implicitWidth + 20
    implicitHeight: vertical ? statusRow.implicitHeight + 20 : thickness
    width: implicitWidth
    height: implicitHeight

    component Hairline: Rectangle {
        width: root.vertical ? root.metrics.hairline : 1
        height: root.vertical ? 1 : root.metrics.hairline
        color: Qt.alpha(CortetsuDesign.colorMuted, 0.14)
    }

    CortetsuIsland {}

    HubFlow {
        id: statusRow
        vertical: root.vertical
        anchors.centerIn: parent
        // Positioners expose implicit size, but their runtime bounds must be
        // explicit for hover ownership and popup anchor calculations.
        width: implicitWidth
        height: implicitHeight
        spacing: 1

        // The four attached system controls form one hover island. Closing on
        // each individual button exit caused an enter/exit race while moving
        // between adjacent icons and while crossing into the popup window.
        HubFlow {
            id: systemControls
            visible: !root.controlsFolded
            vertical: root.vertical
            width: implicitWidth
            height: implicitHeight
            spacing: 1

            // The four icons are one pointer island. Individual MouseArea exit
            // events can arrive before the next icon enter event, so closing
            // from a child would race while moving across the cluster.
            HoverHandler {
                id: systemControlsHover
                enabled: root.statusPopoutsEnabled
                onHoveredChanged: {
                    if (hovered)
                        root.systemControlsEntered();
                    else
                        root.systemControlsExited();
                }
            }

            HubButton {
                id: volumeButton
                visible: root.audioVisible
                buttonSize: root.metrics.statusButton
                iconSize: root.metrics.icon
                icon: root.volumeIcon
                iconColor: root.volumeMuted
                    ? Qt.alpha(CortetsuDesign.colorMuted, 0.68)
                    : CortetsuDesign.colorMuted
                tooltip: root.volumeMuted ? qsTr("Activar sonido") : qsTr("Silenciar")
                tooltipOnHover: false
                tooltipPlacement: root.tooltipPlacement
                onHoveredChanged: {
                    if (hovered && root.statusPopoutsEnabled)
                        root.attachedControlEntered("audio", root.centerFor(volumeButton));
                }
                onClicked: root.volumeMuteRequested()
                takesWheel: CortetsuConfig.bar.scrollActions.volume
                onWheel: delta => root.volumeWheel(delta)
            }

            HubButton {
                id: networkButton
                visible: root.networkVisible
                buttonSize: root.metrics.statusButton
                iconSize: root.metrics.icon
                icon: root.networkIcon
                iconTrack: root.networkTrack
                indicator: root.networkActive
                tooltip: root.networkTooltip
                tooltipOnHover: false
                tooltipPlacement: root.tooltipPlacement
                onHoveredChanged: {
                    if (hovered && root.statusPopoutsEnabled)
                        root.attachedControlEntered("network", root.centerFor(networkButton));
                }
                onClicked: if (root.statusPopoutsEnabled)
                    root.attachedControlRequested("network", root.centerFor(networkButton))
            }

            // The reading, part of the button's hit area: a press opens the
            // same popout.
            CortetsuText {
                id: networkText
                objectName: "hubNetworkValue"
                visible: root.showValues && root.networkValue.length > 0 && networkButton.visible
                height: root.metrics.reading
                verticalAlignment: Text.AlignVCenter
                rightPadding: 6
                text: root.networkValue
                color: CortetsuDesign.colorMuted
                textSize: CortetsuTypography.labelMediumPx
                font.features: { "tnum": 1 }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.statusPopoutsEnabled)
                        root.attachedControlRequested("network", root.centerFor(networkButton))
                }
            }

            HubButton {
                id: bluetoothButton
                visible: root.bluetoothVisible
                buttonSize: root.metrics.statusButton
                iconSize: root.metrics.icon
                icon: root.bluetoothIcon
                indicator: root.bluetoothActive
                tooltip: qsTr("Bluetooth")
                tooltipOnHover: false
                tooltipPlacement: root.tooltipPlacement
                onHoveredChanged: {
                    if (hovered && root.statusPopoutsEnabled)
                        root.attachedControlEntered("bluetooth", root.centerFor(bluetoothButton));
                }
                onClicked: if (root.statusPopoutsEnabled)
                    root.attachedControlRequested("bluetooth", root.centerFor(bluetoothButton))
            }

            HubButton {
                id: batteryButton
                visible: root.batteryVisible
                buttonSize: root.metrics.statusButton
                iconSize: root.metrics.icon
                icon: root.batteryLevel < 0 ? root.batteryIcon : ""
                iconColor: root.batteryCritical
                    ? CortetsuDesign.colorVermillion
                    : hovered || focusVisible ? CortetsuDesign.colorWashi : CortetsuDesign.colorMuted

                // The charge as a gauge: the fill is the real level, not a
                // bucket of six; a bolt only while UPower says Charging, a
                // plug on AC without charging (full or held by a limit).
                Item {
                    objectName: "hubBatteryGauge"
                    visible: root.batteryLevel >= 0
                    anchors.centerIn: parent
                    width: 28
                    height: 15
                    readonly property color ink: batteryButton.iconColor
                    Rectangle {
                        id: gaugeBody
                        width: 25
                        height: parent.height
                        radius: 4 // design-lint: allow token-literal-radius: drawn battery glyph, sized to its 28 px pictogram
                        color: "transparent"
                        border.width: 1.5
                        border.color: Qt.alpha(parent.ink, 0.9)
                        Rectangle {
                            objectName: "hubBatteryFill"
                            x: 3
                            y: 3
                            height: parent.height - 6
                            width: Math.max(root.batteryLevel > 0 ? 2 : 0, Math.round((parent.width - 6) * Math.min(1, root.batteryLevel)))
                            radius: 1.5 // design-lint: allow token-literal-radius: drawn battery glyph, sized to its 28 px pictogram
                            color: root.batteryCritical ? CortetsuDesign.colorVermillion
                                : root.batteryState === "charging" ? CortetsuDesign.colorSuccess
                                : parent.parent.ink
                        }
                    }
                    Rectangle {
                        x: gaugeBody.width + 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 5
                        radius: 1 // design-lint: allow token-literal-radius: drawn battery glyph, sized to its 28 px pictogram
                        color: Qt.alpha(parent.ink, 0.9)
                    }
                    CortetsuIcon {
                        objectName: "hubBatteryMark"
                        anchors.centerIn: gaugeBody
                        visible: root.batteryState === "charging" || root.batteryState === "plugged"
                        text: root.batteryState === "charging" ? "bolt" : "power"
                        iconSize: 13
                        // On the fill when the fill reaches the middle, else on the empty body.
                        color: root.batteryLevel >= 0.5 ? CortetsuDesign.colorSumi : parent.ink
                    }
                }
                tooltip: root.batteryTooltip
                tooltipOnHover: false
                tooltipPlacement: root.tooltipPlacement
                onHoveredChanged: {
                    if (hovered && root.statusPopoutsEnabled)
                        root.attachedControlEntered("battery", root.centerFor(batteryButton));
                }
                onClicked: if (root.statusPopoutsEnabled)
                    root.attachedControlRequested("battery", root.centerFor(batteryButton))
            }

            // The reading, part of the button's hit area: a press opens the
            // same popout.
            CortetsuText {
                id: batteryText
                objectName: "hubBatteryValue"
                visible: root.showValues && root.batteryValue.length > 0 && batteryButton.visible
                height: root.metrics.reading
                verticalAlignment: Text.AlignVCenter
                rightPadding: 6
                text: root.batteryValue
                color: CortetsuDesign.colorMuted
                textSize: CortetsuTypography.labelMediumPx
                font.features: { "tnum": 1 }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.statusPopoutsEnabled)
                        root.attachedControlRequested("battery", root.centerFor(batteryButton))
                }
            }
        }

        Hairline { visible: !root.controlsFolded }

        Item {
            id: bellButton
            implicitWidth: root.metrics.button
            implicitHeight: root.metrics.button
            width: implicitWidth
            height: implicitHeight

            HubButton {
                anchors.fill: parent
                buttonSize: root.metrics.button
                iconSize: root.metrics.icon
                icon: "notifications"
                active: root.sidebarActive
                tooltip: qsTr("Notificaciones")
                tooltipPlacement: root.tooltipPlacement
                onClicked: root.notificationsRequested()
            }

            Rectangle {
                id: countBadge
                objectName: "notificationCountBadge"
                visible: CortetsuConfig.bottomHub.statusCluster.showNotificationCount && root.notificationCount > 0
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 1
                anchors.rightMargin: 1
                width: Math.max(height, badgeText.implicitWidth + CortetsuDesign.spacingUnit * 2)
                height: 18
                radius: height / 2
                color: CortetsuDesign.colorIndigo
                border.width: 0

                CortetsuText {
                    id: badgeText
                    anchors.centerIn: parent
                    text: root.notificationCount > 9 ? qsTr("9+") : root.notificationCount
                    // On the primary fill; colorWashi is only light in Ink.
                    color: CortetsuDesign.colorOnPrimary
                    textSize: CortetsuTypography.labelSmallPx
                }
            }
        }

        StatusPill {
            id: states
            vertical: root.vertical
            metrics: root.metrics
            tooltipPlacement: root.tooltipPlacement
            recordingActive: root.recordingActive
            microphoneActive: root.microphoneActive
            microphoneMuted: root.microphoneMuted
            microphoneUsers: root.microphoneUsers
            onToggleMicrophoneRequested: root.toggleMicrophoneRequested()
            waiting: root.waiting
            onWaitingRequested: root.waitingRequested()
            dndActive: root.dndActive
            idleInhibited: root.idleInhibited
            onStopRecordingRequested: root.stopRecordingRequested()
            onToggleDndRequested: root.toggleDndRequested()
            onToggleIdleInhibitorRequested: root.toggleIdleInhibitorRequested()
        }

        Hairline {}

        Item {
            objectName: "hubClock"
            visible: !root.dayFolded
            implicitWidth: root.vertical ? root.metrics.button : root.metrics.clockWidth
            implicitHeight: root.metrics.button
            width: implicitWidth
            height: implicitHeight
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Calendario, %1").arg(Time.timeStr)

            CortetsuSurface {
                anchors.fill: parent
                anchors.margins: 2
                radiusValue: Math.min(width, height) / 2
                baseColor: "transparent"
                hoverColor: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.72)
                outlineColor: parent.activeFocus
                    ? Qt.alpha(CortetsuDesign.colorWashi, 0.72)
                    : "transparent"
                hovered: clockMouse.containsMouse
                focused: parent.activeFocus
                outlined: parent.activeFocus
            }

            Column {
                anchors.centerIn: parent
                spacing: -2

                CortetsuText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    // A lateral Hub is narrower than "12:34 p. m.": the
                    // meridiem drops to a second line there.
                    text: root.vertical ? Time.timeStr.replace(" ", "\n") : Time.timeStr
                    horizontalAlignment: Text.AlignHCenter
                    color: CortetsuDesign.colorWashi
                    textSize: root.vertical ? CortetsuTypography.labelMediumPx : CortetsuTypography.labelLargePx
                }

                CortetsuText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    // Compact: one line; the date is in the calendar it opens.
                    visible: !root.vertical && root.metrics.clockDate
                    text: CortetsuRegional.formatDate(root.now, "weekdayDay", false)
                    // The Hub lets the wallpaper through: muted text this small fell to
                    // 4.1:1 on Washi over a dark one. The size alone sets it apart.
                    color: CortetsuDesign.colorOnSurface
                    textSize: CortetsuTypography.labelSmallPx
                }
            }

            MouseArea {
                id: clockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: parent.forceActiveFocus()
                onClicked: root.calendarRequested()
            }

            Keys.onEnterPressed: root.calendarRequested()
            Keys.onReturnPressed: root.calendarRequested()
            Keys.onSpacePressed: root.calendarRequested()
        }

        HubButton {
            buttonSize: root.metrics.button
            iconSize: root.metrics.icon
            icon: "power_settings_new"
            active: root.sessionActive
            tooltip: qsTr("Sesión")
            tooltipPlacement: root.tooltipPlacement
            activeColor: Qt.alpha(CortetsuDesign.colorVermillion, 0.74)
            iconColor: active || hovered || activeFocus
                ? CortetsuDesign.colorWashi
                : CortetsuDesign.colorMuted
            onClicked: root.sessionRequested()
        }
    }
}
