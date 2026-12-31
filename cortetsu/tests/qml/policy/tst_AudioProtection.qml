import QtQuick
import QtTest
import "../../../modules/AudioPolicy.js" as AudioPolicy

TestCase {
    name: "AudioProtection"
    function test_limit_increases_but_allows_decreases() {
        compare(AudioPolicy.request(0.2, 1, 1.5, true, 0.1), 0.3);
        compare(AudioPolicy.request(1, 0.1, 1.5, true, 0.1), 0.1);
        compare(AudioPolicy.request(0.2, 1, 1.5, false, 0.1), 1);
        compare(AudioPolicy.request(0.9, 1.8, 1, true, 0.2), 1);
        compare(AudioPolicy.request(0.2, NaN, 1, true, 0.1), 0.2);
    }
    function test_switch_is_confirmed_only_by_the_reported_default() {
        const node = (id, serial, name) => ({ id: id, name: name, properties: { "object.serial": serial } });
        const wanted = AudioPolicy.nodeKey(node(42, "900", "headset"));
        verify(AudioPolicy.switchConfirmed(wanted, node(42, "900", "headset")));
        verify(!AudioPolicy.switchConfirmed(wanted, node(7, "31", "speakers")));
        verify(!AudioPolicy.switchConfirmed(wanted, node(42, "901", "speakers")), "a number given again is another device");
        verify(!AudioPolicy.switchConfirmed(wanted, null));
        verify(!AudioPolicy.switchConfirmed(null, node(0, "1", "x")));
        verify(!AudioPolicy.switchConfirmed(undefined, null));
    }
}
