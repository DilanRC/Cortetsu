import QtQuick
import Quickshell
import "services"
import "modules"

ShellRoot {
    id: root

    readonly property string firstLocation: "12.5,-70.25"
    readonly property string secondLocation: "12.6,-70.3"
    property real deadline: Date.now() + 10000

    function response(tempC): string {
        return JSON.stringify({
            current: {
                weather_code: 0,
                temperature_2m: tempC,
                apparent_temperature: tempC,
                relative_humidity_2m: 50,
                is_day: 1,
                wind_speed_10m: 3
            },
            daily: {
                time: ["2026-11-05"],
                temperature_2m_max: [tempC + 1],
                temperature_2m_min: [tempC - 1],
                weather_code: [0],
                sunrise: ["2026-11-05T06:00"],
                sunset: ["2026-11-05T18:00"]
            }
        });
    }

    function fail(reason: string): void {
        timer.stop();
        console.error("WEATHER_REFRESH_FAIL " + reason);
    }

    Timer {
        id: timer
        interval: 20
        repeat: true
        running: true

        onTriggered: {
            if (!CortetsuConfig.loaded || Weather.loc !== root.firstLocation) {
                if (Date.now() >= root.deadline)
                    root.fail(`setup timed out: loaded=${CortetsuConfig.loaded} loc=${Weather.loc}`);
                return;
            }

            Requests.clear();
            Weather.reload();
            const afterFirstUpdate = Requests.forecastRequests.length;
            Weather.reload();
            const forecasts = Requests.forecastRequests;
            if (afterFirstUpdate !== 1 || forecasts.length !== 2) {
                root.fail(`same-location updates expected counts 1 then 2; got ${afterFirstUpdate} then ${forecasts.length}`);
                return;
            }

            // The second reload superseded the first request: it was cancelled, not left running.
            if (!forecasts[0].cancelled || forecasts[1].cancelled) {
                root.fail(`a reload cancels the request in flight and only that one: ${forecasts[0].cancelled}/${forecasts[1].cancelled}`);
                return;
            }
            forecasts[1].onSuccess(root.response(20), {});
            forecasts[0].onSuccess(root.response(10), {});
            if (Weather.cc?.tempC !== 20) {
                root.fail(`stale response replaced latest forecast: ${Weather.cc?.tempC}`);
                return;
            }

            const skies = [[0, 1], [0, 0], [2, 1], [2, 0], [3, 0], [45, 1], [61, 0], [75, 1], [95, 0], [0, undefined]].map(sky => Weather.weatherIcon(...sky)).join(" ");
            if (Weather.icon !== "sunny" || skies !== "sunny clear_night partly_cloudy_day partly_cloudy_night cloud foggy rainy weather_snowy thunderstorm sunny") {
                root.fail(`the icon of the sky, by day and by night: ${Weather.icon} / ${skies}`);
                return;
            }
            forecasts[1].onSuccess(root.response(20).replace('"is_day":1', '"is_day":0'), {});
            if (Weather.icon !== "clear_night") {
                root.fail(`a clear night is not a sun: ${Weather.icon}`);
                return;
            }

            CortetsuConfig.weatherLocation = root.secondLocation;
            if (Weather.loc !== root.secondLocation || Requests.forecastRequests.length !== 3) {
                root.fail(`location change should make one forecast request; loc=${Weather.loc}, count=${Requests.forecastRequests.length}`);
                return;
            }

            Requests.forecastRequests[2].onError("offline", {});
            Weather.reload();
            if (Requests.forecastRequests.length !== 4) {
                root.fail(`reload after request error should make one forecast request; count=${Requests.forecastRequests.length}`);
                return;
            }

            CortetsuConfig.weatherLocation = "Next City";
            let geocoders = Requests.requests.filter(request => request.url.startsWith("https://geocoding-api.open-meteo.com/v1/search?"));
            if (geocoders.length !== 1) {
                root.fail(`city lookup should make one geocoding request; count=${geocoders.length}`);
                return;
            }
            geocoders[0].onSuccess(JSON.stringify({ results: [{ latitude: 12.6, longitude: -70.3, name: "Next City" }] }), {});
            if (Requests.forecastRequests.length !== 5) {
                root.fail(`geocoding the current location should refresh once; count=${Requests.forecastRequests.length}`);
                return;
            }

            Weather.reload();
            geocoders = Requests.requests.filter(request => request.url.startsWith("https://geocoding-api.open-meteo.com/v1/search?"));
            const staleGeocode = geocoders[1];
            CortetsuConfig.weatherLocation = root.secondLocation;
            if (!staleGeocode.cancelled) {
                root.fail("changing the location cancels the geocoding in flight");
                return;
            }
            staleGeocode.onSuccess(JSON.stringify({ results: [{ latitude: 12.7, longitude: -70.4, name: "Stale City" }] }), {});
            if (Weather.loc !== root.secondLocation || Requests.forecastRequests.length !== 6) {
                root.fail(`stale geocoding response changed the current location or duplicated a request; loc=${Weather.loc}, count=${Requests.forecastRequests.length}`);
                return;
            }

            // The time zone's answer comes from a process: it is still on its
            // way when the place is chosen again, and then it does not count.
            CortetsuConfig.weatherLocation = "";
            CortetsuConfig.weatherLocation = root.secondLocation;
            if (Requests.forecastRequests.length !== 7) {
                root.fail(`choosing the place again should refresh once; count=${Requests.forecastRequests.length}`);
                return;
            }
            timer.stop();
            late.start();
        }
    }

    function zoned(): bool { return Weather.city === "São Paulo" && Weather.loc === "-23.5333,-46.6167"; }
    Timer {
        id: late
        interval: 700
        onTriggered: {
            if (Weather.loc !== root.secondLocation || Requests.forecastRequests.length !== 7) {
                root.fail(`a late time zone changed the chosen place; loc=${Weather.loc}, count=${Requests.forecastRequests.length}`);
                return;
            }
            CortetsuConfig.weatherLocation = "";
            zone.start();
        }
    }
    Timer {
        id: zone
        interval: 20
        repeat: true
        onTriggered: {
            if (!root.zoned()) {
                if (Date.now() >= root.deadline)
                    root.fail(`the time zone gave no place: ${Weather.city} ${Weather.loc}`);
                return;
            }
            zone.stop();
            if (Requests.forecastRequests.length !== 8 || Requests.requests.some(request => !request.url.startsWith("https://"))) {
                root.fail(`the time zone should ask only for one forecast: ${Requests.requests.map(request => request.url).slice(-2)}`);
                return;
            }
            console.log("WEATHER_REFRESH_PASS same-location=2 geocode=1 zone=1 location-change=1 after-error=1 stale-responses=ignored");
            Qt.quit();
        }
    }
}
