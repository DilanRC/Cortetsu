pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "MapModel.js" as Mercator

// OpenStreetMap: drag, wheel or arrows, + and -. The tiles come from the
// helper's cache; only what is in view is asked for, once it stops moving.
FocusScope {
    id: root

    required property var center
    property real lat: 0
    property real lon: 0
    property int zoom: 11
    // The chosen place, with its name.
    property var mark: null
    signal chosen(real lat, real lon)

    readonly property var middle: Mercator.project(lat, lon, zoom)
    readonly property var view: Mercator.cover(lat, lon, zoom, width, height)
    // What has been read of this zoom, to go on showing it while it moves.
    property var tiles: ({})

    function move(dx: real, dy: real): void {
        const at = Mercator.unproject(root.middle.x + dx, root.middle.y + dy, root.zoom);
        root.lat = at.lat;
        root.lon = at.lon;
    }
    // The point under the pointer stays under the pointer.
    function scale(delta: int, x: real, y: real): void {
        const next = Mercator.clampZoom(root.zoom + delta);
        if (next === root.zoom) return;
        const under = Mercator.unproject(root.view.left + x, root.view.top + y, root.zoom);
        root.tiles = ({});
        root.zoom = next;
        const there = Mercator.project(under.lat, under.lon, next);
        const at = Mercator.unproject(there.x - x + root.width / 2, there.y - y + root.height / 2, next);
        root.lat = at.lat;
        root.lon = at.lon;
    }
    function show(lat: real, lon: real, zoom: int): void {
        if (zoom !== root.zoom) root.tiles = ({});
        root.zoom = Mercator.clampZoom(zoom);
        root.lat = lat;
        root.lon = lon;
    }

    clip: true
    readonly property CenterEntry entry: CenterEntry { scope: root }
    activeFocusOnTab: true
    Accessible.role: Accessible.Graphic
    Accessible.name: qsTr("Mapa. Flechas para moverlo, más y menos para acercar o alejar.")
    Keys.onPressed: event => {
        event.accepted = true;
        if (event.key === Qt.Key_Left) root.move(-120, 0);
        else if (event.key === Qt.Key_Right) root.move(120, 0);
        else if (event.key === Qt.Key_Up) root.move(0, -120);
        else if (event.key === Qt.Key_Down) root.move(0, 120);
        else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) root.scale(1, root.width / 2, root.height / 2);
        else if (event.key === Qt.Key_Minus) root.scale(-1, root.width / 2, root.height / 2);
        else if (event.key === Qt.Key_Return) root.chosen(root.lat, root.lon);
        else event.accepted = false;
    }

    readonly property string wanted: width > 0 && height > 0 ? JSON.stringify([zoom, view.x0, view.y0, view.x1, view.y1]) : ""
    onWantedChanged: if (visible) calm.restart()
    onVisibleChanged: if (visible) calm.restart()
    Timer { id: calm; interval: 220; onTriggered: if (root.wanted) loader.args = ["map", "tiles"].concat(JSON.parse(root.wanted).map(String)) }
    CenterClient {
        id: loader
        center: root.center
        active: root.visible
        freshFor: 3600
        onDataChanged: {
            if (!data) return;
            const zoom = Number(args[2]);
            if (zoom !== root.zoom) return;
            const next = Object.assign({}, root.tiles);
            for (const tile of data.tiles) next[`${zoom}/${tile.x}/${tile.y}`] = tile;
            root.tiles = next;
        }
    }

    Rectangle { anchors.fill: parent; color: CortetsuDesign.colorSurfaceHigh }
    Repeater {
        model: Object.values(root.tiles)
        Image {
            required property var modelData
            x: Math.round(modelData.x * Mercator.TILE - root.view.left)
            y: Math.round(modelData.y * Mercator.TILE - root.view.top)
            width: Mercator.TILE
            height: Mercator.TILE
            visible: x > -width && y > -height && x < root.width && y < root.height
            source: `file://${modelData.path}`
            asynchronous: true
            sourceSize: Qt.size(Mercator.TILE, Mercator.TILE)
        }
    }
    MouseArea {
        property point from
        property bool dragged: false
        anchors.fill: parent
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        Accessible.ignored: true
        onPressed: mouse => { root.forceActiveFocus(); from = Qt.point(mouse.x, mouse.y); dragged = false; }
        onPositionChanged: mouse => {
            if (!dragged && Math.abs(mouse.x - from.x) + Math.abs(mouse.y - from.y) < 6) return;
            dragged = true;
            root.move(from.x - mouse.x, from.y - mouse.y);
            from = Qt.point(mouse.x, mouse.y);
        }
        onClicked: mouse => {
            if (dragged) return;
            const at = Mercator.unproject(root.view.left + mouse.x, root.view.top + mouse.y, root.zoom);
            root.chosen(at.lat, at.lon);
        }
        onWheel: wheel => { if (wheel.angleDelta.y !== 0) root.scale(wheel.angleDelta.y > 0 ? 1 : -1, wheel.x, wheel.y); }
    }
    CortetsuIcon {
        readonly property var at: root.mark ? Mercator.project(root.mark.lat, root.mark.lon, root.zoom) : ({ x: 0, y: 0 })
        visible: !!root.mark
        x: at.x - root.view.left - width / 2
        y: at.y - root.view.top - height
        text: "location_on"
        iconSize: CortetsuTypography.iconHeroPx
        color: CortetsuDesign.colorVermillion
        style: Text.Outline
        styleColor: CortetsuDesign.colorSurface
    }
    Rectangle { anchors.fill: parent; color: "transparent"; border.width: root.activeFocus ? 2 : CortetsuDesign.outlineWidth; border.color: root.activeFocus ? CortetsuDesign.colorIndicator : CortetsuDesign.colorOutline }
    Column {
        anchors { right: parent.right; top: parent.top; margins: 12 }
        spacing: CortetsuDesign.spacingUnit
        CortetsuButton { compact: true; icon: "add"; tooltipText: qsTr("Acercar (+)"); onClicked: root.scale(1, root.width / 2, root.height / 2) }
        CortetsuButton { compact: true; icon: "remove"; tooltipText: qsTr("Alejar (-)"); onClicked: root.scale(-1, root.width / 2, root.height / 2) }
        CortetsuButton { compact: true; visible: !!root.mark; icon: "my_location"; tooltipText: qsTr("Volver al lugar"); onClicked: root.show(root.mark.lat, root.mark.lon, root.zoom) }
    }
    Rectangle {
        anchors { left: parent.left; bottom: parent.bottom }
        width: credit.implicitWidth + 16
        height: 36
        color: CortetsuDesign.colorSurface
        CortetsuText { id: credit; anchors.centerIn: parent; text: qsTr("© colaboradores de OpenStreetMap"); textSize: CortetsuTypography.labelSmallPx }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Link; Accessible.name: credit.text; onClicked: root.center.openUrl("https://www.openstreetmap.org/copyright") }
    }
    CortetsuText { anchors.centerIn: parent; visible: !!loader.error && Object.keys(root.tiles).length === 0; text: loader.error?.message ?? ""; color: CortetsuDesign.colorOnSurface }
}
