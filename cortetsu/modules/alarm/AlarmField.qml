import QtQuick
import QtQuick.Controls
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// One text field of the alarm form, styled like the timer's. The surface's
// vertical arrows would move the selected day while the caret is here, so
// they stay with the field; Home and the horizontal arrows edit the text.
TextField {
    id: root

    property bool invalid: false

    implicitHeight: 32
    font.family: CortetsuDesign.fontUi
    font.pixelSize: CortetsuTypography.bodyPx
    color: CortetsuDesign.colorOnSurface
    placeholderTextColor: Qt.alpha(CortetsuDesign.colorOnSurfaceVariant, 0.82)
    selectionColor: Qt.alpha(CortetsuDesign.colorPrimary, 0.56)
    selectedTextColor: CortetsuDesign.colorWashi
    selectByMouse: true
    verticalAlignment: TextInput.AlignVCenter
    leftPadding: CortetsuDesign.spacingCompact
    rightPadding: CortetsuDesign.spacingCompact
    Keys.onPressed: event => {
        if ([Qt.Key_Up, Qt.Key_Down, Qt.Key_PageUp, Qt.Key_PageDown].includes(event.key))
            event.accepted = true;
    }
    background: CortetsuSurface {
        radiusValue: CortetsuDesign.radiusSmall
        baseColor: root.activeFocus
            ? Qt.alpha(CortetsuDesign.colorSurfaceGlassStrong, 0.96)
            : Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.78)
        outlineColor: root.invalid
            ? Qt.alpha(CortetsuDesign.colorVermillion, 0.8)
            : root.activeFocus
                ? Qt.alpha(CortetsuDesign.colorPrimary, 0.72)
                : Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.3)
        outlined: true
        focused: false
    }
}
