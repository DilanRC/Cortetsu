pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography

// The time, and the date under it, straight on the wallpaper. Three faces:
// the figures in a line, the hour over the minutes, or a dial with hands.
Item {
    // The DesktopWidget that draws this: its item, scale and live/editing state.
    required property var widget

    id: clock
    readonly property string face: widget.item?.face ?? "line"
    readonly property bool dated: widget.item?.showDate !== false

    // Nothing is behind the figures but the wallpaper, so they do not take the
    // theme's ink: they are light with a dark halo in every theme, which reads
    // on any picture. A light theme's dark figures were lost on a dark one.
    readonly property color ink: CortetsuDesign.lightGround ? CortetsuDesign.colorSurface : CortetsuDesign.colorOnSurface
    readonly property color inkAccent: CortetsuDesign.lightGround
        ? Qt.tint(CortetsuDesign.colorSurface, Qt.alpha(CortetsuDesign.colorPrimary, 0.4)) : CortetsuDesign.colorPrimary

    layer.enabled: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: CortetsuDesign.shadowTone
        shadowOpacity: 0.85
        shadowBlur: 0.7
        blurMax: 24
        autoPaddingEnabled: true
    }

    component Figure: CortetsuText {
        horizontalAlignment: Text.AlignHCenter
        style: Text.Outline
        styleColor: Qt.alpha(CortetsuDesign.shadowTone, 0.45)
        color: clock.ink
        font.family: CortetsuDesign.fontHeading
        font.weight: Font.Light
        font.features: ({ "tnum": 1 })
    }
    component DateLine: CortetsuText {
        visible: clock.dated
        horizontalAlignment: Text.AlignHCenter
        style: Text.Outline
        styleColor: Qt.alpha(CortetsuDesign.shadowTone, 0.45)
        color: clock.ink
        textSize: clock.widget.px(CortetsuTypography.bodyLargePx)
        text: CortetsuRegional.formatDate(Time.date, "longDay", true) + (Time.amPmStr ? ` · ${Time.amPmStr}` : "")
        elide: Text.ElideRight
    }

    Loader {
        anchors.fill: parent
        sourceComponent: clock.face === "dial" ? dial : clock.face === "stack" ? stack : line
    }

    Component {
        id: line
        ColumnLayout {
            spacing: clock.widget.px(2)
            Figure {
                Layout.fillWidth: true
                text: CortetsuRegional.useSecondPrecision ? `${Time.hourStr}:${Time.minuteStr}:${Time.secondStr}` : `${Time.hourStr}:${Time.minuteStr}`
                textSize: clock.widget.px(CortetsuTypography.displayHeroPx * 1.5)
                elide: Text.ElideRight
            }
            DateLine { Layout.fillWidth: true }
        }
    }

    Component {
        id: stack
        ColumnLayout {
            spacing: 0
            Repeater {
                model: 2
                Figure {
                    required property int index
                    Layout.fillWidth: true
                    text: index === 0 ? Time.hourStr : Time.minuteStr
                    textSize: clock.widget.px(CortetsuTypography.displayHeroPx * 2)
                    lineHeight: 0.82
                    color: index === 0 ? clock.ink : clock.inkAccent
                }
            }
            DateLine { Layout.fillWidth: true }
        }
    }

    Component {
        id: dial
        Item {
            id: plate
            readonly property real radius: Math.min(width, height) / 2
            Accessible.role: Accessible.StaticText
            Accessible.name: `${Time.hourStr}:${Time.minuteStr}`

            // A hand that turns about the middle of the dial.
            component Hand: Item {
                id: hand
                property real reach: 0.5
                property real thickness: 4
                property color ink: CortetsuDesign.colorOnSurface
                anchors.centerIn: parent
                width: thickness
                height: plate.radius * 2
                Rectangle {
                    y: hand.height / 2 - height + hand.thickness * 1.5
                    width: hand.thickness
                    height: plate.radius * hand.reach + hand.thickness * 1.5
                    radius: width / 2
                    color: hand.ink
                    antialiasing: true
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: plate.radius * 2
                height: width
                radius: width / 2
                color: Qt.alpha(CortetsuDesign.colorSurface, 0.55)
                border.width: clock.widget.px(2)
                border.color: Qt.alpha(CortetsuDesign.colorOnSurface, 0.5)
            }
            Repeater {
                model: 12
                Item {
                    id: mark
                    required property int index
                    anchors.centerIn: parent
                    height: plate.radius * 2
                    rotation: index * 30
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: plate.radius * 0.1
                        width: clock.widget.px(mark.index % 3 === 0 ? 3 : 2)
                        height: plate.radius * (mark.index % 3 === 0 ? 0.13 : 0.07)
                        radius: width / 2
                        color: CortetsuDesign.colorOnSurface
                        antialiasing: true
                    }
                }
            }
            CortetsuText {
                anchors.horizontalCenter: parent.horizontalCenter
                y: plate.height / 2 + plate.radius * 0.36
                visible: clock.dated
                text: CortetsuRegional.formatDate(Time.date, "weekdayDay", true)
                textSize: clock.widget.px(CortetsuTypography.labelMediumPx)
            }
            Hand { rotation: (Time.hours % 12 + Time.minutes / 60) * 30; reach: 0.5; thickness: clock.widget.px(7) }
            Hand { rotation: Time.minutes * 6; reach: 0.76; thickness: clock.widget.px(4) }
            Hand {
                visible: CortetsuRegional.useSecondPrecision
                rotation: Time.date.getSeconds() * 6
                reach: 0.8
                thickness: clock.widget.px(2)
                ink: CortetsuDesign.colorPrimary
            }
            Rectangle {
                anchors.centerIn: parent
                width: clock.widget.px(12)
                height: width
                radius: width / 2
                color: CortetsuDesign.colorPrimary
            }
        }
    }
}
