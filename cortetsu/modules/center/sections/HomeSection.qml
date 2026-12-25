pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterNav.js" as Nav
import "../CenterText.js" as Words

// What needs you, from every section that is on, with its action beside it.
// One that does not answer says so below and does not hold the others back.
CenterPage {
    id: root

    readonly property var levels: ({ urgent: qsTr("Atender ahora"), today: qsTr("Hoy"), info: qsTr("Para saber") })
    readonly property var items: ["urgent", "today", "info"].reduce((all, level) => all.concat((home.data?.items ?? []).filter(item => item.level === level)), [])
    readonly property var silent: (home.data?.sources ?? []).filter(source => !source.ok || source.stale)
    readonly property var on: Nav.all().filter(entry => entry.ids.length > 0 && root.center.sectionOn(entry.id))
    // What a thing is, not only where it comes from.
    readonly property var icons: ({ run: "cancel", pull: "call_merge", review: "rate_review", notification: "notifications" })
    readonly property var done: ({ github: qsTr("Reintento pedido a GitHub"), vercel: qsTr("Despliegue pedido a Vercel"), tasks: qsTr("Tarea completada") })
    readonly property bool agenda: root.center.sectionOn("calendar") || root.center.sectionOn("tasks")

    client: home
    list: rows
    creates: agenda
    onCreate: quick.focusField()
    onItemsChanged: if (home.ready) for (const source of home.data.sources) root.center.report(source.section, source.code ?? "", items.filter(item => item.section === source.section && item.level !== "info").length)

    CenterClient { id: home; center: root.center; section: "home"; active: root.on.length > 0; args: ["home"]; freshFor: 45 }

    QuickAdd { id: quick; visible: root.agenda; width: Math.min(640, parent.width); height: visible ? implicitHeight : 0; center: root.center; prefer: root.center.sectionOn("calendar") ? "" : "task" }
    CenterList {
        id: rows
        objectName: "homeList"
        anchors { top: quick.bottom; topMargin: root.agenda ? CortetsuDesign.spacingStandard : 0; bottom: notes.top; bottomMargin: CortetsuDesign.spacingStandard; left: parent.left; right: parent.right }
        center: root.center
        client: root.on.length > 0 ? home : null
        model: root.items
        emptyIcon: root.on.length > 0 ? "done_all" : "hub"
        emptyTitle: root.on.length > 0 ? qsTr("Nada te espera") : qsTr("Aquí verás lo que necesita tu atención")
        emptyDetail: root.on.length > 0 ? qsTr("%1 al día.").arg(root.on.map(entry => entry.title).slice(0, 4).join(", ")) : qsTr("Ejecuciones en rojo, entregas, avisos de seguridad. Elige una sección del menú y actívala; las apagadas no hacen nada.")
        emptyAction: root.on.length > 0 ? "" : qsTr("Empezar por GitHub")
        onEmptyActivated: root.go("github")
        delegate: Column {
            id: entry
            required property var modelData
            required property int index
            readonly property bool first: index === 0 || root.items[index - 1]?.level !== modelData.level
            function clicked(): void { row.clicked(); }
            function act(): void {
                const action = modelData.action;
                if (!action) return;
                if (action.args) root.center.plan(action.args, { section: modelData.section, label: action.label, danger: action.danger === true, text: root.done[modelData.section] });
                // An action that is a place: the gaps to study in are open there.
                else root.go(Object.assign({ study: true }, action.ref));
            }
            width: ListView.view.width
            CenterHeading { visible: entry.first; topPadding: entry.index > 0 ? CortetsuDesign.spacingStandard : 0; bottomPadding: CortetsuDesign.spacingUnit; label: root.levels[entry.modelData.level]; count: root.items.filter(item => item.level === entry.modelData.level).length }
            CenterRow {
                id: row
                width: parent.width
                selected: false
                current: entry.ListView.isCurrentItem && rows.activeFocus
                icon: root.icons[entry.modelData.kind] ?? Nav.find(entry.modelData.section)?.icon ?? "info"
                iconColor: entry.modelData.level === "urgent" ? CortetsuDesign.colorVermillion : CortetsuDesign.colorOnSurfaceVariant
                title: entry.modelData.title
                detail: entry.modelData.detail
                meta: [Nav.find(entry.modelData.section)?.title ?? "", entry.modelData.when ? Words.ago(entry.modelData.when) : ""].filter(text => text).join(" · ")
                keepActions: true
                onClicked: root.go(entry.modelData.ref)
                CortetsuButton {
                    compact: true
                    visible: !!entry.modelData.action
                    label: entry.modelData.action?.label ?? ""
                    tooltipText: qsTr("Espacio")
                    onClicked: entry.act()
                }
            }
        }
    }
    Column {
        id: notes
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        spacing: 2
        Repeater {
            model: root.silent
            CenterRow {
                required property var modelData
                width: notes.width
                activeFocusOnTab: true
                icon: "cloud_off"
                iconColor: CortetsuDesign.colorWarning
                title: qsTr("%1 no respondió").arg(Nav.find(modelData.section)?.title ?? modelData.section)
                detail: (modelData.message ?? "") + (modelData.stale ? qsTr(" Se muestra lo último leído.") : "")
                Keys.onReturnPressed: clicked()
                onClicked: root.go(modelData.section)
            }
        }
    }
}
