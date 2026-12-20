pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../components"
import ".."
import "../../theme"
import "../pomodoro"
import "../CortetsuTypography.js" as CortetsuTypography
import "../pomodoro/PomodoroModel.js" as Model

Item {
    id: root

    required property var screenState
    // Pomodoro service (one per shell) and the helper own the state and every
    // transition; this card used to keep its own copy of both and re-read the
    // state file without reloading it.
    readonly property var pomodoro: Pomodoro.state
    property double nowMs: Date.now()
    readonly property string command: Model.primaryCommand(pomodoro)
    readonly property string actionLabel: command === "resume" ? qsTr("Reanudar") : command === "pause" ? qsTr("Pausar") : qsTr("Iniciar")
    readonly property string actionIcon: command === "pause" ? "pause" : "play_arrow"

    function phaseLabel(): string {
        if (pomodoro.phase === "FOCUS")
            return qsTr("Sesión de concentración");
        if (pomodoro.phase === "BREAK")
            return qsTr("Descanso corto");
        if (pomodoro.phase === "LONG_BREAK")
            return qsTr("Descanso largo");
        if (pomodoro.phase === "TIMER")
            return qsTr("Temporizador");
        if (pomodoro.phase === "PAUSED")
            return Model.isTimer(pomodoro) ? qsTr("Temporizador en pausa") : qsTr("En pausa");
        return qsTr("Listo para concentrarse");
    }

    function sessionsLabel(count: int): string {
        return count === 1 ? qsTr("1 sesión") : qsTr("%1 sesiones").arg(count);
    }

    onPomodoroChanged: nowMs = Date.now()

    SystemClock {
        enabled: (root.screenState?.dashboard ?? false) && Pomodoro.running
        precision: SystemClock.Seconds
        onDateChanged: root.nowMs = Date.now()
    }

    // A margin note: the time left in ink, the phase, a brush of progress.
    ColumnLayout {
        anchors.fill: parent
        spacing: CortetsuDesign.spacingCompact

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingCompact

            Text {
                text: "心"
                font.family: CortetsuDesign.fontKanji
                font.pixelSize: CortetsuTypography.labelLargePx
                color: CortetsuDesign.colorIndicator
                opacity: 0.85
            }

            DashLabel { text: qsTr("CONCENTRACIÓN") }

            Item { Layout.fillWidth: true }

            CortetsuText {
                text: root.sessionsLabel(Number(root.pomodoro.completedSessions || 0))
                textSize: CortetsuTypography.labelSmallPx
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingStandard

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                DashInk {
                    text: Model.timeLeft(root.pomodoro, root.nowMs)
                    textSize: CortetsuTypography.inkLinePx
                }

                CortetsuText {
                    Layout.fillWidth: true
                    text: root.phaseLabel()
                    textSize: CortetsuTypography.bodySmallPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            CortetsuButton {
                compact: true
                icon: root.actionIcon
                label: root.actionLabel
                active: Pomodoro.running
                disabled: Pomodoro.busy
                onClicked: Pomodoro.run(root.command)
            }
        }

        // The progress brush. At rest it has nothing to show and its empty
        // track would read as a second rule above the DashRule below, so it
        // fades out but keeps its place: starting a session moves nothing.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            opacity: root.pomodoro.phase === "IDLE" || root.pomodoro.phase === undefined ? 0 : 1
            CortetsuBrushStroke { anchors.fill: parent; ink: CortetsuDesign.colorWashi; inkAlpha: 0.08 }
            CortetsuBrushStroke {
                height: parent.height
                width: Math.max(height * 3, parent.width * Model.progress(root.pomodoro, root.nowMs))
                visible: Model.progress(root.pomodoro, root.nowMs) > 0
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.pomodoro.phase !== "IDLE" && root.pomodoro.phase !== undefined

            Item { Layout.fillWidth: true }

            CortetsuButton {
                compact: true
                icon: Model.isBreak(root.pomodoro.phase) ? "skip_next" : "restart_alt"
                label: Model.isBreak(root.pomodoro.phase) ? qsTr("Saltar") : Model.isTimer(root.pomodoro) ? qsTr("Cancelar") : qsTr("Reiniciar")
                disabled: Pomodoro.busy
                onClicked: Pomodoro.run(Model.isBreak(root.pomodoro.phase) ? "skip" : Model.isTimer(root.pomodoro) ? "cancel" : "reset")
            }
        }
    }
}
