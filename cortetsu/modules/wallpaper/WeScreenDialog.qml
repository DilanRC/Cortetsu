pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../services"
import "../../components"
import "WeTheme.js" as We

// «Elegir pantalla», as in Wallpaper Engine: the layout of the monitors with
// what each one shows, the mode, the profiles of the chosen monitor, «Cambiar
// el fondo» (edit that monitor) and «Quitar fondo» (back to the static one).
// Spanning one wallpaper across monitors is not something Orbital runs yet,
// so Dividir and Agrupar say so instead of pretending.
Item {
    id: root

    property string monitor                      // the one the library edits
    property bool allMonitors: false
    property var previews: ({})                  // location -> image url
    property string staticPreview                // the static wallpaper, shared by every monitor
    property string chosen: root.monitor
    signal monitorChosen(string name)
    signal allMonitorsChosen(bool on)
    signal closeRequested()

    readonly property var screens: Quickshell.screens.map((screen, index) => ({
        name: screen.name, index, x: screen.x, y: screen.y, width: screen.width, height: screen.height }))
    readonly property var chosenOutput: Orbital.output(root.chosen)
    readonly property var profiles: Orbital.preferences.profiles?.[root.chosen] || ({})
    property string profileMode: ""              // "", "load", "save"

    objectName: "weScreenDialog"
    focus: visible
    onVisibleChanged: if (visible) { root.chosen = root.monitor; root.profileMode = ""; root.forceActiveFocus(); }
    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
    Keys.onEscapePressed: root.closeRequested()

    Rectangle { anchors.fill: parent; color: We.scrim }
    MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }

    Rectangle {
        id: box
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width: Math.min(750, root.width - 40)
        height: Math.min(root.height - 20, column.y + column.implicitHeight + 24)
        color: We.bg
        border.width: 1
        border.color: We.accent
        MouseArea { anchors.fill: parent }

        WeButton {
            objectName: "weScreenClose"
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            tone: "flat"
            icon: "keyboard_arrow_up"
            ink: We.accent
            tooltipText: qsTr("Cerrar")
            onClicked: root.closeRequested()
        }

        Column {
            id: column
            x: 24
            y: 44
            width: box.width - 48
            spacing: 6

            CortetsuText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Elegir pantalla")
                textSize: We.fontTitle + 4
                color: We.text
                bottomPadding: 18
            }

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(500, parent.width)
                spacing: 4
                WeCombo {
                    objectName: "weScreenMode"
                    accessibleName: qsTr("Modo de pantallas")
                    model: [{ key: "each", label: qsTr("Un fondo por pantalla") },
                        { key: "all", label: qsTr("El mismo fondo en todas las pantallas") }]
                    current: root.allMonitors ? "all" : "each"
                    onActivated: key => root.allMonitorsChosen(key === "all")
                }
                Row {
                    width: parent.width
                    spacing: 4
                    WeButton {
                        width: (parent.width - 4) / 2
                        icon: "content_cut"; label: qsTr("Dividir")
                        disabled: true
                        tooltipText: qsTr("Orbital todavía no extiende un fondo entre varias pantallas")
                    }
                    WeButton {
                        width: (parent.width - 4) / 2
                        icon: "select_all"; label: qsTr("Agrupar")
                        disabled: true
                        tooltipText: qsTr("Orbital todavía no extiende un fondo entre varias pantallas")
                    }
                }
                Row {
                    width: parent.width
                    spacing: 4
                    WeButton {
                        objectName: "weScreenLoadProfile"
                        width: (parent.width - 4) / 2
                        icon: "folder_open"; label: qsTr("Cargar perfil")
                        active: root.profileMode === "load"
                        disabled: !Orbital.available
                        onClicked: root.profileMode = root.profileMode === "load" ? "" : "load"
                    }
                    WeButton {
                        objectName: "weScreenSaveProfile"
                        width: (parent.width - 4) / 2
                        icon: "save"; label: qsTr("Guardar perfil")
                        active: root.profileMode === "save"
                        disabled: !Orbital.available || !Orbital.preferences.monitors?.[root.chosen]
                        tooltipText: !Orbital.preferences.monitors?.[root.chosen] ? qsTr("%1 todavía no tiene un fondo animado confirmado").arg(root.chosen) : ""
                        onClicked: root.profileMode = root.profileMode === "save" ? "" : "save"
                    }
                }

                // Profiles of the chosen monitor.
                Row {
                    visible: root.profileMode === "save"
                    width: parent.width
                    spacing: 4
                    OrbitalField {
                        id: profileName
                        objectName: "weScreenProfileName"
                        width: parent.width - saveProfile.width - parent.spacing
                        placeholderText: qsTr("Nombre del perfil")
                        maximumLength: 80
                        onAccepted: if (!saveProfile.disabled) saveProfile.clicked()
                    }
                    WeButton {
                        id: saveProfile
                        tone: "accent"; icon: "check"; label: qsTr("Guardar")
                        disabled: !profileName.text.trim()
                        onClicked: {
                            Orbital.send({ op: "profile-save", monitor: root.chosen, name: profileName.text.trim() });
                            profileName.text = "";
                            root.profileMode = "";
                        }
                    }
                }
                Column {
                    visible: root.profileMode === "load"
                    width: parent.width
                    spacing: 2
                    CortetsuText {
                        visible: Object.keys(root.profiles).length === 0
                        text: qsTr("%1 no tiene perfiles guardados").arg(root.chosen)
                        textSize: We.fontNormal
                        color: We.textSecondary
                    }
                    Repeater {
                        model: Object.keys(root.profiles)
                        delegate: Row {
                            id: profile
                            required property string modelData
                            width: parent.width
                            spacing: 2
                            WeButton {
                                width: parent.width - 2 * (32 + parent.spacing)
                                icon: "bookmark"; label: profile.modelData
                                disabled: !Orbital.available
                                tooltipText: qsTr("Aplicar este perfil en %1").arg(root.chosen)
                                onClicked: { Orbital.send({ op: "profile-apply", monitor: root.chosen, name: profile.modelData }); root.profileMode = ""; }
                            }
                            WeButton {
                                width: 32; icon: "file_download"
                                tooltipText: qsTr("Exportar a %1").arg(root.exportPath(profile.modelData))
                                disabled: !Orbital.available
                                onClicked: Orbital.send({ op: "profile-export", monitor: root.chosen, name: profile.modelData, path: root.exportPath(profile.modelData) })
                            }
                            WeButton {
                                width: 32; icon: "close"
                                tooltipText: qsTr("Borrar el perfil %1").arg(profile.modelData)
                                disabled: !Orbital.available
                                onClicked: Orbital.send({ op: "profile-delete", monitor: root.chosen, name: profile.modelData })
                            }
                        }
                    }
                    Row {
                        width: parent.width
                        spacing: 4
                        OrbitalField {
                            id: profilePath
                            width: parent.width - importProfile.width - parent.spacing
                            placeholderText: qsTr("Ruta absoluta de un perfil exportado")
                            maximumLength: 4096
                        }
                        WeButton {
                            id: importProfile
                            icon: "file_open"; label: qsTr("Importar")
                            disabled: !Orbital.available || !profilePath.text.startsWith("/")
                            tooltipText: qsTr("Guarda el perfil en %1 sin activarlo").arg(root.chosen)
                            onClicked: Orbital.send({ op: "profile-import", monitor: root.chosen, path: profilePath.text })
                        }
                    }
                }
            }

            // The monitors, laid out as Hyprland places them.
            Item {
                id: layout
                objectName: "weScreenLayout"
                width: parent.width
                height: 250
                readonly property real minX: Math.min(...root.screens.map(s => s.x))
                readonly property real minY: Math.min(...root.screens.map(s => s.y))
                readonly property real spanW: Math.max(1, Math.max(...root.screens.map(s => s.x + s.width)) - minX)
                readonly property real spanH: Math.max(1, Math.max(...root.screens.map(s => s.y + s.height)) - minY)
                readonly property real scale: Math.min((width - 40) / spanW, (height - 40) / spanH)
                Repeater {
                    model: root.screens
                    delegate: Rectangle {
                        id: screenTile
                        required property var modelData
                        readonly property var playing: Orbital.output(modelData.name).selection
                        readonly property string preview: screenTile.playing?.location
                            ? root.previews[screenTile.playing.location] ?? "" : root.staticPreview
                        objectName: "weScreen-" + modelData.name
                        x: (layout.width - layout.spanW * layout.scale) / 2 + (modelData.x - layout.minX) * layout.scale
                        y: 20 + (modelData.y - layout.minY) * layout.scale
                        width: modelData.width * layout.scale - 4
                        height: modelData.height * layout.scale - 4
                        color: We.screenEmpty
                        border.width: root.chosen === modelData.name ? 2 : 0
                        border.color: We.accent
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: qsTr("%1x%2, %3").arg(modelData.width).arg(modelData.height).arg(modelData.name)
                        Accessible.checked: root.chosen === modelData.name
                        Image {
                            anchors.fill: parent
                            anchors.margins: parent.border.width
                            visible: screenTile.preview !== ""
                            source: screenTile.preview
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: Math.ceil(width)
                            sourceSize.height: Math.ceil(height)
                        }
                        Rectangle {
                            visible: screenTile.preview === ""
                            anchors.centerIn: parent
                            // design-lint: allow token-literal-radius: Wallpaper Engine's own corner, measured from its window
                            width: 34; height: 34; radius: 17
                            color: We.screenBadge
                            CortetsuText { anchors.centerIn: parent; text: String(screenTile.modelData.index + 1); color: We.text; textSize: We.fontMedium }
                        }
                        Rectangle {
                            x: parent.border.width; y: parent.border.width
                            width: sizeLabel.implicitWidth + 4; height: sizeLabel.implicitHeight
                            color: We.screenLabel
                            CortetsuText {
                                id: sizeLabel
                                x: 2
                                text: qsTr("%1x%2, %3").arg(screenTile.modelData.width).arg(screenTile.modelData.height).arg(screenTile.modelData.name)
                                textSize: We.fontSmall
                                color: We.text
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.chosen = screenTile.modelData.name
                            onDoubleClicked: { root.chosen = screenTile.modelData.name; root.monitorChosen(root.chosen); }
                        }
                    }
                }
            }

            CortetsuText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: root.chosenOutput.selection
                    ? qsTr("%1 reproduce «%2»").arg(root.chosen).arg(root.chosenOutput.selection.location.split("/").pop())
                    : qsTr("%1 muestra el fondo estático").arg(root.chosen)
                textSize: We.fontNormal
                color: We.textSecondary
                bottomPadding: 10
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                WeButton {
                    objectName: "weScreenChange"
                    width: 200
                    tone: "accent"
                    label: qsTr("Cambiar el fondo")
                    tooltipText: qsTr("Edita el fondo de %1").arg(root.chosen)
                    onClicked: root.monitorChosen(root.chosen)
                }
                WeButton {
                    objectName: "weScreenRemove"
                    width: 200
                    label: qsTr("Quitar fondo")
                    disabled: !Orbital.available || !root.chosenOutput.selection
                    tooltipText: qsTr("Detiene el fondo animado de %1 y vuelve al estático").arg(root.chosen)
                    onClicked: Orbital.send({ op: "stop", monitor: root.chosen })
                }
            }
        }
    }

    function exportPath(name: string): string {
        return `${Quickshell.env("HOME")}/orbital-${root.chosen}-${name.replace(/[^A-Za-z0-9_-]+/g, "_")}.json`;
    }
}
