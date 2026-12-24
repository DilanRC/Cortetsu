pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../components"
import "../../theme"
import ".."
import "../CortetsuTypography.js" as CortetsuTypography

// The map of Settings: search on top, then every category with its full name,
// and under the open one its pages, so any page is one press away. While a search has text the list becomes the
// results, each naming the setting and where it lives; opening one goes
// straight to it. Categories are filtered, not rebuilt, so rows keep their
// identity and their focus.
Item {
    id: root

    required property var controller
    required property var context
    property bool collapsed: false
    signal collapseRequested()
    signal contentRequested()

    readonly property bool searching: controller.search.trim().length > 0
    readonly property bool searchHoldsEscape: searchField.activeFocus && searchField.text.length > 0
    // Home stands alone and the maintenance pages close the list, as the
    // groups of the Windows 11 sidebar do.
    readonly property var groupStarts: ["system", "personalization", "advanced"]

    function focusSearch(): void {
        if (root.collapsed)
            root.collapseRequested();
        searchField.forceActiveFocus();
        searchField.selectAll();
    }

    // True while move() changes the selection, so the follow-up below does
    // not focus the row before move() focuses it as a keyboard move.
    property bool moving: false
    // Whether the last thing focused was one of the rows. A row that a
    // selection hides loses the focus before anyone can ask it.
    property bool rowFocused: false

    // Rows claim the focus themselves; anything else that takes it releases
    // them. Null or a bare scope is what a row leaves behind when it hides.
    function noteFocus(item): void {
        if (item && item.isNexusRow !== true && item.Accessible.role !== Accessible.NoRole)
            root.rowFocused = false;
    }

    // The row that stands for the open page: the subpage's, or the
    // category's own when it has no subpages to show.
    function selectedRow(): Item {
        for (let i = 0; i < rows.count; ++i) {
            const entry = rows.itemAt(i);
            if (entry && entry.category.id === root.controller.selectedId)
                return entry.current();
        }
        return null;
    }

    // reason: Qt.TabFocusReason when the keyboard moved it, which shows the
    // row's tooltip; opening Settings or a deep link focuses it quietly.
    function focusSelected(reason): void {
        const row = root.selectedRow();
        if (!row)
            return;
        row.quiet = reason === undefined;
        row.forceActiveFocus(reason ?? Qt.OtherFocusReason);
        Qt.callLater(root.reveal, row);
    }

    // A selection made elsewhere (a deep link, a search result, a card on
    // Inicio) moves the focus with it when the focus was on a row; otherwise
    // the old row would keep its focus ring and tooltip.
    Connections {
        target: root.controller
        function onPageIdChanged(): void {
            if (!root.moving && root.rowFocused)
                root.focusSelected();
        }
    }

    function reveal(row): void {
        if (!row || !row.visible)
            return;
        column.forceLayout();
        const top = row.mapToItem(column, 0, 0).y;
        const bottom = top + row.height;
        if (top < list.contentY)
            list.contentY = top;
        else if (bottom > list.contentY + list.height)
            list.contentY = bottom - list.height;
    }

    function move(delta: int): void {
        root.moving = true;
        root.controller.selectAdjacentPage(delta);
        root.moving = false;
        root.focusSelected(Qt.TabFocusReason);
    }

    function jump(delta: int): void {
        root.moving = true;
        root.controller.selectNeighbour(delta);
        root.moving = false;
        root.focusSelected(Qt.TabFocusReason);
    }

    function focusResult(index: int): void {
        const entry = results.itemAt(Math.max(0, Math.min(results.count - 1, index)));
        if (entry) {
            entry.forceActiveFocus();
            root.reveal(entry);
        }
    }

    function openResult(result): void {
        root.controller.openResult(result.page, result.setting);
        searchField.clear();
        root.contentRequested();
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: CortetsuDesign.spacingStandard

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            Layout.leftMargin: root.collapsed ? 0 : CortetsuDesign.spacingCompact
            spacing: CortetsuDesign.spacingStandard

            CortetsuEvolvingMark {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                Layout.alignment: root.collapsed ? Qt.AlignHCenter : Qt.AlignVCenter
                visible: !root.collapsed
                phase: "Ascended"
                animated: false
                monochrome: true
                monochromeColor: CortetsuDesign.colorOnSurface
            }

            // The product names itself once, here; the page says the rest.
            CortetsuText {
                visible: !root.collapsed
                text: "Cortetsu"
                textSize: CortetsuTypography.titleMediumPx
                font.family: CortetsuDesign.fontHeading
                font.weight: CortetsuDesign.headingWeight
            }

            CortetsuText {
                Layout.fillWidth: true
                // The narrow sidebar has no room for it, and a cut word says less.
                visible: !root.collapsed
                opacity: root.width >= 250 ? 1 : 0
                text: qsTr("Ajustes")
                textSize: CortetsuTypography.bodyLargePx
                color: CortetsuDesign.colorOnSurfaceVariant
                elide: Text.ElideRight
            }

            CortetsuButton {
                objectName: "nexusCollapse"
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: root.collapsed
                compact: true
                icon: root.collapsed ? "left_panel_open" : "left_panel_close"
                label: ""
                tooltipText: root.collapsed ? qsTr("Mostrar nombres") : qsTr("Solo iconos")
                Accessible.name: tooltipText
                onClicked: root.collapseRequested()
            }
        }

        CortetsuSearchBar {
            id: searchField
            objectName: "nexusSearch"
            Layout.fillWidth: true
            visible: !root.collapsed
            compact: true
            placeholderText: qsTr("Buscar un ajuste")
            Accessible.name: qsTr("Buscar un ajuste")
            onTextChanged: root.controller.search = text
            Keys.onDownPressed: root.searching ? root.focusResult(0) : root.focusSelected(Qt.TabFocusReason)
            Keys.onReturnPressed: if (root.searching && root.controller.results.length) root.openResult(root.controller.results[0])
            Keys.onEnterPressed: if (root.searching && root.controller.results.length) root.openResult(root.controller.results[0])
            // Escape first empties the query. With nothing typed the
            // window's own shortcut takes it and closes.
            Keys.onEscapePressed: clear()
        }

        Flickable {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Behavior on contentY {
                NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
            }

            Column {
                id: column
                width: list.width
                spacing: CortetsuDesign.spacingUnit

                Repeater {
                    id: rows
                    model: root.controller.categories

                    delegate: Column {
                        id: entry

                        required property var modelData
                        readonly property var category: modelData
                        readonly property bool expandable: category.pages.length > 1
                        // Folded by hand; opening one of its pages unfolds it.
                        property bool folded: false

                        Connections {
                            target: root.controller
                            function onPageIdChanged(): void { entry.folded = false; }
                        }

                        width: column.width
                        visible: !root.searching
                        spacing: CortetsuDesign.spacingUnit

                        Rectangle {
                            visible: root.groupStarts.includes(entry.category.id)
                            x: CortetsuDesign.spacingStandard
                            width: parent.width - CortetsuDesign.spacingStandard * 2
                            height: visible ? 1 : 0
                            color: Qt.alpha(CortetsuDesign.colorOutlineVariant, 0.5)
                        }

                        Item {
                            width: parent.width
                            height: root.groupStarts.includes(entry.category.id) ? CortetsuDesign.spacingCompact : 0
                        }

                        NexusRow {
                            id: row
                            objectName: `nexus-${entry.category.id}`
                            width: parent.width
                            icon: entry.category.icon
                            title: entry.category.title
                            value: root.context.categorySummary(entry.category.id)
                            alertText: root.context.categoryAlert(entry.category.id)
                            selected: root.controller.selectedId === entry.category.id
                            expandable: entry.expandable
                            expanded: selected && expandable && (!entry.folded || root.collapsed)
                            collapsed: root.collapsed
                            onActivated: {
                                if (selected && expandable && !root.collapsed)
                                    entry.folded = !entry.folded;
                                else
                                    root.controller.select(entry.category.id);
                            }
                            onActiveFocusChanged: if (activeFocus) root.rowFocused = true
                            Keys.onUpPressed: root.move(-1)
                            Keys.onDownPressed: root.move(1)
                            Keys.onRightPressed: root.contentRequested()
                        }

                        // The subpages unfold under their category. The height
                        // is animated; with reduced motion it simply changes.
                        Item {
                            width: parent.width
                            visible: row.expanded || height > 0
                            height: row.expanded ? pagesColumn.implicitHeight : 0
                            clip: height < pagesColumn.implicitHeight
                            // design-lint: allow motion-layout-property: the subpages unfolding under their category; only the rows below move
                            Behavior on height {
                                NumberAnimation { duration: CortetsuDesign.motionFastMs; easing.type: Easing.BezierSpline; easing.bezierCurve: CortetsuDesign.easeOut }
                            }

                        Column {
                            id: pagesColumn
                            width: parent.width
                            spacing: CortetsuDesign.spacingUnit

                        Repeater {
                            id: subrows
                            model: entry.expandable ? entry.category.pages : []

                            delegate: NexusRow {
                                required property var modelData
                                objectName: `nexus-page-${modelData.id}`
                                width: entry.width
                                visible: row.expanded
                                nested: true
                                icon: modelData.icon
                                title: modelData.title
                                value: root.context.pageSummary(modelData.id)
                                alertText: root.context.pageAlert(modelData.id)
                                selected: root.controller.pageId === modelData.id
                                collapsed: root.collapsed
                                onActivated: root.controller.select(modelData.id)
                                onActiveFocusChanged: if (activeFocus) root.rowFocused = true
                                Keys.onUpPressed: root.move(-1)
                                Keys.onDownPressed: root.move(1)
                                Keys.onRightPressed: root.contentRequested()
                                // Out of the subpages: fold them and stand on their
                                // category, where Enter unfolds them again.
                                Keys.onLeftPressed: {
                                    if (root.collapsed)
                                        return;
                                    entry.folded = true;
                                    row.quiet = false;
                                    row.forceActiveFocus(Qt.TabFocusReason);
                                }
                            }
                        }
                        }
                        }

                        function current(): Item {
                            if (!row.expanded)
                                return row;
                            for (let i = 0; i < subrows.count; ++i) {
                                const sub = subrows.itemAt(i);
                                if (sub && sub.modelData.id === root.controller.pageId)
                                    return sub;
                            }
                            return row;
                        }
                    }
                }

                Repeater {
                    id: results
                    model: root.searching ? root.controller.results : []

                    delegate: NexusResult {
                        required property var modelData
                        required property int index
                        objectName: `nexusResult-${index}`
                        width: column.width
                        icon: modelData.icon
                        title: modelData.title
                        path: modelData.path
                        onActivated: root.openResult(modelData)
                        Keys.onUpPressed: index === 0 ? searchField.forceActiveFocus() : root.focusResult(index - 1)
                        Keys.onDownPressed: root.focusResult(index + 1)
                    }
                }
            }

            CortetsuStateMessage {
                objectName: "nexusEmpty"
                anchors.top: parent.top
                anchors.topMargin: CortetsuDesign.spacingSection
                x: CortetsuDesign.spacingCompact
                width: list.width - CortetsuDesign.spacingCompact * 2
                visible: !root.collapsed && root.searching && root.controller.results.length === 0
                kind: "empty"
                icon: "search_off"
                title: qsTr("Sin resultados")
                detail: qsTr("Ningún ajuste coincide con «%1»").arg(root.controller.search.trim())
                actionLabel: qsTr("Borrar la búsqueda")
                actionIcon: "close"
                onActivated: {
                        searchField.clear();
                        searchField.forceActiveFocus();
                    }
            }
        }
    }
}
