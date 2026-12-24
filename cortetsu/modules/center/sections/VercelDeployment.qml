pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// A deployment: its state, why it failed and its log, with the retry beside it.
CenterPage {
    id: root

    readonly property var item: info.data
    readonly property var said: Words.deployment(item?.state ?? "")
    readonly property bool failed: said.tone === "bad"
    readonly property string projectName: item?.name ?? ref.project ?? ""

    client: info
    list: log.list
    onReload: log.client.reload()
    function focusFirst(): void { (again.visible ? again : log.list).forceActiveFocus(); }

    CenterClient { id: info; center: root.center; section: "vercel"; args: ["vercel", "deployment", String(root.ref.id ?? "")]; freshFor: 15 }
    Timer { interval: 10000; repeat: true; running: root.visible && !!root.item && root.said.tone === "busy"; onTriggered: info.reload() }

    CenterWaiting { center: root.center; client: info }
    Column {
        id: top
        width: parent.width
        spacing: CortetsuDesign.spacingStandard
        visible: !!root.item
        CortetsuText { width: parent.width; text: root.item?.commitMessage || root.item?.url || ""; textFormat: Text.PlainText; textSize: CortetsuTypography.titleLargePx; font.weight: Font.DemiBold; elide: Text.ElideRight }
        Row {
            spacing: CortetsuDesign.spacingCompact
            CenterBadge { text: root.said.text; tone: CenterTone.of(root.said.tone) }
            CortetsuText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.item ? [root.item.target === "production" ? qsTr("Producción") : qsTr("Vista previa"), root.item.branch, String(root.item.commit ?? "").slice(0, 7), Words.ago(root.item.createdAt), Words.duration(root.item.durationSeconds ?? NaN)].filter(text => text).join(" · ") : ""
                textSize: CortetsuTypography.labelMediumPx
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }
        CortetsuText { width: parent.width; visible: text.length > 0; text: root.item?.errorMessage ?? ""; textFormat: Text.PlainText; color: CortetsuDesign.colorVermillion; wrapMode: Text.WordWrap }
        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CortetsuButton { id: again; objectName: "vercelRedeploy"; visible: root.said.tone === "bad" || root.said.tone === "off"; active: true; icon: "replay"; label: qsTr("Volver a desplegar")
                onClicked: root.center.plan(["vercel", "redeploy", root.item.id], { label: qsTr("Desplegar"), icon: "rocket_launch", danger: root.item.target === "production", section: "vercel", text: qsTr("Despliegue pedido a Vercel"),
                    done: result => result?.id && root.go({ section: "vercel", view: "deployment", project: root.projectName, id: result.id }) }) }
            CortetsuButton { visible: root.item?.state === "READY"; active: true; icon: "open_in_new"; label: qsTr("Visitar"); onClicked: root.center.openUrl(root.item.url) }
            CortetsuButton { visible: !!root.item?.repo && root.center.sectionOn("github"); icon: "code"; label: qsTr("Ejecuciones del repositorio"); tooltipText: root.item?.repo ?? ""; onClicked: root.go({ section: "github", view: "repo", repo: root.item.repo, tab: "actions" }) }
            CortetsuButton { visible: !!root.item?.errorLink; icon: "help"; label: qsTr("Qué significa el error"); onClicked: root.center.openUrl(root.item.errorLink) }
            CortetsuButton { icon: "open_in_new"; label: qsTr("Abrir en Vercel"); onClicked: root.center.openUrl(root.item.inspectorUrl) }
        }
    }
    CenterLog {
        id: log
        visible: !!root.item
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingComfortable; bottom: parent.bottom; left: parent.left; right: parent.right }
        center: root.center
        emptyTitle: qsTr("Sin líneas de registro")
        emptyDetail: root.item?.state === "BLOCKED" ? qsTr("Vercel no llegó a construirlo.") : ""
        client: CenterClient { center: root.center; section: "vercel"; active: !!root.item; args: ["vercel", "log", String(root.ref.id ?? "")]; freshFor: 30 }
    }
}
