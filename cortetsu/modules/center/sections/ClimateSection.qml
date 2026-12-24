pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import ".."
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// A card for each sky, with the images it can show; choosing one copies it to
// that sky's folder, which is all the wallpaper rule reads.
CenterPage {
    id: root

    readonly property var skies: listing.data?.conditions ?? []
    readonly property var sky: ref.sky ? skies.find(one => one.key === ref.sky) ?? null : null
    property string filter: ""

    client: listing
    crumbs: sky ? [{ label: sky.label, ref }] : []
    function focusFirst(): void { (sky ? library : grid).forceActiveFocus(); }
    function snapshot(): var { return { filter, index: grid.currentIndex }; }
    function restore(state: var): void { if (!state) return; root.filter = state.filter; field.text = state.filter; grid.wanted = state.index; }
    function url(path: string): string { return "file://" + path.split("/").map(encodeURIComponent).join("/"); }
    function name(path: string): string { return path.split("/").pop(); }

    CenterClient { id: listing; center: root.center; section: "climate"; freshFor: 5; args: ["climate", "list"] }
    CenterWaiting { center: root.center; client: listing }

    component Shot: Item {
        id: shot
        property string path: ""
        property bool ring: false
        Rectangle { anchors.fill: parent; radius: CortetsuDesign.radiusMedium; color: CortetsuDesign.colorSurfaceHigh }
        Image { anchors { fill: parent; margins: 2 } source: shot.path ? root.url(shot.path) : ""; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 384 }
        Rectangle { anchors.fill: parent; radius: CortetsuDesign.radiusMedium; color: "transparent"; border.width: shot.ring ? 2 : 1; border.color: shot.ring ? CortetsuDesign.colorIndicator : CortetsuDesign.colorOutline }
    }

    GridView {
        id: grid
        objectName: "climateGrid"
        property int wanted: -1
        visible: !root.sky && listing.ready
        anchors.fill: parent
        readonly property int columns: Math.max(1, Math.floor(width / 280))
        cellWidth: width / columns
        cellHeight: cellWidth * 0.5625 + 62
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        keyNavigationEnabled: true
        Accessible.role: Accessible.List
        ScrollBar.vertical: ScrollBar {}
        model: root.sky ? [] : root.skies
        onCountChanged: if (wanted >= 0 && count > 0) { currentIndex = Math.min(wanted, count - 1); wanted = -1; }
        Keys.onReturnPressed: currentItem?.open()
        Keys.onSpacePressed: currentItem?.open()
        delegate: Item {
            id: card
            required property var modelData
            required property int index
            function open(): void { root.go({ section: "climate", sky: modelData.key }); }
            readonly property bool current: listing.data?.current === modelData.key
            width: grid.cellWidth
            height: grid.cellHeight
            Accessible.role: Accessible.Button
            Accessible.name: `${modelData.label}, ${Words.plural(modelData.files.length, "imagen", "imágenes")}`
            Accessible.onPressAction: open()
            Shot {
                id: shot
                width: parent.width - 16
                height: width * 0.5625
                path: card.modelData.files[0] ?? ""
                ring: grid.activeFocus && card.GridView.isCurrentItem
                CortetsuIcon { anchors.centerIn: parent; visible: card.modelData.files.length === 0; text: Words.skyIcon(card.modelData.key.replace("-noche", ""), !card.modelData.night); iconSize: CortetsuTypography.iconHeroPx; color: CortetsuDesign.colorOnSurfaceVariant }
            }
            Row {
                anchors { top: shot.bottom; topMargin: 8 }
                spacing: CortetsuDesign.spacingCompact
                CortetsuIcon { text: Words.skyIcon(card.modelData.key.replace("-noche", ""), !card.modelData.night); iconSize: CortetsuTypography.iconSmallPx }
                Column {
                    CortetsuText { text: card.modelData.label; font.weight: Font.DemiBold }
                    CortetsuText { text: card.modelData.files.length === 0 ? qsTr("Sin fondo: no cambia nada") : Words.plural(card.modelData.files.length, "imagen", "imágenes"); textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant }
                }
                CenterBadge { visible: card.current; text: qsTr("Ahora"); tone: CortetsuDesign.colorSuccess }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; Accessible.ignored: true; onClicked: { grid.currentIndex = card.index; card.open(); } }
        }
    }

    // One sky: what it has, and the library to choose from.
    Column {
        id: own
        visible: !!root.sky
        width: parent.width
        spacing: CortetsuDesign.spacingStandard
        CenterHeading { label: qsTr("Fondos de «%1»").arg(root.sky?.label ?? ""); count: root.sky?.files.length ?? 0 }
        CortetsuText { visible: root.sky?.files.length === 0; text: qsTr("Ninguno todavía. Elige uno de tu biblioteca, abajo."); color: CortetsuDesign.colorOnSurfaceVariant }
        ListView {
            visible: count > 0
            width: parent.width
            height: visible ? 118 : 0
            orientation: ListView.Horizontal
            spacing: CortetsuDesign.spacingCompact
            clip: true
            model: root.sky?.files ?? []
            delegate: Shot {
                id: mine
                required property string modelData
                width: 210
                height: 118
                path: modelData
                CortetsuButton { anchors { right: parent.right; top: parent.top; margins: 6 } compact: true; icon: "delete"; tooltipText: qsTr("Quitar de este cielo (va a la papelera)"); onClicked: root.center.plan(["climate", "remove", root.sky.key, root.name(mine.modelData)], { label: qsTr("Quitar"), icon: "delete", danger: true, section: "climate", text: qsTr("Fondo quitado") }) }
            }
        }
        Item {
            width: parent.width
            height: 40
            CenterHeading { anchors.verticalCenter: parent.verticalCenter; label: qsTr("Tu biblioteca"); count: library.count }
            CenterFilter { id: field; anchors.right: parent.right; width: Math.min(300, parent.width / 2); placeholderText: qsTr("Filtrar por nombre"); onTextEdited: root.filter = text; onCleared: root.filter = ""; onDown: library.forceActiveFocus() }
        }
    }
    GridView {
        id: library
        objectName: "climateLibrary"
        visible: !!root.sky
        anchors { top: own.bottom; topMargin: CortetsuDesign.spacingCompact; bottom: parent.bottom; left: parent.left; right: parent.right }
        cellWidth: width / Math.max(2, Math.floor(width / 200))
        cellHeight: cellWidth * 0.5625
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        keyNavigationEnabled: true
        reuseItems: true
        Accessible.role: Accessible.List
        ScrollBar.vertical: ScrollBar {}
        model: root.sky ? CortetsuWallpapers.list.map(entry => entry.path).filter(path => !path.includes("/clima/") && (!root.filter || root.name(path).toLowerCase().includes(root.filter.toLowerCase()))) : []
        Keys.onReturnPressed: currentItem?.add()
        Keys.onSpacePressed: currentItem?.add()
        delegate: Item {
            id: cell
            required property string modelData
            required property int index
            function add(): void { root.center.plan(["climate", "add", root.sky.key, modelData], { label: qsTr("Usar con este cielo"), icon: "wallpaper", section: "climate", text: qsTr("Fondo añadido a «%1»").arg(root.sky.label) }); }
            width: library.cellWidth
            height: library.cellHeight
            Accessible.role: Accessible.Button
            Accessible.name: root.name(modelData)
            Accessible.onPressAction: add()
            Shot { width: parent.width - 8; height: parent.height - 8; path: cell.modelData; ring: library.activeFocus && cell.GridView.isCurrentItem }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; Accessible.ignored: true; onClicked: { library.currentIndex = cell.index; cell.add(); } }
        }
        CortetsuStateMessage { anchors.centerIn: parent; width: Math.min(420, parent.width - 32); visible: library.count === 0; icon: "wallpaper"; title: root.filter ? qsTr("Ningún fondo con ese nombre") : qsTr("Tu biblioteca está vacía"); actionLabel: root.filter ? qsTr("Quitar el filtro") : qsTr("Abrir Orbital"); onActivated: { if (root.filter) { root.filter = ""; field.clear(); } else root.center.show("wallpaperManager"); } }
    }
}
