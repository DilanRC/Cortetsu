pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../../components"
import "../../services"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "DesktopLayout.js" as DesktopLayout
import "widgets"

// One desktop widget, drawn the same on the desktop and in the editor. It
// reads its data from the shell's services and never invents a value: a
// sample that has not arrived reads "Leyendo…", a source that does not
// exist says so. Sampling services are held only while `live` (the
// desktop is in view, or the editor shows the widget). This file is the
// frame and the type-to-view map; each view is a file in widgets/.
Item {
    id: root

    required property var item
    // The desktop of this monitor is visible: sampling may run.
    property bool live: true
    // Shown inside the editor: controls do not take clicks.
    property bool editing: false

    readonly property string type: item?.type ?? ""
    readonly property real ui: DesktopLayout.scales[item?.size] ?? 1
    readonly property var box: DesktopLayout.sizeOf(item ?? {})
    readonly property real pad: Math.round(CortetsuDesign.spacingComfortable * ui)

    function px(value: real): int {
        return Math.round(value * root.ui);
    }

    implicitWidth: box.w
    implicitHeight: box.h
    width: box.w
    height: box.h

    Accessible.role: Accessible.Grouping
    Accessible.name: DesktopWidgets.info(type)?.title ?? type

    // 08-widgets: the clock stands on the wallpaper, the protagonist, and so
    // does the ring of sound; every other widget is a card with its icon and name over its content.
    readonly property bool framed: type !== "clock" && type !== "sound"
    readonly property real headerHeight: framed ? px(30) : 0

    CortetsuSurface {
        visible: root.framed
        anchors.fill: parent
        radiusValue: CortetsuDesign.radiusLarge
        baseColor: Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.82)
        outlined: true
    }

    RowLayout {
        objectName: "desktopWidgetHeader"
        visible: root.framed
        x: root.pad
        y: root.pad
        width: root.width - root.pad * 2
        height: root.headerHeight
        spacing: root.px(CortetsuDesign.spacingCompact)
        CortetsuIcon {
            text: DesktopWidgets.info(root.type)?.icon ?? ""
            iconSize: root.px(CortetsuTypography.iconSmallPx)
            color: CortetsuDesign.colorPrimary
        }
        CortetsuText {
            Layout.fillWidth: true
            text: DesktopWidgets.info(root.type)?.title ?? ""
            textSize: root.px(CortetsuTypography.bodyPx)
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    Loader {
        anchors.fill: parent
        anchors.margins: root.pad
        anchors.topMargin: root.pad + root.headerHeight
        sourceComponent: ({
            clock: clockView, date: dateView, weather: weatherView, battery: batteryView,
            system: systemView, storage: storageView, network: networkView, media: mediaView, note: noteView, monitors: monitorsView,
            orbital: orbitalView, actions: actionsView, cpu: metricView, memory: metricView,
            radeon: metricView, nvidia: metricView, temperature: temperatureView, sound: soundView,
            agenda: agendaView, focus: focusView
        })[root.type] ?? null
    }
    Component {
        id: clockView
        ClockWidget { widget: root }
    }
    Component {
        id: dateView
        DateWidget { widget: root }
    }
    Component {
        id: weatherView
        // By URL: compiled only when a weather widget is drawn.
        Loader {
            readonly property var widget: root
            Component.onCompleted: setSource(Qt.resolvedUrl("widgets/WeatherWidget.qml"), { widget })
        }
    }
    Component {
        id: batteryView
        BatteryWidget { widget: root }
    }
    Component {
        id: systemView
        SystemWidget { widget: root }
    }
    Component {
        id: monitorsView
        MonitorsWidget { widget: root }
    }
    Component {
        id: metricView
        MetricWidget { widget: root }
    }
    Component {
        id: temperatureView
        TemperatureWidget { widget: root }
    }
    Component {
        id: orbitalView
        OrbitalWidget { widget: root }
    }
    Component {
        id: actionsView
        ActionsWidget { widget: root }
    }
    Component {
        id: storageView
        StorageWidget { widget: root }
    }
    Component {
        id: networkView
        NetworkWidget { widget: root }
    }
    Component {
        id: mediaView
        MediaWidget { widget: root }
    }
    Component {
        id: soundView
        SoundWidget { widget: root }
    }
    Component {
        id: agendaView
        // By URL, like the weather: the calendar's service exists only where it is shown.
        Loader {
            readonly property var widget: root
            Component.onCompleted: setSource(Qt.resolvedUrl("widgets/AgendaWidget.qml"), { widget })
        }
    }
    Component {
        id: focusView
        FocusWidget { widget: root }
    }
    Component {
        id: noteView
        NoteWidget { widget: root }
    }
}
