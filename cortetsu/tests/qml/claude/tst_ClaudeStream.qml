import QtQuick
import QtTest
import "../../../services/ClaudeStream.js" as Stream

TestCase {
    name: "ClaudeStream"
    visible: true
    when: windowShown
    width: 320
    height: 80

    function test_lines() {
        compare(Stream.read('{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hola"}}}').text, "Hola");
        compare(Stream.read('{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"x"}}}'), null);
        const end = Stream.read('{"type":"result","session_id":"s1","is_error":false,"result":"Hola"}');
        verify(end.done && !end.failed);
        compare(Stream.read('{"type":"system","subtype":"init","session_id":"s1"}').session, "s1");
        for (const odd of ["", "no es JSON", "null", "3", "[]", '{"type":"stream_event"}', '{"type":"nuevo"}'])
            compare(Stream.read(odd), null, odd);
    }
    // Neither pictures nor HTML of an answer reach the network.
    function test_shown() {
        for (const text of ["![x](u)", "!![x](u)", "!!![x](u)", "\\`![x](u)\\`", "`![x](u)`", "![x][1]"])
            verify(!Stream.shown(text).includes("!["), text);
        verify(!/<img/i.test(Stream.shown('<img src="https://a.example/p.png">')));
        compare(Stream.shown("a < b, **c**"), "a < b, **c**");
    }
    // Painted, because it is Qt that decides the colour of a link.
    Text {
        id: painted
        width: 300
        height: 60
        font.pixelSize: 24
        color: "#ffffff"
        textFormat: Text.MarkdownText
        Rectangle { anchors.fill: parent; color: "#000000"; z: -1 }
    }
    function test_links_take_the_colour() {
        painted.text = Stream.shown("[enlace de prueba](https://a.example/b)", "#ff0000");
        wait(50);
        const image = grabImage(painted);
        let red = 0, blue = 0;
        for (let x = 0; x < image.width; ++x)
            for (let y = 0; y < image.height; ++y) {
                if (image.red(x, y) > 200 && image.blue(x, y) < 60) ++red;
                if (image.blue(x, y) > 200 && image.red(x, y) < 60) ++blue;
            }
        verify(red > 20 && blue === 0, `${red} ${blue}`);
        compare(painted.linkAt(20, 14), "https://a.example/b");
    }
    function test_code_stays_as_it_is() {
        const code = "`a[0](x)` y\n```\n[x](https://a.example) a < b\n```";
        compare(Stream.shown(code, "#fff"), code);
    }
    function test_reason() {
        compare(Stream.reason("Invalid API key · Please run /login", ""), "login");
        compare(Stream.reason("", "You've hit your limit"), "limit");
        compare(Stream.reason("", "otra cosa\ndetalle"), "otra cosa");
        compare(Stream.reason("", ""), "");
    }
}
