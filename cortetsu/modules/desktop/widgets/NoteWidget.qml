pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// The widget's own text.
CortetsuText {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    readonly property string body: widget.item?.text ?? ""
    text: body.length > 0 ? body : qsTr("Nota vacía. Escríbela en el modo edición del escritorio.")
    textSize: widget.px(CortetsuTypography.bodyLargePx)
    color: body.length > 0 ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceVariant
    wrapMode: Text.Wrap
    elide: Text.ElideRight
    verticalAlignment: Text.AlignTop
}
