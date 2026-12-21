pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../components"
import "../../theme"
import "../alarm"
import "WorldClockModel.js" as Model
import "../CortetsuTypography.js" as CortetsuTypography

// World clock of the Calendar surface, in the Pomodoro's and the alarms'
// place. It lists this machine's time first and then the zones the user
// chose, each with its own time, the difference with here and the day
// ("Mañana · +8 h"). The first field searches zones by city (Enter adds the
// first match); the second takes a local time and shows what it is there
// ("14:00 aquí") until it is cleared. The helper owns the tz database and
// WorldClock owns the preference; this card only draws and sends commands.
CortetsuInkWell {
    id: card

    // The user asked to go back to the Pomodoro.
    signal pomodoroRequested()

    property bool counted: false
    readonly property bool searching: WorldClock.searching
    readonly property bool comparing: WorldClock.comparing && !searching
    // What the list shows: search matches, or the local row and the zones.
    readonly property var entries: {
        if (searching)
            return WorldClock.results.map(r => ({ kind: "result", zone: r.zone, city: r.city, detail: Model.resultDetail(r) }));
        const local = comparing ? WorldClock.comparisonLocal : WorldClock.localRow;
        const zones = comparing ? WorldClock.comparisonRows : WorldClock.rows;
        const list = local ? [{ kind: "local", zone: "", city: local.city, detail: local.detail, time: local.time, spoken: `Aquí, ${local.time}` }] : [];
        return list.concat(zones.map(z => Object.assign({ kind: "zone" }, z)));
    }

    function sync(): void {
        if (visible === counted)
            return;
        counted = visible;
        WorldClock.consumers += visible ? 1 : -1;
    }
    onVisibleChanged: sync()
    Component.onCompleted: sync()
    Component.onDestruction: {
        if (counted)
            WorldClock.consumers -= 1;
    }

    function addFirst(): void {
        // Only the answer to what is typed now: an older one could add a
        // zone the user already typed past.
        if (!WorldClock.resultsCurrent || WorldClock.results.length === 0)
            return;
        if (WorldClock.addZone(WorldClock.results[0].zone)) {
            searchField.clear();
            WorldClock.setQuery("");
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: CortetsuDesign.spacingStandard
        spacing: CortetsuDesign.spacingCompact

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingCompact

            CortetsuIcon {
                text: "public"
                color: CortetsuDesign.colorOnSurfaceVariant
                iconSize: CortetsuTypography.iconMediumPx
            }
            CortetsuText {
                Layout.fillWidth: true
                text: card.searching ? qsTr("Añadir una zona")
                    : card.comparing ? qsTr("%1 aquí, allí").arg(WorldClock.comparisonTime)
                    : qsTr("Reloj mundial")
                color: CortetsuDesign.colorOnSurface
                textSize: CortetsuTypography.labelLargePx
                elide: Text.ElideRight
            }
            CortetsuButton {
                visible: card.comparing
                compact: true
                icon: "schedule"
                label: ""
                tooltipText: qsTr("Volver a la hora actual")
                onClicked: {
                    compareField.clear();
                    WorldClock.compare("");
                }
            }
            CortetsuButton {
                compact: true
                icon: "timer"
                label: ""
                tooltipText: qsTr("Volver al Pomodoro")
                onClicked: card.pomodoroRequested()
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: CortetsuDesign.spacingUnit
            // At most 13 rows: all of them stay alive, so Tab can reach one
            // that is scrolled out of view.
            cacheBuffer: 13 * 40
            // Keyed by zone: the minute tick replaces the texts of the rows, not
            // the rows, so the focus on a button and the scroll survive it.
            model: ScriptModel {
                values: card.entries
                objectProp: "zone"
            }
            boundsBehavior: Flickable.StopAtBounds

            CortetsuText {
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                visible: card.searching ? WorldClock.results.length === 0 : list.count <= 1
                text: card.searching ? qsTr("Sin coincidencias") : qsTr("Busca una ciudad para añadir su hora")
                color: CortetsuDesign.colorOnSurfaceVariant
                textSize: CortetsuTypography.labelMediumPx
                wrapMode: Text.WordWrap
                anchors.verticalCenterOffset: card.searching ? 0 : 24
            }

            delegate: RowLayout {
                id: row
                required property var modelData
                required property int index
                readonly property bool isResult: modelData.kind === "result"
                readonly property bool isLocal: modelData.kind === "local"
                readonly property bool broken: modelData.error !== undefined && modelData.error !== ""

                width: list.width
                height: 36
                spacing: CortetsuDesign.spacingCompact
                Accessible.role: Accessible.ListItem
                Accessible.name: row.broken ? qsTr("%1, zona desconocida").arg(row.modelData.city) : (row.modelData.spoken ?? `${row.modelData.city}, ${row.modelData.detail}`)

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    CortetsuText {
                        Layout.fillWidth: true
                        text: row.modelData.city
                        color: row.broken ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurface
                        textSize: CortetsuTypography.labelLargePx
                        elide: Text.ElideRight
                    }
                    CortetsuText {
                        Layout.fillWidth: true
                        text: row.broken ? row.modelData.error : row.modelData.detail
                        color: CortetsuDesign.colorOnSurfaceVariant
                        textSize: CortetsuTypography.labelSmallPx
                        elide: Text.ElideRight
                    }
                }
                CortetsuText {
                    visible: !row.isResult && !row.broken
                    text: row.modelData.time ?? ""
                    color: CortetsuDesign.colorOnSurface
                    textSize: CortetsuTypography.titleSmallPx
                }
                CortetsuButton {
                    visible: row.isResult
                    compact: true
                    icon: "add"
                    label: ""
                    tooltipText: qsTr("Añadir %1").arg(row.modelData.city)
                    onClicked: {
                        if (WorldClock.addZone(row.modelData.zone)) {
                            searchField.clear();
                            WorldClock.setQuery("");
                        }
                    }
                    onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(row.index, ListView.Contain)
                }
                CortetsuButton {
                    visible: !row.isResult && !row.isLocal
                    compact: true
                    icon: "delete"
                    label: ""
                    tooltipText: qsTr("Quitar %1").arg(row.modelData.city)
                    onClicked: WorldClock.removeZone(row.modelData.zone)
                    onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(row.index, ListView.Contain)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: CortetsuDesign.spacingCompact

            AlarmField {
                id: searchField
                Layout.fillWidth: true
                Layout.preferredWidth: 120
                placeholderText: qsTr("Ciudad o zona")
                maximumLength: 40
                Accessible.name: qsTr("Buscar zona horaria")
                Accessible.description: qsTr("Escribe una ciudad. Intro añade la primera coincidencia; Escape borra la búsqueda")
                onTextChanged: WorldClock.setQuery(text)
                onAccepted: card.addFirst()
                Keys.onEscapePressed: event => {
                    if (text.length > 0) {
                        clear();
                        event.accepted = true;
                    }
                }
            }
            AlarmField {
                id: compareField
                Layout.preferredWidth: 64
                invalid: WorldClock.error.length > 0
                placeholderText: qsTr("HH:MM")
                maximumLength: 5
                Accessible.name: qsTr("Hora local a comparar")
                Accessible.description: qsTr("Formato HH:MM. Intro muestra qué hora es allí; vacío vuelve a la hora actual")
                onAccepted: WorldClock.compare(text)
                onTextChanged: if (WorldClock.error.length > 0) WorldClock.error = ""
            }
            CortetsuButton {
                compact: true
                icon: "compare_arrows"
                label: ""
                tooltipText: qsTr("Comparar la hora")
                disabled: compareField.text.trim().length === 0
                onClicked: WorldClock.compare(compareField.text)
            }
        }

        // Only for what needs attention: the rows get the room otherwise, and
        // the fields explain themselves to a screen reader.
        CortetsuText {
            Layout.fillWidth: true
            visible: WorldClock.error.length > 0 || WorldClock.notice.length > 0
            text: WorldClock.error.length > 0 ? WorldClock.error : WorldClock.notice
            color: CortetsuDesign.colorVermillion
            textSize: CortetsuTypography.labelSmallPx
            elide: Text.ElideRight
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }
    }
}
