pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../components"
import "../../theme"
import "AlarmModel.js" as Model
import "../CortetsuTypography.js" as CortetsuTypography

// Alarms of the Calendar surface, in the Pomodoro's place. It shows the
// helper's state and sends its commands. What rings (or was lost) replaces
// the title: Posponer and Descartar are right there, and the same buttons
// are on the notification. The form is three fields; Intro in any of them
// adds, and the helper explains what it rejects.
CortetsuInkWell {
    id: card

    // The user asked to go back to the Pomodoro.
    signal pomodoroRequested()
    // The user asked for the world clock, which takes this card's place.
    signal worldRequested()

    property double nowMs: Date.now()
    property bool adding: false
    property int countBefore: 0
    readonly property bool hasRinging: Alarm.ringing.length > 0
    readonly property bool hasMissed: !hasRinging && Alarm.missed.length > 0

    function ringingText(): string {
        const first = Model.ringingTitle(Alarm.ringing[0]);
        return Alarm.ringing.length > 1 ? qsTr("%1 y %2 más").arg(first).arg(Alarm.ringing.length - 1) : first;
    }

    function submit(): void {
        if (Alarm.busy || timeField.text.trim().length === 0)
            return;
        countBefore = Alarm.alarms.length;
        adding = true;
        Alarm.add(timeField.text, daysField.text, labelField.text);
    }

    // A saved alarm clears the form; a rejected one keeps the text to fix.
    Connections {
        target: Alarm
        function onAlarmsChanged(): void {
            if (card.adding && Alarm.alarms.length > card.countBefore) {
                card.adding = false;
                timeField.clear();
                daysField.clear();
                labelField.clear();
            }
        }
        function onErrorChanged(): void {
            if (Alarm.error.length > 0)
                card.adding = false;
        }
    }

    // "Hoy" and "Mañana" follow midnight while the card is on screen.
    Timer {
        interval: 60000
        repeat: true
        running: card.visible
        onTriggered: card.nowMs = Date.now()
    }
    onVisibleChanged: if (visible) nowMs = Date.now()
    Component.onCompleted: nowMs = Date.now()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingCompact

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingCompact

            CortetsuIcon {
                visible: card.hasRinging || card.hasMissed
                text: card.hasRinging ? "alarm_on" : "alarm_off"
                color: card.hasRinging ? CortetsuDesign.colorPrimary : CortetsuDesign.colorOnSurfaceVariant
                iconSize: CortetsuTypography.iconMediumPx
            }
            CortetsuText {
                Layout.fillWidth: true
                text: card.hasRinging ? card.ringingText()
                    : card.hasMissed ? qsTr("Perdida · %1").arg(Model.ringingTitle(Alarm.missed[0]))
                    : qsTr("Alarmas")
                color: CortetsuDesign.colorOnSurface
                textSize: CortetsuTypography.labelLargePx
                elide: Text.ElideRight
                Accessible.role: card.hasRinging ? Accessible.AlertMessage : Accessible.StaticText
            }
            CortetsuButton {
                visible: card.hasRinging
                compact: true
                icon: "snooze"
                label: qsTr("Posponer")
                tooltipText: qsTr("Posponer 9 minutos")
                disabled: Alarm.busy
                onClicked: Alarm.snooze()
            }
            CortetsuButton {
                visible: card.hasRinging || card.hasMissed
                compact: true
                icon: "close"
                label: ""
                tooltipText: qsTr("Descartar")
                disabled: Alarm.busy
                onClicked: Alarm.dismiss()
            }
            CortetsuButton {
                visible: !card.hasRinging
                compact: true
                icon: "public"
                label: ""
                tooltipText: qsTr("Reloj mundial")
                onClicked: card.worldRequested()
            }
            CortetsuButton {
                // Answer first: the room is for what rings.
                visible: !card.hasRinging
                compact: true
                icon: "timer"
                label: ""
                tooltipText: qsTr("Volver al Pomodoro")
                onClicked: card.pomodoroRequested()
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: CortetsuDesign.spacingUnit
            // At most 32 rows: all of them stay alive, so Tab can reach one
            // that is scrolled out of view.
            cacheBuffer: 32 * 40
            model: Alarm.alarms
            boundsBehavior: Flickable.StopAtBounds

            CortetsuText {
                anchors.centerIn: parent
                visible: list.count === 0
                text: qsTr("Sin alarmas. Escribe una hora, p. ej. 07:30")
                color: CortetsuDesign.colorOnSurfaceVariant
                textSize: CortetsuTypography.labelMediumPx
            }

            delegate: RowLayout {
                id: row
                required property var modelData
                required property int index
                readonly property bool waiting: Model.isWaiting(modelData)

                width: list.width
                height: 36
                spacing: CortetsuDesign.spacingCompact

                CortetsuText {
                    Layout.preferredWidth: 52
                    text: row.modelData.time
                    color: row.waiting ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
                    textSize: CortetsuTypography.titleSmallPx
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    CortetsuText {
                        Layout.fillWidth: true
                        text: Model.detail(row.modelData)
                        color: row.waiting ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
                        textSize: CortetsuTypography.labelMediumPx
                        elide: Text.ElideRight
                    }
                    CortetsuText {
                        Layout.fillWidth: true
                        text: Model.whenLabel(row.modelData, card.nowMs)
                        color: CortetsuDesign.colorOnSurfaceVariant
                        textSize: CortetsuTypography.labelSmallPx
                        elide: Text.ElideRight
                    }
                }
                CortetsuToggle {
                    checked: row.modelData.enabled === true
                    disabled: Alarm.busy || row.modelData.damaged === true
                    accessibleName: qsTr("Alarma de las %1: %2").arg(row.modelData.time).arg(Model.detail(row.modelData))
                    onToggled: on => Alarm.setEnabled(row.modelData.id, on)
                    onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(row.index, ListView.Contain)
                }
                CortetsuButton {
                    compact: true
                    icon: "delete"
                    label: ""
                    tooltipText: qsTr("Eliminar la alarma de las %1").arg(row.modelData.time)
                    disabled: Alarm.busy
                    onClicked: Alarm.remove(row.modelData.id)
                    onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(row.index, ListView.Contain)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingCompact

            AlarmField {
                id: timeField
                Layout.preferredWidth: 64
                invalid: Alarm.error.length > 0
                placeholderText: qsTr("07:30")
                maximumLength: 5
                Accessible.name: qsTr("Hora de la alarma")
                Accessible.description: qsTr("Formato HH:MM. Intro añade la alarma")
                onAccepted: card.submit()
                onTextChanged: if (Alarm.error.length > 0) Alarm.error = ""
            }
            AlarmField {
                id: daysField
                Layout.fillWidth: true
                Layout.preferredWidth: 100
                placeholderText: qsTr("Todos los días")
                maximumLength: 40
                Accessible.name: qsTr("Días de la alarma")
                Accessible.description: qsTr("Vacío es todos los días. Por ejemplo lun,mie,vie, laborables, finde o una vez")
                onAccepted: card.submit()
                onTextChanged: if (Alarm.error.length > 0) Alarm.error = ""
            }
            AlarmField {
                id: labelField
                Layout.fillWidth: true
                Layout.preferredWidth: 100
                placeholderText: qsTr("Etiqueta")
                maximumLength: 60
                Accessible.name: qsTr("Etiqueta de la alarma")
                onAccepted: card.submit()
            }
            CortetsuButton {
                compact: true
                icon: "add_alarm"
                label: ""
                tooltipText: qsTr("Añadir alarma")
                disabled: Alarm.busy || timeField.text.trim().length === 0
                onClicked: card.submit()
            }
        }

        CortetsuText {
            Layout.fillWidth: true
            text: Alarm.error.length > 0 ? Alarm.error
                : qsTr("Días: lun,mar,vie · laborables · finde · una vez")
            // Always takes its line, so the list does not jump while typing.
            opacity: Alarm.error.length > 0 || timeField.activeFocus || daysField.activeFocus || labelField.activeFocus ? 1 : 0
            color: Alarm.error.length > 0 ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant
            textSize: CortetsuTypography.labelSmallPx
            elide: Text.ElideRight
            Accessible.role: Alarm.error.length > 0 ? Accessible.AlertMessage : Accessible.StaticText
            Accessible.name: text
        }
    }
}
