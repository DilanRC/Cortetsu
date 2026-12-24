pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../wallpaper"

// Orbital's own Workshop explorer, here. One explorer, two doors: the filters,
// the grid and the way to subscribe (in Steam, by the user) are the same.
CenterPage {
    id: root

    property string tab: "discover"
    property string menu: ""

    list: null
    function snapshot(): var { return { tab, search: browser.search, sort: browser.sort, days: browser.days, page: browser.page, required: browser.required, excluded: browser.excluded, playable: browser.compatibleOnly, selected: browser.selectedId }; }
    function restore(state: var): void {
        if (!state) return;
        root.tab = state.tab;
        browser.search = state.search; browser.sort = state.sort; browser.days = state.days; browser.required = state.required; browser.excluded = state.excluded;
        browser.compatibleOnly = state.playable; browser.page = state.page; browser.selectedId = state.selected;
    }
    function focusFirst(): void { if (tab === "workshop") browser.focusSearch(); else browser.forceActiveFocus(); }
    onReload: browser.refresh()

    CenterTabs {
        id: tabs
        width: Math.min(340, parent.width)
        accessibleName: qsTr("Steam Workshop")
        currentIndex: root.tab === "discover" ? 0 : 1
        model: [{ label: qsTr("Descubrir"), icon: "explore" }, { label: qsTr("Workshop"), icon: "storefront" }]
        onSelected: index => root.tab = index === 0 ? "discover" : "workshop"
    }
    CortetsuButton { anchors { right: parent.right; verticalCenter: tabs.verticalCenter } icon: "wallpaper"; label: qsTr("Mis fondos en Orbital"); onClicked: root.center.show("wallpaperManager") }
    WorkshopBrowser {
        id: browser
        objectName: "centerWorkshop"
        anchors { top: tabs.bottom; topMargin: CortetsuDesign.spacingCompact; bottom: parent.bottom; left: parent.left; right: panel.left }
        view: root.tab
        filtersOpen: true
        openMenu: root.menu
        actionsParent: panel.actionsSlot
        onMenuToggled: name => root.menu = root.menu === name ? "" : name
        onSearchRequested: { root.tab = "workshop"; Qt.callLater(() => browser.focusSearch()); }
        onDiscoverMore: (order, span) => { root.tab = "workshop"; setFilter(() => { sort = order; days = span; }); }
        onPerPageChosen: count => perPage = count
        onShowInLibrary: root.center.show("wallpaperManager")
    }
    WeDetailPanel {
        id: panel
        readonly property var detail: browser.detail
        anchors { top: browser.top; bottom: parent.bottom; right: parent.right }
        width: Math.min(290, parent.width * 0.3)
        hasItem: detail !== null
        title: detail?.title ?? ""
        previewSource: detail?.preview ?? ""
        author: detail?.author ?? ""
        subscribers: detail?.subscribers ?? -1
        kindType: detail?.type ?? ""
        playable: detail?.playable ?? false
        meta: detail?.meta ?? ""
        extra: detail?.extra ?? ""
        tags: detail?.tags ?? []
        notice: detail?.notice ?? ""
        noticeBad: detail?.noticeBad ?? false
        description: detail?.description ?? ""
        onTagClicked: text => { root.tab = "workshop"; browser.tagClicked(text); }
    }
}
