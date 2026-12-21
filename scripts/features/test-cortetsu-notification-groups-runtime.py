#!/usr/bin/env python3
"""Grouped notifications (Notifications 2.0) on the real surfaces.

The real popup list (notifications/Wrapper.qml), card, Notifs and NotifData run
in Quickshell on the offscreen platform, inside a private D-Bus session with a
temporary HOME and a no-op `cortetsu-notifications` on PATH. In both densities:

- five popups of one app take one slot, a card with «+4»;
- a click on «+4» opens the rest, up to the limit, with a line for what is left;
- a critical notification, and one of another app, keep their own slot;
- each notification expires on its own timer, behind the front card too;
- with the pointer or the keyboard on the slot a newer notification does not
  take the front card, and the cards of an open group do not expire;
- a group that shrank to one card opens closed the next time;
- a card displaced by another app while it fades in ends fully opaque.

Then the real notification centre (sidebar/Content.qml): the live list and the
saved history are grouped by day and, inside a day, by app.

    test-cortetsu-notification-groups-runtime.py   (set CORTETSU_RENDER_DIR for PNGs)
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = r"""import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "modules"
import "modules/notifications" as N
import "modules/sidebar" as Sidebar
import "services"
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property int waited: 0
    property int grabbing: 0
    property bool busy: false
    property int serial: 0
    property var density: "standard"
    property var firstCard: null
    property var frontBefore: null
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")

    TestEvent { id: events }
    Component { id: notifData; NotifData {} }
    QtObject { id: screenState; property bool sidebar: false }

    function verify(value, reason) { if (!value) console.log("GROUPS_FAIL", density, reason); else checks++; }
    function findAll(item, test, found = []) {
        if (!item || !item.visible) return found;
        if (test(item)) found.push(item);
        for (const kid of item.children ?? []) findAll(kid, test, found);
        return found;
    }
    function named(item, name) { return findAll(item, it => it.objectName === name); }
    function slots() { return named(wrapper, "notificationSlot"); }
    function cards() { return findAll(wrapper, it => it.dense !== undefined && it.summary !== undefined); }
    function toggles() { return named(wrapper, "notificationGroupToggle"); }
    function click(item) {
        const point = item.mapToItem(window.contentItem, item.width / 2, item.height / 2);
        events.mouseClick(window.contentItem, point.x, point.y, Qt.LeftButton, Qt.NoModifier, -1);
    }
    function add(app, urgency = 1, timeout = 0) {
        const n = ++serial;
        const item = notifData.createObject(root, { key: `k${n}`, summary: `Aviso ${n}`, body: "Cuerpo",
            appName: app, urgency, expireTimeout: timeout, popup: true });
        Notifs.admit(item);
        return item;
    }
    function reset() {
        const old = Notifs.list.slice();
        old.forEach(item => item.close());
    }
    function grab(name) {
        if (!out) return;
        grabbing++;
        window.contentItem.grabToImage(r => { r.saveToFile(`${out}/notification-groups-${name}.png`); root.grabbing--; });
    }

    Window {
        id: window
        width: 900; height: 1400; visible: true
        color: CortetsuDesign.colorSumi

        N.Wrapper {
            id: wrapper
            x: 20; y: 20; width: 320; height: implicitHeight
            screenState: screenState
            sidebarPanel: null
        }
        // Another screen's popups: they hold the same NotifData.
        Loader {
            id: otherScreen
            active: false
            sourceComponent: N.Wrapper { screenState: screenState; sidebarPanel: null; popupsHere: false; width: 320 }
        }
        Item { id: elsewhere; x: 800; y: 1300; width: 10; height: 10 }
        Loader {
            id: centre
            x: 400; y: 20
            active: false
            sourceComponent: Sidebar.Content { screenState: screenState; maxHeight: 1300 }
        }
    }

    function popupSteps(name) {
        return [
            () => {
                density = name;
                reset();
                return Notifs.list.length === 0 && wrapper.slots.length === 0
                    && CortetsuConfig.setVariant("notifications", name) && CortetsuConfig.variantFor("notifications") === name;
            },
            () => {
                for (let i = 0; i < 5; ++i) add("Slack");
                return true;
            },
            () => slots().length > 0,
            () => {
                verify(slots().length === 1 && cards().length === 1, `five of one app take one slot (${slots().length}, ${cards().length})`);
                verify(cards()[0].dense === (name === "compact"), `the card has the chosen density (${CortetsuConfig.variantFor("notifications")} ${JSON.stringify(CortetsuConfig.variants)} ${cards()[0].compact} ${cards()[0].expanded} ${cards()[0].urgent})`);
                verify(cards()[0].summary === `Aviso ${serial}`, `the front card is the newest (${cards()[0].summary} / ${serial} ${JSON.stringify(wrapper.slots.map(s => s.items.map(i => i.key)))} ${JSON.stringify(Notifs.list.map(i => i.key + i.popup))})`);
                verify(toggles().length === 1 && toggles()[0].label === "+4", `the card counts the four behind it (${JSON.stringify(toggles().map(t => [t.label, String(t)]))} ${cards()[0].groupCount})`);
                verify(Math.abs(wrapper.implicitHeight - cards()[0].height) < 1, `the stack is one card tall (${wrapper.implicitHeight})`);
                grab(`${name}-closed`);
                firstCard = cards()[0];
                return true;
            },
            () => grabbing === 0,
            () => { click(toggles()[0]); return true; },
            () => cards().length === 5,
            () => {
                verify(slots().length === 1, "the open group is still one slot");
                verify(cards()[0] === firstCard, "opening keeps the front card");
                verify(!firstCard.expanded, "the count opens the group, not the card");
                verify(named(wrapper, "notificationGroupOverflow").length === 0, "five fit");
                add("Slack"); add("Slack");
                return true;
            },
            () => named(wrapper, "notificationGroupOverflow").length === 1,
            () => {
                verify(cards().length === 5, `an open slot stops at five cards (${cards().length})`);
                verify(named(wrapper, "notificationGroupOverflow")[0].text.indexOf("2") >= 0, "and says how many are left");
                grab(`${name}-open`);
                return true;
            },
            () => grabbing === 0,
            () => { reset(); return Notifs.list.length === 0 && wrapper.slots.length === 0 && wrapper.opened.length === 0; },

            // Critical and other apps keep their own slot.
            () => { add("Slack"); add("Slack", 2); add("Slack", 2); add("Slack"); add("Mail"); return true; },
            () => wrapper.slots.length === 4,
            () => slots().length === 4,
            () => {
                const critical = cards().filter(card => card.urgent);
                verify(critical.length === 2 && critical.every(card => card.groupCount === 1), "two critical, two cards, no count");
                verify(critical.every(card => !card.dense), "a critical card is the full card");
                verify(toggles().length === 1 && toggles()[0].label === "+1", "only the two normal Slack ones group");
                verify(JSON.stringify(wrapper.slots.map(s => s.items.length)) === "[1,2,1,1]", "Mail, the Slack pair where its newest is, then the critical two");
                reset();
                return true;
            },
            () => Notifs.list.length === 0 && wrapper.slots.length === 0,

            // Each notification expires on its own, behind the front card too.
            () => { add("Slack", 1, 250); add("Slack", 1, 0); add("Slack", 1, 0); return true; },
            () => toggles().length === 1 && toggles()[0].label === "+2",
            () => toggles().length === 1 && toggles()[0].label === "+1",
            () => {
                const expired = Notifs.list.filter(item => !item.popup);
                verify(expired.length === 1 && expired[0].expireTimeout === 250 && !expired[0].closed, "only the one with a deadline left the stack, and it stays in the history");
                reset();
                return true;
            },
            () => Notifs.list.length === 0 && wrapper.slots.length === 0,

            // Keyboard on the slot: the front card stays.
            () => { add("Slack"); add("Slack"); return true; },
            () => toggles().length === 1,
            () => {
                verify(!slots()[0].engaged, "the focus the first card takes by itself holds nothing");
                frontBefore = slots()[0].front;
                cards()[0].forceActiveFocus();
                return findAll(cards()[0], it => it.label === "Descartar").length === 1;
            },
            () => {
                findAll(cards()[0], it => it.label === "Descartar")[0].forceActiveFocus();
                return slots()[0].engaged;
            },
            () => { add("Slack"); return true; },
            () => wrapper.slots[0].items.length === 3,
            () => {
                verify(slots()[0].front === frontBefore && cards()[0].modelData === frontBefore, "with the keyboard on it a newer notification does not take the card");
                verify(toggles()[0].label === "+2", "the newcomer is counted");
                elsewhere.forceActiveFocus();
                return !slots()[0].engaged;
            },
            () => {
                verify(slots()[0].front === wrapper.slots[0].items[0] && slots()[0].front !== frontBefore, "once left, the newest is in front");
                click(toggles()[0]);
                return true;
            },
            () => cards().length === 3,
            () => { elsewhere.forceActiveFocus(); events.mouseMove(window.contentItem, 850, 1350, -1, Qt.NoButton, Qt.NoModifier); return !slots()[0].engaged; },
            () => {
                verify(Notifs.list.every(item => !item.interactionActive), "an open group nobody is on expires as usual");
                cards()[1].forceActiveFocus();
                return slots()[0].engaged;
            },
            () => Notifs.list.every(item => item.interactionActive),
            () => {
                verify(true, "with the keyboard on one card of an open group none of them expires");
                elsewhere.forceActiveFocus();
                return !slots()[0].engaged;
            },
            () => Notifs.list.every(item => !item.interactionActive),
            () => {
                verify(true, "and they resume when it leaves");
                click(toggles()[0]);
                return true;
            },
            () => cards().length === 1,
            () => { events.mouseMove(window.contentItem, 850, 1350, -1, Qt.NoButton, Qt.NoModifier); elsewhere.forceActiveFocus(); return !slots()[0].engaged; },

            // The front card of a held group is dismissed: the next one takes
            // its place still held, and a newcomer goes under the cards shown.
            () => { click(toggles()[0]); return true; },
            () => cards().length === 3,
            () => { cards()[1].forceActiveFocus(); elsewhere.forceActiveFocus(); events.mouseMove(window.contentItem, 120, 50, -1, Qt.NoButton, Qt.NoModifier); return slots()[0].engaged; },
            () => Notifs.list.every(item => item.interactionActive),
            () => {
                frontBefore = slots()[0].order.slice();
                cards()[1].expanded = true;
                frontBefore[0].close();
                return true;
            },
            () => wrapper.slots[0].items.length === 2 && cards().length === 2,
            () => {
                verify(slots()[0].engaged, "the pointer is still on the group");
                verify(!cards()[1].expanded, "a card reused for another notification starts closed");
                verify(cards()[0].modelData === frontBefore[1] && cards()[1].modelData === frontBefore[2], "dismissing the front card moves the others up in order");
                verify(Notifs.list.filter(item => !item.closed).every(item => item.interactionActive), "cards that changed notification under the pointer keep holding theirs");
                add("Slack");
                return true;
            },
            () => wrapper.slots[0].items.length === 3 && cards().length === 3,
            () => {
                verify(cards()[0].modelData === frontBefore[1] && cards()[1].modelData === frontBefore[2], "a newcomer does not take the place of a card shown in the open group");
                verify(cards()[2].modelData === wrapper.slots[0].items[0], "it goes last");
                verify(Notifs.list.filter(item => !item.closed).every(item => item.interactionActive), "and is held with the rest");
                events.mouseMove(window.contentItem, 850, 1350, -1, Qt.NoButton, Qt.NoModifier);
                return !slots()[0].engaged;
            },
            () => Notifs.list.every(item => !item.interactionActive),
            () => {
                verify(cards()[0].modelData === wrapper.slots[0].items[0], "left alone, the group is newest first again");
                click(toggles()[0]);
                return true;
            },
            () => cards().length === 1,
            () => { events.mouseMove(window.contentItem, 850, 1350, -1, Qt.NoButton, Qt.NoModifier); elsewhere.forceActiveFocus(); return !slots()[0].engaged; },
            () => { otherScreen.active = true; return true; },
            () => otherScreen.item?.slots.length === 1,

            // Pointer on the slot: the front card stays.
            () => {
                frontBefore = slots()[0].front;
                events.mouseMove(window.contentItem, 120, 50, -1, Qt.NoButton, Qt.NoModifier);
                return slots()[0].engaged;
            },
            () => { add("Slack"); return true; },
            () => wrapper.slots[0].items.length === 4 && otherScreen.item.slots[0].items.length === 4,
            () => {
                verify(slots()[0].front === frontBefore, "with the pointer on it a newer notification does not take the card");
                verify(frontBefore.interactionActive, "another screen moving on to the newer one does not let the held one expire");
                otherScreen.active = false;
                events.mouseMove(window.contentItem, 850, 1350, -1, Qt.NoButton, Qt.NoModifier);
                return !slots()[0].engaged;
            },

            // The front card dismissed: the next one takes its place.
            () => {
                frontBefore = slots()[0].front;
                frontBefore.close();
                return true;
            },
            () => wrapper.slots.length === 1 && wrapper.slots[0].items.length === 3,
            () => {
                verify(slots()[0].front === wrapper.slots[0].items[0], "dismissing the front card shows the next");
                wrapper.toggle("app:Slack");
                wrapper.slots[0].items.slice(1).forEach(item => item.close());
                return true;
            },
            () => wrapper.slots.length === 1 && wrapper.slots[0].items.length === 1,
            () => {
                verify(wrapper.opened.length === 0, "a group that shrank to one card is not open any more");
                add("Slack");
                return true;
            },
            () => toggles().length === 1,
            () => {
                verify(cards().length === 1, `and opens closed the next time (${JSON.stringify(wrapper.opened)} ${cards().map(c => c.summary + c.expanded)} ${toggles().map(t => t.label)})`);
                reset();
                return true;
            },
            () => Notifs.list.length === 0 && wrapper.slots.length === 0,

            // A fullscreen window on another screen: the popup leaves that one
            // at the fullscreen deadline, or never shows there, and stays here.
            () => { otherScreen.active = true; return otherScreen.item !== null; },
            () => { otherScreen.item.fullscreen = true; add("Slack").fullscreenTimeout = 700; return true; },
            () => wrapper.slots.length === 1 && otherScreen.item.slots.length === 1,
            // The first card takes the focus of this window, which holds it.
            () => { elsewhere.forceActiveFocus(); return Notifs.list.every(item => !item.interactionActive); },
            () => otherScreen.item.slots.length === 0,
            () => {
                verify(wrapper.slots.length === 1 && Notifs.popups().length === 1, "the fullscreen deadline is that screen's alone");
                CortetsuConfig.suppressNotificationsInFullscreen = true;
                add("Mail");
                return true;
            },
            () => wrapper.slots.length === 2,
            () => {
                verify(otherScreen.item.slots.length === 0, "hidden over a fullscreen window, shown on the free screen");
                otherScreen.item.fullscreen = false;
                return true;
            },
            () => otherScreen.item.slots.length === 2,
            () => {
                verify(true, "and back when the fullscreen window leaves");
                CortetsuConfig.suppressNotificationsInFullscreen = false;
                otherScreen.active = false;
                reset();
                return true;
            },
            () => Notifs.list.length === 0 && wrapper.slots.length === 0,

            // A second app moves the first card down while it fades in.
            () => { add("Slack"); return true; },
            () => { add("Mail"); return true; },
            () => root.waited >= 10,
            () => {
                const opacities = slots().map(slot => slot.opacity);
                verify(opacities.length === 2 && opacities.every(value => value === 1), `cards displaced while fading in end opaque (${opacities})`);
                reset();
                return true;
            },
            () => Notifs.list.length === 0 && wrapper.slots.length === 0
        ];
    }

    function day(back, hour) {
        const now = new Date();
        return new Date(now.getFullYear(), now.getMonth(), now.getDate() - back, hour);
    }
    function addSeen(app, when) {
        const n = ++serial;
        return notifData.createObject(root, { key: `k${n}`, summary: `Aviso ${n}`, appName: app, time: when });
    }
    readonly property var centreSteps: [
        () => {
            density = "centre";
            Notifs.list = [addSeen("Mail", day(0, 0)), addSeen("Slack", day(0, 0)), addSeen("Mail", day(0, 0)),
                           addSeen("Slack", day(1, 9)), addSeen("Mail", day(3, 9))];
            Notifs.revision++;
            CortetsuNotifications.history = [
                { id: "s1", appName: "Vercel", summary: "uno", time: day(2, 12).getTime() },
                { id: "s2", appName: "GitHub", summary: "dos", time: day(2, 11).getTime() },
                { id: "s3", appName: "Vercel", summary: "tres", time: day(2, 10).getTime() },
                { id: "s4", appName: "Vercel", summary: "cuatro", time: day(5, 10).getTime() },
                { id: "s5", appName: "Vercel", summary: "sin fecha" }];
            centre.active = true;
            return centre.item && centre.item.activeNotifications.length === 5;
        },
        () => named(centre.item, "notificationsGroup").length === 4,
        () => {
            const view = centre.item;
            verify(JSON.stringify(view.activeNotifications.map(item => item.key)) === JSON.stringify(Notifs.list.map((item, i, all) => all[[0, 2, 1, 3, 4][i]].key)),
                "live: today by app, then yesterday, then three days ago");
            const days = named(view, "notificationsDay").map(header => header.title);
            verify(days.length === 3 && days[0] === "Hoy" && days[1] === "Ayer" && days[2] !== "Sin fecha" && days[2].length > 6,
                `live: one heading a day (${JSON.stringify(days)})`);
            const groups = named(view, "notificationsGroup").map(row => findAll(row, it => it.label !== undefined && it.label.length > 0)[0]?.label);
            verify(JSON.stringify(groups) === JSON.stringify(["Mail · 2", "Slack", "Slack", "Mail"]), `live: an app once per day, with that day's count (${JSON.stringify(groups)})`);
            view.toggleGroup(view.groupKey(Notifs.list[1]));
            verify(view.folded[view.groupKey(Notifs.list[1])] && !view.folded[view.groupKey(Notifs.list[3])], "folding today's Slack leaves yesterday's open");
            const savedDays = named(view, "notificationsHistoryDay").map(header => header.title);
            verify(savedDays.length === 3 && savedDays[2] === "Sin fecha", `history: one heading a day, undated last (${JSON.stringify(savedDays)})`);
            const savedGroups = named(view, "notificationsHistoryGroup").map(text => text.text);
            verify(JSON.stringify(savedGroups) === JSON.stringify(["Vercel · 2", "GitHub", "Vercel", "Vercel"]), `history: grouped by app inside each day (${JSON.stringify(savedGroups)})`);
            grab("centre");
            return true;
        },
        () => grabbing === 0,
        () => {
            centre.item.query = "tres";
            return JSON.stringify(named(centre.item, "notificationsHistoryGroup").map(text => text.text)) === JSON.stringify(["Vercel"]);
        },
        () => {
            verify(true, "history: search keeps the heading and counts what matches");
            const many = [];
            for (let i = 0; i < 110; ++i)
                many.push({ id: `a${i}`, appName: "A", time: day(1, 12).getTime() - (i === 0 ? 0 : 3600000 + i) });
            many.splice(1, 0, { id: "b", appName: "B", time: day(1, 12).getTime() - 60000 });
            centre.item.query = "";
            CortetsuNotifications.history = many;
            return true;
        },
        () => centre.item.shownHistory.length === 100,
        () => {
            verify(centre.item.shownHistory.some(entry => entry.id === "b"), "history: the newest 100 are picked before grouping, so a busy app does not hide a newer one");
            return true;
        }
    ]

    readonly property var steps: [...popupSteps("standard"), ...popupSteps("compact"), ...centreSteps]

    Timer {
        interval: 80; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log(`GROUPS_RUNTIME_PASS ${root.checks}`); Qt.quit(); return; }
            root.busy = true;
            try {
                if (root.steps[root.step]()) { root.step++; root.waited = 0; }
                else if (++root.waited > 100) { console.log("GROUPS_FAIL", root.density, `step ${root.step} never became ready ${JSON.stringify(wrapper.opened)} ${root.cards().length} ${root.cards().map(c => c.summary + c.expanded)} ${wrapper.slots.length}`); Qt.quit(); }
            } catch (error) { console.log("GROUPS_FAIL", root.density, `step ${root.step} threw: ${error}`); Qt.quit(); }
            root.busy = false;
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-notification-groups-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    bin_dir = folder / "bin"
    bin_dir.mkdir()
    stub = bin_dir / "cortetsu-notifications"
    stub.write_text("#!/bin/sh\nexit 0\n")
    stub.chmod(0o755)
    home = folder / "home"
    (home / ".config").mkdir(parents=True)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(folder / "state"),
           "XDG_CACHE_HOME": str(folder / "cache"), "PATH": f"{bin_dir}:/usr/bin:/bin",
           "QS_DISABLE_CRASH_HANDLER": "1"}
    for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
        env.pop(key, None)
    # A bare bus: no service activation, so no portal starts without a display.
    bus = folder / "bus.conf"
    bus.write_text('<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" '
                   '"http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd"><busconfig><type>session</type>'
                   '<listen>unix:tmpdir=/tmp</listen><policy context="default"><allow send_destination="*"/>'
                   '<allow receive_sender="*"/><allow own="*"/></policy></busconfig>')
    try:
        result = subprocess.run(["dbus-run-session", f"--config-file={bus}", "--", "quickshell", "-p", str(folder / "shell.qml")],
                                env=env, capture_output=True, text=True, timeout=150)
    except subprocess.TimeoutExpired as error:
        raise AssertionError((error.stdout or b"").decode() + (error.stderr or b"").decode()) from error
    output = result.stdout + result.stderr
    failures = [line for line in output.splitlines() if "GROUPS_FAIL" in line]
    assert not failures and "GROUPS_RUNTIME_PASS" in output, failures or output[-4000:]
    for marker in ("TypeError", "ReferenceError", "Cannot create delegate", "Binding loop", "Unable to assign", "is not a type"):
        assert marker not in output, "\n".join(line for line in output.splitlines() if marker in line)

print("PASS: popups of one app share a slot in both densities, critical ones never, each expires alone, the front card "
      "holds under the pointer and the keyboard; the centre groups live and saved notifications by day and app")
