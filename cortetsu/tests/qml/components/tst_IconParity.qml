import QtQuick
import QtTest
import "../../../components" as Native
import "../../../modules" as Compat
import "../../../theme"
import "../../../theme/ThemeProfiles.js" as Profiles

TestCase {
    id: testCase
    name: "IconParity"
    when: windowShown
    visible: true
    width: 400
    height: 160

    Component {
        id: iconNative
        Native.CortetsuIcon { text: "wifi"; iconSize: 24 }
    }
    Component {
        id: iconCompat
        Compat.CortetsuIcon { text: "wifi"; iconSize: 24 }
    }

    function test_module_alias_keeps_core_font_and_text_contract() {
        const native = createTemporaryObject(iconNative, testCase);
        const compat = createTemporaryObject(iconCompat, testCase);
        compare(native.text, compat.text);
        compare(native.iconSize, compat.iconSize);
        compare(native.font.family, compat.font.family);
        compare(native.font.pixelSize, compat.font.pixelSize);
        compare(native.renderType, compat.renderType);
        compare(native.color, compat.color);
    }

    function test_shared_icon_parameters_remain_mutable() {
        const native = createTemporaryObject(iconNative, testCase);
        const compat = createTemporaryObject(iconCompat, testCase);
        native.iconSize = 32;
        compat.iconSize = 32;
        native.fill = 1;
        compat.fill = 1;
        native.grade = 50;
        compat.grade = 50;
        compare(native.font.pixelSize, compat.font.pixelSize);
        compare(native.fill, compat.fill);
        compare(native.grade, compat.grade);
        compat.text = "bluetooth";
        compare(compat.text, "bluetooth");
    }

    function cleanup() {
        CortetsuDesign.themeTokens = ({});
    }

    // `fill` and `grade` were declared for months and reached no font: who
    // asked for a solid icon got an outline.
    function test_the_axes_reach_the_font() {
        const icon = createTemporaryObject(iconNative, testCase, { text: "anchor" });
        compare(icon.font.variableAxes.FILL, 0);
        icon.fill = 1;
        icon.grade = 50;
        compare(icon.font.variableAxes.FILL, 1);
        compare(icon.font.variableAxes.GRAD, 50);
        // Few optical sizes: each one opens the font again.
        const sizes = new Set();
        for (let size = 12; size <= 64; ++size) {
            icon.iconSize = size;
            sizes.add(icon.font.variableAxes.opsz);
        }
        verify(sizes.size <= 3, `${sizes.size} optical sizes`);
    }

    function test_the_theme_picks_the_family_and_the_weight() {
        const icon = createTemporaryObject(iconNative, testCase, { text: "anchor" });
        compare(icon.font.family, "Material Symbols Rounded");
        CortetsuDesign.themeTokens = Profiles.tokens("yuki");
        compare(icon.font.family, "Material Symbols Sharp");
        compare(icon.font.variableAxes.wght, 300);
    }

    function ink(image) {
        let dark = 0;
        for (let y = 0; y < image.height; ++y)
            for (let x = 0; x < image.width; ++x)
                dark += image.pixel(x, y).r > 0.5 ? 1 : 0;
        return dark;
    }

    // By pixels: a ligature the font does not know paints nothing, and a
    // solid one that is never asked for looks like the outline.
    function test_every_theme_draws_with_its_own_hand() {
        const box = createTemporaryObject(boxComponent, testCase);
        const icon = box.icon;
        const seen = [];
        for (const id of Profiles.ids) {
            CortetsuDesign.themeTokens = Profiles.tokens(id);
            compare(icon.font.family, `Cortetsu ${id[0].toUpperCase()}${id.slice(1)}`);
            icon.fill = 0;
            const line = grabImage(box);
            icon.fill = 1;
            const solid = grabImage(box);
            verify(ink(line) > 60, `${id} draws nothing`);
            verify(ink(solid) > ink(line) * 1.15, `${id}: chosen ${ink(solid)}, not ${ink(line)}`);
            for (const other of seen)
                verify(!line.equals(other.image), `${id} draws like ${other.id}`);
            seen.push({ id: id, image: line });
        }
    }

    function test_a_name_without_a_drawing_stays_in_material_symbols() {
        const icon = createTemporaryObject(iconNative, testCase);
        compare(icon.font.family, "Cortetsu Ink");
        const height = icon.implicitHeight;
        fuzzyCompare(icon.implicitWidth, 24, 0.1);
        icon.text = "anchor";
        compare(icon.font.family, "Material Symbols Rounded");
        fuzzyCompare(icon.implicitWidth, 24, 0.1);
        fuzzyCompare(icon.implicitHeight, height, 1);
        CortetsuDesign.themeTokens = ({ iconHand: "nobody" });
        icon.text = "wifi";
        compare(icon.font.family, "Material Symbols Rounded");
    }

    Component {
        id: boxComponent
        Rectangle {
            property alias icon: drawn
            width: 48
            height: 48
            color: "black"
            Native.CortetsuIcon { id: drawn; anchors.centerIn: parent; text: "folder"; iconSize: 40; color: "white" }
        }
    }

    function test_a_chosen_tab_is_filled() {
        const tab = createTemporaryObject(tabComponent, testCase);
        const icon = findIcon(tab);
        compare(icon.fill, 0);
        tab.selected = true;
        compare(icon.fill, 1);
    }

    function findIcon(item) {
        if (item.opticalSize !== undefined)
            return item;
        for (const child of item.children) {
            const found = findIcon(child);
            if (found)
                return found;
        }
        return null;
    }

    Component {
        id: tabComponent
        Native.CortetsuTab { index: 0; count: 1; icon: "home"; label: "Inicio" }
    }
}
