import QtQuick
import QtTest
import "../../../components/LayoutAudit.js" as LayoutAudit

// The layout audit behind `cortetsu-shell layoutAudit` must catch the detail
// faults it exists for and stay quiet on correct layouts.
TestCase {
    id: testCase
    name: "LayoutAudit"
    when: windowShown
    visible: true
    width: 480
    height: 200

    // The overview "Seleccionada" badge before its fix: the pill was sized
    // from the label alone, so the icon pushed the text past the right end.
    Component {
        id: brokenBadge
        Rectangle {
            width: label.implicitWidth + 18; height: 28; radius: height / 2
            color: "#3a4a3a"; border.width: 1; border.color: "#6a8fc0"
            Row {
                anchors.centerIn: parent; spacing: 4
                // An icon glyph box, as CortetsuIcon draws it.
                Text { width: 22; height: 22; text: "✓"; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
                Text { id: label; text: "Seleccionada"; font.pixelSize: 12 }
            }
        }
    }

    Component {
        id: fixedBadge
        Rectangle {
            width: row.implicitWidth + 16; height: 28; radius: height / 2
            color: "#3a4a3a"; border.width: 1; border.color: "#6a8fc0"
            Row {
                id: row
                anchors.centerIn: parent; spacing: 4
                Text { width: 22; height: 22; text: "✓"; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
                Text { text: "Seleccionada"; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }

    Component {
        id: pillTextHigh
        Rectangle {
            width: 120; height: 32; radius: 16; color: "#333"
            Text { x: 12; y: 2; text: "Arriba"; font.pixelSize: 12 }
        }
    }

    Component {
        id: narrowText
        Rectangle {
            width: 200; height: 40; color: "#222"
            Text { x: 8; width: 60; text: "Un texto demasiado largo para su caja"; font.pixelSize: 12 }
        }
    }

    Component {
        id: elidedText
        Rectangle {
            width: 200; height: 40; color: "#222"
            Text { x: 8; width: 60; elide: Text.ElideRight; text: "Un texto demasiado largo para su caja"; font.pixelSize: 12 }
        }
    }

    Component {
        id: scrolledList
        Rectangle {
            width: 200; height: 60; color: "#222"
            Flickable {
                anchors.fill: parent; contentHeight: 400; clip: true
                Text { y: 300; text: "Fila lejana"; font.pixelSize: 12 }
            }
        }
    }

    // Hardware's eleven tabs before compact padding: the last one rested
    // half visible at the right edge of the strip.
    Component {
        id: cutStrip
        Flickable {
            width: 200; height: 40; contentWidth: strip.implicitWidth
            Row {
                id: strip
                Repeater { model: 3; Rectangle { width: 90; height: 40; color: "#444" } }
            }
        }
    }

    Component {
        id: fittingStrip
        Flickable {
            width: 280; height: 40; contentWidth: strip.implicitWidth
            Row {
                id: strip
                Repeater { model: 3; Rectangle { width: 90; height: 40; color: "#444" } }
            }
        }
    }

    Component {
        id: progressTrack
        Rectangle {
            width: 300; height: 4; radius: 2; color: "#444"
            Rectangle { width: 90; height: 4; radius: 2; color: "#8af" }
        }
    }

    Component {
        id: twoLinePill
        Rectangle {
            width: 150; height: 44; radius: 22; color: "#333"
            Column {
                anchors.centerIn: parent
                Text { text: "Título"; font.pixelSize: 13 }
                Text { text: "Detalle"; font.pixelSize: 11 }
            }
        }
    }

    Component {
        id: searchPill
        Rectangle {
            width: 400; height: 36; radius: 18; color: "#333"
            Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: "Buscar…"; font.pixelSize: 13 }
        }
    }

    // A preview drawn at half size: what counts is the drawn size.
    Component {
        id: scaledPreview
        Rectangle {
            width: 120; height: 60; color: "#333"
            Item {
                width: 200; height: 40; scale: 0.5; transformOrigin: Item.TopLeft
                Text { text: "Contenido de 180 px"; width: 180; font.pixelSize: 12 }
            }
        }
    }

    // A paper pill: a ground and a shadow that falls below it. Neither is content.
    component PaperPill: Rectangle {
        id: paper
        property real slip: 0
        width: 132; height: 40; radius: 20; color: "#e8dfcf"
        Rectangle { x: -5; y: 1; width: parent.width + 10; height: parent.height + 10; radius: 25; color: "#40000000" }
        Rectangle { anchors.fill: parent; radius: 20; color: "#e8dfcf" }
        Text { anchors.centerIn: parent; anchors.horizontalCenterOffset: paper.slip; text: "No disponible"; font.pixelSize: 13 }
    }
    Component { id: paperPill; PaperPill {} }
    Component { id: slippedPaperPill; PaperPill { slip: 12 } }

    function rules(component) {
        const item = createTemporaryObject(component, testCase);
        verify(item);
        waitForRendering(item);
        return LayoutAudit.auditItem(item).map(f => f.rule);
    }

    function test_brokenBadgeIsCaught() {
        const found = rules(brokenBadge);
        verify(found.indexOf("spills-out-of-container") >= 0, found.join(","));
        verify(found.indexOf("off-centre-in-pill") >= 0, found.join(","));
    }

    function test_fixedBadgeIsClean() {
        compare(rules(fixedBadge).join(","), "");
    }

    function test_offCentreTextInPill() {
        verify(rules(pillTextHigh).indexOf("off-centre-in-pill") >= 0);
    }

    function test_groundAndShadowAreNotContent() {
        compare(rules(paperPill).join(","), "");
        verify(rules(slippedPaperPill).indexOf("off-centre-in-pill") >= 0);
    }

    function test_unelidedTextWiderThanItsBox() {
        verify(rules(narrowText).indexOf("text-wider-than-box") >= 0);
    }

    function test_elidedTextIsFine() {
        compare(rules(elidedText).join(","), "");
    }

    function test_scrolledContentIsNotJudged() {
        compare(rules(scrolledList).join(","), "");
    }

    function test_itemCutAtStripEdge() {
        verify(rules(cutStrip).indexOf("cut-at-strip-edge") >= 0);
    }

    function test_fittingStripIsClean() {
        compare(rules(fittingStrip).join(","), "");
    }

    function test_progressTrackIsNotAPill() {
        compare(rules(progressTrack).join(","), "");
    }

    function test_twoLinePillIsJudgedAsABlock() {
        compare(rules(twoLinePill).join(","), "");
    }

    function test_wideSearchPillKeepsItsTextLeft() {
        compare(rules(searchPill).join(","), "");
    }

    function test_scaledContentIsMeasuredAsDrawn() {
        compare(rules(scaledPreview).join(","), "");
    }
}
