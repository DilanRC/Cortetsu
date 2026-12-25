pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.."
import "../../../components"
import "../../../theme"
import "../../../services"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../../services/WeatherWallpaperRule.js" as Rule
import "../../calendar/CalendarModel.js" as Model
import "../CenterText.js" as Words

// The forecast by hours and days, and the map to choose where. Choosing asks
// for that place only; keeping it as one's own is a button.
CenterPage {
    id: root

    readonly property var place: ref.lat !== undefined ? { lat: ref.lat, lon: ref.lon, name: ref.name ?? "" } : null
    readonly property var forecast: listing.data
    readonly property var here: place ?? (forecast ? { lat: forecast.lat, lon: forecast.lon, name: forecast.place ?? "" } : null)
    readonly property bool mapped: CortetsuConfig.integrationEnabled("INT-INFO-02")
    readonly property bool guessed: !place && forecast?.fromZone === true
    readonly property bool roomy: width >= 760
    readonly property var days: forecast?.daily ?? []
    readonly property real low: Math.min(...days.map(day => day.min))
    readonly property real high: Math.max(...days.map(day => day.max))

    client: listing
    list: null
    function snapshot(): var { return mapView.item ? { lat: mapView.item.lat, lon: mapView.item.lon, zoom: mapView.item.zoom } : null; }
    function restore(state: var): void { if (state) root.seen = state; }
    property var seen: null
    function focusFirst(): void { (mapped ? field : root).forceActiveFocus(); }
    function choose(lat: real, lon: real, name: string): void { root.go({ section: "weather", lat: Number(lat.toFixed(4)), lon: Number(lon.toFixed(4)), name }); }
    function sky(code: var, day: bool): string { return Words.skyIcon(Rule.sky(code), day); }
    // The hour there, not here: the offset of the place is left out.
    function local(iso: string): date { return new Date(iso.slice(0, 19)); }
    function temp(value: var): string { return CortetsuRegional.formatTemperature(value); }

    CenterClient { id: listing; center: root.center; section: "weather"; freshFor: 900; args: ["weather", "forecast"].concat(root.place ? ["--lat", String(root.place.lat), "--lon", String(root.place.lon)] : []) }
    CenterClient { id: search; center: root.center; freshFor: 3600; args: [] }
    CenterWaiting { center: root.center; client: listing }

    Flickable {
        id: left
        visible: listing.ready
        width: root.roomy && root.mapped ? parent.width * 0.52 : parent.width
        height: parent.height
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: column
            width: parent.width
            spacing: CortetsuDesign.spacingComfortable
            Row {
                spacing: CortetsuDesign.spacingComfortable
                CortetsuIcon { anchors.verticalCenter: parent.verticalCenter; text: root.sky(root.forecast?.current.code, root.forecast?.current.isDay !== false); iconSize: 64; color: CortetsuDesign.colorOnSurface }
                Column {
                    CortetsuText { text: root.temp(root.forecast?.current.temp); textSize: CortetsuTypography.displayHeroPx; font.weight: Font.Light }
                    CortetsuText { text: [root.here?.name, Weather.weatherText(root.forecast?.current.code, root.forecast?.current.condition ?? "")].filter(text => text).join(" · "); textFormat: Text.PlainText; textSize: CortetsuTypography.titleMediumPx }
                }
            }
            CortetsuText { objectName: "weatherFromZone"; visible: root.guessed; width: parent.width; wrapMode: Text.Wrap; text: qsTr("Es la ciudad de la zona horaria del equipo; puede que no sea la tuya."); color: CortetsuDesign.colorOnSurfaceVariant }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingSection
                CortetsuFact { icon: "thermostat"; label: qsTr("Sensación"); value: root.temp(root.forecast?.current.feels) }
                CortetsuFact { icon: "air"; label: qsTr("Viento"); value: `${Math.round(root.forecast?.current.wind ?? 0)} km/h` }
                CortetsuFact { icon: "humidity_percentage"; label: qsTr("Humedad"); value: `${root.forecast?.current.humidity ?? 0} %` }
                CortetsuFact { visible: root.days.length > 0; icon: "wb_twilight"; label: qsTr("Sol"); value: root.days.length ? `${Qt.formatTime(root.local(root.days[0].sunrise), CortetsuRegional.clockPattern)} – ${Qt.formatTime(root.local(root.days[0].sunset), CortetsuRegional.clockPattern)}` : "" }
            }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                CortetsuButton { objectName: "weatherKeep"; visible: !!root.place; active: true; icon: "home_pin"; label: qsTr("Usar como mi lugar"); tooltipText: qsTr("La barra y los fondos por clima lo usarán"); onClicked: { kept.enabled = true; CortetsuConfig.weatherLocation = `${root.place.lat},${root.place.lon}`; CortetsuConfig.save(); } }
                CortetsuButton { objectName: "weatherChoose"; visible: root.guessed; icon: "edit_location"; label: qsTr("Elegir mi lugar"); onClicked: right.visible ? field.forceActiveFocus() : root.center.openSettings("weather", "") }
                CortetsuButton { visible: !!root.place; icon: "undo"; label: qsTr("Volver a mi lugar"); onClicked: root.go("weather") }
                CortetsuButton { visible: root.center.sectionOn("climate"); icon: "wallpaper"; label: qsTr("Fondo de este cielo"); onClicked: root.go({ section: "climate", sky: Rule.folders(root.forecast.current.code, root.forecast.current.isDay)[0] ?? "" }) }
            }
            CenterHeading { label: qsTr("Próximas horas") }
            ListView {
                id: hours
                width: parent.width
                height: 118
                orientation: ListView.Horizontal
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                keyNavigationEnabled: true
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Pronóstico por horas")
                model: root.forecast?.hourly ?? []
                delegate: Column {
                    id: hour
                    required property var modelData
                    readonly property date at: root.local(modelData.time)
                    width: 62
                    spacing: 6
                    Accessible.role: Accessible.ListItem
                    Accessible.name: `${Qt.formatTime(at, CortetsuRegional.clockPattern)}: ${root.temp(modelData.temp)}, ${qsTr("lluvia %1 %").arg(modelData.rain ?? 0)}`
                    CortetsuText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Qt.formatTime(hour.at, CortetsuRegional.clockPattern); textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant }
                    CortetsuIcon { anchors.horizontalCenter: parent.horizontalCenter; text: root.sky(hour.modelData.code, hour.modelData.isDay ?? (hour.at.getHours() >= 6 && hour.at.getHours() < 18)); iconSize: CortetsuTypography.iconMediumPx }
                    CortetsuText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: root.temp(hour.modelData.temp); font.weight: Font.DemiBold }
                    CortetsuText { width: parent.width; horizontalAlignment: Text.AlignHCenter; visible: (hour.modelData.rain ?? 0) > 0; text: `${hour.modelData.rain} %`; textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant }
                }
            }
            CenterHeading { label: qsTr("Próximos días") }
            Column {
                width: parent.width
                Repeater {
                    model: root.days
                    Item {
                        id: day
                        required property var modelData
                        required property int index
                        readonly property var at: Model.parseDate(modelData.date)
                        width: column.width
                        height: 40
                        Accessible.role: Accessible.StaticText
                        Accessible.name: `${name.text}: ${Weather.weatherText(modelData.code, "")}, ${root.temp(modelData.min)} – ${root.temp(modelData.max)}, ${qsTr("lluvia %1 %").arg(modelData.rain ?? 0)}`
                        CortetsuText { id: name; width: 88; anchors.verticalCenter: parent.verticalCenter; text: day.index === 0 ? qsTr("Hoy") : CortetsuRegional.formatDate(day.at, "weekdayDay", true) }
                        CortetsuIcon { x: 92; anchors.verticalCenter: parent.verticalCenter; text: root.sky(day.modelData.code, true); iconSize: CortetsuTypography.iconMediumPx }
                        CortetsuText { x: 124; width: 48; anchors.verticalCenter: parent.verticalCenter; text: (day.modelData.rain ?? 0) > 0 ? `${day.modelData.rain} %` : ""; textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant }
                        CortetsuText { id: min; x: 176; width: 44; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: root.temp(day.modelData.min); color: CortetsuDesign.colorOnSurfaceVariant }
                        // The day's range inside the range of all of them.
                        Rectangle {
                            id: track
                            anchors { left: min.right; leftMargin: 12; right: max.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            height: 6
                            radius: height / 2
                            color: Qt.alpha(CortetsuDesign.colorOnSurface, 0.1)
                            Rectangle {
                                readonly property real span: Math.max(1, root.high - root.low)
                                x: (day.modelData.min - root.low) / span * track.width
                                width: Math.max(6, (day.modelData.max - day.modelData.min) / span * track.width)
                                height: parent.height
                                radius: height / 2
                                color: CortetsuDesign.colorIndicator
                            }
                        }
                        CortetsuText { id: max; width: 44; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: root.temp(day.modelData.max); font.weight: Font.DemiBold }
                    }
                }
            }
            CortetsuText { width: parent.width; text: qsTr("Datos de Open-Meteo"); textSize: CortetsuTypography.labelSmallPx; color: CortetsuDesign.colorOnSurfaceVariant }
            CortetsuButton { visible: !root.mapped; icon: "map"; label: qsTr("Activar el mapa"); tooltipText: qsTr("OpenStreetMap recibe la zona que mires y lo que busques"); onClicked: root.center.turnOn("INT-INFO-02") }
        }
    }
    Item {
        id: right
        visible: listing.ready && root.mapped && root.roomy
        anchors { left: left.right; leftMargin: CortetsuDesign.spacingSection; right: parent.right; top: parent.top; bottom: parent.bottom }
        CenterFilter {
            id: field
            objectName: "mapSearch"
            width: parent.width
            placeholderText: qsTr("Buscar un lugar (Intro)")
            // OpenStreetMap asks not to be searched letter by letter.
            onAccepted: if (text.trim().length > 1) search.args = ["map", "search", text.trim()]
            onCleared: search.args = []
            onDown: found.itemAt(0)?.forceActiveFocus()
        }
        Column {
            id: places
            anchors { top: field.bottom; topMargin: visible ? CortetsuDesign.spacingUnit : 0 }
            width: parent.width
            visible: search.args.length > 0
            height: visible ? implicitHeight : 0
            CortetsuText { visible: text.length > 0; padding: 8; text: search.loading ? qsTr("Buscando…") : search.error ? search.error.message : search.ready && search.data.places.length === 0 ? qsTr("Ningún lugar con ese nombre") : ""; color: CortetsuDesign.colorOnSurfaceVariant }
            Repeater {
                id: found
                model: (search.data?.places ?? []).slice(0, 5)
                CenterRow {
                    required property var modelData
                    required property int index
                    objectName: `mapPlace${index}`
                    width: places.width
                    activeFocusOnTab: true
                    icon: "location_on"
                    title: modelData.name
                    detail: modelData.detail
                    Keys.onReturnPressed: clicked()
                    Keys.onDownPressed: found.itemAt(index + 1)?.forceActiveFocus()
                    Keys.onUpPressed: index > 0 ? found.itemAt(index - 1).forceActiveFocus() : field.forceActiveFocus()
                    onClicked: { search.args = []; field.clear(); mapView.item.show(modelData.lat, modelData.lon, 11); root.choose(modelData.lat, modelData.lon, modelData.name); }
                }
            }
        }
        // By URL: off, the map is not even compiled.
        Loader {
            id: mapView
            readonly property bool wanted: right.visible && !!root.here
            anchors { top: places.bottom; topMargin: CortetsuDesign.spacingCompact; bottom: parent.bottom; left: parent.left; right: parent.right }
            onWantedChanged: wanted ? setSource("../MapView.qml", { objectName: "map", center: root.center }) : source = ""
            onLoaded: {
                const at = root.seen ?? { lat: root.here.lat, lon: root.here.lon, zoom: 11 };
                item.mark = Qt.binding(() => root.here);
                item.chosen.connect((lat, lon) => root.choose(lat, lon, ""));
                item.show(at.lat, at.lon, at.zoom);
            }
        }
    }
    // «Usar como mi lugar»: the helper reads the place from the file, so it is
    // asked again only when the file has it.
    Connections {
        id: kept
        enabled: false
        target: CortetsuConfig
        function onStored(): void {
            kept.enabled = false;
            root.center.forget("weather");
            root.go("weather");
        }
    }
}
