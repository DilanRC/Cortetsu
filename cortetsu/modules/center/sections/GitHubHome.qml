pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// Your repositories, and before them what waits for you in any of them.
CenterPage {
    id: root

    client: repos
    list: rows
    property alias filter: search.text
    readonly property var waiting: {
        const data = attention.data;
        if (!data) return [];
        const item = (entry, why, icon, tone) => ({ title: entry.title, detail: `${entry.repo} #${entry.number}`, why, icon, tone,
            ref: { section: "github", view: "item", repo: entry.repo, number: entry.number, kind: entry.kind } });
        return data.failingRuns.map(run => ({ title: run.title, detail: `${run.repo} · ${run.workflow} · ${run.branch}`, why: qsTr("Falló"), icon: "cancel", tone: "bad",
                ref: { section: "github", view: "run", repo: run.repo, run: run.id } }))
            .concat(data.failingPulls.map(entry => item(entry, qsTr("CI en rojo"), "cancel", "bad")))
            .concat(data.reviewRequests.map(entry => item(entry, qsTr("Te piden revisión"), "rate_review", "busy")))
            .concat(data.notifications.map(entry => ({ title: entry.title, detail: entry.repo, why: qsTr("Aviso"), icon: "notifications", tone: "off", url: entry.url })));
    }
    readonly property var shown: {
        const text = root.filter.trim().toLowerCase();
        return (repos.data?.repos ?? []).filter(repo => !text || `${repo.fullName} ${repo.description ?? ""}`.toLowerCase().includes(text));
    }

    function snapshot(): var { return { filter: root.filter, index: rows.currentIndex, y: rows.contentY }; }
    function restore(state: var): void { if (!state) return; root.filter = state.filter ?? ""; rows.restore(state); }
    onReload: attention.reload()
    onWaitingChanged: if (attention.data) root.center.report("github", "", root.waiting.length)

    CenterClient { id: repos; center: root.center; section: "github"; args: ["github", "repos"]; freshFor: 300 }
    CenterClient { id: attention; center: root.center; section: "github"; args: ["github", "attention"] }

    Column {
        id: top
        width: parent.width
        spacing: CortetsuDesign.spacingStandard

        CenterHeading { width: parent.width; visible: root.waiting.length > 0; label: qsTr("Te espera"); count: root.waiting.length }
        Column {
            width: parent.width
            spacing: 2
            Repeater {
                model: root.waiting.slice(0, 4)
                CenterRow {
                    required property var modelData
                    width: top.width
                    activeFocusOnTab: true
                    icon: modelData.icon
                    iconColor: CenterTone.of(modelData.tone)
                    title: modelData.title
                    detail: modelData.detail
                    badge: modelData.why
                    badgeColor: CenterTone.of(modelData.tone)
                    Keys.onReturnPressed: clicked()
                    onClicked: modelData.ref ? root.go(modelData.ref) : root.center.openUrl(modelData.url)
                }
            }
        }
        Row {
            width: parent.width
            spacing: CortetsuDesign.spacingStandard
            CenterHeading { id: heading; anchors.verticalCenter: parent.verticalCenter; width: parent.width - search.width - parent.spacing; label: qsTr("Repositorios"); count: root.shown.length }
            CenterFilter { id: search; width: Math.min(320, parent.width * 0.5); placeholderText: qsTr("Buscar un repositorio"); onDown: rows.forceActiveFocus() }
        }
    }
    CenterList {
        id: rows
        objectName: "githubRepos"
        anchors { top: top.bottom; topMargin: CortetsuDesign.spacingCompact; bottom: parent.bottom; left: parent.left; right: parent.right }
        center: root.center
        client: repos
        model: root.shown
        emptyIcon: "code"
        emptyTitle: root.filter ? qsTr("Ningún repositorio con «%1»").arg(root.filter) : qsTr("Todavía no tienes repositorios")
        emptyAction: root.filter ? qsTr("Quitar el filtro") : qsTr("Crear uno en GitHub")
        emptyActionIcon: root.filter ? "filter_alt_off" : "open_in_new"
        onEmptyActivated: root.filter ? root.filter = "" : root.center.openUrl("https://github.com/new")
        onOpened: item => root.go({ section: "github", view: "repo", repo: item.fullName, tab: "pulls" })
        delegate: CenterRow {
            required property var modelData
            icon: modelData.private ? "lock" : modelData.fork ? "fork_right" : "book_2"
            title: modelData.fullName
            detail: modelData.description ?? ""
            badge: modelData.archived ? qsTr("Archivado") : ""
            meta: [modelData.openIssuesAndPulls > 0 ? Words.plural(modelData.openIssuesAndPulls, "abierto", "abiertos") : "", Words.ago(modelData.pushedAt)].filter(text => text).join(" · ")
            onClicked: rows.opened(modelData)
        }
    }
}
