pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.."
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// The AUR as its web has it: search, the table and the package. Beside it,
// what is installed from there and what the pending updates bring.
CenterPage {
    id: root

    // The updates, unless there are none and nobody chose: then, the search.
    property int tab: 2
    property bool chosen: false
    property string query: ""
    property string by: "name-desc"
    property string sort: "votes"
    property string filter: ""
    readonly property bool package_: view === "package"
    readonly property var pkg: info.data
    readonly property var updates: risk.data?.updates ?? []
    readonly property var shown: tab === 0 ? search.data?.results ?? [] : tab === 1 ? installed.data?.results ?? [] : updates.slice().sort((a, b) => root.weight(b) - root.weight(a))
    readonly property var kept: shown.filter(one => !filter || one.name.includes(filter.toLowerCase()))

    function weight(one: var): int { return ({ high: 2, medium: 1 })[one.level] ?? 0; }

    client: package_ ? info : tab === 0 ? (search.args.length > 0 ? search : null) : tab === 1 ? installed : risk
    list: package_ ? null : rows
    crumbs: package_ ? [{ label: ref.name ?? "", ref }] : []
    function snapshot(): var { return { tab, query, by, sort, filter, index: rows.currentIndex, y: rows.contentY }; }
    function restore(state: var): void {
        if (!state) return;
        root.chosen = true; root.tab = state.tab; root.by = state.by; root.sort = state.sort; root.query = state.query; root.filter = state.filter;
        field.text = state.tab === 0 ? state.query : state.filter;
        rows.restore(state);
    }
    function focusFirst(): void { package_ ? actions.forceActiveFocus() : tab === 0 && shown.length === 0 ? field.forceActiveFocus() : rows.forceActiveFocus(); }
    // A link can name the tab or the search; it may come with the section open.
    function take(): void {
        if (ref.tab || ref.query) root.chosen = true;
        if (ref.tab) root.tab = ({ search: 0, installed: 1, updates: 2 })[ref.tab] ?? 0;
        if (ref.query) { root.tab = 0; root.query = ref.query; }
        if (ref.tab === "updates" && ref.filter) root.filter = ref.filter;
        field.text = root.tab === 0 ? root.query : root.filter;
    }
    onRefChanged: take()
    readonly property bool upToDate: risk.ready && updates.length === 0
    onUpToDateChanged: if (upToDate && !chosen && !package_) { tab = 0; field.text = query; if (activeFocus) focusFirst(); }
    Component.onCompleted: take()

    CenterClient { id: search; center: root.center; section: "aur"; freshFor: 600; args: root.query.trim().length >= 2 ? ["aur", "search", root.query.trim(), "--by", root.by, "--sort", root.sort] : [] }
    CenterClient { id: installed; center: root.center; section: "aur"; freshFor: 600; active: root.tab === 1 && !root.package_; args: ["aur", "installed"] }
    CenterClient { id: risk; center: root.center; section: "aur"; freshFor: 600; active: root.tab === 2 && !root.package_; args: ["updates", "risk"] }
    CenterClient { id: info; center: root.center; section: "aur"; freshFor: 600; active: root.package_; args: root.package_ ? ["aur", "info", root.ref.name] : [] }

    Column {
        id: top
        visible: !root.package_
        width: parent.width
        spacing: CortetsuDesign.spacingStandard
        CenterTabs {
            width: Math.min(480, parent.width)
            accessibleName: qsTr("AUR")
            currentIndex: root.tab
            model: [{ label: qsTr("Buscar"), icon: "search" }, { label: qsTr("Instalados"), icon: "inventory_2" }, { label: qsTr("Actualizaciones"), icon: "update" }]
            onSelected: index => { root.chosen = true; root.tab = index; field.text = index === 0 ? root.query : root.filter; root.focusFirst(); }
        }
        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CenterFilter {
                id: field
                objectName: "aurSearch"
                width: Math.min(420, parent.width)
                placeholderText: root.tab === 0 ? qsTr("Buscar un paquete (Intro)") : qsTr("Filtrar por nombre")
                // The AUR is asked with Enter, not with each letter.
                onAccepted: { if (root.tab === 0) root.query = text; rows.forceActiveFocus(); }
                onTextEdited: { root.chosen = true; if (root.tab !== 0) root.filter = text; }
                onCleared: { if (root.tab === 0) root.query = ""; else root.filter = ""; }
                onDown: rows.forceActiveFocus()
            }
            CortetsuButton { pill: true; visible: root.tab === 0; active: root.by === "name"; label: qsTr("Solo el nombre"); onClicked: root.by = root.by === "name" ? "name-desc" : "name" }
            CortetsuButton { pill: true; visible: root.tab === 0; active: root.by === "maintainer"; label: qsTr("Por mantenedor"); onClicked: root.by = root.by === "maintainer" ? "name-desc" : "maintainer" }
            CortetsuButton {
                visible: root.tab === 0
                readonly property var orders: [{ key: "votes", label: qsTr("Votos") }, { key: "popularity", label: qsTr("Popularidad") }, { key: "modified", label: qsTr("Recientes") }, { key: "name", label: qsTr("Nombre") }]
                readonly property int at: orders.findIndex(one => one.key === root.sort)
                icon: "sort"
                label: qsTr("Orden: %1").arg(orders[at].label)
                tooltipText: qsTr("Cambiar el orden")
                onClicked: root.sort = orders[(at + 1) % orders.length].key
            }
            CortetsuButton {
                objectName: "updateAll"
                visible: root.tab === 2
                active: true
                disabled: root.updates.length === 0 || SystemUpgrade.running
                icon: "system_update_alt"
                label: qsTr("Actualizar todo")
                tooltipText: qsTr("Pide tu contraseña y sigue en Ajustes, donde se ve el progreso y se puede cancelar")
                onClicked: { SystemUpgrade.start(true); root.center.openSettings("updates", ""); }
            }
        }
        CortetsuText {
            width: parent.width
            visible: text.length > 0
            text: root.tab === 0 && search.ready && search.data.total > search.data.results.length ? qsTr("%1 paquetes; se ven los primeros %2. Afina la búsqueda.").arg(search.data.total).arg(search.data.results.length)
                : root.tab === 1 && installed.data?.notInAur.length > 0 ? qsTr("Fuera de los repositorios y del AUR: %1").arg(installed.data.notInAur.join(", "))
                : root.tab === 2 && risk.ready ? root.scope() : ""
            textSize: CortetsuTypography.labelMediumPx
            color: CortetsuDesign.colorOnSurfaceVariant
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }
    // What the risk was judged with: a source that is off is a doubt, not a no.
    function scope(): string {
        const names = { "INT-DEV-05": "AUR", "INT-DEV-07": qsTr("avisos de seguridad"), "INT-DEV-06": "CVE", "INT-DEV-04": qsTr("noticias") };
        const missing = risk.data.skipped.concat(risk.data.failed.map(one => one.id)).map(id => names[id] ?? id);
        const serious = root.updates.filter(one => one.level !== "none").length;
        return (serious ? qsTr("%1 de %2 piden mirarlas antes.").arg(serious).arg(root.updates.length) : qsTr("%1 actualizaciones, ninguna con aviso.").arg(root.updates.length)) + (missing.length ? qsTr(" Sin contar: %1.").arg(missing.join(", ")) : "");
    }

    CenterList {
        id: rows
        objectName: "aurList"
        visible: !root.package_
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: parent.right }
        center: root.center
        client: root.client
        model: root.package_ ? [] : root.kept
        emptyIcon: root.tab === 0 && !root.query ? "search" : "package_2"
        emptyTitle: root.tab === 0 ? (root.query ? qsTr("Ningún paquete con «%1»").arg(root.query) : qsTr("Busca en el AUR")) : root.tab === 1 ? qsTr("Nada instalado del AUR") : qsTr("Todo al día")
        emptyDetail: root.tab === 0 && !root.query ? qsTr("Escribe el nombre o lo que hace y pulsa Intro.") : ""
        emptyAction: root.filter ? qsTr("Quitar el filtro") : root.tab === 0 ? qsTr("Escribir") : ""
        onEmptyActivated: { if (root.filter) { root.filter = ""; field.clear(); } else field.forceActiveFocus(); }
        delegate: CenterRow {
            required property var modelData
            readonly property bool update: root.tab === 2
            readonly property bool risky: update && modelData.level !== "none"
            icon: risky ? "warning" : update ? "update" : modelData.installed ? "check_circle" : "package_2"
            iconColor: risky ? (modelData.level === "high" ? CortetsuDesign.colorVermillion : CortetsuDesign.colorWarning) : modelData.installed && !update ? CortetsuDesign.colorSuccess : CortetsuDesign.colorOnSurfaceVariant
            title: update ? modelData.name : `${modelData.name}  ${modelData.version}`
            detail: update ? [`${modelData.current} → ${modelData.next}`, modelData.reason].filter(text => text).join(" · ") : modelData.description ?? ""
            badge: update ? (risky ? (modelData.level === "high" ? qsTr("Mirar antes") : qsTr("Con cuidado")) : "") : modelData.outOfDate ? qsTr("Desactualizado") : modelData.installed ? qsTr("Instalado") : ""
            badgeColor: update ? iconColor : modelData.outOfDate ? CortetsuDesign.colorWarning : CortetsuDesign.colorSuccess
            meta: update ? modelData.repo ?? "" : `${Words.plural(modelData.votes, "voto", "votos")} · ${Words.ago(modelData.modified)}`
            onClicked: {
                if (!update) root.go(modelData.ref);
                else if (modelData.advisories.length > 0) root.go({ section: "security", view: "advisory", id: modelData.advisories[0] });
                else if (modelData.news.length > 0) root.go({ section: "news", view: "item", url: modelData.news[0] });
                else if (modelData.repo === "aur") root.go({ section: "aur", view: "package", name: modelData.name });
                else root.center.openUrl(`https://archlinux.org/packages/?q=${encodeURIComponent(modelData.name)}`);
            }
        }
    }

    CenterWaiting { center: root.center; client: root.package_ ? info : null }
    Flickable {
        anchors.fill: parent
        visible: root.package_ && info.ready
        contentHeight: detail.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: detail
            width: Math.min(900, parent.width)
            spacing: CortetsuDesign.spacingComfortable
            CortetsuText { width: parent.width; text: `${root.pkg?.name ?? ""}  ${root.pkg?.version ?? ""}`; textFormat: Text.PlainText; textSize: CortetsuTypography.displaySmallPx; font.weight: Font.DemiBold; wrapMode: Text.WrapAnywhere }
            CortetsuText { width: parent.width; text: root.pkg?.description ?? ""; textFormat: Text.PlainText; wrapMode: Text.WordWrap }
            Flow {
                id: actions
                function forceActiveFocus(): void { install.forceActiveFocus(); }
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                CortetsuButton { id: install; objectName: "aurInstall"; active: true; icon: "terminal"; label: root.pkg?.installed ? qsTr("Reinstalar en la terminal") : qsTr("Instalar en la terminal"); tooltipText: `yay -S ${root.pkg?.name ?? ""}`; onClicked: root.center.install(root.pkg.name) }
                CortetsuButton { icon: "content_copy"; label: qsTr("Copiar la orden"); onClicked: root.center.copy(`yay -S ${root.pkg.name}`, qsTr("La orden")) }
                CortetsuButton { icon: "open_in_new"; label: qsTr("Ver en el AUR"); onClicked: root.center.openUrl(root.pkg.url) }
                CortetsuButton { icon: "forum"; label: qsTr("Comentarios"); onClicked: root.center.openUrl(root.pkg.commentsUrl) }
                CortetsuButton { visible: /^https:/.test(root.pkg?.upstream ?? ""); icon: "home"; label: qsTr("Su web"); onClicked: root.center.openUrl(root.pkg.upstream) }
            }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingSection
                CortetsuFact { icon: "check_circle"; label: qsTr("Aquí"); value: root.pkg?.installed ?? qsTr("Sin instalar") }
                CortetsuFact { icon: "thumb_up"; label: qsTr("Votos"); value: String(root.pkg?.votes ?? "") }
                CortetsuFact { icon: "trending_up"; label: qsTr("Popularidad"); value: Number(root.pkg?.popularity ?? 0).toFixed(2) }
                CortetsuFact { icon: "person"; label: qsTr("Mantiene"); value: root.pkg?.maintainer ?? qsTr("Nadie (huérfano)") }
                CortetsuFact { icon: "schedule"; label: qsTr("Actualizado"); value: Words.ago(root.pkg?.modified) }
                CortetsuFact { icon: "flag"; visible: !!root.pkg?.outOfDate; label: qsTr("Marcado desactualizado"); value: Words.ago(root.pkg?.outOfDate) }
                CortetsuFact { icon: "gavel"; visible: value.length > 0; label: qsTr("Licencia"); value: (root.pkg?.license ?? []).join(", ") }
            }
            Repeater {
                model: [{ label: qsTr("Depende de"), names: root.pkg?.depends ?? [] }, { label: qsTr("Para construirlo"), names: root.pkg?.makeDepends ?? [] }, { label: qsTr("Opcionales"), names: root.pkg?.optDepends ?? [] }]
                Column {
                    id: group
                    required property var modelData
                    visible: modelData.names.length > 0
                    width: detail.width
                    spacing: CortetsuDesign.spacingUnit
                    CenterHeading { label: group.modelData.label; count: group.modelData.names.length }
                    CortetsuText { width: parent.width; text: group.modelData.names.join(" · "); textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: CortetsuDesign.colorOnSurfaceVariant }
                }
            }
        }
    }
}
