import QtQuick
import QtTest
import "../../../modules/areapicker"

// The preview after an area capture: each button asks for one action, and a
// capture left alone is saved, never dropped.
TestCase {
    id: testCase
    name: "ScreenshotPreview"
    when: windowShown
    visible: true
    width: 500
    height: 400

    Component {
        id: previewComponent
        ScreenshotPreview {
            property var asked: []
            autoSaveMs: 150
            onCopyRequested: asked = asked.concat(["copy"])
            onSaveRequested: asked = asked.concat(["save"])
            onEditRequested: asked = asked.concat(["edit"])
            onDiscardRequested: asked = asked.concat(["discard"])
            onReadRequested: asked = asked.concat(["read"])
            onBackRequested: { asked = asked.concat(["back"]); said = null; }
            onTextRequested: text => asked = asked.concat([`text:${text}`])
            onLinkRequested: url => asked = asked.concat([`link:${url}`])
        }
    }

    function make() {
        const preview = createTemporaryObject(previewComponent, testCase, { source: "file:///nonexistent.png" });
        verify(preview);
        return preview;
    }

    function test_each_button_asks_for_its_action() {
        const preview = make();
        preview.autoSaveMs = 60000;
        for (const name of ["copy", "save", "edit", "read", "discard"]) {
            const button = findChild(preview, name);
            verify(button, name);
            mouseClick(button);
        }
        compare(preview.asked, ["copy", "save", "edit", "read", "discard"]);
    }

    function test_busy_blocks_buttons_and_the_timer() {
        const preview = make();
        preview.busy = true;
        mouseClick(findChild(preview, "copy"));
        wait(300);
        compare(preview.asked, []);
        preview.busy = false;
        tryCompare(preview, "asked", ["save"], 2000);
    }

    function test_left_alone_it_saves_once() {
        const preview = make();
        tryCompare(preview, "asked", ["save"], 2000);
        wait(300);
        compare(preview.asked, ["save"]);
    }

    function test_what_it_says_is_shown_before_it_is_copied() {
        const preview = make();
        preview.said = { text: "error[E0308] <b>aquí</b>\nsegunda línea", codes: ["https://example.com/a?b=c", "WIFI:S:casa;;"], missing: [] };
        // Longer than the wait of a capture left alone: reading is not that.
        wait(400);
        compare(preview.asked, []);
        const words = findChild(preview, "words");
        compare(words.text, "error[E0308] <b>aquí</b>\nsegunda línea");
        compare(findChild(preview, "code0").text, "https://example.com/a?b=c");
        verify(!findChild(preview, "copy").visible);
        mouseClick(findChild(preview, "copyText"));
        words.select(0, 5);
        mouseClick(findChild(preview, "copyText"));
        mouseClick(findChild(preview, "copyCode1"));
        // Only an address opens, and only when asked.
        verify(!findChild(preview, "openCode1").visible);
        mouseClick(findChild(preview, "openCode0"));
        compare(preview.asked, [`text:${words.text}`, "text:error", "text:WIFI:S:casa;;", "link:https://example.com/a?b=c"]);
        mouseClick(findChild(preview, "back"));
        verify(findChild(preview, "copy").visible);
        tryVerify(() => preview.asked.includes("save"), 2000, "the image has its wait again");
    }

    function test_nothing_to_read_says_why() {
        const preview = make();
        preview.said = { text: "", codes: [], missing: [] };
        const nothing = findChild(preview, "nothing");
        verify(nothing.visible && nothing.text.startsWith("No hay texto"));
        preview.said = { text: "", codes: [], missing: ["zbar", "tesseract"] };
        compare(nothing.text, "Para leer capturas falta instalar zbar y tesseract.");
        verify(!findChild(preview, "copyText").visible);
    }

    function test_hover_holds_the_capture() {
        const preview = make();
        mouseMove(preview, 10, 10);
        wait(400);
        compare(preview.asked, []);
        mouseMove(testCase, testCase.width - 2, testCase.height - 2);
        tryCompare(preview, "asked", ["save"], 2000);
    }

    function test_new_image_restarts_the_wait() {
        const preview = make();
        preview.autoSaveMs = 400;
        wait(250);
        preview.source = "file:///nonexistent.png?v=1";
        wait(250);
        compare(preview.asked, []);
        tryCompare(preview, "asked", ["save"], 2000);
    }
}
