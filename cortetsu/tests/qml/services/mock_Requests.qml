pragma Singleton

import QtQml

QtObject {
    id: root

    property var requests: []
    readonly property var forecastRequests: requests.filter(request => request.url.startsWith("https://api.open-meteo.com/v1/forecast?"))

    function get(url, onSuccess, onError, headers = {}, group = ""): void {
        requests = requests.concat([{ url, onSuccess, onError, headers, group, cancelled: false }]);
    }

    // Like the real one, minus the process: the request is only marked. A
    // cancelled request still delivers a callback fired by hand, unlike the
    // real one; fixture_WeatherRefresh.qml relies on that to prove the
    // generation guard in Weather, which stays as a second defence.
    function cancel(group: string): void {
        if (group)
            requests.filter(request => request.group === group).forEach(request => { request.cancelled = true; });
    }

    function clear(): void {
        requests = [];
    }
}
