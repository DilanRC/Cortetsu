import QtQuick
import QtTest
import "../../../modules/CortetsuNotificationModel.js" as Model

TestCase {
    name: "NotificationGroups"

    function note(key, app, urgency = 1) { return {key, appName: app, urgency}; }
    function shape(slots) { return slots.map(slot => `${slot.key}=${slot.items.map(item => item.key).join(",")}`); }

    function test_one_app_takes_one_slot() {
        const five = ["e", "d", "c", "b", "a"].map(key => note(key, "Slack"));
        compare(shape(Model.popupSlots(five)), ["app:Slack=e,d,c,b,a"]);
    }
    function test_arrival_order_between_and_inside_slots() {
        // Newest first, as Notifs keeps them: a slot sits where its newest is.
        const items = [note("4", "Mail"), note("3", "Slack"), note("2", "Mail"), note("1", "Slack")];
        compare(shape(Model.popupSlots(items)), ["app:Mail=4,2", "app:Slack=3,1"]);
    }
    function test_critical_never_groups() {
        const items = [note("4", "Slack"), note("3", "Slack", 2), note("2", "Slack", 2), note("1", "Slack")];
        compare(shape(Model.popupSlots(items)), ["app:Slack=4,1", "id:3=3", "id:2=2"]);
    }
    function test_low_urgency_groups_with_normal() {
        compare(shape(Model.popupSlots([note("2", "Slack", 0), note("1", "Slack")])), ["app:Slack=2,1"]);
    }
    function test_no_app_name_never_groups() {
        compare(shape(Model.popupSlots([note("2", ""), note("1", "")])), ["id:2=2", "id:1=1"]);
    }
    function test_app_names_are_not_object_keys() {
        compare(shape(Model.popupSlots([note("2", "__proto__"), note("1", "constructor")])), ["app:__proto__=2", "app:constructor=1"]);
    }
    function test_nothing() {
        compare(Model.popupSlots([]), []);
        compare(Model.popupSlots(null), []);
        compare(Model.popupSlots([null]), []);
    }

    function at(app, id, y, m, d, h) { return {id, appName: app, time: new Date(y, m, d, h).getTime()}; }
    function test_day_key_is_the_local_day() {
        compare(Model.dayKey(new Date(2026, 11, 15, 0, 0, 1)), "2026-12-15");
        compare(Model.dayKey(new Date(2026, 11, 15, 23, 59).getTime()), "2026-12-15");
        compare(Model.dayKey(undefined), "");
        compare(Model.dayKey(null), "");
        compare(Model.dayKey("x"), "");
    }
    function test_history_by_day_then_app() {
        const items = [at("A", "a3", 2026, 11, 15, 12), at("B", "b2", 2026, 11, 15, 11), at("A", "a2", 2026, 11, 15, 10),
                       at("B", "b1", 2026, 11, 14, 9), at("A", "a1", 2026, 11, 14, 8)];
        compare(Model.groupByDayApp(items).map(item => item.id), ["a3", "a2", "b2", "b1", "a1"]);
    }
    function test_history_newest_day_first_and_undated_last() {
        const items = [{id: "none", appName: "A"}, at("A", "old", 2026, 10, 30, 9), at("A", "new", 2026, 11, 15, 9)];
        compare(Model.groupByDayApp(items).map(item => item.id), ["new", "old", "none"]);
    }
    function test_day_relation() {
        const now = new Date(2026, 0, 1, 0, 30);
        compare(Model.dayRelation("2026-01-01", now), "today");
        compare(Model.dayRelation("2025-12-31", now), "yesterday");
        compare(Model.dayRelation("2025-12-30", now), "other");
    }
}
