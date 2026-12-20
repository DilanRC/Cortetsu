pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../Format.js" as Format
import "../Health.js" as Health

// The verdict. It answers "is everything fine?" before any number is read,
// and lists what needs attention with the page that explains each item.
Item {
    id: root

    required property var health
    required property var snapshot
    required property string status
    required property var sampleTime
    required property var pageLabels
    // F5 H-2: the health probe's answer, its status ("" = this view does not
    // use it) and when that answer was taken.
    // The most height this strip may take (0 = no limit). The open list of
    // failed units gives up rows before the meters below lose their room.
    property real budget: 0
    readonly property int listRows: root.budget <= 0
        ? 4
        : Math.max(1, Math.min(4, Math.floor((root.budget - 68 - issueFlow.height - CortetsuDesign.spacingCompact * 2 - 20) / CortetsuDesign.tabHeight)))
    property var extra: null
    property string healthStatus: ""
    property var healthTime: null

    signal pageRequested(string target)
    signal retryRequested()
    // F5 H-2: read-only actions on a failed unit.
    signal unitCopyRequested(string unit)
    signal unitLogRequested(string unit, string scope)

    // The failed-unit list is open while its row is toggled on.
    property bool unitsOpen: false
    readonly property var unitIssue: {
        for (const issue of root.issues) {
            if (issue.kind === "units")
                return issue;
        }
        return null;
    }
    // Only a list that exists can stay open.
    readonly property bool unitsShown: root.unitsOpen && root.unitIssue !== null
    function noteCopied(unit): void {
        unitList.noteCopied(unit);
    }

    readonly property bool stale: root.status === "stale"
    readonly property var issues: root.health?.issues ?? []
    readonly property string tone: root.health?.level === "critical"
        ? "critical"
        : root.stale || root.health?.level === "attention" ? "warning" : "ok"
    readonly property color toneColor: root.tone === "critical"
        ? CortetsuDesign.colorVermillion
        : root.tone === "warning" ? CortetsuDesign.colorWarning : CortetsuDesign.colorSuccess
    readonly property string timeText: Format.clock(root.sampleTime, CortetsuConfig.useTwelveHourClock)

    readonly property string headline: root.stale
        ? qsTr("Lecturas detenidas")
        : root.tone === "critical"
            ? qsTr("Requiere atención ahora")
            : root.tone === "warning" ? qsTr("Conviene revisar")
            : root.unchecked.length > 0 ? qsTr("Sin avisos en lo comprobado") : qsTr("Todo en orden")
    // A probe reading a simulated sysfs tree must never pass for this machine.
    readonly property string detail: Format.join([root.snapshot?.simulated === true ? qsTr("Datos simulados") : "", root.baseDetail])
    readonly property var unchecked: Health.unchecked(root.extra, root.healthStatus)
    readonly property string uncheckedDetail: Format.join(root.unchecked.map(item => root.uncheckedText(item)))
    readonly property string smartText: {
        const at = Health.smartTime(root.extra);
        return at > 0 ? qsTr("SMART de las %1").arg(Format.clock(new Date(at * 1000), CortetsuConfig.useTwelveHourClock)) : "";
    }
    readonly property string baseDetail: root.stale
        ? qsTr("La sonda no responde. Los datos son de las %1.").arg(root.timeText)
        : root.tone === "ok"
            ? (root.unchecked.length > 0
                ? Format.join([root.uncheckedDetail, qsTr("Lectura de las %1").arg(root.timeText)])
                : Format.join([qsTr("Temperaturas, memoria, disco y batería dentro de lo normal"), root.smartText, qsTr("Lectura de las %1").arg(root.timeText)]))
            : Format.join([qsTr("Lectura de las %1").arg(root.timeText), root.uncheckedDetail])

    function uncheckedText(item): string {
        switch (item.kind) {
        case "disks": return qsTr("Salud del disco no comprobada");
        case "units": return qsTr("Servicios no comprobados");
        case "smart-stale": return qsTr("SMART sin lectura reciente (%1)").arg(item.label);
        case "smart-partial": return qsTr("Desgaste y errores de %1 no comprobados").arg(item.label);
        case "old": return root.healthTime
            ? qsTr("Salud del disco y servicios: datos de las %1").arg(Format.clock(root.healthTime, CortetsuConfig.useTwelveHourClock))
            : qsTr("Salud del disco y servicios: datos antiguos");
        }
        return "";
    }

    function issueTitle(issue): string {
        const value = Format.fixed(issue.value, 0);
        switch (issue.kind) {
        case "cpu-temp": return qsTr("CPU a %1 °C").arg(value);
        case "gpu-temp": return issue.label
            ? qsTr("GPU %1 a %2 °C").arg(issue.label).arg(value)
            : qsTr("GPU a %1 °C").arg(value);
        case "memory": return qsTr("Memoria al %1 %").arg(value);
        case "disk": return qsTr("Disco al %1 %").arg(value);
        case "battery": return qsTr("Batería al %1 %").arg(value);
        case "disk-smart": return diskTitle(issue);
        case "units": return Number(issue.value) === 1
            ? qsTr("1 servicio fallido")
            : qsTr("%1 servicios fallidos").arg(value);
        }
        return "";
    }

    function diskTitle(issue): string {
        const name = issue.label || qsTr("sin nombre");
        const value = Format.fixed(issue.value, 0);
        switch (issue.sub) {
        case "smart-warning": return qsTr("Disco %1: aviso crítico de SMART").arg(name);
        case "smart-failing": return qsTr("Disco %1: SMART anuncia un fallo").arg(name);
        case "wear": return qsTr("Disco %1 desgastado al %2 %").arg(name).arg(value);
        case "media-errors": return qsTr("Disco %1: %2 errores de medio").arg(name).arg(value);
        case "bad-sectors": return qsTr("Disco %1: %2 sectores defectuosos").arg(name).arg(value);
        case "temperature": return qsTr("Disco %1 a %2 °C").arg(name).arg(value);
        }
        return qsTr("Disco %1: revisar SMART").arg(name);
    }

    function diskDetail(issue): string {
        const limit = issue.limit === null || issue.limit === undefined ? "" : Format.fixed(issue.limit, 0);
        switch (issue.sub) {
        case "smart-warning": return issue.flags.join(" · ");
        case "smart-failing": return qsTr("El propio disco dice que va a fallar: copia lo importante");
        case "wear": return qsTr("Vida útil gastada; el aviso salta desde el %1 %").arg(limit);
        case "media-errors": return qsTr("El disco no pudo leer o escribir datos");
        case "bad-sectors": return qsTr("Sectores que el disco ya no usa");
        case "temperature": return limit ? qsTr("Por encima de %1 °C, el límite del disco").arg(limit) : "";
        }
        return "";
    }

    function issueDetail(issue): string {
        const step = issue.severity === "critical" ? 1 : 0;
        switch (issue.kind) {
        case "cpu-temp": return qsTr("Por encima de %1 °C").arg(Health.limits.cpuTempC[step]);
        case "gpu-temp": return qsTr("Por encima de %1 °C").arg(Health.limits.gpuTempC[step]);
        case "memory": {
            const free = Format.gib(root.snapshot?.memory?.available_gb);
            return free ? qsTr("%1 disponibles").arg(free) : "";
        }
        case "disk": {
            const free = Format.gib(root.snapshot?.disk?.free_gb, 0);
            return free ? qsTr("%1 libres").arg(free) : "";
        }
        case "battery": return qsTr("Sin cargador conectado");
        case "disk-smart": return diskDetail(issue);
        case "units": return issue.units.slice(0, 2).map(unit => unit.unit).join(" · ")
            + (issue.units.length > 2 ? "…" : "");
        }
        return "";
    }

    implicitHeight: column.implicitHeight

    CortetsuSurface {
        anchors.fill: parent
        radiusValue: CortetsuDesign.radiusLarge
        baseColor: root.tone === "ok"
            ? Qt.alpha(CortetsuDesign.colorSurfaceGlass, 0.72)
            : Qt.alpha(root.toneColor, 0.10)
        outlined: root.tone !== "ok"
        outlineColor: Qt.alpha(root.toneColor, 0.46)
    }

    Column {
        id: column
        width: parent.width

        Item {
            width: parent.width
            height: 68

            CortetsuIcon {
                id: verdictIcon
                anchors.left: parent.left
                anchors.leftMargin: CortetsuDesign.spacingComfortable
                anchors.verticalCenter: parent.verticalCenter
                text: root.stale ? "sync_problem" : root.tone === "critical" ? "error" : root.tone === "warning" ? "warning" : root.unchecked.length > 0 ? "info" : "check_circle"
                color: root.toneColor
                iconSize: CortetsuTypography.iconLargePx
                fill: 1
            }

            Column {
                anchors.left: verdictIcon.right
                anchors.leftMargin: CortetsuDesign.spacingStandard
                anchors.right: retry.visible ? retry.left : parent.right
                anchors.rightMargin: CortetsuDesign.spacingComfortable
                anchors.verticalCenter: parent.verticalCenter
                spacing: CortetsuDesign.spacingUnit

                CortetsuText {
                    objectName: "healthHeadline"
                    width: parent.width
                    text: root.headline
                    textSize: CortetsuTypography.titleLargePx
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                CortetsuText {
                    width: parent.width
                    text: root.detail
                    color: CortetsuDesign.colorOnSurfaceMuted
                    textSize: CortetsuTypography.bodySmallPx
                    elide: Text.ElideRight
                }
            }

            CortetsuButton {
                id: retry
                objectName: "healthRetry"
                anchors.right: parent.right
                anchors.rightMargin: CortetsuDesign.spacingComfortable
                anchors.verticalCenter: parent.verticalCenter
                visible: root.stale
                disabled: !root.stale
                icon: "refresh"
                label: qsTr("Reintentar")
                onClicked: root.retryRequested()
            }
        }

        Flow {
            id: issueFlow
            width: parent.width
            // Past three issues the rows pair up, so the strip never takes
            // more than three lines from the meters below it.
            readonly property int columns: root.issues.length > 3 ? 2 : 1

            Repeater {
                id: issueRows
                objectName: "healthIssues"
                // Index-based on purpose: a new reading updates the rows in place
                // and delegates are created only when the number of issues changes.
                model: root.issues.length

                delegate: NavBlock {
                    id: row
                    required property int index
                    readonly property var issue: root.issues[row.index] ?? ({})

                    width: issueFlow.width / issueFlow.columns
                    height: CortetsuDesign.tabHeight
                    framed: false
                    compact: true
                    padding: CortetsuDesign.spacingComfortable
                    radiusValue: CortetsuDesign.radiusMedium
                    // The failed-unit row opens its list in place; every other
                    // row goes to the page that explains it.
                    readonly property bool opensUnits: row.issue.kind === "units"
                    destination: row.opensUnits
                        ? (root.unitsShown ? qsTr("Ocultar") : qsTr("Ver servicios"))
                        : root.pageLabels[row.issue.target] ?? ""
                    accessibleName: `${root.issueTitle(row.issue)}. ${root.issueDetail(row.issue)}`
                    onActivated: row.opensUnits ? root.unitsOpen = !root.unitsOpen : root.pageRequested(row.issue.target)

                    SeverityIcon {
                        id: issueIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 3
                        anchors.verticalCenter: parent.verticalCenter
                        severity: row.issue.severity ?? ""
                        iconSize: CortetsuTypography.iconMediumPx
                    }

                    CortetsuText {
                        id: issueTitleText
                        anchors.left: issueIcon.right
                        anchors.leftMargin: CortetsuDesign.spacingStandard + 3
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.issueTitle(row.issue)
                        textSize: CortetsuTypography.bodyLargePx
                        font.weight: Font.DemiBold
                    }

                    CortetsuText {
                        anchors.left: issueTitleText.right
                        anchors.leftMargin: CortetsuDesign.spacingStandard
                        anchors.right: parent.right
                        anchors.rightMargin: 120
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.issueDetail(row.issue)
                        color: CortetsuDesign.colorOnSurfaceMuted
                        textSize: CortetsuTypography.bodySmallPx
                        elide: Text.ElideRight
                    }
                }
            }
        }

        FailedUnits {
            id: unitList
            objectName: "failedUnits"
            width: parent.width
            visible: root.unitsShown
            height: root.unitsShown ? implicitHeight : 0
            units: root.unitIssue?.units ?? []
            visibleLimit: root.listRows
            onCopyRequested: unit => root.unitCopyRequested(unit)
            onLogRequested: (unit, scope) => root.unitLogRequested(unit, scope)
        }

        Item {
            width: parent.width
            height: root.issues.length > 0 ? CortetsuDesign.spacingCompact : 0
        }
    }
}
