pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// Your projects as cards: what is in production and how it got there.
CenterPage {
    id: root

    client: awaits.all ? attention : projects
    list: awaits.all ? awaits.list : grid
    readonly property var waiting: (attention.data?.deployments ?? []).map(one => {
        const said = Words.deployment(one.state);
        return { title: one.commitMessage || one.name, detail: `${one.name} · ${one.branch}`, why: said.text, icon: said.icon, tone: said.tone, meta: Words.ago(one.createdAt),
            ref: { section: "vercel", view: "deployment", project: one.name, id: one.id } };
    })
    readonly property var shown: {
        const text = search.text.trim().toLowerCase();
        return (projects.data?.projects ?? []).filter(project => !text || `${project.name} ${project.repo ?? ""}`.toLowerCase().includes(text));
    }
    function snapshot(): var { return { filter: search.text, at: root.list.where() }; }
    function restore(state: var): void { if (!state) return; search.text = state.filter ?? ""; root.list.restore(state); }
    onReload: (awaits.all ? projects : attention).reload()

    CenterClient { id: projects; center: root.center; section: "vercel"; args: ["vercel", "projects"]; freshFor: 120 }
    CenterClient { id: attention; center: root.center; section: "vercel"; args: ["vercel", "attention"]; onAnswered: data => root.center.report("vercel", "", data.deployments.length) }

    Column {
        id: top
        width: parent.width
        spacing: CortetsuDesign.spacingStandard
        CenterAwaits { id: awaits; width: parent.width; page: root; client: attention; items: root.waiting; few: 3 }
        Row {
            visible: !awaits.all
            width: parent.width
            spacing: CortetsuDesign.spacingStandard
            CenterHeading { anchors.verticalCenter: parent.verticalCenter; width: parent.width - search.width - parent.spacing; label: qsTr("Proyectos"); count: root.shown.length }
            CenterFilter { id: search; width: Math.min(320, parent.width * 0.5); placeholderText: qsTr("Buscar un proyecto"); onDown: grid.forceActiveFocus() }
        }
    }
    GridView {
        id: grid
        objectName: "vercelProjects"
        visible: !awaits.all
        property var wanted: null
        readonly property int columns: Math.max(1, Math.floor(width / 340))
        function move(delta: int): void { if (count > 0) { currentIndex = Math.max(0, Math.min(count - 1, currentIndex + delta)); positionViewAtIndex(currentIndex, GridView.Contain); } }
        function restore(state: var): void { wanted = state?.at ?? state; settle(); }
        function where(): var { return keep.where(); }
        function settle(): void { if (wanted) Qt.callLater(place); }
        function place(): void {
            if (!wanted || count === 0) return;
            const state = wanted;
            wanted = null;
            currentIndex = keep.indexOf(state);
            Qt.callLater(() => contentY = Math.max(0, Math.min(state.y ?? 0, contentHeight - height)));
        }
        onCountChanged: settle()
        CenterKeep { id: keep; client: projects; view: grid }
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        activeFocusOnTab: true
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: width / columns
        cellHeight: 172
        model: root.shown
        Accessible.role: Accessible.List
        Keys.onReturnPressed: currentItem?.enter()
        Keys.onEnterPressed: currentItem?.enter()
        delegate: Item {
            id: card
            required property var modelData
            required property int index
            readonly property var production: modelData.production
            readonly property var said: Words.deployment(production?.state ?? "")
            function enter(): void { root.go({ section: "vercel", view: "project", project: modelData.name }); }
            width: grid.cellWidth
            height: grid.cellHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: `${modelData.name}, ${said.text}, ${production?.commitMessage ?? ""}`
            Accessible.onPressAction: enter()
            CortetsuSurface {
                id: face
                anchors { fill: parent; rightMargin: CortetsuDesign.spacingStandard; bottomMargin: CortetsuDesign.spacingStandard }
                radiusValue: CortetsuDesign.radiusLarge
                focused: card.GridView.isCurrentItem && grid.activeFocus
                hovered: mouse.containsMouse
                pressed: mouse.pressed
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.ignored: true; onClicked: { grid.currentIndex = card.index; card.enter(); } }
                Column {
                    anchors { fill: parent; margins: CortetsuDesign.spacingComfortable }
                    spacing: CortetsuDesign.spacingCompact
                    Item {
                        width: parent.width
                        height: name.implicitHeight
                        CortetsuText { id: name; anchors { left: parent.left; right: badge.left; rightMargin: 8 } text: card.modelData.name; textFormat: Text.PlainText; textSize: CortetsuTypography.titleSmallPx; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        CenterBadge { id: badge; anchors.right: parent.right; text: card.said.text; tone: CenterTone.of(card.said.tone) }
                    }
                    CortetsuText { width: parent.width; text: card.modelData.repo ?? card.modelData.framework ?? qsTr("Sin repositorio"); textFormat: Text.PlainText; textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant; elide: Text.ElideRight }
                    CortetsuText { width: parent.width; height: 38; text: card.production?.commitMessage || qsTr("Todavía no hay nada en producción"); textFormat: Text.PlainText; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Item {
                        width: parent.width
                        height: 32
                        CortetsuText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - visit.width; visible: !!card.production; text: `${card.production?.branch ?? ""} · ${Words.ago(card.production?.createdAt)}`; textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorOnSurfaceVariant; elide: Text.ElideRight }
                        CortetsuButton { id: visit; anchors.right: parent.right; compact: true; visible: card.production?.state === "READY"; icon: "open_in_new"; label: qsTr("Visitar"); tooltipText: card.production?.url ?? ""; onClicked: root.center.openUrl(card.production.url) }
                    }
                }
            }
        }
        CortetsuStateMessage {
            anchors.centerIn: parent
            width: Math.min(420, parent.width - 32)
            visible: grid.count === 0
            kind: projects.kind
            icon: kind === "empty" ? "rocket_launch" : kind === "loading" ? "sync" : "error_outline"
            title: kind === "loading" ? qsTr("Leyendo…") : kind === "error" ? qsTr("No se pudo leer") : search.text ? qsTr("Ningún proyecto con «%1»").arg(search.text) : qsTr("Todavía no tienes proyectos")
            detail: kind === "error" ? projects.error?.message ?? "" : ""
            actionLabel: kind === "error" ? projects.error?.next?.label ?? qsTr("Reintentar") : search.text ? qsTr("Quitar el filtro") : qsTr("Crear uno en Vercel")
            onActivated: kind === "error" ? root.center.follow(projects.error?.next?.action ?? "retry", projects) : search.text ? search.clear() : root.center.openUrl("https://vercel.com/new")
        }
    }
}
