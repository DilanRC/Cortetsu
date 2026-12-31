import QtQuick
import QtTest
import "../../../modules/WindowPrivacy.js" as WindowPrivacy

TestCase {
    name: "WindowPrivacy"

    function test_a_private_window_is_never_captured() {
        const secret = { wayland: { appId: "org.claves" } }, plain = { wayland: { appId: "org.claves2" } };
        compare(WindowPrivacy.source(secret, ["org.claves"]), null);
        compare(WindowPrivacy.source(plain, ["org.claves"]), plain.wayland);
        compare(WindowPrivacy.source(secret, []), secret.wayland);
        compare(WindowPrivacy.source(secret, undefined), secret.wayland);
        compare(WindowPrivacy.source(null, ["org.claves"]), null);
        compare(WindowPrivacy.source({}, []), null);
    }

    function test_the_file_holds_each_class_once() {
        compare(WindowPrivacy.sanitise(["a", "a", "", 7, null, "b\nc", "x".repeat(201), "Año (x)"]), ["a", "Año (x)"]);
        compare(WindowPrivacy.sanitise("a"), []);
        compare(WindowPrivacy.sanitise(undefined), []);
    }

    function test_a_private_window_has_no_title() {
        compare(WindowPrivacy.title("org.claves", "Banco — clave", ["org.claves"], "Ventana privada"), "Ventana privada");
        compare(WindowPrivacy.title("kitty", "~/x", ["org.claves"], "Ventana privada"), "~/x");
        // Not known which application: private while a list is in use.
        compare(WindowPrivacy.title("", "Banco", ["org.claves"], "Ventana privada"), "Ventana privada");
        compare(WindowPrivacy.title("", "Banco", [], "Ventana privada"), "Banco");
        compare(WindowPrivacy.source({ wayland: { appId: "" } }, ["org.claves"]), null);
    }
}
