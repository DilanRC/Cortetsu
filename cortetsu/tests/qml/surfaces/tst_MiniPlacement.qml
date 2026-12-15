import QtQuick
import QtTest
import "../../../modules/HubAnchor.js" as HubAnchor
import "../../../modules/ScreenPrefs.js" as ScreenPrefs
import "../../../modules/SurfaceRegistry.js" as Surfaces
import "../../../modules/osd/MiniPlacement.js" as MiniPlacement

// Where the mini OSD sits (OSD 2.0): the default is not at the top centre,
// and no variant, position or Hub edge puts it under the Hub or the
// notification cards. The real sizes and the panels that move it aside are
// checked in Quickshell (test-cortetsu-osd-variants-runtime.py, realm qa).
TestCase {
    name: "MiniPlacement"

    readonly property var area: ({ width: 1920, height: 1080 })
    readonly property int gap: 12
    readonly property int hub: 60
    // Each variant at about its real size.
    readonly property var sizes: ({
        capsule: { width: 360, height: 56 },
        floating: { width: 72, height: 260 },
        minimal: { width: 120, height: 36 }
    })

    function rectFor(variant, position, anchor) {
        const reserved = HubAnchor.reserved(anchor, hub);
        const size = sizes[variant];
        const at = MiniPlacement.place(variant, position, area, size, reserved, gap);
        return { x: at.x, y: at.y, width: size.width, height: size.height, edge: at.edge, side: at.side, reserved };
    }

    // One notification card at the top right, as Panels.qml docks them (a
    // model of Panels.miniClearance: keep in step): only a reading that
    // pushes panels moves it down; the others must keep clear of it.
    function cardsFor(reserved, mini) {
        const width = 400;
        const pushed = MiniPlacement.pushesPanels(mini.edge) && mini.x + mini.width > area.width - width - reserved.right - gap
            ? mini.y + mini.height + gap : 0;
        return { x: area.width - width - reserved.right - gap, y: Math.max(reserved.top + gap, pushed), width, height: 120 };
    }

    function test_default_is_the_floating_slab() {
        compare(Surfaces.fallbackOf("miniOsd"), "floating");
        compare(Surfaces.variantFor({}, "miniOsd"), "floating");
    }

    function test_default_is_not_top_centre_on_any_hub_edge() {
        const variant = Surfaces.fallbackOf("miniOsd");
        for (const anchor of HubAnchor.ids) {
            const mini = rectFor(variant, "top", anchor);
            verify(!MiniPlacement.atTopCentre(mini, area), `${variant} at the top centre with the Hub ${anchor}`);
            verify(MiniPlacement.clearOfHub(mini, area, mini.reserved), `${variant} under the Hub ${anchor}`);
            verify(!MiniPlacement.overlaps(mini, cardsFor(mini.reserved, mini)), `${variant} over the cards with the Hub ${anchor}`);
            compare(mini.edge, "right");
        }
    }

    function test_floating_is_centred_between_the_hub_bands() {
        const top = rectFor("floating", "top", "top-center");
        const bottom = rectFor("floating", "top", "bottom-center");
        compare(top.y + top.height / 2, hub + (area.height - hub) / 2);
        compare(bottom.y + bottom.height / 2, (area.height - hub) / 2);
        compare(rectFor("floating", "top", "middle-right").x, area.width - hub - gap - sizes.floating.width);
    }

    function test_every_position_keeps_clear_of_the_hub_and_the_cards() {
        for (const variant of Surfaces.variantsOf("miniOsd")) {
            for (const position of ScreenPrefs.OSD_POSITIONS) {
                for (const anchor of HubAnchor.ids) {
                    const mini = rectFor(variant, position, anchor);
                    const label = `${variant} ${position} with the Hub ${anchor}`;
                    verify(MiniPlacement.clearOfHub(mini, area, mini.reserved), `${label}: under the Hub`);
                    verify(!MiniPlacement.overlaps(mini, cardsFor(mini.reserved, mini)), `${label}: over the cards`);
                    verify(mini.x >= 0 && mini.y >= 0 && mini.x + mini.width <= area.width && mini.y + mini.height <= area.height,
                        `${label}: off screen`);
                }
            }
        }
    }

    function test_corners_belong_to_the_minimal_pill() {
        const cases = [
            ["top-left", "top", "left"], ["top-right", "top", "right"],
            ["bottom-left", "bottom", "left"], ["bottom-right", "bottom", "right"],
            ["top", "top", "centre"], ["bottom", "bottom", "centre"]
        ];
        for (const [position, edge, side] of cases) {
            const pill = rectFor("minimal", position, "middle-left");
            compare(pill.edge, edge, position);
            compare(pill.side, side, position);
            // The capsule is wide: a corner keeps it at the centre of that edge.
            const capsule = rectFor("capsule", position, "middle-left");
            compare(capsule.edge, edge, `capsule ${position}`);
            compare(capsule.side, "centre", `capsule ${position}`);
        }
        compare(rectFor("minimal", "top-left", "middle-left").x, hub + gap, "beside a left Hub");
        compare(rectFor("minimal", "bottom-right", "bottom-center").y, area.height - hub - gap - sizes.minimal.height,
            "above a bottom Hub");
        compare(rectFor("minimal", "top-right", "middle-right").x, area.width - hub - gap - sizes.minimal.width,
            "beside a right Hub");
    }

    function test_a_damaged_position_reads_as_the_top_edge() {
        compare(MiniPlacement.edgeOf(undefined), "top");
        compare(MiniPlacement.edgeOf("sideways"), "top");
        compare(MiniPlacement.sideOf("minimal", 42), "centre");
    }

    function test_overlap_and_top_centre() {
        verify(MiniPlacement.overlaps({ x: 0, y: 0, width: 10, height: 10 }, { x: 9, y: 9, width: 5, height: 5 }));
        verify(!MiniPlacement.overlaps({ x: 0, y: 0, width: 10, height: 10 }, { x: 10, y: 0, width: 5, height: 5 }));
        verify(!MiniPlacement.overlaps({ x: 0, y: 0, width: 0, height: 10 }, { x: 0, y: 0, width: 5, height: 5 }));
        // The old default, the capsule at the top, is what OSD 2.0 moved away from.
        verify(MiniPlacement.atTopCentre(rectFor("capsule", "top", "bottom-center"), area));
        verify(MiniPlacement.atTopCentre(rectFor("minimal", "top", "bottom-center"), area));
        verify(!MiniPlacement.atTopCentre(rectFor("minimal", "top-left", "bottom-center"), area));
    }
}
