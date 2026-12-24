import QtQuick
import ".."
import "WeTheme.js" as We

// Wallhaven (INT-PERS-01) inside the wide library, loaded by URL for the same
// reason as WorkshopTab.
WallhavenBrowser {
    required property var library

    anchors.fill: parent
    anchors.leftMargin: We.margin
    anchors.rightMargin: We.margin
    anchors.topMargin: We.tileGap
    directory: CortetsuWallpapers.wallsdir
    visible: library.tab === "wallhaven"
    onLibraryChanged: library.refresh()
    onShowInLibrary: location => library.revealInLibrary(location)
}
