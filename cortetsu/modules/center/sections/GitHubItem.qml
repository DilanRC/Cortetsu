pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// A pull request or an issue: what it says on the left; on the right its state,
// its checks and what can be done about it.
CenterPage {
    id: root

    readonly property string repo: ref.repo ?? ""
    readonly property var item: info.data
    readonly property var said: Words.item(item)

    client: info
    function snapshot(): var { return { y: page.contentY }; }
    function restore(state: var): void { if (state) page.wantedY = state.y ?? 0; }
    function focusFirst(): void { (start.visible ? start : page).forceActiveFocus(); }

    CenterClient { id: info; center: root.center; section: "github"; args: ["github", "item", root.repo, String(root.ref.number ?? "")] }

    CenterWaiting { center: root.center; client: info }
    Flickable {
        id: page
        property real wantedY: 0
        visible: !!root.item
        anchors.fill: parent
        contentHeight: Math.max(text.implicitHeight, root.narrow ? text.implicitHeight + side.implicitHeight + 32 : side.implicitHeight)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        Keys.onUpPressed: contentY = Math.max(0, contentY - 60)
        Keys.onDownPressed: contentY = Math.max(0, Math.min(contentHeight - height, contentY + 60))
        ScrollBar.vertical: ScrollBar { policy: page.contentHeight > page.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
        onContentHeightChanged: if (wantedY > 0 && contentHeight > height) { contentY = Math.min(wantedY, contentHeight - height); wantedY = 0; }

        Column {
            id: text
            width: root.narrow ? page.width : page.width - side.width - 40
            spacing: CortetsuDesign.spacingStandard
            CortetsuText { width: parent.width; text: root.item?.title ?? ""; textFormat: Text.PlainText; textSize: CortetsuTypography.titleLargePx; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
            Row {
                spacing: CortetsuDesign.spacingCompact
                CenterBadge { text: root.said.text; tone: CenterTone.of(root.said.tone) }
                CortetsuText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.item ? qsTr("%1 · %2 · %3").arg(root.item.author).arg(Words.ago(root.item.updatedAt)).arg(Words.plural(root.item.comments, "comentario", "comentarios")) : ""
                    textSize: CortetsuTypography.labelMediumPx
                    color: CortetsuDesign.colorOnSurfaceVariant
                }
            }
            CortetsuDivider { width: parent.width }
            // Markdown without its pictures or its HTML: nothing is fetched to draw it.
            CortetsuText {
                width: parent.width
                text: (root.item?.body ?? "").replace(/!\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/<[^>]*>/g, "") || qsTr("Sin descripción.")
                textFormat: Text.MarkdownText
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                linkColor: CortetsuDesign.colorIndicator
                onLinkActivated: link => root.center.openUrl(link)
            }
            CortetsuButton { visible: root.item?.bodyTruncated === true; compact: true; icon: "open_in_new"; label: qsTr("Leerla entera en GitHub"); onClicked: root.center.openUrl(root.item.url) }
        }
        Column {
            id: side
            x: root.narrow ? 0 : page.width - width - 12
            y: root.narrow ? text.implicitHeight + 32 : 0
            width: root.narrow ? page.width - 12 : 300
            spacing: CortetsuDesign.spacingCompact

            CortetsuButton { id: start; objectName: "githubStart"; width: parent.width; visible: root.item?.kind === "issue" && root.item.state === "open"; active: true; icon: "play_arrow"; label: qsTr("Empezar a trabajar"); tooltipText: qsTr("Crea la rama, abre el editor y, si quieres, una tarea"); onClicked: work.open = !work.open }
            GitHubStart { id: work; property bool open: false; visible: open; width: parent.width; center: root.center; item: root.item }
            CortetsuButton { objectName: "githubTask"; width: parent.width; visible: root.center.sectionOn("tasks"); icon: "add_task"; label: qsTr("Crear una tarea")
                onClicked: root.center.plan(["tasks", "add", "--title", root.item.title, "--notes", root.item.url], { label: qsTr("Crear la tarea"), icon: "add_task", section: "tasks", text: qsTr("Tarea creada") }) }
            CortetsuButton { width: parent.width; icon: "open_in_new"; label: qsTr("Abrir en GitHub"); onClicked: root.center.openUrl(root.item.url) }
            CortetsuButton { width: parent.width; icon: "content_copy"; label: qsTr("Copiar el enlace"); onClicked: root.center.copy(root.item.url, qsTr("Enlace")) }

            CenterHeading { width: parent.width; topPadding: CortetsuDesign.spacingStandard; visible: root.item?.kind === "pr"; label: qsTr("Ramas") }
            CortetsuText { width: parent.width; visible: root.item?.kind === "pr"; text: `${root.item?.head?.ref ?? ""} → ${root.item?.base ?? ""}`; wrapMode: Text.WrapAnywhere; color: CortetsuDesign.colorOnSurfaceVariant }
            CenterHeading { width: parent.width; topPadding: CortetsuDesign.spacingStandard; visible: checks.count > 0; label: qsTr("Comprobaciones"); count: checks.count }
            Repeater {
                id: checks
                model: root.item?.checks ?? []
                CenterRow {
                    required property var modelData
                    readonly property var state: Words.outcome(modelData)
                    width: side.width
                    activeFocusOnTab: true
                    icon: state.icon
                    iconColor: CenterTone.of(state.tone)
                    title: modelData.name
                    detail: state.text
                    Keys.onReturnPressed: clicked()
                    onClicked: modelData.runId ? root.go({ section: "github", view: "run", repo: root.repo, run: modelData.runId }) : root.center.openUrl(modelData.url)
                }
            }
            CenterHeading { width: parent.width; topPadding: CortetsuDesign.spacingStandard; visible: (root.item?.labels?.length ?? 0) > 0; label: qsTr("Etiquetas") }
            Flow {
                width: parent.width
                spacing: CortetsuDesign.spacingCompact
                Repeater { model: root.item?.labels ?? []; CenterBadge { required property var modelData; text: modelData.name } }
            }
        }
    }
}
