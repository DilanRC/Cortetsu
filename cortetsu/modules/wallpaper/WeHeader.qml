import QtQuick
import "../../components"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Title with the monitor chooser, the three tabs (plus Wallhaven when it is
// enabled), the links at the right and the accent line under them.
Item {
    id: root

    property string monitorTitle
    property var monitors: []         // [{ key, label }]
    property string monitor
    property bool monitorMenuOpen: false
    property string tab: "installed"
    property bool wallhaven: false
    property bool wide: true
    signal tabRequested(string tab)
    signal monitorChosen(string name)
    signal monitorMenuToggled()
    signal refreshRequested()
    signal compactRequested()
    signal propertiesRequested()
    property bool showProperties: false
    property bool propertiesOpen: false

    implicitHeight: 114
    z: 5

    CortetsuText {
        id: title
        objectName: "weTitle"
        x: We.margin + 13
        y: 30
        text: root.monitorTitle
        textSize: We.fontTitle
        color: We.text
    }
    WeDropdown {
        objectName: "weMonitorMenu"
        x: title.x + title.implicitWidth + 16
        y: 40
        width: 150
        height: 26
        title: qsTr("Elegir pantalla")
        radius: height / 2
        model: root.monitors
        current: root.monitor
        open: root.monitorMenuOpen
        textSize: We.fontNormal
        onActivated: key => root.monitorChosen(key)
        onToggled: root.monitorMenuToggled()
    }

    Row {
        id: tabs
        x: We.margin
        y: 76
        spacing: 4
        Repeater {
            model: [
                { key: "installed", label: qsTr("Instalados"), icon: "image" },
                { key: "discover", label: qsTr("Descubrir"), icon: "explore" },
                { key: "workshop", label: qsTr("Workshop"), icon: "storefront" },
                { key: "wallhaven", label: "Wallhaven", icon: "image_search" }
            ].filter(item => item.key !== "wallhaven" || root.wallhaven)
            delegate: WeButton {
                required property var modelData
                objectName: "weTab-" + modelData.key
                width: implicitWidth + 12
                label: modelData.label
                icon: modelData.icon
                active: root.tab === modelData.key
                textSize: We.fontNormal
                onClicked: root.tabRequested(modelData.key)
            }
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: root.wide ? 15 : We.margin
        y: 76
        spacing: 2
        WeButton {
            objectName: "weProperties"
            visible: root.showProperties
            tone: "flat"
            active: root.propertiesOpen
            icon: "tune"
            tooltipText: qsTr("Propiedades")
            onClicked: root.propertiesRequested()
        }
        WeButton {
            objectName: "weRefresh"
            visible: root.tab === "installed"
            tone: "flat"
            icon: "refresh"
            label: qsTr("Actualizar")
            onClicked: root.refreshRequested()
        }
        WeButton {
            objectName: "wePantallas"
            tone: "flat"
            icon: "desktop_windows"
            label: root.wide ? qsTr("Pantallas") : ""
            tooltipText: qsTr("Elegir pantalla")
            onClicked: root.monitorMenuToggled()
        }
        WeButton {
            objectName: "weCompact"
            tone: "flat"
            icon: "close_fullscreen"
            label: root.wide ? qsTr("Vista compacta") : ""
            tooltipText: qsTr("Vista compacta")
            onClicked: root.compactRequested()
        }
    }

    Rectangle {
        x: We.margin
        y: 109
        width: root.width - We.margin * 2
        height: 3
        color: We.accent
    }
}
