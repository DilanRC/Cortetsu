import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../components"
import "../../theme"
import "."
import "../CortetsuTypography.js" as CortetsuTypography

// Entry of the free timer: a duration typed as "5m", "1h30m", "90s", "1:30" or
// digits like a microwave ("130" = 1:30), Enter to start. The helper parses and
// validates the text (one parser), so a rejection is shown as it answers.
// While a timer exists the same row cancels it.
ColumnLayout {
    id: root

    spacing: CortetsuDesign.spacingUnit

    function submit(): void {
        if (Pomodoro.timerActive) {
            Pomodoro.run("cancel");
            return;
        }
        if (field.text.trim().length === 0 || Pomodoro.busy)
            return;
        Pomodoro.timer(field.text);
    }

    // A started timer clears the field; a rejected one keeps the text to fix.
    Connections {
        target: Pomodoro
        function onTimerActiveChanged(): void {
            if (Pomodoro.timerActive)
                field.clear();
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: CortetsuDesign.spacingCompact

        TextField {
            id: field
            Layout.fillWidth: true
            implicitHeight: 32
            visible: !Pomodoro.timerActive
            // readOnly, not disabled: a disabled field loses the focus on submit.
            readOnly: Pomodoro.busy
            placeholderText: qsTr("Temporizador: 5m, 1h30m, 1:30")
            maximumLength: 16
            font.family: CortetsuDesign.fontUi
            font.pixelSize: CortetsuTypography.bodyPx
            color: CortetsuDesign.colorOnSurface
            placeholderTextColor: Qt.alpha(CortetsuDesign.colorOnSurfaceVariant, 0.82)
            selectionColor: Qt.alpha(CortetsuDesign.colorPrimary, 0.56)
            selectedTextColor: CortetsuDesign.colorWashi
            selectByMouse: true
            verticalAlignment: TextInput.AlignVCenter
            Accessible.name: qsTr("Duración del temporizador")
            Accessible.description: qsTr("Por ejemplo 5m, 1h30m, 90s o 1:30. Intro inicia el temporizador")
            onAccepted: root.submit()
            onTextChanged: if (Pomodoro.error.length > 0) Pomodoro.error = ""
            // The surface's arrows and Home would move the selected day while
            // the caret is here; Home and the modified arrows stay with the text.
            Keys.onPressed: event => {
                if ([Qt.Key_Up, Qt.Key_Down, Qt.Key_PageUp, Qt.Key_PageDown].includes(event.key))
                    event.accepted = true;
            }
            background: CortetsuSurface {
                radiusValue: CortetsuDesign.radiusSmall
                baseColor: field.activeFocus
                    ? Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.96)
                    : Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.78)
                outlineColor: Pomodoro.error.length > 0
                    ? Qt.alpha(CortetsuDesign.colorVermillion, 0.8)
                    : field.activeFocus
                        ? Qt.alpha(CortetsuDesign.colorPrimary, 0.72)
                        : Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.3)
                outlined: true
                focused: false
            }
        }

        CortetsuText {
            Layout.fillWidth: true
            visible: Pomodoro.timerActive
            text: qsTr("Temporizador en curso")
            color: CortetsuDesign.colorOnSurfaceVariant
            textSize: CortetsuTypography.labelMediumPx
            elide: Text.ElideRight
        }

        CortetsuButton {
            compact: true
            icon: Pomodoro.timerActive ? "close" : "timer"
            label: Pomodoro.timerActive ? qsTr("Cancelar") : qsTr("Temporizador")
            disabled: Pomodoro.busy || (!Pomodoro.timerActive && field.text.trim().length === 0)
            onClicked: root.submit()
        }
    }

    CortetsuText {
        Layout.fillWidth: true
        visible: Pomodoro.error.length > 0
        text: Pomodoro.error
        color: CortetsuDesign.colorVermillion
        textSize: CortetsuTypography.labelSmallPx
        elide: Text.ElideRight
        Accessible.role: Accessible.AlertMessage
        Accessible.name: Pomodoro.error
    }
}
