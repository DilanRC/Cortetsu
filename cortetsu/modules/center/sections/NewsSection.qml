pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../calendar/CalendarModel.js" as Model
import "../.."

// The news of Arch, the ones that name something installed first said so.
CenterPage {
    id: root

    property bool mine: false
    readonly property var items: listing.data?.items ?? []
    readonly property var item: view === "item" ? items.find(one => one.url === ref.url) ?? null : null

    client: listing
    list: view ? null : rows
    crumbs: view ? [{ label: item?.title ?? "", ref }] : []
    function snapshot(): var { return { mine, index: rows.currentIndex, y: rows.contentY }; }
    function restore(state: var): void { if (!state) return; root.mine = state.mine; rows.restore(state); }
    function focusFirst(): void { (view ? body : rows).forceActiveFocus(); }
    onItemsChanged: root.center.report("news", listing.error?.code ?? "", items.filter(one => one.recent && one.packages.length > 0).length)

    CenterClient { id: listing; center: root.center; section: "news"; freshFor: 900; args: ["news", "list"] }

    CortetsuButton { id: mine; visible: !root.view; pill: true; active: root.mine; icon: "inventory_2"; label: qsTr("Nombran algo que tengo"); onClicked: root.mine = !root.mine }
    CenterList {
        id: rows
        objectName: "newsList"
        visible: !root.view
        anchors { top: mine.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: parent.right }
        center: root.center
        client: listing
        model: root.view ? [] : root.items.filter(one => !root.mine || one.packages.length > 0)
        emptyIcon: "newspaper"
        emptyTitle: root.mine ? qsTr("Ninguna noticia nombra algo instalado") : qsTr("Sin noticias")
        emptyAction: root.mine ? qsTr("Ver todas") : ""
        onEmptyActivated: root.mine = false
        delegate: CenterRow {
            required property var modelData
            icon: modelData.packages.length > 0 ? "warning" : "newspaper"
            iconColor: modelData.packages.length > 0 && modelData.recent ? CortetsuDesign.colorWarning : CortetsuDesign.colorOnSurfaceVariant
            title: modelData.title
            detail: modelData.packages.length > 0 ? qsTr("Tienes %1").arg(modelData.packages.slice(0, 4).join(", ")) : modelData.summary
            badge: modelData.recent ? qsTr("Nueva") : ""
            meta: CortetsuRegional.formatDate(new Date(modelData.published), "shortDate", false)
            onClicked: root.go(modelData.ref)
        }
    }
    CenterWaiting { center: root.center; client: root.view ? listing : null }
    CortetsuStateMessage { anchors.centerIn: parent; width: Math.min(420, parent.width - 32); visible: root.view !== "" && listing.ready && !root.item; icon: "newspaper"; title: qsTr("Esa noticia ya no está en la lista"); actionLabel: qsTr("Ver las noticias"); onActivated: root.go("news") }
    Flickable {
        id: body
        visible: !!root.item
        anchors.fill: parent
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        Keys.onUpPressed: contentY = Math.max(0, contentY - 60)
        Keys.onDownPressed: contentY = Math.max(0, Math.min(contentHeight - height, contentY + 60))
        Column {
            id: column
            width: Math.min(760, parent.width)
            spacing: CortetsuDesign.spacingComfortable
            CortetsuText { width: parent.width; text: root.item?.title ?? ""; textFormat: Text.PlainText; textSize: CortetsuTypography.displaySmallPx; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
            CortetsuText { text: root.item ? CortetsuRegional.formatDate(new Date(root.item.published), "longDay", true) : ""; color: CortetsuDesign.colorOnSurfaceVariant }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                Repeater {
                    model: root.item?.packages ?? []
                    CenterBadge { required property string modelData; text: qsTr("Tienes %1").arg(modelData); tone: CortetsuDesign.colorWarning }
                }
            }
            CortetsuText { width: parent.width; text: root.item?.body ?? ""; textFormat: Text.PlainText; wrapMode: Text.WordWrap; lineHeight: 1.25 }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                CortetsuButton { active: true; icon: "open_in_new"; label: qsTr("Leer en archlinux.org"); onClicked: root.center.openUrl(root.item.url) }
                CortetsuButton { visible: root.center.sectionOn("aur") && (root.item?.packages ?? []).length > 0; icon: "update"; label: qsTr("Ver las actualizaciones"); onClicked: root.go({ section: "aur", tab: "updates" }) }
            }
        }
    }
}
