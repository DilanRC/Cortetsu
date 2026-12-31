pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "."
import "center" as Center
import "cheatsheet" as Cheatsheet
import "hardware" as Hardware
import "keyboards" as Keyboards
import "wallpaper" as Wallpaper
import "CortetsuOverlayPolicy.js" as OverlayPolicy

// Hardware, the Center, Orbital, the keyboards editor and the shortcut sheet
// are normal windows of the desktop, like Settings: they can be moved, tiled
// and left on another workspace, and no other surface closes them. Claude is
// one too while it is pinned. Its flag in ScreenState opens and closes each.
Scope {
    id: host

    // title: matched by hyprland/rules.lua (Claude) and used to find the window.
    readonly property var kinds: ({
        hardware: { title: qsTr("Hardware de Cortetsu"), width: 1120, height: 820 },
        center: { title: qsTr("Centro de Cortetsu"), width: 1400, height: 900 },
        wallpaperManager: { title: qsTr("Orbital de Cortetsu"), width: 1500, height: 920 },
        keyboards: { title: qsTr("Atajos y teclados de Cortetsu"), width: 1280, height: 820 },
        cheatsheet: { title: qsTr("Hoja de atajos de Cortetsu"), width: 1120, height: 760 },
        claude: { title: "Claude de Cortetsu", width: 480, height: 620 }
    })

    function isOpen(surface: string, screen: ShellScreen): bool {
        if (surface === "claude")
            return CortetsuShellState.isPinned(surface) && CortetsuShellState.pinnedScreens[surface] === screen;
        return OverlayPolicy.isOpen(CortetsuShellState.forScreen(screen), surface);
    }

    // Each window is created the first time it opens and then kept, unmapped:
    // the wrappers decide what of their content outlives a close (an order
    // being carried out, a selection).
    property list<string> created: []
    readonly property list<string> wanted: {
        const keys = [];
        for (const screen of CortetsuScreens.screens)
            for (const surface of Object.keys(kinds))
                if (isOpen(surface, screen))
                    keys.push(`${surface}|${screen.name}`);
        return keys;
    }
    onWantedChanged: {
        const fresh = wanted.filter(key => !created.includes(key));
        if (fresh.length > 0)
            created = created.concat(fresh);
    }

    Variants {
        model: host.created

        FloatingWindow {
            id: window
            required property string modelData
            readonly property string surface: modelData.split("|")[0]
            // Null while its screen is unplugged.
            readonly property ShellScreen place: CortetsuScreens.screens.find(screen => screen.name === modelData.split("|")[1]) ?? null
            readonly property var screenState: CortetsuShellState.forScreen(place)
            readonly property var kind: host.kinds[surface]
            readonly property bool open: place !== null && host.isOpen(surface, place)
            readonly property var toplevel: !open ? null
                : CortetsuHypr.toplevels.values.find(client => client.title === kind.title) ?? null

            function present(): void {
                CortetsuHypr.focusWindow(toplevel?.address ?? "");
                if (surface === "claude")
                    contentLoader.item?.openSurface();
            }
            function applyOpenState(): void {
                visible = open;
                if (open && surface === "claude")
                    contentLoader.item?.openSurface();
            }

            screen: place
            title: kind.title
            color: "transparent"
            surfaceFormat.opaque: false
            visible: false
            implicitWidth: Math.min(kind.width, (place?.width ?? 1920) - 96)
            implicitHeight: Math.min(kind.height, (place?.height ?? 1080) - 96)
            minimumSize.width: Math.min(420, implicitWidth)
            minimumSize.height: Math.min(420, implicitHeight)

            // As in SettingsHost: mapping emits signals synchronously, so it
            // waits for the binding to return and reads the current intent.
            onOpenChanged: Qt.callLater(window.applyOpenState)
            Component.onCompleted: Qt.callLater(window.applyOpenState)
            // Closed by the window manager.
            onClosed: {
                if (surface === "claude")
                    CortetsuShellState.unpin(surface);
                else
                    OverlayPolicy.closeOn(screenState, surface);
                Qt.callLater(window.applyOpenState);
            }

            // The wrappers are types of this file and each loads its content by
            // URL. By URL too, a wrapper opened in the first seconds failed
            // with «… is not a type» until the shell restarted.
            Component {
                id: hardwareComponent
                Hardware.Wrapper {
                    screen: window.place
                    screenState: window.screenState
                    // On a workspace nobody sees it does not measure.
                    // ponytail: a special workspace counts as seen even while hidden; ask its monitor if that ever costs.
                    seen: {
                        const workspace = window.toplevel?.workspace;
                        return !workspace || workspace.active || String(workspace.name).startsWith("special:");
                    }
                }
            }
            Component { id: centerComponent; Center.Wrapper { screen: window.place; screenState: window.screenState } }
            Component { id: wallpaperComponent; Wallpaper.Wrapper { screen: window.place; screenState: window.screenState } }
            Component { id: keyboardsComponent; Keyboards.Wrapper { screen: window.place; screenState: window.screenState } }
            Component { id: cheatsheetComponent; Cheatsheet.Wrapper { screen: window.place; screenState: window.screenState } }

            Loader {
                id: contentLoader
                objectName: "surfaceWindowContent"
                anchors.fill: parent
                focus: true
                onLoaded: if (window.surface === "claude" && window.open) item.openSurface()
                Component.onCompleted: {
                    if (window.surface === "claude")
                        setSource(Qt.resolvedUrl("claude/Content.qml"), { pinned: true, screenState: Qt.binding(() => window.screenState) });
                    else
                        sourceComponent = ({ hardware: hardwareComponent, center: centerComponent, wallpaperManager: wallpaperComponent,
                            keyboards: keyboardsComponent, cheatsheet: cheatsheetComponent })[window.surface];
                }
            }

            Shortcut {
                sequence: "Escape"
                enabled: window.surface !== "claude"
                onActivated: OverlayPolicy.closeOn(window.screenState, window.surface)
            }

            Connections {
                target: CortetsuShellState
                function onWindowRequested(surface: string): void {
                    if (surface === window.surface && window.open)
                        window.present();
                }
            }
        }
    }
}
