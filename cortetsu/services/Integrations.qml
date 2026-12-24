pragma Singleton

import QtQuick
import Quickshell
import "../modules"

// The opt-in integrations that work in the background (integraciones.md).
// Each lives in its own file under integrations/, loaded by URL only while the
// user has it enabled: turning it off destroys its timers and processes, and
// its file is neither compiled nor opened. Never import that directory, and
// never use LazyLoader here: it compiles its source even while inactive.
// GitHub and Vercel work here only for their alerts: having them in the Center
// (modules/center) does not poll them.
Singleton {
    id: root

    readonly property var github: githubLoader.item
    readonly property var vercel: vercelLoader.item
    readonly property var weather: weatherLoader.item

    Loader {
        id: githubLoader
        active: CortetsuConfig.alertsEnabled("INT-DEV-01")
        source: "integrations/GitHubNotifications.qml"
    }
    Loader {
        id: vercelLoader
        active: CortetsuConfig.alertsEnabled("INT-DEV-02")
        source: "integrations/VercelDeployments.qml"
    }
    Loader {
        id: weatherLoader
        active: CortetsuConfig.integrationEnabled("INT-INFO-01")
        source: "integrations/WeatherFeed.qml"
    }
    // It paints the sky Open-Meteo reports, so it needs that one on too.
    Loader {
        active: CortetsuConfig.integrationEnabled("INT-PERS-03")
        source: "integrations/WeatherWallpaper.qml"
    }
}
