import QtQuick
import ".."

// Wallhaven (INT-PERS-01) inside the wide library, loaded by URL for the same
// reason as WorkshopTab.
WallhavenBrowser {
    required property var library

    directory: CortetsuWallpapers.wallsdir
    visible: library.tab === "wallhaven"
    onLibraryChanged: library.refresh()
    onShowInLibrary: location => library.revealInLibrary(location)
}
