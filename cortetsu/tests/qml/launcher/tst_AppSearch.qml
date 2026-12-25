import QtTest
import "../../../modules/launcher/services/AppSearch.js" as AppSearch

TestCase {
    name: "AppSearch"

    readonly property var apps: AppSearch.index([
        { id: "calc.desktop", name: "Calculadora", genericName: "Matemáticas", keywords: ["cuentas"], comment: "Suma y resta" },
        { id: "code.desktop", name: "Visual Studio Code", genericName: "Editor de texto", keywords: ["vscode"], comment: "Code Editing" },
        { id: "firefox.desktop", name: "Firefox", genericName: "Navegador web", keywords: ["internet"], comment: "Navega por la web" },
        { id: "info.desktop", name: "Información del sistema", comment: "Firmware y hardware" },
        { id: "mic.desktop", name: "Micrófono", comment: "" },
        { id: "steam.desktop", name: "Steam", comment: "Juegos" },
        { id: "store.desktop", name: "Stereo", comment: "" }
    ])

    function ids(text, fuzzy = true, recent = []) {
        return AppSearch.search(apps, text, fuzzy, recent).map(entry => entry.id.replace(".desktop", ""));
    }

    function test_order() {
        compare(ids("code"), ["code"]);
        compare(ids("fire"), ["firefox"], "the beginning of the name");
        compare(ids("st"), ["steam", "store", "code", "info"], "names that start with it, words of a name, and then letters inside");
        compare(ids("vsc")[0], "code", "initials");
        compare(ids("studio visual"), ["code"], "words in any order");
        compare(ids("steam")[0], "steam", "the whole name");
    }
    function test_accents_and_other_words() {
        compare(ids("microfono"), ["mic"]);
        compare(ids("INFORMACIÓN"), ["info"]);
        compare(ids("navegador"), ["firefox"], "the generic name");
        compare(ids("cuentas"), ["calc"], "a keyword");
        compare(ids("hardware"), ["info"], "the comment, last of all");
    }
    function test_fuzzy_is_a_choice() {
        compare(ids("frfox"), ["firefox"]);
        compare(ids("frfox", false), []);
        compare(ids("clcld"), ["calc"]);
        compare(ids("fx"), [], "two letters are not enough");
    }
    function test_recent_breaks_ties_only() {
        compare(ids("st", true, ["store.desktop"])[0], "store");
        compare(ids("tud", true, ["info.desktop"]), ["code"]);
        compare(ids("web", true, ["firefox.desktop"]), ["firefox"]);
        const two = AppSearch.index([{ id: "a", name: "Notas", genericName: "Editor" }, { id: "b", name: "Reeditor" }]);
        compare(AppSearch.search(two, "editor", true, ["a"])[0].id, "b", "inside the name beats a recent one that only says it elsewhere");
        compare(ids("steam", true, ["code.desktop", "store.desktop"])[0], "steam");
        compare(ids("code", true, ["steam.desktop"]), ["code"], "and adds nothing that does not match");
    }
    function test_nothing_typed() {
        compare(ids("  ").length, 7);
        compare(ids("zzz"), []);
        compare(ids("(.*"), [], "a text, not an expression");
    }
}
