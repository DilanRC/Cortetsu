import QtQuick
import QtTest
import "../../../modules"
import "../../../theme"
import "../../../theme/ThemeProfiles.js" as Profiles
import "../../../theme/CortetsuDesignDefaults.js" as Defaults
import "../../../modules/ThemePreferences.js" as Preferences

TestCase {
    name: "ThemeProfiles"
    width: 120
    height: 60

    CortetsuIsland {
        id: bottomHubIsland
        objectName: "bottomHubThemeIsland"
        anchors.fill: parent
    }

    function cleanup() {
        CortetsuDesign.themeTokens = ({});
        CortetsuDesign.userTokens = ({});
        CortetsuDesign.scheme = ({});
        CortetsuDesign.reducedMotion = false;
        bottomHubIsland.transparencyFactor = 1;
    }
    function test_ink_keeps_compiled_defaults() {
        CortetsuDesign.themeTokens = Profiles.tokens("ink");
        compare(CortetsuDesign.radiusSurface, Defaults.radiusSurface);
        compare(CortetsuDesign.fontUi, Defaults.fontUi);
        compare(CortetsuDesign.materialGrain, Defaults.materialGrain);
        verify(Qt.colorEqual(CortetsuDesign.colorSurface, Defaults.colorSurface));
    }
    function test_washi_defaults_and_explicit_scheme_precedence() {
        CortetsuDesign.scheme = ({});
        CortetsuDesign.themeTokens = Profiles.tokens("washi");
        verify(CortetsuDesign.luminance(CortetsuDesign.colorSurface) > 0.7);
        verify(CortetsuDesign.contrast(CortetsuDesign.colorOnSurface, CortetsuDesign.colorSurface) >= 4.5);
        compare(CortetsuDesign.fontUi, "Noto Sans");
        compare(CortetsuDesign.radiusSurface, 24);
        compare(CortetsuDesign.materialStyle, 1);
        compare(CortetsuDesign.fontHeading, "Noto Serif");
        compare(CortetsuDesign.tabHeight, 42);
        compare(CortetsuDesign.twoLineRowHeight, 62);
        verify(CortetsuDesign.materialShadowAlpha > 0);
        CortetsuDesign.themeTokens = Profiles.tokens("kurogane");
        verify(CortetsuDesign.luminance(CortetsuDesign.colorSurface) < 0.1);
        compare(CortetsuDesign.rowHeight, 44);
        // Tabs and two-line rows follow the theme, 4 px over control and row.
        compare(CortetsuDesign.tabHeight, 34);
        compare(CortetsuDesign.twoLineRowHeight, 48);
        compare(CortetsuDesign.materialStyle, 2);
        compare(CortetsuDesign.labelCaps, 1);
        verify(CortetsuDesign.radiusSurface < Defaults.radiusSurface / 2, "steel is angular");
        CortetsuDesign.scheme = ({surface: "101010", onSurface: "ffffff"});
        verify(Qt.colorEqual(CortetsuDesign.colorSurface,"#101010"));
    }
    function test_reduced_motion_wins_over_theme() {
        CortetsuDesign.themeTokens = Profiles.tokens("kurogane");
        compare(CortetsuDesign.motionStandardMs, 120);
        CortetsuDesign.reducedMotion = true;
        compare(CortetsuDesign.motionStandardMs, 0);
        compare(CortetsuDesign.motionPanelMs, 0);
    }
    function test_bottom_hub_island_radius_follows_theme_and_preserves_ink() {
        CortetsuDesign.themeTokens = Profiles.tokens("ink");
        compare(bottomHubIsland.radius, bottomHubIsland.height / 2, "Ink keeps the existing capsule shape");

        CortetsuDesign.themeTokens = Profiles.tokens("washi");
        compare(bottomHubIsland.radius, 24, "Washi applies its compiled surface radius to Bottom Hub");

        CortetsuDesign.themeTokens = Profiles.tokens("kurogane");
        compare(bottomHubIsland.radius, 8, "Kurogane applies its technical surface radius to Bottom Hub");
    }
    // The theme's ground, never under what its text needs to be read over
    // whatever is behind the island (test-cortetsu-glass.py).
    function test_bottom_hub_island_material_follows_theme_and_stays_readable() {
        const wanted = ground => 0.82 * ground / Defaults.materialGroundAlpha * bottomHubIsland.transparencyFactor;
        for (const [theme, ground] of [["ink", Defaults.materialGroundAlpha], ["washi", 0.96], ["kurogane", 0.97]]) {
            CortetsuDesign.themeTokens = Profiles.tokens(theme);
            bottomHubIsland.transparencyFactor = CortetsuDesign.materialTransparencyFactor;
            verify(wanted(ground) < CortetsuGlass.floor, `${theme}: thinner than its text can take`);
            fuzzyCompare(bottomHubIsland.color.a, CortetsuGlass.floor, 0.001, `${theme} stops at the floor`);
            bottomHubIsland.transparencyFactor = 1.1;
            verify(wanted(ground) > CortetsuGlass.floor);
            fuzzyCompare(bottomHubIsland.color.a, Math.min(1, wanted(ground)), 0.001, `${theme} applies its own ground above it`);
        }
    }
    function test_unknown_theme_falls_back_to_ink() {
        compare(Object.keys(Profiles.tokens("unknown")).length, 0);
    }
    function test_validated_preferences_win_and_reset_recovers_theme() {
        CortetsuDesign.themeTokens = Profiles.tokens("washi");
        CortetsuDesign.userTokens = Preferences.sanitise({radiusSurface: 30, materialGrain: 9, fontUi: "\x01", rowHeight: -10});
        compare(CortetsuDesign.radiusSurface, 30);
        compare(CortetsuDesign.materialGrain, 0.3);
        compare(CortetsuDesign.rowHeight, 36);
        compare(CortetsuDesign.fontUi, "Noto Sans");
        CortetsuDesign.userTokens = ({});
        compare(CortetsuDesign.radiusSurface, 24);
    }
}
