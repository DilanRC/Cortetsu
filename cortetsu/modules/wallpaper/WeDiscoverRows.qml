pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Descubrir: «Tu contenido» and «Buscar» on top, then four horizontal rows,
// each its own `workshop browse` query with a different order (the helper
// caches every page by its URL). The queries are created when the tab is first
// shown (`active`), never when the library opens. A row shows 8 tiles of the
// 30 on a Steam page; › moves through them and then to the next page.
Item {
    id: root
    objectName: "weDiscoverRows"

    // The WorkshopBrowser: query arguments, the selection and the shared item table.
    required property var browser
    property bool active: false
    // «Tu contenido»: the same switch as the Workshop sidebar's «Solo reproducibles».
    readonly property string content: root.browser.compatibleOnly ? "playable" : "all"
    property bool contentOpen: false
    signal searchRequested()
    signal moreRequested(string sort, int days)
    signal contentToggled()

    readonly property int perRow: 8
    readonly property var rows: [
        { key: "trend", title: qsTr("Tendencias actuales"), sort: "trend", days: 7 },
        { key: "toprated", title: qsTr("Mejor valorados"), sort: "toprated", days: 7 },
        { key: "mostrecent", title: qsTr("Más nuevos"), sort: "mostrecent", days: 7 },
        { key: "totaluniquesubscribers", title: qsTr("Más suscritos"), sort: "totaluniquesubscribers", days: 7 }
    ]
    readonly property real side: We.tileSide(root.width - We.margin - 44 - 58, root.perRow)

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight + 20
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: WeScrollBar {}

        Column {
            id: column
            x: We.margin + 44
            width: root.width - x - 58
            spacing: 4

            Row {
                spacing: 14
                z: 8
                height: 44
                WeDropdown {
                    objectName: "weContent"
                    width: 230
                    large: true
                    title: qsTr("Tu contenido")
                    model: [{ key: "playable", label: qsTr("Solo reproducibles") }, { key: "all", label: qsTr("Todo el Workshop") }]
                    current: root.content
                    open: root.contentOpen
                    textSize: We.fontNormal
                    onActivated: key => root.browser.setFilter(() => root.browser.compatibleOnly = key === "playable")
                    onToggled: root.contentToggled()
                }
                WeButton {
                    objectName: "weSearchTab"
                    height: 36
                    icon: "search"
                    label: qsTr("Buscar")
                    textSize: We.fontLarge
                    onClicked: root.searchRequested()
                }
            }

            Repeater {
                model: root.rows
                delegate: Item {
                    id: row
                    required property var modelData
                    width: column.width
                    height: heading.height + root.side + 52

                    property int page: 1
                    property int offset: 0
                    property bool lastChunk: false
                                    readonly property var slice: query.items.slice(row.offset, row.offset + root.perRow)
                    readonly property bool hasNext: row.offset + root.perRow < query.items.length || row.page < Math.min(query.pages, 1000)
                    readonly property bool hasPrevious: row.offset > 0 || row.page > 1
                    readonly property var args: root.browser.argsFor(row.modelData.sort, row.modelData.days, row.page, "", root.content === "playable")

                    function reload(): void { if (root.active) query.run(); }
                    onArgsChanged: if (root.active) debounce.restart()
                    Component.onCompleted: if (root.active) query.run()
                    Connections {
                        target: root
                        function onActiveChanged(): void { if (root.active && query.items.length === 0 && !query.loading) query.run(); }
                    }
                    Timer { id: debounce; interval: 120; onTriggered: row.reload() }

                    WorkshopQuery {
                        id: query
                        helper: root.browser.helper
                        args: row.args
                        onPageLoaded: {
                            root.browser.remember(query.items);
                            if (row.lastChunk) { row.offset = Math.max(0, Math.ceil(query.items.length / root.perRow) - 1) * root.perRow; row.lastChunk = false; }
                            else row.offset = 0;
                        }
                        onThumbsChanged: root.browser.rememberThumbs(query.thumbs)
                    }

                    CortetsuText {
                        id: heading
                        text: row.modelData.title
                        textSize: We.fontLarge
                        color: We.text
                        height: implicitHeight + 8
                    }

                    ListView {
                        id: tiles
                        objectName: "weDiscoverRow-" + row.modelData.key
                        y: heading.height
                        width: parent.width
                        height: root.side
                        orientation: ListView.Horizontal
                        interactive: false
                        spacing: We.tileGap - 1
                        reuseItems: true
                        model: row.slice
                        delegate: WeTile {
                            id: tile
                            required property var modelData
                            width: root.side
                            height: root.side
                            dpr: root.browser.dpr
                            title: modelData.title
                            source: root.browser.fileUrl(root.browser.thumbs[modelData.id] ?? "")
                            selected: root.browser.selectedId === modelData.id
                            playable: modelData.compatibility === "supported"
                            owned: modelData.installed === true
                            onClicked: root.browser.selectedId = modelData.id
                        }
                        CortetsuText {
                            anchors.centerIn: parent
                            visible: row.slice.length === 0
                            width: parent.width - 40
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            color: We.textSecondary
                            textSize: We.fontNormal
                            text: query.loading ? qsTr("Consultando el Workshop…")
                                : query.errorCode ? query.errorText || qsTr("No se pudo leer el Workshop")
                                : qsTr("Ningún fondo coincide")
                        }
                    }

                    // › and ‹ move through the loaded page, then through Steam's pages.
                    WeButton {
                        objectName: "weRowNext-" + row.modelData.key
                        visible: row.hasNext && row.slice.length > 0
                        x: tiles.width + 12
                        y: heading.height + (root.side - height) / 2
                        width: 36
                        height: 60
                        tone: "flat"
                        icon: "chevron_right"
                        tooltipText: qsTr("Siguiente")
                        disabled: query.loading
                        onClicked: {
                            if (row.offset + root.perRow < query.items.length) row.offset += root.perRow;
                            else { row.page++; row.offset = 0; }
                        }
                    }
                    WeButton {
                        objectName: "weRowPrevious-" + row.modelData.key
                        visible: row.hasPrevious
                        x: -52
                        y: heading.height + (root.side - height) / 2
                        width: 36
                        height: 60
                        tone: "flat"
                        icon: "chevron_left"
                        tooltipText: qsTr("Anterior")
                        disabled: query.loading
                        onClicked: {
                            if (row.offset > 0) row.offset -= root.perRow;
                            else { row.lastChunk = true; row.page--; }
                        }
                    }
                    WeButton {
                        objectName: "weRowMore-" + row.modelData.key
                        y: heading.height + root.side + 8
                        label: qsTr("Ver más")
                        textSize: We.fontMedium
                        onClicked: root.moreRequested(row.modelData.sort, row.modelData.days)
                    }
                }
            }
        }
    }
}
