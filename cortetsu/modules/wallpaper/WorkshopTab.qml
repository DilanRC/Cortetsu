import QtQuick

// Descubrir and Workshop (INT-PERS-02) inside the wide library. A file of its
// own so SteamLibrary can load it by URL: while the integration is off none of
// the Workshop's views is even compiled.
WorkshopBrowser {
    id: root

    required property var library

    view: library.tab === "discover" ? "discover" : "workshop"
    perPage: library.perPage
    onPerPageChosen: count => library.perPage = count
    actionsParent: library.detailPanel.actionsSlot
    openMenu: library.openMenu
    onMenuToggled: name => library.toggleMenu(name)
    onLibraryChanged: library.refresh()
    onShowInLibrary: location => library.revealInLibrary(location)
    onSearchRequested: { library.tab = "workshop"; Qt.callLater(() => root.focusSearch()); }
    onDiscoverMore: (order, span) => {
        library.tab = "workshop";
        setFilter(() => { sort = order; days = span; });
    }
}
