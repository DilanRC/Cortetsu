import QtQuick
import QtTest
import "../../../modules/alarm/AlarmModel.js" as Model

// What the alarm card shows for a helper state, and the arguments its form
// sends back.
TestCase {
    name: "AlarmModel"

    // 2026-12-18 (Friday) 12:00 local.
    readonly property real nowMs: new Date(2026, 11, 18, 12, 0, 0).getTime()

    function fire(day, hour, minute) {
        return new Date(2026, 11, day, hour, minute, 0).getTime() / 1000;
    }

    function test_damaged_state_is_empty() {
        for (const state of [undefined, null, {}, { alarms: 5 }, { alarms: "x", ringing: {}, missed: 1 }]) {
            compare(Model.alarms(state).length, 0);
            compare(Model.ringing(state).length, 0);
            compare(Model.missed(state).length, 0);
            compare(Model.nextAlarm(state), null);
            compare(Model.indicator(state), "");
        }
    }

    function test_days_are_summarised() {
        compare(Model.daysLabel([]), "Una vez");
        compare(Model.daysLabel(undefined), "Una vez");
        compare(Model.daysLabel([1, 2, 3, 4, 5, 6, 7]), "Todos los días");
        compare(Model.daysLabel([1, 2, 3, 4, 5]), "Laborables");
        compare(Model.daysLabel([6, 7]), "Fin de semana");
        compare(Model.daysLabel([1, 3, 5]), "Lu Mi Vi");
        compare(Model.daysLabel([2, 9]), "Ma");
    }

    function test_next_alarm_is_the_earliest_that_will_ring() {
        const state = { alarms: [
            { id: 1, time: "09:00", nextFire: fire(19, 9, 0) },
            { id: 2, time: "07:00", nextFire: 0, enabled: false },
            { id: 3, time: "22:00", nextFire: fire(18, 22, 0) }
        ] };
        compare(Model.nextAlarm(state).id, 3);
        compare(Model.indicator(state), "22:00");
        compare(Model.isWaiting(state.alarms[1]), false);
        compare(Model.indicator({ alarms: [state.alarms[1]] }), "");
    }

    function test_when_label() {
        compare(Model.whenLabel({ nextFire: fire(18, 22, 0) }, nowMs), "Hoy");
        compare(Model.whenLabel({ nextFire: fire(19, 7, 0) }, nowMs), "Mañana");
        compare(Model.whenLabel({ nextFire: fire(21, 7, 0) }, nowMs), "El lunes");
        compare(Model.whenLabel({ nextFire: fire(23, 7, 0) }, nowMs), "El miércoles");
        compare(Model.whenLabel({ nextFire: 0 }, nowMs), "Desactivada");
        // across a month end
        compare(Model.whenLabel({ nextFire: new Date(2027, 0, 2, 7, 0).getTime() / 1000 }, nowMs), "El sábado");
    }

    function test_detail_and_ringing_title() {
        compare(Model.detail({ days: [1, 2, 3, 4, 5], label: " Despertar " }), "Laborables · Despertar");
        compare(Model.detail({ days: [], label: "" }), "Una vez");
        compare(Model.detail({ days: [] }), "Una vez");
        verify(Model.detail({ days: [], damaged: true }).indexOf("dañados") >= 0);
        compare(Model.ringingTitle({ time: "07:00", label: "Tren" }), "07:00 · Tren");
        compare(Model.ringingTitle({ time: "07:00", label: "" }), "07:00");
    }

    function test_form_becomes_helper_arguments() {
        compare(Model.addArguments("07:30", "", ""), ["add", "07:30"]);
        compare(Model.addArguments(" 7:30 ", " Lun,Mie ", " Gimnasio "), ["add", "7:30", "--days", "lun,mie", "--label", "Gimnasio"]);
        compare(Model.addArguments("07:30", "una vez", "x"), ["add", "07:30", "--once", "--label", "x"]);
        compare(Model.addArguments("07:30", "Una Vez", ""), ["add", "07:30", "--once"]);
        compare(Model.addArguments(undefined, undefined, undefined), ["add", ""]);
        // what the user typed is never reinterpreted: the helper explains it
        compare(Model.addArguments("07:30", "laborables", ""), ["add", "07:30", "--days", "laborables"]);
    }
}
