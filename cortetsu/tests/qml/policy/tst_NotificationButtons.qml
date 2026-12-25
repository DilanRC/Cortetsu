import QtQuick
import QtTest
import "../../../modules/notifications/NotificationKind.js" as NotificationKind

TestCase {
    name: "NotificationButtons"

    function texts(actions: var): var {
        return NotificationKind.buttons(actions, "Abrir").map(action => action.text);
    }

    function test_an_unnamed_default_is_no_blank_button(): void {
        const open = { identifier: "default", text: "", invoke: () => "opened" };
        compare(texts([open, { identifier: "1", text: "Ir a la terminal" }]), ["Ir a la terminal"]);
        compare(texts([open]), ["Abrir"]);
        compare(NotificationKind.buttons([open], "Abrir")[0].invoke(), "opened");
        compare(texts([{ identifier: "default", text: "Ver" }, { identifier: "x", text: "Borrar" }]), ["Ver", "Borrar"]);
        compare(texts([]), []);
    }
}
