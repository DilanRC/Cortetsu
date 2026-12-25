pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../../components"
import "../../../theme"
import "../../pomodoro"
import "../../pomodoro/PomodoroModel.js" as Model
import "../../CortetsuTypography.js" as CortetsuTypography

// The Pomodoro of the shell, on the desktop: what is left of the phase inside
// its circle, and the one button that makes sense now.
RowLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: focus
    property double nowMs: Date.now()
    readonly property var pomodoro: Pomodoro.state
    readonly property string command: Model.primaryCommand(pomodoro)
    readonly property bool idle: !Model.isRunning(Model.countedPhase(pomodoro))
    onPomodoroChanged: nowMs = Date.now()

    spacing: widget.px(CortetsuDesign.spacingStandard)

    SystemClock {
        enabled: focus.widget.live && Pomodoro.running
        precision: SystemClock.Seconds
        onDateChanged: focus.nowMs = Date.now()
    }

    CortetsuEnso {
        Layout.preferredWidth: height
        Layout.fillHeight: true
        value: Model.progress(focus.pomodoro, focus.nowMs)
        ink: Model.isBreak(Model.countedPhase(focus.pomodoro)) ? CortetsuDesign.colorIndicator : CortetsuDesign.colorPrimary
        CortetsuText {
            anchors.centerIn: parent
            text: Model.timeLeft(focus.pomodoro, focus.nowMs)
            textSize: focus.widget.px(CortetsuTypography.titleMediumPx)
            font.features: ({ "tnum": 1 })
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: focus.widget.px(CortetsuDesign.spacingCompact)
        CortetsuText {
            Layout.fillWidth: true
            text: focus.pomodoro.phase === "PAUSED" ? qsTr("En pausa")
                : focus.idle ? qsTr("Listo para concentrarse")
                : Model.isTimer(focus.pomodoro) ? qsTr("Temporizador")
                : Model.isBreak(focus.pomodoro.phase) ? qsTr("Descanso") : qsTr("Concentración")
            textSize: focus.widget.px(CortetsuTypography.bodyPx)
            color: CortetsuDesign.colorOnSurfaceVariant
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        RowLayout {
            spacing: CortetsuDesign.spacingUnit
            CortetsuButton {
                objectName: "focusWidgetPrimary"
                compact: true
                icon: focus.command === "pause" ? "pause" : "play_arrow"
                label: focus.command === "pause" ? qsTr("Pausar") : focus.command === "resume" ? qsTr("Seguir") : qsTr("Iniciar")
                disabled: focus.widget.editing || Pomodoro.busy
                onClicked: Pomodoro.run(focus.command)
            }
            CortetsuButton {
                compact: true
                visible: !focus.idle
                icon: "close"
                label: ""
                tooltipText: qsTr("Terminar")
                disabled: focus.widget.editing || Pomodoro.busy
                onClicked: Pomodoro.run(Model.isTimer(focus.pomodoro) ? "cancel" : "reset")
            }
        }
    }
}
