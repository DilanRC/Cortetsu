import QtQuick
import QtTest
import "../../../modules/areapicker"
import "../../../modules/areapicker/Annotations.js" as Annotations

// Drawing over a capture. The capture is 602x401: black and white columns two
// pixels wide on the left half, plain grey on the right. Those sides have no
// whole size in a window at 1.25, where this file also runs
// (test-cortetsu-capture-edit-runtime.py).
TestCase {
    id: testCase
    name: "AnnotationEditor"
    when: windowShown
    visible: true
    width: 1000
    height: 700

    property string folder: ""

    Canvas {
        id: sample
        width: 602
        height: 401
        property bool painted: false
        onPaint: {
            const ctx = getContext("2d");
            ctx.fillStyle = "#808080";
            ctx.fillRect(0, 0, 602, 401);
            for (let x = 0; x < 300; x += 2) {
                ctx.fillStyle = x % 4 === 0 ? "#000000" : "#ffffff";
                ctx.fillRect(x, 0, 2, 401);
            }
        }
        onPainted: painted = true
    }

    Component {
        id: editorComponent
        AnnotationEditor {
            property var ended: []
            width: 1000
            height: 700
            onFinished: (copy, written) => ended = ended.concat([`${copy ? "copy" : "done"}:${written}`])
            onCancelled: ended = ended.concat(["cancelled"])
            onFailed: ended = ended.concat(["failed"])
        }
    }
    Component { id: resultComponent; Image { cache: false; smooth: false } }

    function initTestCase() {
        folder = `/tmp/cortetsu-annotations-${Date.now()}`;
        tryCompare(sample, "painted", true);
        verify(sample.save(`${folder}.png`, Qt.size(602, 401)), "the sample capture");
        sample.visible = false;
    }

    function make(name) {
        const editor = createTemporaryObject(editorComponent, testCase, { source: `file://${folder}.png`, path: `${folder}-${name}.png` });
        verify(editor);
        tryCompare(findChild(editor, "picture"), "implicitWidth", 602);
        waitForRendering(editor);
        editor.forceActiveFocus();
        return editor;
    }

    // From and to are pixels of the capture, wherever it is shown.
    function drag(editor, x, y, x2, y2) {
        const area = findChild(editor, "drawing");
        mousePress(area, x, y);
        mouseMove(area, (x + x2) / 2, (y + y2) / 2);
        mouseMove(area, x2, y2);
        mouseRelease(area, x2, y2);
    }

    function saved(editor) {
        const image = createTemporaryObject(resultComponent, testCase, { source: `file://${editor.path}` });
        tryCompare(image, "status", Image.Ready);
        // The helper cuts what is left over (`--fit`).
        const right = image.implicitWidth - 602, below = image.implicitHeight - 401;
        verify(right >= 0 && right <= 2 && below >= 0 && below <= 2, `${image.implicitWidth}x${image.implicitHeight}`);
        if (Screen.devicePixelRatio === 1)
            compare([right, below], [0, 0], "the size of the capture, not of the screen");
        // One pixel of the file for each of the window, whatever its scale.
        image.width = image.implicitWidth / Screen.devicePixelRatio;
        image.height = image.implicitHeight / Screen.devicePixelRatio;
        waitForRendering(image);
        return grabImage(image);
    }

    function test_each_tool_draws_and_saves_at_the_size_of_the_capture() {
        const editor = make("tools");
        for (const tool of ["arrow", "line", "rect", "ellipse", "pen", "marker"]) {
            mouseClick(findChild(editor, `tool-${tool}`));
            compare(editor.tool, tool);
            drag(editor, 320, 40, 420, 90);
        }
        compare(editor.shapes.map(shape => shape.tool), ["arrow", "line", "rect", "ellipse", "pen", "marker"]);
        editor.tool = "cover";
        mouseClick(findChild(editor, "colour-3"));
        drag(editor, 400, 200, 500, 300);
        editor.finish(false);
        tryCompare(editor, "ended", ["done:true"], 5000);
        const image = saved(editor);
        compare(String(image.pixel(450, 250)), Annotations.COLOURS[3], "the blue cover is where it was drawn");
        compare(String(image.pixel(470, 320)), "#808080", "and the rest is untouched");
    }

    // Shown to fit, the pointer is almost never on a whole pixel.
    function test_a_cover_leaves_no_edge_to_read() {
        const editor = make("cover");
        editor.tool = "cover";
        editor.colour = Annotations.COLOURS[3];
        drag(editor, 100.4, 50.3, 180.6, 90.7);
        // Over the cover, and later: its blocks are of the capture.
        editor.tool = "pixelate";
        drag(editor, 120, 60, 170, 80);
        const area = Annotations.box(editor.shapes[0]);
        compare([area.x, area.y, area.width, area.height].map(side => side % 1), [0, 0, 0, 0]);
        verify(area.x <= editor.shapes[0].x && area.x + area.width >= editor.shapes[0].x2);
        waitForRendering(editor);
        editor.finish(false);
        tryCompare(editor, "ended", ["done:true"], 5000);
        const image = saved(editor);
        for (const y of [area.y, area.y + 10, area.y + area.height - 1])
            for (let x = area.x; x < area.x + area.width; ++x)
                if (String(image.pixel(x, y)) !== Annotations.COLOURS[3]) fail(`${x},${y} is ${image.pixel(x, y)}`);
        for (const [x, y] of [[area.x - 1, area.y + 10], [area.x + area.width, area.y + 10], [area.x + 10, area.y - 1], [area.x + 10, area.y + area.height]])
            verify(["#000000", "#ffffff"].includes(String(image.pixel(x, y))), `${x},${y} outside is ${image.pixel(x, y)}`);
    }

    // A capture larger than the screen is shown smaller and saved whole.
    function test_a_capture_that_does_not_fit_is_saved_whole() {
        const editor = createTemporaryObject(editorComponent, testCase, { height: 420, source: `file://${folder}.png`, path: `${folder}-small.png` });
        tryCompare(findChild(editor, "picture"), "implicitWidth", 602);
        verify(findChild(editor, "board").shown < 1);
        editor.tool = "cover";
        editor.colour = Annotations.COLOURS[3];
        drag(editor, 400, 200, 500, 300);
        editor.finish(false);
        tryCompare(editor, "ended", ["done:true"], 5000);
        const image = saved(editor);
        compare(String(image.pixel(450, 250)), Annotations.COLOURS[3]);
        compare(String(image.pixel(470, 320)), "#808080");
        verify(String(image.pixel(20, 80)) !== String(image.pixel(22, 80)), "with every pixel of its own");
    }

    function test_what_is_pixelated_cannot_be_read() {
        const editor = make("private");
        editor.tool = "pixelate";
        drag(editor, 40, 40, 200, 120);
        waitForRendering(editor);
        editor.finish(false);
        tryCompare(editor, "ended", ["done:true"], 5000);
        const image = saved(editor);
        const side = Annotations.block(editor.shapes[0]);
        verify(side >= 10, `blocks of ${side}`);
        let changes = 0;
        for (let x = 45; x < 195; ++x)
            if (String(image.pixel(x, 80)) !== String(image.pixel(x + 1, 80))) changes++;
        verify(changes <= 160 / side + 1, `${changes} changes along the row: the columns are gone`);
        verify(String(image.pixel(20, 80)) !== String(image.pixel(22, 80)), "outside they are still there");
    }

    function test_return_ends_the_drawing_after_a_button() {
        const editor = make("return");
        drag(editor, 320, 40, 420, 90);
        drag(editor, 320, 140, 420, 190);
        const undo = findChild(editor, "undo");
        mouseMove(undo, 5, 5);
        mouseMove(undo, undo.width / 2, undo.height / 2);
        mouseClick(undo);
        compare(editor.shapes.length, 1);
        keyClick(Qt.Key_Return);
        compare(editor.shapes.length, 1, "Return is not the button again");
        // Nothing changes while the file is written.
        verify(editor.saving);
        keyClick(Qt.Key_Escape);
        keyClick(Qt.Key_Escape);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        tryCompare(editor, "ended", ["done:true"], 5000);
        compare(editor.shapes.length, 1);
    }

    function test_undo_redo_and_numbers() {
        const editor = make("undo");
        keyClick(Qt.Key_8);
        compare(editor.tool, "number");
        const area = findChild(editor, "drawing");
        mouseClick(area, 400, 60);
        mouseClick(area, 400, 160);
        compare(editor.shapes.map(shape => shape.number), [1, 2]);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(editor.shapes.length, 1);
        keyClick(Qt.Key_Y, Qt.ControlModifier);
        compare(editor.shapes.map(shape => shape.number), [1, 2]);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        mouseClick(area, 400, 260);
        compare(editor.shapes.map(shape => shape.number), [1, 2], "the number undone is used again");
        compare(editor.undone.length, 0, "a new stroke leaves nothing to redo");
    }

    function test_text_is_written_in_place() {
        const editor = make("text");
        editor.tool = "text";
        mouseClick(findChild(editor, "drawing"), 350, 100);
        const words = findChild(editor, "words");
        verify(words.activeFocus);
        // Numbers are text here, not tools.
        for (const letter of "Hola 3") keyClick(letter);
        keyClick(Qt.Key_Return);
        compare(editor.shapes.map(shape => shape.text), ["Hola 3"]);
        compare(editor.tool, "text");
        compare(editor.ended, [], "Return ends the text, not the drawing");
        mouseClick(findChild(editor, "drawing"), 350, 200);
        keyClick("x");
        keyClick(Qt.Key_Escape);
        compare(editor.shapes.length, 1, "Escape drops the text");
        compare(editor.ended, []);
    }

    function test_leaving_asks_only_when_something_is_drawn() {
        const empty = make("empty");
        keyClick(Qt.Key_Escape);
        compare(empty.ended, ["cancelled"]);
        const editor = make("leave");
        drag(editor, 320, 40, 420, 90);
        keyClick(Qt.Key_Escape);
        compare(editor.ended, []);
        verify(editor.leaving);
        keyClick(Qt.Key_Escape);
        compare(editor.ended, ["cancelled"]);
    }

    function test_without_a_stroke_nothing_is_written() {
        const editor = make("nothing");
        const area = findChild(editor, "drawing");
        mouseClick(area, 350, 100);
        compare(editor.shapes, [], "a click is not an arrow");
        keyClick(Qt.Key_C, Qt.ControlModifier);
        compare(editor.ended, ["copy:false"]);
    }

    function test_a_file_that_cannot_be_written_is_said() {
        const editor = make("fail");
        editor.path = "/proc/no/se/puede.png";
        drag(editor, 320, 40, 420, 90);
        editor.finish(false);
        tryCompare(editor, "ended", ["failed"], 5000);
        compare(editor.shapes.length, 1, "the drawing is still there");
        verify(!editor.saving);
    }

    function test_shapes() {
        const line = Annotations.extend(Annotations.begin("line", 0, 0, "#ffffff", 3), 100, 8, true);
        fuzzyCompare(line.y2, 0, 0.001, "Shift keeps a line straight");
        const square = Annotations.extend(Annotations.begin("rect", 10, 10, "#ffffff", 3), 50, 20, true);
        compare([square.x2, square.y2], [50, 50]);
        compare(Annotations.box(Annotations.extend(Annotations.begin("rect", 50, 40, "#ffffff", 3), 10, 20, false)),
            { x: 10, y: 20, width: 40, height: 20 }, "drawn backwards");
        compare(Annotations.blocks({ tool: "pixelate", x: 0, y: 0, x2: 100, y2: 12 }), { across: 12, down: 1 }, "never under eight pixels");
        compare(Annotations.contrast("#ffffff"), "#101418");
        compare(Annotations.contrast("#2f7fe0"), "#ffffff");
    }
}
