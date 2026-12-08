import QtQuick
import Quickshell
import "../services"

Scope {
    Component.onCompleted: {
        CortetsuAudio;
        CortetsuPower;
        Audio;
        Brightness;
        Players;
        Time;
        CortetsuNotifications;
        CortetsuSpectrum;
        // Applies the saved curve when the opt-in filter-chain node exists;
        // starts no process otherwise.
        CortetsuEqualizer;
        Orbital;
        // Opt-in (INT-DEV-01): no timer or process while disabled.
        GitHubNotifications;
        // Opt-in (INT-DEV-02): no timer or process while disabled.
        VercelDeployments;
        // Opt-in (INT-PERS-03): touches Weather only while enabled.
        WeatherWallpaper;
    }
}
