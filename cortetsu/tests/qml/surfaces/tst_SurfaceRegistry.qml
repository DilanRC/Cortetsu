import QtQuick
import QtTest
import "../../../modules"
import "../../../modules/SurfaceRegistry.js" as Surfaces
import "../../../modules/OverlayPolicy.js" as OverlayPolicy
import "../../../modules/CortetsuOverlayPolicy.js" as CortetsuOverlayPolicy

// Runtime contract of the canonical surface registry: the groups, the typed
// state built on it and both exclusion policies, evaluated by the QML engine.
TestCase {
    name: "SurfaceRegistry"

    component LegacyState: QtObject {
        id: legacy
        property bool bar
        property bool osd
        property bool session
        property bool launcher
        property bool dashboard
        property bool settings
        property bool sidebar
        property bool overview
        property bool calendar
        property bool clipboard
        property bool hardware
        property bool displayManager
        property bool wallpaperManager
        property bool keyboards
        property bool cheatsheet
        property bool claude
        property bool desktopWidgets
        property bool center
        readonly property CortetsuScreenState cortetsuState: CortetsuScreenState { legacyState: legacy }
    }

    LegacyState { id: screenA }
    LegacyState { id: screenB }

    // Records every write the policy sends through the typed API.
    QtObject {
        id: spy
        property var writes: []
        property bool launcher: true
        property bool overview: true
        function setFlag(flag, value) { writes = writes.concat([flag + "=" + value]); return true; }
    }

    readonly property var transientPanels: ["launcher", "session", "dashboard", "settings", "sidebar"]
    readonly property var retainedSurfaces: ["overview", "calendar", "clipboard", "hardware", "center", "displayManager", "wallpaperManager", "keyboards", "cheatsheet", "claude", "desktopWidgets"]
    // Windows of the desktop: another surface does not close them.
    readonly property var windows: ["settings", "wallpaperManager", "hardware", "center", "keyboards", "cheatsheet"]
    readonly property var overlays: retainedSurfaces.filter(flag => !windows.includes(flag))

    function init() {
        for (const state of [screenA, screenB])
            for (const flag of Surfaces.names)
                state[flag] = false;
        spy.writes = [];
    }

    function openFlags(state) {
        return Surfaces.names.filter(flag => state[flag]);
    }

    function test_inventory_is_complete_and_unique() {
        compare(Surfaces.names.length, 18);
        compare(new Set(Surfaces.names).size, Surfaces.names.length);
        compare(Surfaces.retained.slice().sort(), retainedSurfaces.slice().sort());
        compare(Surfaces.transient.slice().sort(), transientPanels.concat(["osd"]).sort());
        compare(Surfaces.exclusive.slice().sort(), transientPanels.concat(retainedSurfaces).sort());
        compare(Surfaces.keyboardOwners.slice().sort(), ["launcher", "session", "osd"].concat(overlays).sort());
        compare(Surfaces.fullscreenGuarded.slice().sort(), ["dashboard", "launcher", "osd", "session", "settings", "sidebar"]);
        compare(Surfaces.overlays.slice().sort(), overlays.slice().sort());
        compare(Surfaces.windows.slice().sort(), windows.slice().sort());
        compare(Surfaces.yielding, Surfaces.exclusive.filter(flag => !windows.includes(flag)));
        compare(Surfaces.pinnable, ["claude"]);
        for (const flag of Surfaces.names)
            verify(screenA[flag] !== undefined, `ScreenState fixture lacks ${flag}`);
    }

    function test_previewable_surfaces_come_from_the_registry() {
        const previewable = Surfaces.previewable ?? [];
        compare(previewable.slice().sort(), ["dashboard", "launcher", "session"]);
        for (const flag of Surfaces.names)
            verify(typeof Surfaces.isPreviewable === "function"
                && Surfaces.isPreviewable(flag) === previewable.includes(flag), flag);
    }

    function test_registry_is_frozen() {
        verify(Object.isFrozen(Surfaces.surfaces));
        verify(Object.isFrozen(Surfaces.retained));
        verify(Object.isFrozen(Surfaces.surfaces[0]));
    }

    function test_unknown_names_are_rejected() {
        for (const bogus of ["", "bogus", "Overview", "retainedOverlayOpen", "requiresFullInputMask", "dashboardTab"]) {
            verify(!Surfaces.isKnown(bogus), bogus);
            verify(!screenA.cortetsuState.setFlag(bogus, true), bogus);
            verify(!screenA.cortetsuState.setRetained(bogus, true), bogus);
            verify(!OverlayPolicy.setFlag(screenA, bogus, true), bogus);
        }
        verify(!screenA.cortetsuState.setRetained("launcher", true));
        verify(!screenA.cortetsuState.setFlag("bar", true));
        compare(openFlags(screenA), []);
    }

    function test_setflag_routes_by_kind() {
        verify(screenA.cortetsuState.setFlag("hardware", true));
        verify(screenA.cortetsuState.setFlag("osd", true));
        verify(screenA.cortetsuState.setFlag("launcher", true));
        compare(openFlags(screenA).sort(), ["hardware", "launcher", "osd"]);
        compare(openFlags(screenB), []);
    }

    function test_explicit_osd_requests_keyboard_focus() {
        const typed = screenA.cortetsuState;
        verify(!typed.requiresWindowKeyboardFocus);
        verify(typed.setFlag("osd", true));
        verify(typed.requiresWindowKeyboardFocus);
        verify(!typed.requiresFullInputMask);
        verify(typed.setFlag("osd", false));
        verify(!typed.requiresWindowKeyboardFocus);
    }

    function test_derived_flags_follow_the_registry() {
        const typed = screenA.cortetsuState;
        for (const flag of overlays) {
            screenA[flag] = true;
            verify(typed[flag], flag);
            verify(typed.retainedOverlayOpen && typed.requiresFullInputMask, flag);
            verify(typed.requiresOverlayLayer && typed.requiresWindowKeyboardFocus, flag);
            screenA[flag] = false;
            verify(!typed.retainedOverlayOpen && !typed.requiresWindowKeyboardFocus, flag);
        }
        for (const flag of ["launcher", "session"]) {
            screenA[flag] = true;
            verify(typed.requiresWindowKeyboardFocus && typed.requiresOverlayLayer, flag);
            verify(!typed.requiresFullInputMask && !typed.retainedOverlayOpen, flag);
            screenA[flag] = false;
        }
        // These panels and windows never claim the drawer window's keyboard.
        for (const flag of ["dashboard", "sidebar", "bar"].concat(windows)) {
            screenA[flag] = true;
            verify(!typed.requiresWindowKeyboardFocus && !typed.requiresFullInputMask, flag);
            screenA[flag] = false;
        }
    }

    function test_focus_capture_and_fullscreen_transition_are_observable() {
        const state = screenA.cortetsuState;
        state.focusGrabRequested = true;
        state.focusGrabActive = true;
        state.fullscreenTransitionProgress = 0.5;
        verify(state.focusGrabRequested);
        verify(state.focusGrabActive);
        compare(state.fullscreenTransitionProgress, 0.5);
    }

    function test_close_other_panels_keeps_osd_and_bar() {
        for (const flag of Surfaces.names)
            screenA[flag] = true;
        OverlayPolicy.closeOtherPanels(screenA.cortetsuState);
        compare(openFlags(screenA).sort(), ["bar", "osd"].concat(windows).sort());
    }

    function test_windows_do_not_compete() {
        for (const flag of windows)
            screenA[flag] = true;
        verify(!OverlayPolicy.hasCompetingPanel(screenA));
        verify(!screenA.cortetsuState.retainedOverlayOpen);
        screenA.launcher = true;
        verify(OverlayPolicy.hasCompetingPanel(screenA));
        verify(OverlayPolicy.hasCompetingPanel(screenA.cortetsuState));
        OverlayPolicy.closeOtherPanels(screenA);
        compare(openFlags(screenA).sort(), windows.slice().sort());
    }

    // A surface that already has a window is told when it is asked for again;
    // a pinned one answers for the overlay, which then does not open.
    function test_a_request_reaches_the_window_it_has() {
        const asked = [];
        screenA.cortetsuState.showWindow = flag => { asked.push(flag); return flag === "claude"; };
        verify(CortetsuOverlayPolicy.open([screenA], screenA, "hardware"));
        verify(CortetsuOverlayPolicy.open([screenA], screenA, "claude"));
        verify(CortetsuOverlayPolicy.close([screenA], "claude"));
        screenA.cortetsuState.showWindow = null;
        compare(asked, ["hardware", "claude"]);
        verify(screenA.hardware && !screenA.claude);
    }

    function test_policy_writes_go_through_setflag() {
        OverlayPolicy.closeOtherPanels(spy);
        compare(spy.writes, Surfaces.yielding.map(flag => flag + "=false"));
        verify(spy.launcher && spy.overview, "the policy wrote around setFlag");
        spy.writes = [];
        CortetsuOverlayPolicy.closeExclusiveEverywhere([{ cortetsuState: spy }]);
        compare(spy.writes, Surfaces.yielding.map(flag => flag + "=false"));
        spy.writes = [];
        CortetsuOverlayPolicy.open([{ cortetsuState: spy }], { cortetsuState: spy }, "hardware");
        compare(spy.writes, Surfaces.yielding
            .map(flag => flag + "=false").concat(["hardware=true"]));
    }

    function test_open_exclusive_is_idempotent() {
        screenA.launcher = true;
        screenA.clipboard = true;
        screenA.osd = true;
        verify(CortetsuOverlayPolicy.open([screenA], screenA, "calendar"));
        compare(openFlags(screenA).sort(), ["calendar", "osd"]);
        verify(CortetsuOverlayPolicy.open([screenA], screenA, "calendar"));
        compare(openFlags(screenA).sort(), ["calendar", "osd"]);
        verify(!CortetsuOverlayPolicy.open([screenA], screenA, "bar"));
        verify(!CortetsuOverlayPolicy.open([screenA], screenA, "bogus"));
        compare(openFlags(screenA).sort(), ["calendar", "osd"]);
    }

    function test_hover_preview_preserves_an_exclusive_surface_on_another_monitor() {
        const states = [screenA, screenB];
        verify(CortetsuOverlayPolicy.open(states, screenA, "hardware"));
        verify(CortetsuOverlayPolicy.openPreview(states, screenB, "launcher", "hover"));
        verify(screenA.hardware);
        verify(screenB.launcher);
        compare(screenB.cortetsuState.openCause("launcher"), "hover_preview");
        verify(screenB.cortetsuState.isPreview("launcher"));
        verify(!screenB.cortetsuState.requiresWindowKeyboardFocus);
    }

    function test_drag_preview_cannot_compete_locally_and_promotes_explicitly() {
        const states = [screenA, screenB];
        verify(CortetsuOverlayPolicy.open(states, screenB, "clipboard"));
        verify(!CortetsuOverlayPolicy.openPreview(states, screenB, "session", "drag"));
        verify(!screenB.session);
        verify(screenB.clipboard);

        CortetsuOverlayPolicy.closeOn(screenB, "clipboard");
        verify(CortetsuOverlayPolicy.openPreview(states, screenB, "session", "drag"));
        verify(!screenB.cortetsuState.requiresWindowKeyboardFocus);
        verify(CortetsuOverlayPolicy.promotePreview(states, screenB, "session"));
        compare(screenB.cortetsuState.openCause("session"), "explicit");
        verify(!screenB.cortetsuState.isPreview("session"));
        verify(screenB.cortetsuState.requiresWindowKeyboardFocus);
    }

    function test_preview_close_does_not_close_an_explicit_surface() {
        verify(CortetsuOverlayPolicy.open([screenA], screenA, "dashboard"));
        verify(!CortetsuOverlayPolicy.closePreview(screenA, "dashboard"));
        verify(screenA.dashboard);
        compare(screenA.cortetsuState.openCause("dashboard"), "explicit");
    }

    function test_legacy_close_turns_a_later_preview_reopen_into_explicit_open() {
        verify(CortetsuOverlayPolicy.openPreview([screenA, screenB], screenB, "launcher", "hover"));
        verify(screenB.cortetsuState.isPreview("launcher"));

        // Legacy callers such as `showall` and launcher actions still write flags.
        screenB.launcher = false;
        verify(screenB.cortetsuState.openCauses.launcher === undefined);
        screenB.launcher = true;

        compare(screenB.cortetsuState.openCause("launcher"), "explicit");
        verify(!screenB.cortetsuState.isPreview("launcher"));
        verify(screenB.cortetsuState.requiresWindowKeyboardFocus);
    }

    function test_close_preview_is_scoped_to_its_screen() {
        verify(CortetsuOverlayPolicy.openPreview([screenA, screenB], screenA, "launcher", "hover"));
        verify(screenA.launcher);
        verify(CortetsuOverlayPolicy.isPreview(screenA, "launcher"));
        verify(CortetsuOverlayPolicy.hasPreviewOnOtherScreen([screenA, screenB], screenB));
        verify(CortetsuOverlayPolicy.closePreview(screenA, "launcher"));
        verify(!screenA.launcher);
        verify(!CortetsuOverlayPolicy.isPreview(screenA, "launcher"));
        verify(!CortetsuOverlayPolicy.hasPreviewOnOtherScreen([screenA, screenB], screenB));
        verify(!screenB.launcher);
    }

    function test_close_and_reopen_cycles_leave_nothing_retained() {
        for (let cycle = 0; cycle < 40; ++cycle) {
            for (const flag of overlays) {
                verify(CortetsuOverlayPolicy.open([screenA, screenB], screenA, flag));
                compare(openFlags(screenA), [flag]);
                verify(screenA.cortetsuState.retainedOverlayOpen);
            }
            screenA.cortetsuState.closeRetainedOverlays();
            verify(!screenA.cortetsuState.retainedOverlayOpen);
        }
        compare(openFlags(screenA), []);
        compare(openFlags(screenB), []);
    }

    function test_close_other_retained_and_except() {
        for (const flag of overlays)
            screenA[flag] = true;
        screenA.launcher = true;
        screenA.cortetsuState.closeRetainedOverlaysExcept("clipboard");
        compare(openFlags(screenA).sort(), ["clipboard", "launcher"]);
        // A window is not one of them.
        screenA.hardware = true;
        screenA.cortetsuState.closeRetainedOverlaysExcept("clipboard");
        compare(openFlags(screenA).sort(), ["clipboard", "hardware", "launcher"]);
    }

    // Per-screen state stays per screen: closing the retained group of one
    // screen (Escape, fullscreen) leaves the other alone. Opening goes through
    // CortetsuOverlayPolicy.open, which is exclusive across screens
    // (tst_OverlayTransitions).
    function test_screens_are_independent() {
        screenB.clipboard = true;
        screenB.sidebar = true;
        screenA.overview = true;
        compare(openFlags(screenB).sort(), ["clipboard", "sidebar"]);
        verify(screenB.cortetsuState.retainedOverlayOpen);
        screenA.cortetsuState.closeRetainedOverlays();
        verify(screenB.cortetsuState.clipboard);
        verify(!screenA.overview);
    }

    function test_plain_objects_keep_direct_writes() {
        // Fixtures without cortetsuState (tst_Orbit) and missing flags.
        const plain = { launcher: true, clipboard: true, hardware: true };
        OverlayPolicy.closeOtherPanels(plain);
        compare(plain, { launcher: false, clipboard: false, hardware: true });
        verify(!OverlayPolicy.setFlag(plain, "keyboards", true));
        verify(!OverlayPolicy.setFlag(null, "launcher", true));
        verify(!OverlayPolicy.hasCompetingPanel(null));
    }

    // Visual variants (phase 3): only the chosen one is built, and any stored
    // form reads as a valid choice.
    function test_variants_fall_back_to_a_known_variant() {
        compare(Surfaces.variantsOf("miniOsd").join(","), "capsule,floating,minimal");
        // OSD 2.0: the floating slab, not the capsule at the top centre.
        compare(Surfaces.fallbackOf("miniOsd"), "floating");
        compare(Surfaces.variantFor({}, "miniOsd"), "floating");
        compare(Surfaces.variantFor({ miniOsd: "capsule" }, "miniOsd"), "capsule");
        compare(Surfaces.variantFor({ miniOsd: "sideways" }, "miniOsd"), "floating", "a gone variant");
        compare(Surfaces.variantFor(null, "miniOsd"), "floating");
        compare(Surfaces.variantFor({}, "nothing"), "", "an unknown component has no variant");
        compare(Surfaces.variantComponentNames().join(","), "miniOsd,switcher,notifications,bar,hub,launcher,lock");
        compare(Surfaces.variantsOf("bar").join(","), "standard,compact");
        compare(Surfaces.variantFor({ bar: "thin" }, "bar"), "standard", "a gone density");
        compare(Surfaces.variantsOf("launcher").join(","), "standard,classic");
        compare(Surfaces.variantFor({}, "launcher"), "standard");
        compare(Surfaces.variantsOf("lock").join(","), "standard,classic");
        compare(Surfaces.variantFor({}, "lock"), "standard");
        compare(Surfaces.variantsOf("notifications").join(","), "standard,compact");
        compare(Surfaces.variantFor({}, "notifications"), "standard");
        compare(Surfaces.variantsOf("switcher").join(","), "strip,icons");
        compare(Surfaces.variantFor({ miniOsd: "floating", switcher: "icons" }, "switcher"), "icons",
            "each component reads its own choice");
        verify(!Surfaces.isVariant("miniOsd", "capsule ") && !Surfaces.isVariant("bar", "capsule"));
    }

    function test_stored_variants_migrate_and_keep_a_newer_schema() {
        compare(JSON.stringify(Surfaces.sanitiseVariants(undefined)), JSON.stringify({ choices: {}, foreign: null, unknown: {} }));
        compare(JSON.stringify(Surfaces.sanitiseVariants([1])), JSON.stringify({ choices: {}, foreign: null, unknown: {} }));
        compare(JSON.stringify(Surfaces.sanitiseVariants({ miniOsd: "floating" }).choices), JSON.stringify({ miniOsd: "floating" }),
            "schema 0, a flat map, is migrated");
        compare(JSON.stringify(Surfaces.sanitiseVariants({ schema: 1, choices: { miniOsd: "sideways", bar: "x", nothing: "y" } }).choices), "{}",
            "unknown variants and components are not kept");
        // A stored choice that now equals the fallback stays as it was:
        // moving a fallback never rewrites what someone chose.
        compare(JSON.stringify(Surfaces.sanitiseVariants({ schema: 1, choices: { miniOsd: "floating" } }).choices),
            JSON.stringify({ miniOsd: "floating" }), "an explicit choice equal to the fallback is kept");
        compare(JSON.stringify(Surfaces.serialiseVariants({ miniOsd: "floating", bar: "standard" }, null)),
            JSON.stringify({ schema: 1, choices: { miniOsd: "floating", bar: "standard" } }));
        // One retired, or not here yet: the fallback shows and the word stays.
        const held = Surfaces.sanitiseVariants({ schema: 1, choices: { miniOsd: "sideways", bar: "compact", dial: "round", lock: 3, hub: "no vale" } });
        compare(JSON.stringify(held), JSON.stringify({ choices: { bar: "compact" }, foreign: null, unknown: { miniOsd: "sideways", dial: "round" } }));
        compare(Surfaces.variantFor(held.choices, "miniOsd"), Surfaces.fallbackOf("miniOsd"));
        compare(JSON.stringify(Surfaces.serialiseVariants(held.choices, null, held.unknown)),
            JSON.stringify({ schema: 1, choices: { miniOsd: "sideways", dial: "round", bar: "compact" } }), "saving something else keeps them");
        const newer = { schema: 2, choices: { miniOsd: "orbit" } };
        const read = Surfaces.sanitiseVariants(newer);
        compare(JSON.stringify(read.choices), "{}");
        verify(read.foreign === newer, "a newer schema is handed back as it was");
        verify(Surfaces.serialiseVariants({ miniOsd: "floating" }, newer) === newer);
        compare(JSON.stringify(Surfaces.serialiseVariants({ miniOsd: "floating" }, null)),
            JSON.stringify({ schema: 1, choices: { miniOsd: "floating" } }));
    }
}
