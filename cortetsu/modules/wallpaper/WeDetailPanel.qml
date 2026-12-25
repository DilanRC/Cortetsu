import QtQuick
import QtQuick.Controls
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// The right panel, always on screen. It only draws: owners (Instalados,
// Workshop, Descubrir) fill its properties and put their buttons in
// `actionsSlot`; SteamPlayback goes into the default content, under
// «Configuración del fondo».
Item {
    id: root

    property bool hasItem: false
    property string title
    property url previewSource
    property string author
    property int subscribers: -1
    property string kindType
    property bool playable: false
    property string meta
    property string extra
    property string description
    // [{ text, filterable, active }]
    property var tags: []
    property bool favoriteEnabled: false
    property bool favorite: false
    // A line under the buttons: real compatibility, download state.
    property string notice
    // What to do while there is nothing chosen.
    property string hint: qsTr("Selecciona un fondo")
    property bool noticeBad: false
    property bool showSettings: false
    property bool canReset: false
    property real devicePixelRatio: 1
    default property alias content: settings.data
    readonly property alias actionsSlot: actions
    readonly property alias previewSlot: previewArea
    signal tagClicked(string text)
    signal favoriteToggled()
    signal resetRequested()

    objectName: "weDetailPanel"

    Rectangle { anchors.fill: parent; color: We.panel }

    CortetsuText {
        visible: !root.hasItem
        anchors.horizontalCenter: parent.horizontalCenter
        y: 98
        text: root.hint
        textSize: We.fontMedium
        color: We.textSecondary
    }

    Flickable {
        id: flick
        anchors.fill: parent
        visible: root.hasItem
        contentWidth: width
        contentHeight: column.implicitHeight + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: WeScrollBar {}

        Column {
            id: column
            width: flick.width - 8
            spacing: 8

            // Square preview that fades into the panel colour with one gradient
            // layer (no per-frame mask), the title over its lower part.
            Item {
                id: previewArea
                objectName: "wePreview"
                width: parent.width
                height: width
                Rectangle { anchors.fill: parent; color: We.gap }
                Image {
                    anchors.fill: parent
                    asynchronous: true
                    cache: true
                    fillMode: Image.PreserveAspectCrop
                    source: root.previewSource
                    sourceSize.width: Math.ceil(width * root.devicePixelRatio)
                    sourceSize.height: Math.ceil(height * root.devicePixelRatio)
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: parent.height * 0.42
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: We.panel }
                    }
                }
                CortetsuText {
                    objectName: "weDetailTitle"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.bottomMargin: 8
                    text: root.title
                    textSize: We.fontMedium
                    color: We.text
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            Item {
                visible: root.author.length > 0 || root.subscribers >= 0
                width: parent.width
                height: 30
                CortetsuText {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.right: subscribersPill.visible ? subscribersPill.left : parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.author
                    textSize: We.fontMedium
                    color: We.author
                    elide: Text.ElideRight
                }
                Rectangle {
                    id: subscribersPill
                    visible: root.subscribers >= 0
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: subscribersRow.implicitWidth + 20
                    height: 24
                    radius: height / 2
                    color: We.control
                    Row {
                        id: subscribersRow
                        anchors.centerIn: parent
                        spacing: 5
                        CortetsuIcon { anchors.verticalCenter: parent.verticalCenter; text: "group"; iconSize: CortetsuTypography.iconSmallPx; color: We.text }
                        CortetsuText { anchors.verticalCenter: parent.verticalCenter; text: Number(root.subscribers).toLocaleString(Qt.locale(), "f", 0); textSize: We.fontNormal; color: We.text }
                    }
                }
            }

            Row {
                x: 10
                spacing: 8
                WallpaperKindPill {
                    anchors.verticalCenter: parent.verticalCenter
                    type: root.kindType
                    tint: "transparent"
                    iconColor: root.playable ? We.trophy : We.textSecondary
                }
                CortetsuText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.meta
                    textSize: We.fontNormal
                    color: We.textSecondary
                }
            }

            CortetsuText {
                visible: root.extra.length > 0
                x: 10
                width: parent.width - 20
                text: root.extra
                wrapMode: Text.WordWrap
                textSize: We.fontSmall + 1
                color: We.textSecondary
                opacity: 0.8
            }

            Flow {
                objectName: "weDetailTags"
                visible: root.tags.length > 0
                x: 8
                width: parent.width - 8
                spacing: 4
                Repeater {
                    model: root.tags
                    // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        height: 24
                        width: chipText.implicitWidth + 20
                        radius: height / 2
                        color: chipMouse.containsMouse && chip.modelData.filterable ? We.controlHover : We.control
                        border.width: chip.modelData.active ? 1 : 0
                        border.color: We.accent
                        objectName: chip.modelData.filterable ? "workshopTagFilter" : "workshopTagChip"
                        CortetsuText { id: chipText; anchors.centerIn: parent; text: chip.modelData.text; textSize: We.fontNormal; color: We.text }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            enabled: chip.modelData.filterable
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.tagClicked(chip.modelData.text)
                        }
                    }
                }
            }

            // Five accent stars, decorative: the public API gives no votes.
            Item {
                width: parent.width
                height: 30
                Row {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12
                    Accessible.ignored: true
                    Repeater {
                        model: 5
                        delegate: WeIcon { text: "star"; iconSize: 22; color: We.accent }
                    }
                }
                // design-lint: allow layout-small-target: Wallpaper Engine's control metrics; the pointer target is the whole row or control
                Rectangle {
                    id: heartButton
                    objectName: "weDetailFavorite"
                    visible: root.favoriteEnabled
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 26
                    radius: We.radius
                    color: heartMouse.containsMouse ? We.controlHover : We.control
                    activeFocusOnTab: visible
                    Accessible.role: Accessible.Button
                    Accessible.name: root.favorite ? qsTr("Quitar de favoritos") : qsTr("Añadir a favoritos")
                    WeIcon { anchors.centerIn: parent; text: "favorite"; iconSize: 18; color: root.favorite ? We.heart : We.text }
                    MouseArea { id: heartMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.favoriteToggled() }
                    Keys.onReturnPressed: root.favoriteToggled()
                    Keys.onSpacePressed: root.favoriteToggled()
                }
            }

            Column {
                id: actions
                objectName: "weActions"
                width: parent.width
                spacing: 6
            }
            CortetsuText {
                objectName: "weDetailNotice"
                visible: root.notice.length > 0
                x: 10
                width: parent.width - 20
                text: root.notice
                textSize: We.fontNormal
                color: root.noticeBad ? We.danger : We.textSecondary
                wrapMode: Text.Wrap
            }

            CortetsuText {
                visible: root.description.length > 0
                x: 10
                width: parent.width - 20
                text: root.description
                textSize: We.fontSmall + 1
                color: We.textSecondary
                wrapMode: Text.Wrap
                maximumLineCount: 6
                elide: Text.ElideRight
            }

            Item {
                visible: root.showSettings
                width: parent.width
                height: 30
                CortetsuText {
                    id: settingsTitle
                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Configuración del fondo")
                    textSize: We.fontNormal
                    color: We.text
                }
                WeButton {
                    id: resetSettings
                    objectName: "weSettingsReset"
                    anchors.right: parent.right
                    tone: "flat"
                    icon: "refresh"
                    label: qsTr("Restablecer")
                    disabled: !root.canReset
                    tooltipText: qsTr("Descarta los ajustes que todavía no se han aplicado")
                    onClicked: root.resetRequested()
                }
                Rectangle {
                    anchors.left: settingsTitle.right
                    anchors.leftMargin: 8
                    anchors.right: resetSettings.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    height: 1
                    color: We.rowDivider
                }
            }
            Column {
                id: settings
                width: parent.width
                spacing: 8
            }
        }
    }
}
