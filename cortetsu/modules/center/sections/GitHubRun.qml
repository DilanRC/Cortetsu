pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// A run: what failed and its log, open at the error, with the retry beside it.
CenterPage {
    id: root

    readonly property string repo: ref.repo ?? ""
    readonly property string runId: String(ref.run ?? "")
    readonly property var run: info.data
    readonly property var said: Words.outcome(run)
    readonly property bool failed: said.tone === "bad"

    client: info
    list: log.list
    onReload: log.client.reload()
    function focusFirst(): void { (retry.visible ? retry : log.list).forceActiveFocus(); }
    function rerun(failedOnly: bool): void {
        root.center.plan(["github", "rerun", root.repo, root.runId].concat(failedOnly ? ["--failed"] : []),
            { label: qsTr("Reintentar"), icon: "replay", section: "github", text: qsTr("Reintento pedido a GitHub") });
    }

    CenterClient { id: info; center: root.center; section: "github"; args: ["github", "run", root.repo, root.runId]; freshFor: 15 }
    // A run in progress is read again while it is on screen and ends with it.
    Timer { interval: 15000; repeat: true; running: root.visible && !!root.run && root.said.tone === "busy"; onTriggered: info.reload() }

    Column {
        id: top
        width: parent.width
        spacing: CortetsuDesign.spacingStandard
        visible: !!root.run
        CortetsuText { width: parent.width; text: root.run?.title ?? ""; textFormat: Text.PlainText; textSize: CortetsuTypography.titleLargePx; font.weight: Font.DemiBold; elide: Text.ElideRight }
        Row {
            spacing: CortetsuDesign.spacingCompact
            CenterBadge { text: root.said.text; tone: CenterTone.of(root.said.tone) }
            CortetsuText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.run ? `${root.run.workflow} #${root.run.number} · ${root.run.branch} · ${root.run.sha.slice(0, 7)} · ${Words.ago(root.run.updatedAt)}` : ""
                textSize: CortetsuTypography.labelMediumPx
                color: CortetsuDesign.colorOnSurfaceVariant
            }
        }
        Flow {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CortetsuButton { id: retry; objectName: "githubRerunFailed"; visible: root.failed && root.run?.rerunnable === true; active: true; icon: "replay"; label: qsTr("Reintentar lo que falló"); onClicked: root.rerun(true) }
            CortetsuButton { visible: root.run?.rerunnable === true; icon: "replay"; label: qsTr("Reintentar todo"); onClicked: root.rerun(false) }
            CortetsuButton { icon: "rocket_launch"; label: qsTr("Despliegues de la rama"); visible: root.center.sectionOn("vercel"); tooltipText: qsTr("Despliegues de %1 en Vercel").arg(root.run?.branch ?? ""); onClicked: root.go({ section: "vercel", view: "project", repo: root.repo, branch: root.run.branch }) }
            CortetsuButton { icon: "open_in_new"; label: qsTr("Abrir en GitHub"); onClicked: root.center.openUrl(root.run.url) }
        }
    }
    CenterWaiting { center: root.center; client: info }
    Flickable {
        id: jobs
        visible: !!root.run
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingComfortable; bottom: root.narrow ? undefined : parent.bottom; left: parent.left }
        width: root.narrow ? root.width : 300
        height: root.narrow ? Math.min(180, contentHeight) : undefined
        contentHeight: jobColumn.implicitHeight
        clip: true
        Column {
            id: jobColumn
            width: parent.width
            spacing: 2
            Repeater {
                model: root.run?.jobs ?? []
                Column {
                    id: job
                    required property var modelData
                    readonly property var said: Words.outcome(modelData)
                    width: jobColumn.width
                    CenterRow {
                        width: parent.width
                        activeFocusOnTab: true
                        icon: job.said.icon
                        iconColor: CenterTone.of(job.said.tone)
                        title: job.modelData.name
                        detail: job.said.text
                        meta: Words.duration(job.modelData.durationSeconds ?? NaN)
                        Keys.onReturnPressed: clicked()
                        onClicked: root.center.openUrl(job.modelData.url)
                    }
                    Repeater {
                        model: job.modelData.steps.filter(step => Words.outcome(step).tone === "bad")
                        CortetsuText { required property var modelData; x: 46; width: job.width - 52; bottomPadding: 6; text: qsTr("Falló en: %1").arg(modelData.name); textFormat: Text.PlainText; textSize: CortetsuTypography.labelMediumPx; color: CortetsuDesign.colorVermillion; wrapMode: Text.WordWrap }
                    }
                }
            }
        }
    }
    CenterLog {
        id: log
        visible: !!root.run
        anchors { top: root.narrow ? jobs.bottom : top.bottom; topMargin: CortetsuDesign.spacingComfortable; bottom: parent.bottom; left: root.narrow ? parent.left : jobs.right; leftMargin: root.narrow ? 0 : CortetsuDesign.spacingSection; right: parent.right }
        center: root.center
        emptyTitle: root.said.tone === "busy" ? qsTr("Todavía no hay registro") : qsTr("Solo se lee el registro de lo que falla")
        emptyDetail: root.said.tone === "busy" ? qsTr("Llega cuando termina.") : qsTr("Esta ejecución no falló.")
        client: CenterClient { center: root.center; section: "github"; active: root.failed; args: ["github", "log", root.repo, root.runId]; freshFor: 600 }
    }
}
