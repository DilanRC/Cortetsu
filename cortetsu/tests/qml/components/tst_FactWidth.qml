import QtQuick
import QtTest
import "../../../components"

// A fact in a Flow has no width of its own to be given: it takes the one of its
// texts, and stops there.
TestCase {
    name: "FactWidth"
    width: 400
    height: 100
    visible: true
    when: windowShown

    Component { id: fact; CortetsuFact { icon: "shield"; label: "Gravedad"; value: "Crítica, con arreglo" } }

    function test_natural_width_settles() {
        const item = createTemporaryObject(fact, this);
        verify(item.implicitWidth > 40 && item.implicitWidth < 400, item.implicitWidth);
        const before = item.implicitWidth;
        item.value = "Baja";
        verify(item.implicitWidth < before);
        item.width = 60;
        verify(item.implicitWidth > 60 && item.implicitWidth < before);
    }
}
