import QtQuick
import ".."
import "../../theme"
import "../ScreenPrefs.js" as ScreenPrefs

Item {
    id: root

    property var screen: null
    readonly property string screenKey: ScreenPrefs.keyFor(screen)
    readonly property string sourcePath: CortetsuWallpapers.shownOn(screenKey)
    // The one that did not load; the next one is tried as any other.
    property string failed: ""

    Rectangle {
        anchors.fill: parent
        color: CortetsuDesign.colorSurface
    }

    Image {
        id: image

        anchors.fill: parent
        asynchronous: true
        cache: true
        fillMode: Image.PreserveAspectCrop
        // Decode at screen resolution: with PreserveAspectCrop Qt scales to
        // cover this size, so a 4625x2600 wallpaper costs ~8 MiB, not ~48 MiB.
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        source: width <= 0 || height <= 0 ? "" : root.failed === root.sourcePath ? CortetsuWallpapers.fallback : root.sourcePath

        onStatusChanged: {
            if (status === Image.Error && root.failed !== root.sourcePath && !CortetsuWallpapers.reject(root.screenKey, root.sourcePath))
                root.failed = root.sourcePath;
        }
    }
}
