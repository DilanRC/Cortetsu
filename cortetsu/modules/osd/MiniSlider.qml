pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// The capsule variant of the transient OSD: a wide pill with the icon, the
// name of what changed and its level, at the top or bottom centre of the
// screen. What it shows comes from MiniReading.
MiniReading {
    id: root

    implicitWidth: kind === "media" ? 360 : 320
    implicitHeight: level ? 64 : 60

    // A capsule: ends fully round in every theme.
    CortetsuPopupSurface {
        anchors.fill: parent
        popupRadius: height / 2

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: CortetsuDesign.spacingStandard
            anchors.rightMargin: CortetsuDesign.spacingSpacious
            spacing: CortetsuDesign.spacingStandard

            MiniGlyph {
                reading: root
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: root.level ? 6 : 1

                RowLayout {
                    Layout.fillWidth: true
                    CortetsuText {
                        Layout.fillWidth: true
                        text: root.label
                        textSize: CortetsuTypography.bodyPx
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    CortetsuText {
                        objectName: "osdAmount"
                        text: root.amount
                        textSize: CortetsuTypography.bodySmallPx
                        font.weight: root.level ? Font.Normal : Font.DemiBold
                        font.features: { "tnum": 1 }
                        color: root.attention ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant
                    }
                }

                CortetsuText {
                    objectName: "osdDetail"
                    Layout.fillWidth: true
                    visible: root.kind === "media" && root.detail.length > 0
                    text: root.detail
                    textSize: CortetsuTypography.labelSmallPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                    elide: Text.ElideRight
                }

                Item {
                    visible: root.level
                    Layout.fillWidth: true
                    Layout.preferredHeight: 12

                    Rectangle {
                        id: track
                        objectName: "osdTrack"
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 6
                        radius: height / 2
                        color: CortetsuDesign.colorSurfaceHigh

                        Rectangle {
                            width: track.width * root.presentedProgress
                            height: parent.height
                            radius: height / 2
                            color: root.tone
                        }
                    }
                    // Where the level stands; a reading, not a handle.
                    Rectangle {
                        visible: root.available && !root.muted
                        width: 12
                        height: 12
                        radius: width / 2
                        x: Math.max(0, Math.min(parent.width - width, track.width * root.presentedProgress - width / 2))
                        anchors.verticalCenter: parent.verticalCenter
                        color: CortetsuDesign.colorWashi
                        border.width: 2
                        border.color: root.tone
                    }
                }
            }
        }
    }
}
