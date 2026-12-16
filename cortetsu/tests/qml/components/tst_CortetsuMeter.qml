import QtQuick
import QtTest
import "../../../components"

// The one rule both looks share: no reading is said, never drawn as 0 %.
TestCase {
    id: testCase
    name: "CortetsuMeter"
    when: windowShown
    visible: true
    width: 320
    height: 320

    Component {
        id: fixture
        CortetsuMeter { width: 150; height: 150; label: "CPU" }
    }

    function shownTexts(item) {
        let found = [];
        for (const child of item.children) {
            if (!child.visible)
                continue;
            if (child.text !== undefined && child.text !== "")
                found.push(String(child.text));
            found = found.concat(shownTexts(child));
        }
        return found;
    }

    function test_reading_data() {
        return [
            { tag: "ring, none", look: "ring", value: -1, reading: false, says: "…" },
            { tag: "ring, NaN", look: "ring", value: NaN, reading: false, says: "…" },
            { tag: "ring, zero", look: "ring", value: 0, reading: true, says: "0 %" },
            { tag: "ring, part", look: "ring", value: 0.42, reading: true, says: "42 %" },
            { tag: "ink, none", look: "ink", value: -1, reading: false, says: "Sin lectura" },
            { tag: "ink, NaN", look: "ink", value: NaN, reading: false, says: "Sin lectura" },
            { tag: "ink, part", look: "ink", value: 0.42, reading: true, says: "%" }
        ];
    }

    function test_reading(data) {
        const meter = createTemporaryObject(fixture, testCase, { look: data.look, value: data.value });
        compare(meter.hasReading, data.reading);
        tryVerify(() => shownTexts(meter).includes(data.says), 1000, JSON.stringify(shownTexts(meter)));
        if (!data.reading)
            verify(!shownTexts(meter).some(text => text.includes("%")), JSON.stringify(shownTexts(meter)));
        compare(meter.Accessible.description, data.reading ? `${Math.round(data.value * 100)} %` : data.says);
    }

    function test_unnamed_meter_stays_out_of_the_accessibility_tree() {
        const meter = createTemporaryObject(fixture, testCase, { label: "" });
        verify(meter.Accessible.ignored);
        meter.label = "GPU";
        verify(!meter.Accessible.ignored);
    }

    function test_pending_is_the_callers() {
        const meter = createTemporaryObject(fixture, testCase, { pending: "—" });
        tryVerify(() => shownTexts(meter).includes("—"));
        meter.value = 0.6;
        tryVerify(() => shownTexts(meter).includes("60 %") && !shownTexts(meter).includes("—"));
    }
}
