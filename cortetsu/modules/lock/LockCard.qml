pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../components"
import ".."
import "../../services"
import "../../utils"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "../desktop" as Desktop

// What the lock screen shows: a whole scene (07-lockscreen, with the
// composition of Nebula's LockScene studied, not copied): the mark over a
// horizon of light, the clock, who is locked, the password capsule, what
// plays on the left, who wrote on the right, and the state of the machine
// in a bar at the foot. After a quiet while the scene goes ambient: the
// secondary parts dim, the clock stays. Keys never wait for that: they go
// to LockSurface, which owns focus, PAM and the release, so this item only
// reads PAM state and can be rendered without a session lock.
Item {
    id: root

    required property var pam
    // PAM accepted the attempt; the lock is about to be released.
    property bool accepted: false
    // False while LockSurface still waits for its first frame: only the mark,
    // the clock and the password field are built then. The sky, the widgets
    // and the usage cards come after that frame, so a locked screen is
    // covered sooner and the second monitor's surface is not queued behind
    // the first one's whole scene. A card without a surface to wait for
    // (the offscreen render checks) builds everything at once.
    property bool decorated: true
    // The «Clásico» variant (SurfaceRegistry.js, `lock`): a large clock, who
    // is locked and the password, with no sky, mark or widgets. The field,
    // its states and PAM's are the same ones; what it leaves out is not built.
    property bool classic: false
    // False in a disabled preview (Settings): nothing animates or times out.
    readonly property bool live: enabled
    // The usage probes and the sky's clock run only while the card is on screen and
    // the idle DPMS has not turned the outputs off.
    // The sky, the rings and the usage waves exist: the scene is built and is not Clásico.
    readonly property bool ambientMotion: root.decorated && !root.classic
    readonly property bool probesActive: root.visible && !CortetsuHypr.idleDpmsOff
    // The mark follows the authentication, never the other way round
    // (ADR-008): Ascended while locked, even while typing; Monster after PAM
    // rejects an attempt, until another is allowed; Cosmic once PAM accepts.
    readonly property string markPhase: accepted ? "Cosmic" : rejected ? "Monster" : "Ascended"
    property string userLabel: ""
    property string keyboardLayout: ""
    property bool capsLock: false
    property bool numLock: false
    property string batteryLabel: ""
    property bool batteryCharging: false
    property string networkLabel: ""
    // Pam.PamState: 1 Error, 2 MaxTries, 3 Failed. LockCard is rendered
    // with a plain double as well, so it reads the numbers.
    readonly property bool unavailable: root.pam.state === 1
    readonly property bool lockedOut: root.pam.state === 2
    readonly property bool failed: root.pam.state === 3
    readonly property bool rejected: failed || lockedOut
    readonly property alias passwordField: field

    readonly property bool checking: root.pam.checking ?? false

    signal focusRequested()

    // Each rejected attempt shakes the field twice in 200 ms, without bounce.
    // flashMsg fires per attempt even when the state stays Failed.
    Connections {
        target: root.pam
        function onFlashMsg(): void {
            if (root.rejected && !CortetsuDesign.reducedMotion)
                shake.restart();

        }
    }

    readonly property bool wings: width >= 1240
    // Nebula's proportions are drawn for 1080 p and follow the height.
    readonly property real unit: Math.max(0.7, Math.min(1.3, height / 1080))
    // The usage cards sit below the field and never cover it or the clock.
    // Their height does not follow `unit`, so on a short screen (1280x720)
    // two rows no longer fit: show two rows when they fit, one when only that
    // fits, none otherwise. This is LockUsageCard.implicitHeight; the runtime
    // test checks that the rects never meet.
    readonly property real usageCardHeight: CortetsuDesign.spacingUnit * 30
    readonly property real usageTop: entry.y + entry.height + 26 * unit
    readonly property real usageRoom: height - 24 * unit - usageTop
    readonly property int usageRows: width < 600 ? 0
        : usageRoom >= usageCardHeight * 2 + 14 * unit ? 2 : usageRoom >= usageCardHeight ? 1 : 0
    // What sits straight on the night sky follows the sky, not the theme:
    // Washi's ink is dark and vanished on it. Same rule as LockSky's stars.
    readonly property color sceneInk: CortetsuDesign.readable(CortetsuDesign.colorWashi, [CortetsuDesign.colorScrim], 7)
    readonly property color sceneInkMuted: CortetsuDesign.readable(CortetsuDesign.colorOnSurfaceVariant, [CortetsuDesign.colorScrim])

    // Ambient: nothing typed and nothing wrong for a while. Any key (the
    // buffer changes) or a pointer move brings the scene back at once.
    property bool ambient: false
    property real secondaryOpacity: ambient ? 0.3 : 1
    Behavior on secondaryOpacity {
        enabled: !CortetsuDesign.reducedMotion
        NumberAnimation { duration: CortetsuDesign.motionPanelMs; easing.type: Easing.OutCubic }
    }
    function wake(): void {
        root.ambient = false;
        ambientTimer.restart();
    }
    Timer {
        id: ambientTimer
        interval: 15000
        // A preview could not be woken.
        running: root.live
        onTriggered: root.ambient = root.pam.buffer.length === 0 && root.pam.state === 0 && !root.checking
    }
    Connections {
        target: root.pam
        function onBufferChanged(): void { root.wake(); }
        function onStateChanged(): void { root.wake(); }
    }
    HoverHandler { onPointChanged: root.wake() }

    // One slow clock for the sky, the rings and the usage waves. It runs only
    // where they exist (`ambientMotion`) and stops with the
    // outputs off (`probesActive`), with a disabled preview (`live`) and with
    // reduced motion; it resumes where it was.
    LockClock {
        id: motionClock
        running: root.probesActive && root.live && root.ambientMotion && !CortetsuDesign.reducedMotion
    }

    Loader {
        objectName: "lockSkyLoader"
        anchors.fill: parent
        z: -1
        active: root.ambientMotion
        asynchronous: true
        sourceComponent: LockSky {
            clockMs: motionClock.ms
            centerY: center.y + 110 * root.unit
        }
    }

    // --- Brand and user, top left ---------------------------------------------
    RowLayout {
        objectName: "lockBrand"
        x: 40 * root.unit
        y: 32 * root.unit
        spacing: CortetsuDesign.spacingStandard
        opacity: root.secondaryOpacity
        visible: !root.classic
        CortetsuText {
            text: "Cortetsu"
            textSize: CortetsuTypography.titleSmallPx
            font.weight: Font.DemiBold
            color: root.sceneInk
        }
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: CortetsuDesign.spacingSpacious
            color: Qt.alpha(root.sceneInk, 0.3)
        }
        CortetsuIcon {
            text: "person"
            iconSize: CortetsuTypography.iconSmallPx
            color: root.sceneInk
        }
        CortetsuText {
            text: root.userLabel
            Layout.maximumWidth: CortetsuDesign.spacingUnit * 80
            textSize: CortetsuTypography.bodySmallPx
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            color: root.sceneInk
        }
    }

    // --- Above the clock: sky, moon, battery (Nebula's bubbles) -------------
    // The moon's age from a known new moon (2000-01-06 18:14 UTC); a real
    // computation, not a picture.
    readonly property real moonAge: {
        void Time.date;
        const days = (Date.now() - Date.UTC(2000, 0, 6, 18, 14)) / 86400000;
        return ((days % 29.530588853) + 29.530588853) % 29.530588853;
    }
    readonly property string moonGlyph: ["🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘"][Math.round(moonAge / 29.530588853 * 8) % 8]

    // --- Centre: the mark, large, and the time (Clásico: the time alone) ---
    ColumnLayout {
        id: center
        objectName: "lockCenter"
        x: (root.width - width) / 2
        y: root.height * (root.classic ? 0.36 : 0.40) - height / 2
        spacing: 0

        Loader {
            active: !root.classic
            visible: active
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 220 * root.unit
            Layout.preferredHeight: 220 * root.unit
            sourceComponent: Item {
                anchors.fill: parent

                LockBlackHole {
                    anchors.centerIn: parent
                    width: parent.width * 0.7
                    height: width
                    clockMs: motionClock.ms
                    playing: !!Players.active?.isPlaying
                    tone: root.accepted ? CortetsuDesign.colorSuccess : root.rejected ? CortetsuDesign.colorVermillion : CortetsuDesign.colorPrimary
                }

                // Acceptance lights a halo around the mark before the release.
                Rectangle {
                    objectName: "lockAcceptedHalo"
                    anchors.centerIn: parent
                    width: parent.width
                    height: width
                    scale: root.accepted ? 1.25 : 1.1
                    radius: width / 2
                    color: Qt.alpha(root.accepted ? CortetsuDesign.colorSuccess : root.rejected ? CortetsuDesign.colorVermillion : CortetsuDesign.colorPrimary,
                        root.accepted ? 0.22 : root.rejected ? 0.2 : 0.10)
                    border.width: root.accepted ? 3 : 0
                    border.color: Qt.alpha(CortetsuDesign.colorSuccess, 0.6)
                    Behavior on scale { enabled: !CortetsuDesign.reducedMotion; NumberAnimation { duration: CortetsuDesign.motionPanelMs; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: CortetsuDesign.motionPopoverMs } }
                }
                CortetsuEvolvingMark {
                    id: mark
                    objectName: "lockMark"
                    anchors.fill: parent
                    phase: root.markPhase
                            animated: !CortetsuDesign.reducedMotion && root.live
                    monochrome: true
                    monochromeColor: root.rejected ? CortetsuDesign.colorVermillion
                        : root.accepted ? CortetsuDesign.colorSuccess : root.sceneInk
                }
            }
        }
        CortetsuText {
            objectName: "lockClock"
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 8 * root.unit
            text: Time.timeStr
            textSize: Math.round((root.classic ? 168 : 84) * root.unit)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            color: root.sceneInk
            style: Text.Raised
            styleColor: Qt.alpha(CortetsuDesign.colorSumi, 0.4)
        }
        CortetsuText {
            Layout.alignment: Qt.AlignHCenter
            text: CortetsuRegional.formatDate(Time.date, "longDay", true)
            textSize: CortetsuTypography.titleSmallPx
            color: Qt.alpha(root.sceneInk, 0.85)
        }
        CortetsuText {
            objectName: "lockUser"
            visible: root.classic
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: Math.min(480, root.width - CortetsuDesign.spacingSection * 2)
            Layout.topMargin: 20 * root.unit
            text: root.userLabel
            textSize: CortetsuTypography.bodyLargePx
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            color: root.sceneInk
        }
    }

    ColumnLayout {
        id: entry
        x: (root.width - width) / 2
        y: center.y + center.height + 24 * root.unit
        width: Math.min(root.width - CortetsuDesign.spacingSection * 2, 340)
        spacing: CortetsuDesign.spacingCompact

        Rectangle {
            id: field
            objectName: "lockPasswordField"
            Layout.fillWidth: true
            implicitHeight: CortetsuDesign.spacingUnit * 14
            radius: height / 2
            color: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.82)
            border.width: root.rejected ? 2 : root.accepted ? 2 : 1.5
            border.color: root.rejected ? CortetsuDesign.colorVermillion
                : root.accepted ? CortetsuDesign.colorSuccess : Qt.alpha(CortetsuDesign.colorPrimary, 0.8)
            transform: Translate { id: nudge }

            CortetsuIcon {
                id: lockIcon
                anchors.left: parent.left
                anchors.leftMargin: CortetsuDesign.spacingUnit * 5
                anchors.verticalCenter: parent.verticalCenter
                text: root.accepted ? "lock_open" : root.rejected ? "lock_reset" : "lock"
                iconSize: CortetsuTypography.iconMediumPx
                color: root.rejected ? CortetsuDesign.colorVermillion
                    : root.accepted ? CortetsuDesign.colorSuccess : CortetsuDesign.colorOnSurfaceVariant
            }

            CortetsuText {
                anchors.left: lockIcon.right
                anchors.right: capsBadge.visible ? capsBadge.left : parent.right
                anchors.margins: CortetsuDesign.spacingStandard
                anchors.verticalCenter: parent.verticalCenter
                text: root.accepted ? qsTr("Desbloqueando…")
                    : root.checking ? qsTr("Comprobando…")
                    : root.pam.buffer.length ? "• ".repeat(root.pam.buffer.length) : qsTr("Contraseña")
                // Typed characters show as coloured dots (below); the text
                // stays for screen readers and the tests.
                opacity: root.pam.buffer.length && !root.checking && !root.accepted ? 0 : 1
                textSize: CortetsuTypography.bodyLargePx
                color: root.accepted ? CortetsuDesign.colorSuccess
                    : root.pam.buffer.length ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
                elide: Text.ElideLeft
            }

            // One dot per character fades in using the scheme's colours
            // (Nebula's input), at most twelve.
            Row {
                objectName: "lockTypedDots"
                anchors.left: lockIcon.right
                anchors.leftMargin: CortetsuDesign.spacingStandard
                anchors.verticalCenter: parent.verticalCenter
                spacing: CortetsuDesign.spacingCompact
                visible: root.pam.buffer.length > 0 && !root.checking && !root.accepted
                Repeater {
                    model: Math.min(root.pam.buffer.length, 12)
                    delegate: Rectangle {
                        required property int index
                        width: CortetsuDesign.spacingUnit * 3.5
                        height: width
                        radius: [7, 4, 7][index % 3]
                        rotation: index % 3 === 1 ? 45 : 0
                        color: [CortetsuDesign.colorPrimary, CortetsuDesign.colorIndicator, CortetsuDesign.colorSecondary][index % 3]
                        opacity: 0
                        Component.onCompleted: opacity = 1
                        Behavior on opacity { enabled: !CortetsuDesign.reducedMotion; NumberAnimation { duration: CortetsuDesign.motionFastMs } }
                    }
                }
            }

            // Caps Lock matters while typing a password, so it sits in the field.
            CortetsuText {
                id: capsBadge
                objectName: "lockCapsLock"
                anchors.right: parent.right
                anchors.rightMargin: CortetsuDesign.spacingUnit * 5
                anchors.verticalCenter: parent.verticalCenter
                visible: root.capsLock
                text: qsTr("Bloq Mayús")
                textSize: CortetsuTypography.labelSmallPx
                font.weight: Font.DemiBold
                color: CortetsuDesign.colorWarning
            }

            // design-lint: allow a11y-unnamed-control: the card only hands the keyboard back, which it already has
            MouseArea {
                anchors.fill: parent
                onClicked: root.focusRequested()
            }

            SequentialAnimation {
                id: shake
                // design-lint: allow token-literal-duration: four 50 ms legs make the 200 ms budget
                NumberAnimation { target: nudge; property: "x"; to: -8; duration: 50; easing.type: Easing.OutCubic }
                NumberAnimation { target: nudge; property: "x"; to: 8; duration: 50; easing.type: Easing.OutCubic } // design-lint: allow token-literal-duration: part of the 200 ms shake
                NumberAnimation { target: nudge; property: "x"; to: -4; duration: 50; easing.type: Easing.OutCubic } // design-lint: allow token-literal-duration: part of the 200 ms shake
                NumberAnimation { target: nudge; property: "x"; to: 0; duration: 50; easing.type: Easing.OutCubic } // design-lint: allow token-literal-duration: part of the 200 ms shake
            }
        }

        // Under the field: what went wrong, or that PAM is ready.
        Item {
            Layout.fillWidth: true
            implicitHeight: Math.max(message.implicitHeight, ready.implicitHeight)

            CortetsuText {
                id: message
                objectName: "lockMessage"
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                opacity: root.pam.state > 0 && !root.checking ? 1 : 0
                // Too many attempts is its own state: it used to be shadowed by
                // the wrong-password text and was never shown.
                text: root.lockedOut
                    ? qsTr("Demasiados intentos. Espera antes de volver a probar.")
                    : root.failed
                        ? qsTr("Contraseña incorrecta. Inténtalo de nuevo.")
                        : qsTr("La autenticación no está disponible")
                textSize: CortetsuTypography.bodySmallPx
                color: CortetsuDesign.colorVermillion
            }

            RowLayout {
                id: ready
                objectName: "lockReady"
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.pam.state === 0
                opacity: root.accepted ? 1 : root.secondaryOpacity
                spacing: CortetsuDesign.spacingCompact
                Rectangle {
                    Layout.preferredWidth: CortetsuDesign.spacingCompact
                    Layout.preferredHeight: CortetsuDesign.spacingCompact
                    radius: height / 2
                    color: root.checking ? CortetsuDesign.colorWarning : CortetsuDesign.colorSuccess
                }
                CortetsuText {
                    text: root.accepted ? qsTr("Autenticación correcta")
                        : root.checking ? qsTr("PAM comprueba la contraseña") : qsTr("Escribe para desbloquear · Intro confirma")
                    textSize: CortetsuTypography.labelSmallPx
                    font.weight: root.accepted ? Font.DemiBold : Font.Normal
                    color: root.accepted ? CortetsuDesign.colorSuccess : root.sceneInkMuted
                }
            }
        }
    }

    // The rest of the scene, built after the first frame (see `decorated`).
    // Asynchronous: the incubator works between frames, so neither monitor's
    // lock surface stalls while the other one fills in.
    Loader {
        objectName: "lockDecor"
        anchors.fill: parent
        active: root.decorated
        asynchronous: true
        sourceComponent: Item {
            anchors.fill: parent

            Loader {
                anchors.fill: parent
                active: !root.classic
                sourceComponent: Item {
                    Row {
                        objectName: "lockBubbles"
                        x: (root.width - width) / 2
                        y: center.y - height - 24 * root.unit
                        // On a very short screen there is no room above the mark.
                        visible: y >= 8
                        spacing: 22 * root.unit
                        opacity: root.secondaryOpacity
                        LockBubble {
                            visible: !!Weather.cc
                            icon: Weather.icon
                            text: Weather.temp
                        }
                        LockBubble {
                            glyph: root.moonGlyph
                            text: qsTr("Luna")
                        }
                        LockBubble {
                            visible: CortetsuPower.hasBattery
                            ring: CortetsuPower.value
                        }
                    }

                    LockMusicCard {
                        objectName: "lockMedia"
                        visible: root.wings && !!player
                        opacity: root.secondaryOpacity
                        width: Math.round(300 * root.unit)
                        // Left of the clock and clear of the field, which is wider than the mark.
                        x: Math.min(center.x - 70 * root.unit, entry.x - 24 * root.unit) - width
                        y: center.y + center.height / 2 - height / 2
                        onHandBackFocus: root.focusRequested()
                    }

                    LockMissed {
                        objectName: "lockMissed"
                        visible: root.wings && !CortetsuConfig.lockHideNotifs && apps.length > 0
                        opacity: root.secondaryOpacity
                        width: Math.round(320 * root.unit)
                        x: Math.max(center.x + center.width + 70 * root.unit, entry.x + entry.width + 24 * root.unit)
                        y: center.y + center.height / 2 - height / 2
                    }

                    // The machine under the password (Nebula's usage cards): two rows of
                    // three real readings with a minute of history; probes run only while
                    // the lock is on screen and the outputs are lit.
                    Desktop.ServiceUse { target: Cpu; active: root.probesActive }
                    Desktop.ServiceUse { target: Gpu; active: root.probesActive }
                    Desktop.ServiceUse { target: Memory; active: root.probesActive }
                    Desktop.ServiceUse { target: Storage; active: root.probesActive }
                    Desktop.ServiceUse { target: NetworkUsage; active: root.probesActive }

                    Grid {
                        objectName: "lockStatusBar"
                        visible: root.usageRows > 0
                        columns: 3
                        spacing: 14 * root.unit
                        x: (root.width - width) / 2
                        y: root.usageTop
                        opacity: root.secondaryOpacity

                        LockUsageCard { clockMs: motionClock.ms; label: qsTr("CPU"); icon: "memory"; fraction: Cpu.percentage; text: `${Math.round(Cpu.percentage * 100)} %`
                            subText: Cpu.temperature > 0 ? qsTr("%1 °C").arg(Math.round(Cpu.temperature)) : "" }
                        LockUsageCard {
                            clockMs: motionClock.ms
                            label: qsTr("GPU"); icon: "developer_board"
                            fraction: Gpu.type !== Gpu.noneType ? Gpu.percentage : -1
                            text: Gpu.type !== Gpu.noneType ? `${Math.round(Gpu.percentage * 100)} %` : qsTr("En reposo")
                        }
                        LockUsageCard { clockMs: motionClock.ms; label: qsTr("Memoria"); icon: "memory_alt"; fill: CortetsuDesign.colorIndicator
                            fraction: Memory.total > 0 ? Memory.percentage : -1; text: Memory.total > 0 ? `${Math.round(Memory.percentage * 100)} %` : "—"
                            subText: Memory.total > 0 ? qsTr("%1 GB en uso").arg((Memory.used / 1048576).toFixed(1)) : "" }
                        LockUsageCard {
                            clockMs: motionClock.ms
                            visible: root.usageRows > 1
                            label: CortetsuPower.hasBattery ? qsTr("Batería") : qsTr("Energía"); icon: CortetsuPower.hasBattery ? Icons.getBatteryIcon(CortetsuPower.value, root.batteryCharging) : "power"
                            fraction: CortetsuPower.hasBattery ? CortetsuPower.value : -1
                            text: CortetsuPower.hasBattery ? root.batteryLabel.replace(qsTr("Batería "), "") : qsTr("Enchufado")
                            subText: CortetsuPower.hasBattery && root.batteryCharging ? qsTr("Cargando") : ""
                        }
                        LockUsageCard {
                            clockMs: motionClock.ms
                            visible: root.usageRows > 1
                            label: qsTr("Disco"); icon: "hard_drive"; fill: CortetsuDesign.colorSecondary
                            fraction: Storage.primaryDisk ? Storage.percentage : -1
                            text: Storage.primaryDisk ? `${Math.round(Storage.percentage * 100)} %` : "—"
                            subText: Storage.primaryDisk ? (Storage.primaryDisk.mount ?? "") : ""
                        }
                        LockUsageCard {
                            clockMs: motionClock.ms
                            visible: false
                            label: qsTr("Temperatura"); icon: "thermostat"
                            fraction: Cpu.temperature > 0 ? Math.min(1, Cpu.temperature / 100) : -1
                            text: Cpu.temperature > 0 ? qsTr("%1 °C").arg(Math.round(Cpu.temperature)) : "—"
                        }
                        LockUsageCard {
                            clockMs: motionClock.ms
                            id: netCard
                            visible: root.usageRows > 1
                            function speed(bytes: var): string {
                                if (bytes === null)
                                    return qsTr("Sin dato");
                                return bytes >= 1048576 ? qsTr("%1 MB/s").arg((bytes / 1048576).toFixed(1)) : qsTr("%1 KB/s").arg(Math.round(bytes / 1024));
                            }
                            label: root.networkLabel; icon: CortetsuNetwork.activeEthernet ? "cable" : (CortetsuNetwork.active ? "wifi" : "wifi_off")
                            fill: CortetsuDesign.colorIndicator
                            fraction: -1
                            text: ""
                            // Nebula's speed pills: down and up, each with its arrow.
                            Column {
                                x: CortetsuDesign.spacingComfortable
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: CortetsuDesign.spacingStandard
                                spacing: CortetsuDesign.spacingCompact
                                Repeater {
                                    model: [["arrow_downward", NetworkUsage.downloadSpeed], ["arrow_upward", NetworkUsage.uploadSpeed]]
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: CortetsuDesign.spacingUnit * 38
                                        height: CortetsuDesign.spacingUnit * 7
                                        radius: height / 2
                                        color: Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.7)
                                        Rectangle {
                                            x: CortetsuDesign.spacingUnit; anchors.verticalCenter: parent.verticalCenter
                                            width: CortetsuDesign.spacingUnit * 5; height: width; radius: height / 2
                                            color: Qt.alpha(CortetsuDesign.colorIndicator, 0.22)
                                            CortetsuIcon { anchors.centerIn: parent; text: parent.parent.modelData[0]; iconSize: 13; color: CortetsuDesign.colorIndicator }
                                        }
                                        CortetsuText {
                                            x: CortetsuDesign.spacingUnit * 8; anchors.verticalCenter: parent.verticalCenter
                                            text: netCard.speed(parent.modelData[1])
                                            textSize: CortetsuTypography.labelSmallPx
                                            font.features: ({ "tnum": 1 })
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Clásico keeps one reading: how much battery is left.
            CortetsuText {
                objectName: "lockBattery"
                visible: root.classic && CortetsuPower.hasBattery
                x: root.width - width - 40 * root.unit
                y: root.height - height - 40 * root.unit
                opacity: root.secondaryOpacity
                text: root.batteryCharging ? qsTr("%1 · cargando").arg(root.batteryLabel) : root.batteryLabel
                textSize: CortetsuTypography.bodySmallPx
                color: root.sceneInk
            }

            // Power and the greeter, at the bottom left (Nebula keeps them there).
            LockSessionControls {
                objectName: "lockSessionControls"
                x: 40 * root.unit
                y: root.height - height - 32 * root.unit
                opacity: root.secondaryOpacity
                onHandBackFocus: root.focusRequested()
            }
        }
    }
}
