pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../services"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "summary"
import "Format.js" as Format
import "ProcessSignal.js" as ProcessSignal
import Quickshell
import Quickshell.Io

Item {
    id: root

    required property var processes
    // Memory breakdown from the probe for the selected process, or null.
    property var processDetail: null
    // The selected row's fill and the indicator bar on it. The page ground
    // depends on the material, so the bar reaches 3:1 (WCAG 1.4.11) against
    // the fill composited over each ground it can sit on, and the grounds.
    readonly property color selectedRowColor: Qt.alpha(CortetsuDesign.colorPrimaryContainer, 0.76)
    readonly property color selectionBarColor: {
        const d = CortetsuDesign;
        const grounds = [d.colorTetsu, d.colorSurface, d.colorSurfaceHigh];
        return d.readable(d.colorIndicator, grounds.concat(grounds.map(g => Qt.tint(g, root.selectedRowColor))), 3);
    }

    property string filterText: ""
    property string sortKey: "cpu"
    property bool sortDescending: true
    property bool paused: false
    property bool numericMode: true
    property var frozenProcesses: []
    property int selectedPid: -1
    // A process another page asked to see (the owner of a listening port):
    // PID and start time (-1 when unknown) name it. It is selected as soon as
    // the list has it. A PID that shows up with another start time is a
    // different process; one that never shows up exited. Both say so.
    property int wantedPid: -1
    property real wantedStart: -1
    readonly property string goneText: qsTr("El proceso ya no existe")
    property string actionStatus: ""

    readonly property bool hasSelection: Number(selectedProcess?.pid ?? -1) > 0
    readonly property var stateLabels: ({
        "R": qsTr("En ejecución"),
        "S": qsTr("En espera"),
        "D": qsTr("Esperando al disco"),
        "I": qsTr("Inactivo"),
        "T": qsTr("Detenido"),
        "t": qsTr("Detenido por depurador"),
        "Z": qsTr("Zombi")
    })

    required property int detailIntervalMs
    readonly property string rssHelp: qsTr("Resident Set Size: páginas del proceso en RAM ahora, incluidas las que comparte con otros. No incluye swap. La tabla usa el contador rápido del kernel (statm), que puede ser aproximado; aquí se muestra el valor exacto de smaps_rollup cuando está disponible.")
    readonly property string pssHelp: qsTr("Proportional Set Size: el RSS con cada página compartida repartida entre quienes la usan. Sumado entre procesos da la RAM real ocupada.")
    readonly property string swapHelp: qsTr("Páginas del proceso movidas a swap (zram), fuera de la RAM, incluida la memoria compartida que mapea. Va aparte: no forma parte del RSS ni del PSS.")

    readonly property var sourceProcesses: paused ? frozenProcesses : processes
    readonly property var visibleProcesses: buildProcesses(sourceProcesses)
    readonly property var rowSlots: Array.from({ length: visibleProcesses.length }, (_, i) => i)
    readonly property var selectedProcess: findSelected()
    readonly property bool selectedStopped: String(selectedProcess?.state ?? "") === "T"
    // A zombie has already exited and only waits for its parent to reap it:
    // no signal reaches it, so the actions stay off.
    readonly property bool selectedZombie: root.hasSelection && String(selectedProcess?.state ?? "") === "Z"
    readonly property bool canSignal: root.hasSelection && !root.selectedZombie
    // PID and start time name one process: a reused PID gets a later start.
    // The telemetry reads the breakdown for this key and hands back only a
    // reading that carries it, so `processDetail` is always this process's.
    readonly property string selectedKey: root.hasSelection ? root.identity(selectedProcess) : ""

    function identity(proc): string {
        const pid = Number(proc?.pid ?? -1);
        const start = Number(proc?.start_ticks ?? -1);
        return pid > 0 && start >= 0 ? `${pid}:${start}` : "";
    }

    function buildProcesses(source): var {
        const query = filterText.trim().toLowerCase();
        let result = Array.from(source ?? []);
        if (query.length > 0) {
            const terms = query.split(/\s+/).filter(t => t.length > 0);
            result = result.filter(p => {
                const haystack = `${p?.name ?? ""} ${p?.user ?? ""} ${p?.command ?? ""} ${p?.pid ?? ""}`.toLowerCase();
                return terms.every(term => haystack.includes(term));
            });
        }

        result.sort((a, b) => {
            let left = a?.[sortKey] ?? 0;
            let right = b?.[sortKey] ?? 0;
            if (sortKey === "name" || sortKey === "user") {
                left = String(left).toLowerCase();
                right = String(right).toLowerCase();
                const cmp = left.localeCompare(right);
                return sortDescending ? -cmp : cmp;
            }
            const cmp = Number(left) - Number(right);
            return sortDescending ? -cmp : cmp;
        });
        return result;
    }

    function findSelected(): var {
        const source = visibleProcesses ?? [];
        for (const proc of source) {
            if (Number(proc?.pid) === selectedPid)
                return proc;
        }
        return ({});
    }

    function setSort(key): void {
        if (sortKey === key)
            sortDescending = !sortDescending;
        else {
            sortKey = key;
            sortDescending = key !== "name" && key !== "user";
        }
    }

    function togglePause(): void {
        if (!paused)
            frozenProcesses = Array.from(processes ?? []);
        paused = !paused;
    }

    function sendSignal(signal): void {
        const pid = Number(selectedProcess?.pid ?? -1);
        if (pid < 1 || root.selectedZombie)
            return;
        // The row may be old (a frozen list): the signal goes only to the
        // process the latest reading still shows under this PID.
        const live = (processes ?? []).find(p => Number(p?.pid) === pid);
        if (root.selectedKey === "" || root.identity(live) !== root.selectedKey) {
            actionStatus = qsTr("El proceso %1 ya no existe; no se envió ninguna señal").arg(pid);
            return;
        }
        // PMAN-03: the status reports kill's own result, never an assumed one.
        if (signaller.running) {
            actionStatus = qsTr("Hay otra señal en curso; espera su resultado");
            return;
        }
        signaller.exitCode = null;
        signaller.output = null;
        signaller.target = { pid, signal };
        // EXH0040-processes-02: the probe checks the start time against a pidfd
        // and refuses a PID reused since the last reading. A process of
        // another user goes through the signal helper (cortetsu-signal).
        signaller.command = [Quickshell.env("HOME") + "/.local/bin/cortetsu-hardware-probe",
            "--signal", `${root.selectedKey}:${signal}`];
        actionStatus = qsTr("Enviando la señal %1 al proceso %2…").arg(signal).arg(pid);
        signaller.running = true;
    }

    Process {
        id: signaller
        property var target: ({})
        // Exit code and stdout arrive in either order; the status is
        // written once both are known (null = not yet).
        property var exitCode: null
        property var output: null
        stdout: StdioCollector {
            onStreamFinished: { signaller.output = text; signaller.report(); }
        }
        onExited: code => { signaller.exitCode = code; signaller.report(); }
        function report(): void {
            if (exitCode === null || output === null)
                return;
            const outcome = ProcessSignal.outcome(exitCode, output);
            const t = target;
            exitCode = null;
            output = null;
            // A result for a row the user has left is not shown on another.
            if (t.pid !== root.selectedPid)
                return;
            root.actionStatus = outcome === "sent" ? qsTr("Señal %1 enviada al proceso %2").arg(t.signal).arg(t.pid)
                : outcome === "denied" ? qsTr("Sin permiso para enviar la señal %1 al proceso %2").arg(t.signal).arg(t.pid)
                : outcome === "unavailable" ? qsTr("El proceso %1 es de otro usuario y el servicio de señales no responde. Instálalo con «cortetsu signal-helper install»").arg(t.pid)
                : outcome === "gone" ? qsTr("El proceso %1 terminó antes de recibir la señal").arg(t.pid)
                : outcome === "refused" ? qsTr("Señal INT al PID 1 rechazada: reiniciaría el equipo")
                : outcome === "replaced" ? qsTr("El PID %1 ya es otro proceso; no se envió ninguna señal").arg(t.pid)
                : qsTr("No se pudo enviar la señal %1 al proceso %2").arg(t.signal).arg(t.pid);
        }
    }

    function moveSelection(delta): void {
        const list = root.visibleProcesses;
        if (list.length === 0)
            return;
        const at = list.findIndex(p => Number(p?.pid) === root.selectedPid);
        const next = Math.max(0, Math.min(list.length - 1, at < 0 ? 0 : at + delta));
        root.selectedPid = Number(list[next].pid);
        processList.positionViewAtIndex(next, ListView.Contain);
    }

    // The last action's message belongs to the process it was about.
    onSelectedPidChanged: root.actionStatus = ""

    function toggleSelectedPause(): void {
        sendSignal(selectedStopped ? "CONT" : "STOP");
    }

    function cpuText(proc): string {
        const usage = Number(proc?.cpu ?? 0);
        return numericMode ? (usage / 100).toFixed(2) : `${usage.toFixed(1)} %`;
    }

    // Resident bytes as read by the probe, or their share of RAM. The two are
    // separate readings: the size never comes back from the percentage.
    function ramText(proc): string {
        return numericMode ? Format.bytes(proc?.rss_bytes) : Format.withUnit(proc?.mem, 1, "%");
    }

    // The inspector shows the exact Rss of the same smaps_rollup read as PSS
    // and swap; until that read arrives, the table's statm figure.
    function inspectorRssText(): string {
        if (root.numericMode && root.processDetail?.status === "ok" && root.processDetail?.smaps === "ok")
            return Format.bytes(root.processDetail.rss_bytes);
        return root.ramText(root.selectedProcess);
    }

    // A breakdown field: "Leyendo…" until the first read for this process,
    // "" (shown as unavailable) when the kernel did not give it.
    function detailText(field): string {
        if (!root.processDetail)
            return qsTr("Leyendo…");
        if (root.processDetail.status !== "ok")
            return "";
        return Format.bytes(root.processDetail[field]);
    }

    Timer {
        id: wantedExpiry
        interval: 4000
        running: root.wantedPid > 0
        onTriggered: root.dropWanted(root.goneText)
    }

    function dropWanted(message): void {
        wantedPid = -1;
        wantedStart = -1;
        if (message !== "")
            actionStatus = message;
    }

    // Reveals the wanted process once the list holds it.
    function selectWanted(): void {
        if (root.wantedPid <= 0)
            return;
        const at = visibleProcesses.findIndex(p => Number(p?.pid) === root.wantedPid);
        if (at < 0)
            return;
        const start = Number(visibleProcesses[at]?.start_ticks ?? -1);
        if (root.wantedStart >= 0 && start >= 0 && start !== root.wantedStart) {
            root.dropWanted(root.goneText);
            return;
        }
        selectedPid = root.wantedPid;
        dropWanted("");
        Qt.callLater(() => processList.positionViewAtIndex(at, ListView.Center));
    }

    onWantedPidChanged: selectWanted()
    Component.onCompleted: selectWanted()

    onVisibleProcessesChanged: {
        root.selectWanted();
        const has = list => Array.from(list ?? []).some(p => Number(p?.pid) === selectedPid);
        // Signals ask nothing, so a selected process that ended leaves the
        // selection empty: moving it to the first row would hand the second
        // press of a double click to a process nobody chose. A filter that
        // hides the selected process does move it.
        if (!has(visibleProcesses) && (selectedPid < 1 || has(sourceProcesses)))
            selectedPid = Number(visibleProcesses[0]?.pid ?? -1);
    }

    Row {
        anchors.fill: parent
        spacing: CortetsuDesign.spacingStandard

        Panel {
            id: listCard
            width: Math.round((parent.width - parent.spacing) * 0.66)
            height: parent.height

            Row {
                id: toolbar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 38
                spacing: CortetsuDesign.spacingCompact

                CortetsuSearchBar {
                    id: search
                    objectName: "processSearch"
                    width: parent.width - units.width - freeze.width - parent.spacing * 2
                    compact: true
                    placeholderText: qsTr("Filtrar por nombre, usuario, comando o PID")
                    text: root.filterText
                    onTextChanged: root.filterText = text
                }

                CortetsuButton {
                    id: units
                    compact: true
                    height: parent.height
                    icon: "swap_horiz"
                    label: root.numericMode ? qsTr("Núcleos y MiB") : qsTr("Porcentaje")
                    tooltipText: qsTr("Cambiar entre cantidades y porcentaje")
                    onClicked: root.numericMode = !root.numericMode
                }

                CortetsuButton {
                    id: freeze
                    compact: true
                    height: parent.height
                    active: root.paused
                    icon: root.paused ? "play_arrow" : "pause"
                    label: root.paused ? qsTr("Reanudar lista") : qsTr("Congelar lista")
                    tooltipText: qsTr("Detiene la actualización de la lista, no los procesos")
                    onClicked: root.togglePause()
                }
            }

            Item {
                id: columns
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: toolbar.bottom
                anchors.topMargin: CortetsuDesign.spacingCompact
                anchors.leftMargin: CortetsuDesign.spacingCompact
                anchors.rightMargin: CortetsuDesign.spacingCompact
                height: 28

                ColumnHeader { x: 0; width: parent.width * 0.42; label: qsTr("Proceso"); key: "name" }
                ColumnHeader { x: parent.width * 0.42; width: parent.width * 0.16; label: qsTr("Usuario"); key: "user" }
                ColumnHeader { x: parent.width * 0.58; width: parent.width * 0.12; label: qsTr("PID"); key: "pid"; alignRight: true }
                ColumnHeader { x: parent.width * 0.70; width: parent.width * 0.15; label: root.numericMode ? qsTr("Núcleos") : qsTr("CPU"); key: "cpu"; alignRight: true }
                ColumnHeader { x: parent.width * 0.85; width: parent.width * 0.15; label: qsTr("RSS"); key: "rss_bytes"; alignRight: true }
            }

            ListView {
                id: processList
                objectName: "processList"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: columns.bottom
                anchors.bottom: parent.bottom
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                // The model holds row positions, not processes: a new reading
                // only adds or drops rows at the end and each row reads its
                // process by position, so the scroll position stays put. Rows
                // matched by PID made every re-sort a row move, and Qt 6.12's
                // delegate model crashed the shell on one of those moves.
                model: ScriptModel {
                    values: root.rowSlots
                }

                Keys.onUpPressed: root.moveSelection(-1)
                Keys.onDownPressed: root.moveSelection(1)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_PageUp) { root.moveSelection(-10); event.accepted = true; }
                    else if (event.key === Qt.Key_PageDown) { root.moveSelection(10); event.accepted = true; }
                }

                delegate: Item {
                    id: processRow
                    required property int index
                    readonly property var modelData: root.visibleProcesses[processRow.index] ?? null
                    readonly property bool selected: Number(processRow.modelData?.pid) === root.selectedPid

                    width: processList.width
                    height: 36

                    CortetsuSurface {
                        anchors.fill: parent
                        radiusValue: CortetsuDesign.radiusSmall
                        outlined: false
                        active: processRow.selected
                        hovered: rowMouse.containsMouse
                        focused: processRow.selected && processList.activeFocus
                        baseColor: Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0)
                        hoverColor: CortetsuDesign.colorSurfaceGlassStrong
                        activeColor: root.selectedRowColor
                        outlineColor: Qt.alpha(CortetsuDesign.colorWashi, 0.86)
                    }

                    // The fill alone is too faint on light themes: mark the
                    // selection like Settings' sidebar, with the 3:1 indicator.
                    Rectangle {
                        objectName: "selectionBar"
                        anchors.left: parent.left
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        visible: processRow.selected
                        width: 3
                        height: 18
                        radius: CortetsuDesign.materialStyle === 2 ? 0 : 1.5
                        // colorIndicator is lifted against the plain grounds;
                        // here it sits on the selected fill too (2.98:1 in Ink).
                        color: root.selectionBarColor
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            processList.forceActiveFocus();
                            root.selectedPid = Number(processRow.modelData?.pid ?? -1);
                        }
                    }

                    Item {
                        anchors.fill: parent
                        anchors.leftMargin: CortetsuDesign.spacingCompact
                        anchors.rightMargin: CortetsuDesign.spacingCompact

                        CortetsuAppIcon {
                            id: processIcon
                            objectName: "processIcon"
                            anchors.verticalCenter: parent.verticalCenter
                            size: CortetsuTypography.iconSmallPx
                            source: ProcessIcons.processSource(processRow.modelData)
                            glyph: ProcessIcons.processGlyph(processRow.modelData)
                        }

                        Cell { x: processIcon.width + CortetsuDesign.spacingCompact; width: parent.width * 0.42 - x; text: processRow.modelData?.name ?? ""; strong: true }
                        Cell { x: parent.width * 0.42; width: parent.width * 0.16; text: processRow.modelData?.user ?? "" }
                        Cell { x: parent.width * 0.58; width: parent.width * 0.12; text: String(processRow.modelData?.pid ?? ""); alignRight: true }
                        Cell { x: parent.width * 0.70; width: parent.width * 0.15; text: root.cpuText(processRow.modelData); alignRight: true; strong: Number(processRow.modelData?.cpu ?? 0) >= 50 }
                        Cell { x: parent.width * 0.85; width: parent.width * 0.15; text: root.ramText(processRow.modelData); alignRight: true }
                    }
                }
            }

            CortetsuStateMessage {
                anchors.centerIn: processList
                visible: root.visibleProcesses.length === 0
                width: 320
                kind: "empty"
                icon: root.filterText.length > 0 ? "search_off" : "hourglass_empty"
                title: root.filterText.length > 0 ? qsTr("Ningún proceso coincide") : qsTr("Leyendo procesos…")
                detail: root.filterText.length > 0 ? qsTr("Prueba con menos términos o con el PID.") : ""
                actionLabel: root.filterText.length > 0 ? qsTr("Quitar el filtro") : ""
                actionIcon: "filter_alt_off"
                onActivated: root.filterText = ""
            }
        }

        Panel {
            width: parent.width - listCard.width - parent.spacing
            height: parent.height

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: CortetsuDesign.spacingCompact

                SummaryLabel {
                    objectName: "selectedProcessLabel"
                    icon: root.hasSelection ? ProcessIcons.processGlyph(root.selectedProcess) : "terminal"
                    iconSource: root.hasSelection ? ProcessIcons.processSource(root.selectedProcess) : ""
                    text: root.hasSelection ? (root.selectedProcess.name ?? "") : qsTr("Sin selección")
                    detail: root.hasSelection ? qsTr("PID %1 · %2").arg(root.selectedProcess.pid).arg(root.selectedProcess.user ?? "") : ""
                    anchors.rightMargin: 0
                }

                CortetsuText {
                    width: parent.width
                    text: root.hasSelection
                        ? (root.selectedProcess.command ?? "")
                        : qsTr("Elige un proceso de la lista para ver su comando y actuar sobre él.")
                    color: CortetsuDesign.colorOnSurfaceVariant
                    textSize: CortetsuTypography.bodySmallPx
                    wrapMode: Text.WrapAnywhere
                    elide: Text.ElideRight
                    maximumLineCount: 5
                }

                Item { width: 1; height: CortetsuDesign.spacingUnit }

                Column {
                    visible: root.hasSelection
                    width: parent.width

                    FactRow { width: parent.width; label: root.numericMode ? qsTr("Núcleos en uso") : qsTr("CPU"); value: root.cpuText(root.selectedProcess); emphasized: true }
                    FactRow { width: parent.width; label: qsTr("RSS"); value: root.inspectorRssText(); emphasized: true; tooltipText: root.rssHelp }
                    FactRow { width: parent.width; label: qsTr("Estado"); value: root.stateLabels[root.selectedProcess?.state] ?? String(root.selectedProcess?.state ?? "") }
                    FactRow { width: parent.width; label: qsTr("Hilos"); value: Format.fixed(root.selectedProcess?.threads, 0) }
                    FactRow { width: parent.width; label: qsTr("Proceso padre"); value: Format.fixed(root.selectedProcess?.ppid, 0) }
                    FactRow { width: parent.width; label: qsTr("Tiempo activo"); value: Format.duration(root.selectedProcess?.elapsed_sec) }
                }

                Column {
                    objectName: "memoryDetail"
                    visible: root.hasSelection
                    width: parent.width

                    CortetsuText {
                        objectName: "memoryDetailCaption"
                        width: parent.width
                        topPadding: CortetsuDesign.spacingCompact
                        text: root.processDetail?.status !== "ok" || root.processDetail?.smaps === "ok"
                            ? qsTr("Desglose de memoria · cada %1 s").arg(Math.round(root.detailIntervalMs / 1000))
                            : root.processDetail.smaps === "denied"
                            ? qsTr("Desglose de memoria · sin permiso para leer el resto")
                            : qsTr("Desglose de memoria · el kernel no lo ofrece para este proceso")
                        color: CortetsuDesign.colorOnSurfaceMuted
                        textSize: CortetsuTypography.labelSmallPx
                        elide: Text.ElideRight
                    }

                    FactRow { width: parent.width; label: qsTr("PSS"); value: root.detailText("pss_bytes"); tooltipText: root.pssHelp }
                    FactRow { width: parent.width; label: qsTr("Memoria privada"); value: root.detailText("private_bytes"); tooltipText: qsTr("Páginas residentes que solo usa este proceso (Private_Clean + Private_Dirty): lo que se liberaría al cerrarlo.") }
                    FactRow { width: parent.width; label: qsTr("Memoria anónima"); value: root.detailText("pss_anon_bytes"); tooltipText: qsTr("Parte del PSS que no viene de archivos: montículo, pilas y búferes (Pss_Anon).") }
                    FactRow { width: parent.width; label: qsTr("Swap"); value: root.detailText("swap_bytes"); tooltipText: root.swapHelp }
                    FactRow { width: parent.width; label: qsTr("THP"); value: root.detailText("anon_huge_bytes"); tooltipText: qsTr("Memoria anónima en páginas grandes de 2 MiB (AnonHugePages). Ya está contada en el RSS.") }
                }
            }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: CortetsuDesign.spacingCompact

                CortetsuText {
                    objectName: "zombieNote"
                    width: parent.width
                    visible: root.selectedZombie
                    text: qsTr("Este proceso ya terminó. Queda en la tabla hasta que su padre (PID %1) recoja su estado o se cierre; no admite señales.").arg(Format.fixed(root.selectedProcess?.ppid, 0))
                    color: CortetsuDesign.colorOnSurfaceVariant
                    textSize: CortetsuTypography.labelSmallPx
                    wrapMode: Text.WordWrap
                }

                CortetsuText {
                    width: parent.width
                    objectName: "actionStatus"
                    text: root.actionStatus
                    visible: text.length > 0
                    color: CortetsuDesign.colorOnSurfaceMuted
                    textSize: CortetsuTypography.labelSmallPx
                    wrapMode: Text.WordWrap
                }

                Grid {
                    id: actions
                    width: parent.width
                    columns: 2
                    columnSpacing: CortetsuDesign.spacingCompact
                    rowSpacing: CortetsuDesign.spacingCompact

                    readonly property real cell: (width - columnSpacing) / 2

                    CortetsuButton {
                        width: actions.cell
                        disabled: !root.canSignal
                        icon: root.selectedStopped ? "play_arrow" : "pause"
                        label: root.selectedStopped ? qsTr("Reanudar") : qsTr("Pausar")
                        onClicked: root.toggleSelectedPause()
                    }

                    CortetsuButton {
                        width: actions.cell
                        disabled: !root.canSignal
                        icon: "cancel"
                        label: qsTr("Interrumpir")
                        tooltipText: qsTr("Envía SIGINT, como Ctrl+C")
                        onClicked: root.sendSignal("INT")
                    }

                    CortetsuButton {
                        width: actions.cell
                        disabled: !root.canSignal
                        icon: "power_settings_new"
                        label: qsTr("Terminar")
                        tooltipText: qsTr("Envía SIGTERM: el proceso puede cerrar con orden")
                        onClicked: root.sendSignal("TERM")
                    }

                    CortetsuButton {
                        objectName: "forceClose"
                        width: actions.cell
                        disabled: !root.canSignal
                        danger: true
                        icon: "dangerous"
                        label: qsTr("Forzar cierre")
                        tooltipText: qsTr("Envía SIGKILL: cierre inmediato, sin guardar")
                        onClicked: root.sendSignal("KILL")
                    }
                }
            }
        }
    }

    // A column title that sorts by its column.
    component ColumnHeader: Item {
        id: columnHeader

        property string label: ""
        property string key: ""
        property bool alignRight: false
        readonly property bool current: root.sortKey === columnHeader.key

        height: parent.height
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Ordenar por %1").arg(columnHeader.label)
        Accessible.onPressAction: root.setSort(columnHeader.key)

        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: columnHeader.alignRight ? undefined : parent.left
            anchors.right: columnHeader.alignRight ? parent.right : undefined
            spacing: CortetsuDesign.spacingUnit

            CortetsuText {
                anchors.verticalCenter: parent.verticalCenter
                text: columnHeader.label
                color: columnHeader.current || columnHeader.activeFocus || headerMouse.containsMouse
                    ? CortetsuDesign.colorOnSurface
                    : CortetsuDesign.colorOnSurfaceVariant
                textSize: CortetsuTypography.labelMediumPx
                font.weight: columnHeader.current ? Font.DemiBold : Font.Normal
                font.underline: columnHeader.activeFocus
            }

            CortetsuIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: columnHeader.current
                text: root.sortDescending ? "arrow_downward" : "arrow_upward"
                color: CortetsuDesign.colorOnSurface
                iconSize: 14
            }
        }

        MouseArea {
            id: headerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.setSort(columnHeader.key)
        }

        Keys.onEnterPressed: root.setSort(columnHeader.key)
        Keys.onReturnPressed: root.setSort(columnHeader.key)
        Keys.onSpacePressed: root.setSort(columnHeader.key)
    }

    component Cell: CortetsuText {
        property bool alignRight: false
        property bool strong: false

        anchors.verticalCenter: parent.verticalCenter
        color: strong ? CortetsuDesign.colorOnSurface : CortetsuDesign.colorOnSurfaceMuted
        textSize: CortetsuTypography.bodySmallPx
        horizontalAlignment: alignRight ? Text.AlignRight : Text.AlignLeft
        elide: Text.ElideRight
    }
}
