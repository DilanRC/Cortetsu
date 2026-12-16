pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// The time, and the date under it, straight on the wallpaper.
ColumnLayout {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    spacing: widget.px(2)
    CortetsuText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        style: Text.Raised
        styleColor: Qt.alpha(CortetsuDesign.colorSumi, 0.5)
        text: CortetsuRegional.useSecondPrecision ? `${Time.hourStr}:${Time.minuteStr}:${Time.secondStr}` : `${Time.hourStr}:${Time.minuteStr}`
        textSize: widget.px(CortetsuTypography.displayHeroPx * 1.5)
        font.family: CortetsuDesign.fontHeading
        font.weight: Font.Light
        font.features: ({ "tnum": 1 })
        color: CortetsuDesign.colorOnSurface
        elide: Text.ElideRight
    }
    CortetsuText {
        Layout.fillWidth: true
        visible: widget.item?.showDate !== false
        horizontalAlignment: Text.AlignHCenter
        style: Text.Raised
        styleColor: Qt.alpha(CortetsuDesign.colorSumi, 0.5)
        text: CortetsuRegional.formatDate(Time.date, "longDay", true) + (Time.amPmStr ? ` · ${Time.amPmStr}` : "")
        textSize: widget.px(CortetsuTypography.bodyLargePx)
        color: CortetsuDesign.colorOnSurfaceVariant
        elide: Text.ElideRight
    }
}
