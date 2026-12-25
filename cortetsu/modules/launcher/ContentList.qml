pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import ".."
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import ".."
import "../../components"
import "../../utils"
import "services"
import "services/LauncherProviders.js" as Providers
import "services/TextCase.js" as TextCase
import "../CortetsuOverlayPolicy.js" as OverlayPolicy

Item {
    id: root

    required property var content
    required property var screenState
    required property var panels
    required property real maxHeight
    required property TextField search
    required property int padding
    required property int rounding
    property string category: "home"
    readonly property bool classic: content.classic
    readonly property int listWidth: classic ? 520 : 760

    readonly property string provider: Providers.modeFor(search.text, CortetsuConfig.actionPrefix)
    readonly property bool providerOff: Providers.blocked(search.text, CortetsuConfig.actionPrefix, CortetsuConfig.launcherProvidersOff)
    readonly property bool showWallpapers: provider === "wallpapers" && !providerOff
    readonly property bool listLoading: showWallpapers && wallpaperList.status === Loader.Loading
    function resetApps(): void {
        appList.item?.resetView();
    }

    readonly property var currentList: showWallpapers ? wallpaperList.item : appList.item // Can be either ListView or PathView, so can't type properly
    property string animState: showWallpapers ? "wallpapers" : "apps"

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom

    clip: true
    state: animState

    states: [
        State {
            name: "apps"

            PropertyChanges {
                root.implicitWidth: root.listWidth
                root.implicitHeight: Math.min(root.maxHeight, appList.implicitHeight > 0 ? appList.implicitHeight : empty.implicitHeight)
                appList.active: true
            }

            AnchorChanges {
                anchors.left: root.parent.left
                anchors.right: root.parent.right
            }
        },
        State {
            name: "wallpapers"

            PropertyChanges {
                root.implicitWidth: Math.max(760 * 1.2, wallpaperList.implicitWidth)
                root.implicitHeight: 300
                wallpaperList.active: true
            }
        }
    ]

    Behavior on animState {
        SequentialAnimation {
            CortetsuAnim {
                target: root
                property: "opacity"
                from: 1
                to: 0
                type: CortetsuAnim.DefaultEffects
            }
            PropertyAction {}
            CortetsuAnim {
                target: root
                property: "opacity"
                from: 0
                to: 1
                type: CortetsuAnim.DefaultEffects
            }
        }
    }

    Loader {
        id: appList

        active: false

        anchors.fill: parent

        sourceComponent: AppList {
            objectName: "launcherAppList"

            category: root.category
            classic: root.classic
            search: root.search
            screenState: root.screenState
        }
    }

    Loader {
        id: wallpaperList

        asynchronous: true
        active: false

        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter

        sourceComponent: WallpaperList {
            objectName: "launcherWallpaperList"

            search: root.search
            screenState: root.screenState
            panels: root.panels
            content: root.content
        }
    }

    CortetsuStateMessage {
        id: empty

        opacity: !root.listLoading && root.currentList?.count === 0 ? 1 : 0
        // Faded out it is still there: its button must not take a click meant
        // for the list, nor a Tab.
        visible: opacity > 0

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: 360
        icon: root.state === "wallpapers" ? "wallpaper_slideshow" : "manage_search"
        readonly property bool files: root.search.text.startsWith(Files.prefixFor())
        readonly property bool longCase: TextCase.tooLong(root.search.text.slice(`${CortetsuConfig.actionPrefix}caso `.length))
        readonly property bool textCase: root.search.text.startsWith(`${CortetsuConfig.actionPrefix}caso `)
        readonly property bool projects: root.search.text.startsWith(Projects.prefixFor())
        readonly property bool tmux: root.search.text.startsWith(TmuxSessions.prefixFor())
        title: root.providerOff ? qsTr("Esta búsqueda está apagada")
            : textCase && longCase ? qsTr("El texto es demasiado largo")
            : textCase ? qsTr("Escribe el texto a transformar")
            : root.state === "wallpapers" ? qsTr("No se encontraron fondos")
            : files && Files.status === "unavailable" ? qsTr("El índice de archivos no está disponible")
            : files && Files.status === "searching" ? qsTr("Buscando archivos…")
            : files && Files.status === "idle" ? qsTr("Escribe al menos dos letras del nombre")
            : projects && Projects.status === "loading" ? qsTr("Leyendo proyectos recientes…")
            : projects && Projects.all.length > 0 ? qsTr("Sin resultados")
            : projects ? qsTr("No hay proyectos recientes")
            : tmux && TmuxSessions.status === "loading" ? qsTr("Preguntando a tmux…")
            : tmux && TmuxSessions.all.length === 0 ? qsTr("No hay sesiones de tmux")
            : qsTr("Sin resultados")
        detail: root.providerOff ? qsTr("Vuelve a encenderla en Ajustes › Lanzador › Proveedores")
            : root.state === "wallpapers" && CortetsuWallpapers.list.length === 0
            ? qsTr("Coloca algunos fondos en %1").arg(Paths.shortenHome(CortetsuWallpapers.wallsdir))
            : textCase && longCase ? qsTr("Acorta el texto a menos de 8 000 caracteres para ver sus variantes")
            : textCase ? qsTr("Intro copia la variante elegida: mayúsculas, camelCase, snake_case…")
            : files && Files.status === "unavailable" ? qsTr("plocate no pudo leer su base; la crea el temporizador plocate-updatedb")
            : projects && Projects.all.length > 0 ? qsTr("Prueba con otra búsqueda")
            : projects && Projects.note ? Projects.note
            : projects ? qsTr("Se leen de VS Code y de JetBrains; solo se listan los editores que están en el PATH y las carpetas que aún existen")
            : tmux && TmuxSessions.all.length === 0 ? qsTr("Las sesiones que dejes abiertas aparecen aquí")
            : files ? qsTr("Busca por nombre en tu carpeta personal, sin carpetas ocultas; el índice se actualiza una vez al día")
            : qsTr("Prueba con otra búsqueda")
        // An application that is not there may be a file that is.
        readonly property bool tryFiles: !root.providerOff && root.state !== "wallpapers"
            && root.search.text.trim().length > 1 && !root.search.text.startsWith(CortetsuConfig.actionPrefix)
            && Providers.on(CortetsuConfig.launcherProvidersOff, "files")
        actionLabel: root.providerOff ? qsTr("Volver a encenderla")
            : tryFiles ? qsTr("Buscarlo en tus archivos")
            : root.state === "wallpapers" && CortetsuWallpapers.list.length === 0 ? qsTr("Abrir la biblioteca")
            : root.search.text.length > 0 && !textCase ? qsTr("Borrar la búsqueda") : ""
        actionIcon: root.providerOff ? "toggle_on" : tryFiles ? "folder_open" : root.state === "wallpapers" ? "wallpaper" : "close"
        onActivated: {
            if (root.providerOff)
                CortetsuConfig.launcherProvidersOff = CortetsuConfig.launcherProvidersOff.filter(id => id !== Providers.modeFor(root.search.text, CortetsuConfig.actionPrefix));
            else if (root.state === "wallpapers" && CortetsuWallpapers.list.length === 0)
                OverlayPolicy.open(CortetsuShellState.allStates(), root.screenState, "wallpaperManager");
            else if (tryFiles)
                root.search.text = `${Files.prefixFor()}${root.search.text.trim()}`;
            else
                root.search.clear();
            root.search.forceActiveFocus();
        }

        Behavior on opacity {
            CortetsuAnim {
                type: CortetsuAnim.DefaultEffects
            }
        }
    }

    CortetsuStateMessage {
        id: loading

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: 360
        visible: root.listLoading
        kind: "loading"
        icon: "sync"
        title: qsTr("Cargando fondos")
        detail: qsTr("Preparando la biblioteca de fondos")
    }

}
