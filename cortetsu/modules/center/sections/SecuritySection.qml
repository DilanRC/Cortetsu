pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../settings/controls"
import "../../../services/SystemUpgradeModel.js" as Upgrade
import "../CenterText.js" as Words

// The Arch Security Tracker as a table, starting with what touches this
// machine, and the detail of each CVE from OSV when that is on.
CenterPage {
    id: root

    property bool all: false
    property string severity: ""
    property string filter: ""
    readonly property var advisories: listing.data?.advisories ?? []
    readonly property var shown: advisories.filter(one => (!severity || one.severity === severity) && (!filter || `${one.id} ${one.packages.join(" ")} ${one.cves.join(" ")}`.toLowerCase().includes(filter.toLowerCase())))
        .sort((a, b) => root.group(a) - root.group(b) || root.rank(b) - root.rank(a))
    readonly property var groups: [qsTr("Se arregla actualizando"), root.all ? qsTr("El resto") : qsTr("Sin arreglo todavía")]
    readonly property var advisory: view === "advisory" ? advisories.find(one => one.id === ref.id) ?? null : null
    readonly property bool osv: CortetsuConfig.integrationEnabled("INT-DEV-06")
    readonly property string cve: view === "cve" ? ref.id : ""

    function rank(one: var): int { return ({ Critical: 4, High: 3, Medium: 2, Low: 1 })[one.severity] ?? 0; }
    // What an update fixes goes first: it is the only thing to do here.
    function group(one: var): int { return one.fixable ? 0 : 1; }
    function tone(severity: string): color { return severity === "Critical" || severity === "High" ? CortetsuDesign.colorVermillion : severity === "Medium" ? CortetsuDesign.colorWarning : CortetsuDesign.colorOnSurfaceVariant; }

    client: cve ? detail : listing
    list: view ? null : rows
    crumbs: cve ? (ref.from ? [{ label: ref.from, ref: { section: "security", view: "advisory", id: ref.from } }] : []).concat([{ label: cve, ref }]) : view ? [{ label: ref.id ?? "", ref }] : []
    function snapshot(): var { return { all, severity, filter, index: rows.currentIndex, y: rows.contentY }; }
    function restore(state: var): void { if (!state) return; root.all = state.all; root.severity = state.severity; root.filter = state.filter; field.text = state.filter; rows.restore(state); }
    function focusFirst(): void { view ? body.forceActiveFocus() : rows.forceActiveFocus(); }
    onAdvisoriesChanged: if (!all && listing.ready) root.center.report("security", listing.error?.code ?? "", advisories.filter(one => one.fixable).length)

    // An advisory reached from outside may not touch this machine.
    CenterClient { id: listing; center: root.center; section: "security"; freshFor: 600; args: ["security", "list"].concat(root.all || root.view === "advisory" && root.ref.all ? ["--all"] : []) }
    CenterClient { id: detail; center: root.center; section: "security"; freshFor: 3600; active: root.cve !== "" && root.osv; args: root.cve ? ["security", "cve", root.cve] : [] }

    Flow {
        id: top
        visible: !root.view
        width: parent.width
        spacing: CortetsuDesign.spacingCompact
        SettingSegmented { accessibleName: qsTr("Qué avisos"); current: root.all; options: [{ value: false, label: qsTr("Me afectan") }, { value: true, label: qsTr("Todos") }]; onChosen: value => root.all = value }
        CenterFilter { id: field; width: Math.min(280, parent.width); placeholderText: qsTr("Paquete, AVG o CVE"); onTextEdited: root.filter = text; onCleared: root.filter = ""; onDown: rows.forceActiveFocus(); onAccepted: rows.forceActiveFocus() }
        Repeater {
            model: ["Critical", "High", "Medium", "Low"]
            CortetsuButton { required property string modelData; pill: true; active: root.severity === modelData; label: Upgrade.severityLabel(modelData); onClicked: root.severity = active ? "" : modelData }
        }
        CortetsuButton { objectName: "securityUpdate"; visible: root.advisories.some(one => one.fixable); active: true; icon: "system_update_alt"; label: qsTr("Actualizar"); tooltipText: qsTr("Ajustes, con su plan y su copia"); onClicked: root.center.openSettings("updates", "") }
    }
    CenterList {
        id: rows
        objectName: "securityList"
        visible: !root.view
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: parent.right }
        center: root.center
        client: listing
        model: root.view ? [] : root.shown
        readonly property bool filtered: root.severity !== "" || root.filter !== ""
        emptyIcon: "verified_user"
        emptyTitle: filtered ? qsTr("Ningún aviso con estos filtros") : qsTr("Ningún aviso toca lo que tienes instalado")
        emptyAction: filtered ? qsTr("Quitar los filtros") : root.all ? "" : qsTr("Ver todos los avisos")
        onEmptyActivated: { if (filtered) { root.severity = ""; root.filter = ""; field.clear(); } else root.all = true; }
        delegate: Column {
            id: entry
            required property var modelData
            required property int index
            readonly property int group: root.group(modelData)
            readonly property bool first: index === 0 || root.group(root.shown[index - 1] ?? modelData) !== group
            function clicked(): void { row.clicked(); }
            width: ListView.view.width
            CenterHeading { visible: entry.first; topPadding: entry.index > 0 ? CortetsuDesign.spacingStandard : 0; bottomPadding: CortetsuDesign.spacingUnit; label: root.groups[entry.group]; count: root.shown.filter(one => root.group(one) === entry.group).length }
            CenterRow {
                id: row
                width: parent.width
                selected: false
                current: entry.ListView.isCurrentItem && rows.activeFocus
                icon: root.rank(entry.modelData) >= 3 ? "gpp_bad" : "gpp_maybe"
                iconColor: root.tone(entry.modelData.severity)
                title: entry.modelData.packages.join(", ")
                detail: `${entry.modelData.id} · ${Upgrade.advisoryType(entry.modelData.type)} · ${entry.modelData.cves.length > 1 ? qsTr("%1 CVE").arg(entry.modelData.cves.length) : entry.modelData.cves[0] ?? ""}`
                badge: Upgrade.severityLabel(entry.modelData.severity)
                badgeColor: root.tone(entry.modelData.severity)
                meta: entry.modelData.fixable ? qsTr("Llega en %1").arg(entry.modelData.fixed ?? "") : entry.modelData.fixed ? qsTr("Arreglado en %1").arg(entry.modelData.fixed) : ""
                keepActions: true
                onClicked: root.go(root.all ? Object.assign({}, entry.modelData.ref, { all: true }) : entry.modelData.ref)
            }
        }
    }

    CenterWaiting { center: root.center; client: root.view === "advisory" ? listing : root.cve && root.osv ? detail : null }
    CortetsuStateMessage { anchors.centerIn: parent; width: Math.min(420, parent.width - 32); visible: root.cve !== "" && !root.osv; icon: "travel_explore"; title: qsTr("El detalle de los CVE está apagado"); detail: qsTr("Viene de osv.dev, que solo recibe el identificador."); actionLabel: qsTr("Activar el detalle"); onActivated: root.center.turnOn("INT-DEV-06") }
    CortetsuStateMessage { anchors.centerIn: parent; width: Math.min(420, parent.width - 32); visible: root.view === "advisory" && listing.ready && !root.advisory; icon: "verified_user"; title: qsTr("%1 ya no te afecta").arg(root.ref.id ?? ""); actionLabel: qsTr("Ver los avisos"); onActivated: root.go("security") }
    Flickable {
        id: body
        visible: !!root.advisory || (root.cve !== "" && detail.ready)
        anchors.fill: parent
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        Keys.onUpPressed: contentY = Math.max(0, contentY - 60)
        Keys.onDownPressed: contentY = Math.max(0, Math.min(contentHeight - height, contentY + 60))
        Column {
            id: column
            width: Math.min(900, parent.width)
            spacing: CortetsuDesign.spacingComfortable
            CortetsuText { width: parent.width; text: root.advisory ? root.advisory.packages.join(", ") : detail.data?.summary || root.cve; textFormat: Text.PlainText; textSize: CortetsuTypography.displaySmallPx; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingSection
                CortetsuFact { visible: !!root.advisory || !!detail.data?.severity; icon: "shield"; label: qsTr("Gravedad"); value: root.advisory ? Upgrade.severityLabel(root.advisory.severity) : String(detail.data?.severity ?? ""); }
                CortetsuFact { visible: !!root.advisory; icon: "inventory_2"; label: qsTr("Aquí"); value: root.advisory?.installed ?? qsTr("Sin instalar") }
                CortetsuFact { visible: !!root.advisory; icon: "bug_report"; label: qsTr("Afecta a"); value: root.advisory?.affected ?? "" }
                CortetsuFact { visible: !!root.advisory; icon: "build"; label: qsTr("Arreglado en"); value: root.advisory?.fixed ?? qsTr("Todavía no") }
                CortetsuFact { visible: root.cve !== ""; icon: "schedule"; label: qsTr("Publicado"); value: Words.ago(detail.data?.published) }
                CortetsuFact { visible: (detail.data?.affects ?? []).length > 0 && root.cve !== ""; icon: "inventory_2"; label: qsTr("Tienes"); value: (detail.data?.affects ?? []).map(one => one.name ?? one).join(", ") }
            }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                CortetsuButton { visible: root.advisory?.fixable === true; active: true; icon: "system_update_alt"; label: qsTr("Actualizar"); tooltipText: qsTr("Ajustes, con su plan y su copia"); onClicked: root.center.openSettings("updates", "") }
                CortetsuButton { icon: "open_in_new"; label: root.advisory ? qsTr("Ver en Arch Security") : qsTr("Ver en OSV"); onClicked: root.center.openUrl(root.advisory ? root.advisory.url : `https://osv.dev/vulnerability/${encodeURIComponent(root.cve)}`) }
                CortetsuButton { icon: "content_copy"; label: qsTr("Copiar %1").arg(root.ref.id ?? ""); onClicked: root.center.copy(root.ref.id, root.ref.id) }
            }
            CenterHeading { visible: !!root.advisory; label: qsTr("CVE"); count: root.advisory?.cves.length ?? 0 }
            Column {
                visible: !!root.advisory
                width: parent.width
                Repeater {
                    model: root.advisory?.cves ?? []
                    CenterRow {
                        required property string modelData
                        width: column.width
                        activeFocusOnTab: true
                        icon: "bug_report"
                        title: modelData
                        Keys.onReturnPressed: clicked()
                        onClicked: root.go({ section: "security", view: "cve", id: modelData, from: root.advisory.id })
                    }
                }
            }
            CortetsuText { width: parent.width; visible: root.cve !== ""; text: detail.data?.details ?? ""; textFormat: Text.PlainText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere }
            CenterHeading { visible: root.cve !== "" && (detail.data?.references ?? []).length > 0; label: qsTr("Referencias"); count: (detail.data?.references ?? []).length }
            Column {
                visible: root.cve !== ""
                width: parent.width
                Repeater {
                    model: root.cve ? detail.data?.references ?? [] : []
                    CenterRow { required property string modelData; width: column.width; implicitHeight: 40; activeFocusOnTab: true; icon: "link"; title: modelData; Keys.onReturnPressed: clicked(); onClicked: root.center.openUrl(modelData) }
                }
            }
        }
    }
}
