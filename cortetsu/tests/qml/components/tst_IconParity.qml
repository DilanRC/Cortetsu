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
        const icon = createTemporaryObject(iconNative, testCase);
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
        const icon = createTemporaryObject(iconNative, testCase);
        compare(icon.font.family, "Material Symbols Rounded");
        CortetsuDesign.themeTokens = Profiles.tokens("yuki");
        compare(icon.font.family, "Material Symbols Sharp");
        compare(icon.font.variableAxes.wght, 300);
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
