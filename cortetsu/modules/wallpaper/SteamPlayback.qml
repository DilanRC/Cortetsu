pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../../services"
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography
import "WeTheme.js" as We

// Playback controls for one Steam Workshop entry. Every verdict shown here
// comes from the Rust supervisor: compatibility from its backend inspection,
// state from its per-monitor snapshot. Nothing reads as applied until the
// supervisor reports the renderer's surface on screen.
Column {
    id: root

    required property var entry
    required property var assets
    required property string monitor
    property Item actionsParent: root
    property int fps: 30
    property int volume: 15
    property bool muted: false
    property string scaling: "fill"
    property string gpu: "integrated"
    property bool battery: true
    property bool fullscreen: true
    property bool restore: true
    property var values: ({})

    readonly property var output: Orbital.output(monitor)
    readonly property string phase: output.state || "stopped"
    readonly property var diagnostics: {
        const sample = Orbital.diagnostics[monitor];
        return sample?.pid === output.pid && sample?.generation === output.generation ? sample : null;
    }
    readonly property bool busy: phase === "preparing" || phase === "applying"
    readonly property var verdict: entry ? Orbital.inspections[entry.location] : undefined
    readonly property bool supported: verdict?.supported === true
    readonly property bool engineReady: (Orbital.backends.find(b => b.id === "almamu-wayland")?.available) === true
    readonly property bool showsThis: !!entry && output.selection?.location === entry.location
    readonly property var playlist: Orbital.preferences.playlists?.[monitor] || ({ entries: [], interval: 300, shuffle: false, enabled: false })
    readonly property var profiles: Orbital.preferences.profiles?.[monitor] || ({})
    readonly property var editable: Object.keys(entry?.properties || {})
        .filter(key => ["bool", "slider", "combo"].includes(entry.properties[key]?.type)).slice(0, 64)
    // The backend ignores colour properties (orbital_session.rs): shown, read only.
    readonly property var colours: Object.keys(entry?.properties || {})
        .filter(key => entry.properties[key]?.type === "color").slice(0, 16)
    function swatch(value: var): color {
        const parts = String(value ?? "0 0 0").split(/\s+/).map(Number);
        return Qt.rgba(parts[0] || 0, parts[1] || 0, parts[2] || 0, 1);
    }
    function truthy(value: var): bool { return value === true || value === 1 || value === "1"; }

    readonly property var phaseLabels: ({
        preparing: qsTr("Preparando"), applying: qsTr("Aplicando"), active: qsTr("Activo"),
        stopped: qsTr("Detenido · fondo estático"), paused: qsTr("En pausa · fondo estático"), error: qsTr("Error · fondo estático")
    })
    readonly property var pauseLabels: ({
        battery: qsTr("Con batería se mantiene el fondo estático."),
        "monitor-off": qsTr("El monitor está apagado."),
        locked: qsTr("La sesión está bloqueada; se reanuda al desbloquear."),
        context: qsTr("El contexto activo mantiene el fondo estático."),
        resume: qsTr("Volviendo de la suspensión; se reanuda en unos segundos.")
    })
    readonly property var errorLabels: ({
        busy: qsTr("Este monitor ya está cambiando de fondo."),
        disconnected: qsTr("El monitor se desconectó."),
        "foreign-owner": qsTr("Otro programa ya dibuja el fondo de este monitor. Ciérralo antes de aplicar."),
        unavailable: qsTr("Falta un recurso del motor."),
        invalid: qsTr("El proyecto o los ajustes no son válidos."),
        incompatible: qsTr("Este motor no admite el fondo."),
        missing: qsTr("No hay nada guardado que restaurar."),
        limit: qsTr("Se alcanzó un límite de la biblioteca."),
        persist: qsTr("No se pudo guardar la preferencia."),
        spawn: qsTr("El motor no pudo iniciarse."),
        "renderer-exited": qsTr("El motor se cerró."),
        "surface-lost": qsTr("El motor dejó de mostrarse en este monitor."),
        "transition-timeout": qsTr("El motor no mostró nada en 15 segundos."),
        restore: qsTr("No se pudo restaurar el fondo animado."),
        compositor: qsTr("Hyprland no respondió."),
        supervisor: qsTr("El supervisor de Orbital se cerró."),
        unavailable_supervisor: qsTr("El supervisor de Orbital no está disponible.")
    })

    function describe(error: var): string {
        if (!error) return "";
        const summary = errorLabels[error.code] || qsTr("Error");
        return error.message ? summary + "\n" + error.message : summary;
    }
    function typeLimits(): string {
        if (entry?.type === "scene")
            return qsTr("Escena con el renderizador OpenGL de Almamu. Algunos shaders, efectos, SceneScript y reacciones al audio pueden verse distinto que en Windows.");
        return qsTr("Vídeo con libmpv. Con la GPU integrada se decodifica por software.");
    }
    function compatibilityText(): string {
        if (!entry) return "";
        if (!Orbital.available) return qsTr("Iniciando el supervisor de Orbital…");
        if (!verdict) return qsTr("Comprobando compatibilidad…");
        if (!engineReady) return qsTr("El motor linux-wallpaperengine no está instalado en /opt/linux-wallpaperengine.");
        if (supported) return typeLimits();
        if (entry.type === "web")
            return qsTr("Incompatible: el CEF instalado se ejecuta sin sandbox y Orbital no abre páginas no confiables sin aislamiento.");
        if (entry.type === "image")
            return qsTr("Es una imagen: aplícala desde la biblioteca estática para conservar la paleta de colores.");
        return (verdict.code === "invalid" ? qsTr("Proyecto incompleto: ") : qsTr("Incompatible: ")) + verdict.message;
    }
    readonly property var savedDraft: {
        const saved = Orbital.preferences.monitors?.[root.monitor];
        return {
            fps: saved?.fps || 30, volume: saved?.volume ?? 15, muted: saved?.muted ?? false,
            scaling: saved?.scaling || "fill", gpu: saved?.gpu || "integrated",
            pauseOnBattery: saved?.pauseOnBattery ?? true, pauseFullscreen: saved?.pauseFullscreen ?? true,
            restoreOnStart: saved?.restoreOnStart ?? true,
            properties: saved?.location === root.entry?.location ? saved?.properties || {} : {}
        };
    }
    readonly property var draft: ({
        fps, volume, muted, scaling, gpu, properties: values,
        pauseOnBattery: battery, pauseFullscreen: fullscreen, restoreOnStart: restore
    })
    readonly property bool draftChanged: !!savedDraft && !!draft && Object.keys(draft).some(key => {
        if (key !== "properties") return draft[key] !== savedDraft[key];
        const saved = savedDraft.properties;
        const current = draft.properties;
        return Object.keys(saved).length !== Object.keys(current).length
            || Object.keys(current).some(name => current[name] !== saved[name]);
    })
    readonly property bool unchangedActive: showsThis && phase === "active" && !draftChanged

    function loadPreferences(): void {
        const saved = savedDraft;
        if (!saved) return;
        fps = saved.fps;
        volume = saved.volume;
        muted = saved.muted;
        scaling = saved.scaling;
        gpu = saved.gpu;
        battery = saved.pauseOnBattery;
        fullscreen = saved.pauseFullscreen;
        restore = saved.restoreOnStart;
        values = saved.properties;
    }
    readonly property bool canApply: Orbital.available && root.supported && root.engineReady && !root.busy
        && !root.unchangedActive && !!root.monitor && root.assets.length > 0
    // A double click in the library asks for this: apply as soon as the
    // project is known to play (its inspection may still be on its way).
    property bool applyPending: false
    function applyWhenReady(): void {
        if (root.busy || root.unchangedActive)
            return;
        root.applyPending = true;
        root.tryPendingApply();
    }
    function tryPendingApply(): void {
        if (!root.applyPending || !root.entry)
            return;
        if (root.verdict && root.verdict.supported !== true) {
            root.applyPending = false;
            return;
        }
        if (root.canApply) {
            root.applyPending = false;
            Orbital.apply(root.monitor, root.selection());
        }
    }
    onCanApplyChanged: tryPendingApply()
    onVerdictChanged: tryPendingApply()

    function selection(): var {
        return Object.assign({ location: entry.location, backend: "almamu-wayland", assets: assets[0] || "" }, draft);
    }
    function setValue(key: string, value: var): void {
        const next = Object.assign({}, values);
        next[key] = value;
        values = next;
    }
    function updatePlaylist(changes: var): void {
        Orbital.send({ op: "playlist", monitor, playlist: Object.assign({}, playlist, changes) });
    }

    onMonitorChanged: { applyPending = false; loadPreferences(); }
    // A pending double-click apply belongs to the card that asked for it.
    onEntryChanged: { applyPending = false; loadPreferences(); if (entry) Orbital.inspect(entry.location); }
    Component.onCompleted: {
        loadPreferences();
        Orbital.ensure();
    }
    Connections {
        target: Orbital
        function onAvailableChanged(): void {
            if (!Orbital.available) return;
            root.loadPreferences();
            if (root.entry) Orbital.inspect(root.entry.location);
        }
    }

    spacing: 6

    // The presentation is the properties panel of the original (skin dark):
    // rows of icon, label and control inside collapsible groups. All the
    // state above (draft, saved values, apply, playlist, profiles) is unchanged.

    // --- Status of the chosen monitor ---------------------------------------
    Column {
        width: parent.width
        spacing: 2
        Row {
            spacing: 8
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8; height: 8; radius: 4
                color: root.phase === "active" ? We.trophy : root.phase === "error" ? We.danger : root.busy ? We.accent : We.textDisabled
            }
            CortetsuText {
                text: qsTr("%1 · %2").arg(root.monitor).arg(root.phaseLabels[root.phase] || root.phase)
                textSize: We.fontNormal
                color: We.text
                font.weight: Font.DemiBold
            }
        }
        CortetsuText {
            width: parent.width
            visible: !!root.output.selection
            elide: Text.ElideMiddle
            text: (root.showsThis ? qsTr("Este fondo") : root.output.selection?.location.split("/").pop() || "")
                + (root.output.restarts > 0 ? " · " + qsTr("reiniciado %n vez/veces", "", root.output.restarts) : "")
            color: We.textSecondary
            textSize: We.fontSmall + 1
        }
        CortetsuText {
            width: parent.width
            visible: root.output.pid > 0 && !!root.output.owner
            wrapMode: Text.Wrap
            text: visible ? qsTr("Motor: %1 · Proceso: %2").arg(root.output.owner).arg(root.output.pid) : ""
            color: We.textSecondary
            textSize: We.fontSmall + 1
        }
        CortetsuText {
            width: parent.width
            visible: root.phase === "paused" && !!root.output.pauseReason
            wrapMode: Text.Wrap
            text: root.pauseLabels[root.output.pauseReason] || ""
            color: We.textSecondary
            textSize: We.fontSmall + 1
        }
        // Applied, then paused at once because the laptop is unplugged:
        // say so, and offer to play anyway (it stays remembered).
        WeButton {
            objectName: "orbitalPlayOnBattery"
            visible: root.phase === "paused" && root.output.pauseReason === "battery"
            icon: "battery_alert"
            label: qsTr("Reproducir también con batería")
            disabled: !root.canApply && !root.showsThis
            onClicked: {
                root.battery = false;
                Orbital.apply(root.monitor, root.selection());
            }
        }
        CortetsuText {
            width: parent.width
            visible: text.length > 0
            wrapMode: Text.Wrap
            maximumLineCount: 6
            elide: Text.ElideRight
            text: root.describe(root.output.error) || (Orbital.error ? root.describe({ code: Orbital.errorCode === "unavailable" ? "unavailable_supervisor" : Orbital.errorCode, message: Orbital.error }) : "")
            color: We.danger
            textSize: We.fontSmall + 1
        }
    }

    CortetsuText {
        width: parent.width
        wrapMode: Text.Wrap
        text: root.compatibilityText()
        color: root.supported ? We.textSecondary : We.text
        textSize: We.fontSmall + 1
    }

    // The buttons that go under the favourite row of the panel.
    Column {
        parent: root.actionsParent
        visible: root.visible && !!root.entry
        width: parent.width
        spacing: 6
        WeButton {
            objectName: "orbitalApply"
            width: parent.width
            tone: "accent"
            icon: root.busy ? "hourglass_top" : "play_arrow"
            label: root.busy ? root.phaseLabels[root.phase] + "…"
                : root.unchangedActive ? qsTr("Aplicado")
                : root.showsThis && root.phase === "active" ? qsTr("Aplicar cambios") : qsTr("Aplicar")
            disabled: !root.canApply
            tooltipText: !root.assets.length ? qsTr("No se encontraron los assets de Wallpaper Engine en Steam") : ""
            onClicked: Orbital.apply(root.monitor, root.selection())
        }
        Row {
            width: parent.width
            spacing: 6
            WeButton {
                width: (parent.width - 12) / 3
                icon: "stop"
                label: qsTr("Detener")
                disabled: !Orbital.available || root.phase === "stopped"
                tooltipText: qsTr("Vuelve al fondo estático en este monitor")
                onClicked: Orbital.send({ op: "stop", monitor: root.monitor })
            }
            WeButton {
                width: (parent.width - 12) / 3
                icon: "history"
                label: qsTr("Anterior")
                disabled: !Orbital.available || root.busy || !Orbital.preferences.previous?.[root.monitor]
                tooltipText: Orbital.preferences.previous?.[root.monitor]?.location.split("/").pop() || qsTr("Restaurar el fondo anterior")
                onClicked: Orbital.send({ op: "restore", monitor: root.monitor })
            }
            // The scheme follows the animated wallpaper while it plays here. Off
            // the screen it would be overwritten by the static one, so only the
            // wallpaper active on this monitor offers it.
            WeButton {
                objectName: "orbitalColours"
                width: (parent.width - 12) / 3
                // Same condition as Ajustes → Colores → «Esquema según el fondo».
                readonly property bool followsWallpaper: CortetsuConfig.smartScheme && CortetsuColours.origin !== "manual"
                // The last request's result, when it was for this wallpaper.
                readonly property string colourResult: Orbital.colourPreview === (root.entry?.preview ?? "") ? Orbital.colourState : ""
                icon: colourResult === "applied" ? "check" : "palette"
                label: Orbital.colourState === "busy" ? qsTr("Aplicando…") : qsTr("Colores")
                disabled: !root.showsThis || root.phase !== "active" || !root.entry?.preview
                    || !followsWallpaper || Orbital.colourState === "busy"
                tooltipText: !followsWallpaper ? qsTr("Activa «Esquema según el fondo» en Ajustes → Colores")
                    : !root.entry?.preview ? qsTr("Este fondo no trae imagen de portada")
                    : root.phase !== "active" || !root.showsThis ? qsTr("Disponible con este fondo activo en el monitor")
                    : colourResult === "refused" ? qsTr("Hay un esquema elegido a mano; vuelve al del fondo para usar este")
                    : colourResult === "error" ? qsTr("No se pudieron extraer los colores: %1").arg(Orbital.colourError)
                    : qsTr("Toma la paleta de su portada; al detenerlo vuelven los colores del fondo estático")
                onClicked: Orbital.adoptColours(root.entry.preview)
            }
        }
    }

    // --- Properties ---------------------------------------------------------
    WeSectionHeader { title: qsTr("Propiedades"); detail: root.draftChanged ? qsTr("Cambios pendientes") : "" }

    WePropertyGroup {
        title: qsTr("Reproducción")
        WePropertyRow {
            icon: "play_arrow"; label: qsTr("Límite de FPS")
            WeSlider { width: parent.width; from: 1; to: 144; step: 1; value: root.fps; accessibleName: qsTr("Límite de FPS"); onMoved: value => root.fps = Math.round(value) }
        }
        WePropertyRow {
            icon: "volume_up"; label: qsTr("Volumen")
            WeSlider { width: parent.width; from: 0; to: 100; step: 1; value: root.volume; disabled: root.muted; accessibleName: qsTr("Volumen"); onMoved: value => root.volume = Math.round(value) }
        }
        WePropertyRow {
            icon: "volume_off"; label: qsTr("Silencio")
            WeCheck { anchors.right: parent.right; checked: root.muted; onToggled: root.muted = !root.muted }
        }
        WePropertyRow {
            icon: "image"; label: qsTr("Posicionamiento")
            WeCombo {
                accessibleName: qsTr("Posicionamiento")
                model: [{ key: "fill", label: qsTr("Rellenar") }, { key: "fit", label: qsTr("Ajustar") }, { key: "stretch", label: qsTr("Estirar") }]
                current: root.scaling
                onActivated: key => root.scaling = key
            }
        }
    }

    WePropertyGroup {
        title: qsTr("Energía")
        expanded: false
        WePropertyRow {
            icon: "memory"; label: qsTr("GPU")
            WeCombo {
                accessibleName: qsTr("GPU")
                model: [{ key: "integrated", label: qsTr("GPU integrada") }, { key: "system", label: qsTr("GPU del sistema") }]
                current: root.gpu
                onActivated: key => root.gpu = key
            }
        }
        WePropertyRow { icon: "battery_saver"; label: qsTr("Pausar con batería"); WeCheck { anchors.right: parent.right; checked: root.battery; onToggled: root.battery = !root.battery } }
        WePropertyRow { icon: "fullscreen"; label: qsTr("Pausar con pantalla completa"); WeCheck { anchors.right: parent.right; checked: root.fullscreen; onToggled: root.fullscreen = !root.fullscreen } }
        WePropertyRow { icon: "login"; label: qsTr("Restaurar al iniciar sesión"); WeCheck { anchors.right: parent.right; checked: root.restore; onToggled: root.restore = !root.restore } }
        WeButton {
            visible: !!root.output.pid
            icon: "monitoring"
            label: root.diagnostics ? qsTr("Actualizar lectura de GPU") : qsTr("Observar GPU del proceso")
            onClicked: Orbital.send({ op: "diagnostics", monitor: root.monitor })
        }
        CortetsuText {
            visible: !!root.diagnostics && !!text
            width: parent.width
            wrapMode: Text.Wrap
            textSize: We.fontSmall + 1
            text: {
                if (!root.diagnostics)
                    return "";
                const opened = Object.keys(root.diagnostics.devices);
                const rendered = opened.filter(device => root.diagnostics.devices[device]);
                return opened.length === 0 ? qsTr("Sin dispositivos gráficos observados")
                    : qsTr("Dispositivos abiertos: %1\nActividad gráfica registrada: %2").arg(opened.join(", "))
                        .arg(rendered.length ? rendered.join(", ") : qsTr("Sin contador disponible"));
            }
            color: We.textSecondary
        }
    }

    // --- Author properties (no icons) ---------------------------------------
    WePropertyGroup {
        visible: root.editable.length > 0 || root.colours.length > 0
        title: qsTr("Propiedades del autor")
        Repeater {
            model: root.editable
            delegate: WePropertyRow {
                id: authorProperty
                required property string modelData
                readonly property var definition: root.entry.properties[modelData]
                readonly property var current: root.values[modelData] ?? definition.value
                // Authors may write HTML in labels; it is shown as plain text.
                label: String(definition.text || modelData).replace(/<[^>]*>/g, "")
                WeCheck {
                    anchors.right: parent.right
                    visible: authorProperty.definition.type === "bool"
                    checked: root.truthy(authorProperty.current)
                    onToggled: root.setValue(authorProperty.modelData, !checked)
                }
                WeSlider {
                    width: parent.width
                    visible: authorProperty.definition.type === "slider"
                    from: Number(authorProperty.definition.min ?? 0)
                    to: Number(authorProperty.definition.max ?? 1)
                    step: Number(authorProperty.definition.step || 0.01)
                    value: Number(authorProperty.current ?? 0)
                    accessibleName: authorProperty.label
                    onMoved: value => root.setValue(authorProperty.modelData, value)
                }
                WeCombo {
                    visible: authorProperty.definition.type === "combo"
                    accessibleName: authorProperty.label
                    model: authorProperty.definition.type === "combo"
                        ? (authorProperty.definition.options || []).slice(0, 32).map(option => ({ key: String(option.value), label: String(option.label ?? option.value) })) : []
                    current: String(authorProperty.current)
                    onActivated: key => root.setValue(authorProperty.modelData, key)
                }
            }
        }
        Repeater {
            model: root.colours
            delegate: WePropertyRow {
                id: colourProperty
                required property string modelData
                readonly property var definition: root.entry.properties[modelData]
                label: String(definition.text || modelData).replace(/<[^>]*>/g, "")
                Row {
                    anchors.right: parent.right
                    spacing: 6
                    Rectangle { width: 28; height: 20; color: root.swatch(colourProperty.definition.value); border.width: 1; border.color: We.controlBorder; opacity: 0.7 }
                    WeIcon { anchors.verticalCenter: parent.verticalCenter; fillAxis: 0; text: "arrow_drop_down"; iconSize: 18; color: We.textDisabled }
                    MouseArea { id: colourHover; anchors.fill: parent; hoverEnabled: true }
                    CortetsuTooltip { target: parent; hovered: colourHover.containsMouse; text: qsTr("Orbital todavía no aplica colores del autor") }
                }
            }
        }
    }

    // --- Library: playlist, profiles, collections ----------------------------
    WePropertyGroup {
        title: qsTr("Rotación de %1").arg(root.monitor)
        detail: qsTr("%n fondo(s)", "", root.playlist.entries.length)
        expanded: false
        Flow {
            width: parent.width
            spacing: 6
            WeButton {
                icon: "playlist_add"
                label: (root.playlist.entries || []).some(s => s.location === root.entry?.location) ? qsTr("Actualizar en la lista") : qsTr("Añadir a la lista")
                disabled: !Orbital.available || !root.supported || root.playlist.entries.length >= 100
                onClicked: root.updatePlaylist({ entries: root.playlist.entries.filter(s => s.location !== root.entry.location).concat([root.selection()]) })
            }
            WeButton {
                icon: "playlist_remove"; label: qsTr("Quitar de la lista")
                visible: (root.playlist.entries || []).some(s => s.location === root.entry?.location)
                onClicked: root.updatePlaylist({ entries: root.playlist.entries.filter(s => s.location !== root.entry.location), enabled: root.playlist.enabled && root.playlist.entries.length > 2 })
            }
        }
        WePropertyRow { icon: "autorenew"; label: qsTr("Rotar"); WeCheck { anchors.right: parent.right; checked: root.playlist.enabled; disabled: root.playlist.entries.length < 2; onToggled: root.updatePlaylist({ enabled: !root.playlist.enabled }) } }
        WePropertyRow { icon: "shuffle"; label: qsTr("Aleatorio"); WeCheck { anchors.right: parent.right; checked: root.playlist.shuffle; disabled: root.playlist.entries.length < 3; onToggled: root.updatePlaylist({ shuffle: !root.playlist.shuffle }) } }
        WePropertyRow {
            icon: "schedule"; label: qsTr("Cada")
            WeCombo {
                accessibleName: qsTr("Intervalo de rotación")
                model: [1, 5, 15, 30, 60, 240].map(minutes => ({ key: String(minutes * 60), label: minutes < 60 ? qsTr("%1 min").arg(minutes) : qsTr("%1 h").arg(minutes / 60) }))
                current: String(root.playlist.interval)
                onActivated: key => { if (Orbital.available) root.updatePlaylist({ interval: Number(key) }); }
            }
        }
        CortetsuText {
            width: parent.width
            wrapMode: Text.Wrap
            text: qsTr("La rotación avanza mientras el monitor tiene un fondo activo. Detener la desactiva.")
            color: We.textSecondary
            textSize: We.fontSmall
        }
    }

    WePropertyGroup {
        title: qsTr("Perfiles de %1").arg(root.monitor)
        expanded: false
        Row {
            width: parent.width
            spacing: 6
            OrbitalField {
                id: profileName
                width: parent.width - saveProfile.width - parent.spacing
                placeholderText: qsTr("Nombre del perfil")
                maximumLength: 80
                onAccepted: if (!saveProfile.disabled) saveProfile.clicked()
            }
            WeButton {
                id: saveProfile
                icon: "bookmark_add"; label: qsTr("Guardar")
                disabled: !Orbital.available || !profileName.text.trim()
                    || (!(["active", "paused"].includes(root.phase) && root.output.selection)
                        && !Orbital.preferences.monitors?.[root.monitor])
                tooltipText: qsTr("Guarda el último fondo confirmado en este monitor")
                onClicked: { Orbital.send({ op: "profile-save", monitor: root.monitor, name: profileName.text.trim() }); profileName.text = ""; }
            }
        }
        Row {
            width: parent.width
            spacing: 6
            OrbitalField {
                id: profilePath
                width: parent.width - importProfile.width - parent.spacing
                placeholderText: qsTr("Ruta absoluta del archivo de perfil")
                maximumLength: 4096
            }
            WeButton {
                id: importProfile
                icon: "file_open"; label: qsTr("Importar")
                disabled: !Orbital.available || !profilePath.text.startsWith("/")
                tooltipText: qsTr("Guarda el perfil en este monitor sin activarlo")
                onClicked: Orbital.send({ op: "profile-import", monitor: root.monitor, path: profilePath.text })
            }
        }
        Repeater {
            model: Object.keys(root.profiles)
            delegate: Row {
                id: profile
                required property string modelData
                spacing: 4
                WeButton { label: profile.modelData; disabled: root.busy || !Orbital.available; tooltipText: qsTr("Aplicar este perfil"); onClicked: Orbital.send({ op: "profile-apply", monitor: root.monitor, name: profile.modelData }) }
                WeButton {
                    icon: "file_download"
                    tooltipText: qsTr("Exportar el perfil %1 a la ruta indicada").arg(profile.modelData)
                    disabled: importProfile.disabled
                    onClicked: Orbital.send({ op: "profile-export", monitor: root.monitor, name: profile.modelData, path: profilePath.text })
                }
                WeButton { icon: "close"; tooltipText: qsTr("Borrar el perfil %1").arg(profile.modelData); disabled: !Orbital.available; onClicked: Orbital.send({ op: "profile-delete", monitor: root.monitor, name: profile.modelData }) }
            }
        }
    }

    WePropertyGroup {
        title: qsTr("Colecciones")
        expanded: false
        Row {
            width: parent.width
            spacing: 6
            OrbitalField {
                id: collectionName
                width: parent.width - toggleCollection.width - parent.spacing
                placeholderText: qsTr("Nombre de la colección")
                maximumLength: 80
                onAccepted: if (!toggleCollection.disabled) toggleCollection.clicked()
            }
            WeButton {
                id: toggleCollection
                icon: "library_add"
                label: (Orbital.preferences.collections?.[collectionName.text.trim()] || []).includes(root.entry?.location) ? qsTr("Quitar") : qsTr("Añadir")
                disabled: !Orbital.available || !root.entry || !collectionName.text.trim()
                onClicked: Orbital.send({ op: "collection", name: collectionName.text.trim(), location: root.entry.location })
            }
        }
    }
}
