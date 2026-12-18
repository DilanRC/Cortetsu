import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// One square thumbnail: picture, title on a dark band over the lower 15 %,
// heart and trophy at the top left, accent border when selected and a light
// one under the pointer. Used by Instalados, Workshop and Descubrir.
// F7: the picture decodes at the size and device pixel ratio it shows, the
// band is a flat rectangle (no mask, no layer) and nothing animates forever.
Item {
    id: root

    property string title
    property url source
    property bool selected: false
    // Keyboard focus ring of the grid's current item.
    property bool focusRing: false
    property bool playable: false
    property bool favorite: false
    // A heart that can be clicked (installed items); Workshop tiles only show it.
    property bool heartEnabled: false
    // Marks an item that is already in the library.
    property bool owned: false
    property real dpr: 1
    readonly property bool hovered: mouse.containsMouse || heart.hovered
    signal clicked()
    signal doubleClicked()
    signal heartClicked()

    objectName: "weTile"
    Accessible.role: Accessible.Button
    Accessible.name: root.title
    Accessible.selected: root.selected

    Rectangle { anchors.fill: parent; color: We.gap }
    Image {
        id: picture
        anchors.fill: parent
        asynchronous: true
        cache: true
        fillMode: Image.PreserveAspectCrop
        source: root.source
        sourceSize.width: Math.ceil(root.width * root.dpr)
        sourceSize.height: Math.ceil(root.height * root.dpr)
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 40
        color: We.captionBand
    }
    CortetsuText {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        height: 40
        text: root.title || qsTr("Sin título")
        textSize: We.fontSmall + 1
        color: root.hovered ? We.text : We.textSecondary
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    // Top left: favourite (heart) and playable (trophy) on small dark plates.
    Row {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: 4
        spacing: 2
        Rectangle {
            visible: root.playable || root.owned
            // design-lint: allow token-literal-radius: Wallpaper Engine's own corner, measured from its window
            width: 20; height: 18; radius: 3
            color: We.iconPlate
            WeIcon {
                anchors.centerIn: parent
                text: root.owned && !root.playable ? "check_circle" : "emoji_events"
                iconSize: 14
                color: We.trophy
            }
        }
        Rectangle {
            id: heart
            readonly property bool hovered: heartMouse.containsMouse
            visible: root.favorite || (root.heartEnabled && root.hovered)
            // design-lint: allow token-literal-radius: Wallpaper Engine's own corner, measured from its window
            width: 20; height: 18; radius: 3
            color: We.iconPlate
            WeIcon {
                anchors.centerIn: parent
                text: "favorite"
                iconSize: 14
                color: root.favorite ? We.heart : We.textSecondary
            }
            MouseArea {
                id: heartMouse
                objectName: "tileHeart"
                anchors.fill: parent
                // 20x18 is the WE size; the hit area is wider so it stays clickable.
                anchors.margins: -4
                enabled: root.heartEnabled
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.heartClicked()
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: root.selected ? 3 : root.focusRing ? 2 : root.hovered ? 1 : 0
        border.color: root.selected ? We.accent : root.focusRing ? We.text : We.hoverBorder
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        z: -1
        onClicked: root.clicked()
        onDoubleClicked: root.doubleClicked()
    }
}
