pragma Singleton

import QtQml
import "Navigation.js" as Navigation
import "../../theme/ThemeProfiles.js" as ThemeProfiles

// Where Settings is and how it got there. Categories hold subpages, grouped
// by what the user comes looking for: Apariencia › Temas y colores. A category has no
// page of its own; it opens on its first subpage. Every control stays owned by its
// service; this object only routes, remembers the way back and searches.
QtObject {
    id: root

    property string search: ""
    // The category open in the sidebar and, inside it, the subpage. Only a
    // category without subpages (Inicio, Acerca de) leaves the subpage empty.
    property string selectedId: "home"
    property string subpageId: ""
    // Earlier places, most recent last, for the back button.
    property var history: []
    // A setting that a search result asked to show once its page is open.
    property string reveal: ""

    readonly property var categories: [
        { id: "home", title: qsTr("Inicio"), icon: "home", pages: [], keywords: qsTr("inicio resumen estado accesos rápidos frecuentes") },
        { id: "system", title: qsTr("Sistema"), icon: "computer", keywords: qsTr("sistema equipo"), pages: [
            { id: "display", title: qsTr("Pantalla"), icon: "monitor", summary: "display", detail: qsTr("Disposición, resolución, escala, brillo y color"),
              keywords: qsTr("pantallas brillo gamma filtro temperatura color vibrance saturación nvidia monitor resolución escala frecuencia hz rotación orientación vrr disposición gestor luz nocturna noche horario hyprsunset"),
              settings: [qsTr("Brillo de esta pantalla"), qsTr("Filtro de color"), qsTr("Luz nocturna programada"), qsTr("Temperatura de color"), qsTr("Gamma"), qsTr("Vibrance NVIDIA"), qsTr("Resolución, posición y escala")] },
            { id: "sound", title: qsTr("Sonido"), icon: "volume_up", summary: "audio", detail: qsTr("Salida, entrada, volumen por aplicación y protección"),
              keywords: qsTr("audio volumen altavoz micrófono pipewire salida entrada"),
              settings: [qsTr("Volumen de salida"), qsTr("Silenciar la salida"), qsTr("Volumen de entrada"), qsTr("Silenciar el micrófono"), qsTr("Limitar aumentos bruscos"), qsTr("Aumento máximo por ajuste"), qsTr("Límite al ajustar el volumen"), qsTr("Incremento por paso")] },
            { id: "power", title: qsTr("Energía y batería"), icon: "battery_horiz_075", summary: "power", detail: qsTr("Batería, reposo y perfiles de energía"),
              keywords: qsTr("energía batería reposo suspender inactividad bloquear carga bloqueo pantalla de bloqueo estilo variante clásico escena reloj"),
              settings: [qsTr("Nivel de aviso"), qsTr("Mantener despierto"), qsTr("Bloquear tras inactividad"), qsTr("Apagar la pantalla tras inactividad"), qsTr("Suspender tras inactividad"), qsTr("Suspender por inactividad solo con batería"), qsTr("Evitar reposo en pantalla completa"), qsTr("Evitar reposo durante el audio"), qsTr("Evitar reposo mientras carga"), qsTr("Bloquear antes de suspender"), qsTr("Estilo del bloqueo"), qsTr("Perfil, límites y automatización")] },
            { id: "screens", title: qsTr("Ajustes por pantalla"), icon: "monitor", summary: "", detail: qsTr("Excepciones de Overview y Hub para cada monitor"),
              keywords: qsTr("pantalla monitor por pantalla excepción heredar general externo hdmi portátil columnas espacios"),
              settings: [qsTr("Densidad propia del Hub"), qsTr("Forma propia del Hub"), qsTr("Pantalla"), qsTr("Overview en esta pantalla"), qsTr("Hub en esta pantalla"), qsTr("Quitar todas las excepciones de esta pantalla")] },
            { id: "clock", title: qsTr("Reloj y unidades"), icon: "schedule", summary: "", detail: qsTr("Formato de la hora y unidades de temperatura"),
              keywords: qsTr("reloj hora segundos 12 horas fahrenheit celsius unidades formatos"),
              settings: [qsTr("Reloj de 12 horas"), qsTr("Mostrar segundos"), qsTr("Temperatura en Fahrenheit")] }
        ] },
        { id: "network", title: qsTr("Red e Internet"), icon: "wifi", keywords: qsTr("red internet conexiones"), pages: [
            { id: "wifi", title: qsTr("Wi-Fi"), icon: "wifi", summary: "network", detail: qsTr("Redes, perfiles y diagnóstico"),
              keywords: qsTr("wifi red conexiones redes guardadas contraseña perfil ip dns"),
              settings: [qsTr("Wi-Fi"), qsTr("Redes cercanas"), qsTr("Redes guardadas"), qsTr("Conexión automática"), qsTr("Copiar contraseña"), qsTr("Perfiles de red"), qsTr("DNS")] }
        ] },
        { id: "devices", title: qsTr("Dispositivos"), icon: "devices", keywords: qsTr("dispositivos periféricos bluetooth teclado"), pages: [
            { id: "bluetooth", title: qsTr("Bluetooth"), icon: "bluetooth", summary: "bluetooth", detail: qsTr("Adaptador y dispositivos emparejados"),
              keywords: qsTr("bluetooth emparejar auriculares adaptador"), settings: [qsTr("Bluetooth"), qsTr("Dispositivos")] },
            { id: "input", title: qsTr("Teclado y entrada"), icon: "keyboard", summary: "input", detail: qsTr("Distribución y navegación por teclado"),
              keywords: qsTr("teclado entrada distribución vim"), settings: [qsTr("Distribución activa"), qsTr("Navegación estilo Vim")] },
            { id: "touchpad", title: qsTr("Touchpad y gestos"), icon: "trackpad_input", detail: qsTr("Desplazamiento, toque y lo que hace cada gesto"),
              keywords: qsTr("touchpad trackpad gestos dedos deslizar pellizcar scroll desplazamiento zoom"),
              settings: [qsTr("Desplazamiento natural"), qsTr("Tocar para hacer clic"), qsTr("Ignorarlo mientras escribes"), qsTr("Velocidad de desplazamiento"), qsTr("Recorrido para cambiar de escritorio"), qsTr("Gestos con 3 dedos"), qsTr("Gestos con 4 dedos")] },
            { id: "shortcuts", title: qsTr("Atajos de teclado"), icon: "keyboard_command_key", summary: "shortcuts", detail: qsTr("Atajos del shell y su edición"),
              keywords: qsTr("atajos teclas combinaciones keybinds"), settings: [qsTr("Cambiar o añadir atajos")] }
        ] },
        { id: "personalization", title: qsTr("Apariencia"), icon: "palette", keywords: qsTr("personalizar personalización apariencia"), pages: [
            { id: "themes", title: qsTr("Temas y colores"), icon: "style", summary: "look", detail: qsTr("%1 temas con su material; esquema de color y paleta").arg(ThemeProfiles.ids.length),
              keywords: ThemeProfiles.ids.join(" ") + " " + qsTr("tema temas apariencia alto contraste material tipografía fuente radio geometría transparencia claro oscuro color colores esquema scheme paleta variante"),
              settings: [...ThemeProfiles.catalog.map(theme => theme.name), qsTr("Modo"), qsTr("Superficies transparentes"), qsTr("Fuente de interfaz"), qsTr("Fuente de títulos"), qsTr("Radio de paneles"), qsTr("Altura de filas"), qsTr("Opacidad del material"), qsTr("Esquema activo"), qsTr("Esquema según el fondo"), qsTr("Variante de paleta"), qsTr("Previsualizar esquemas antes de aplicar")] },
            { id: "background", title: qsTr("Fondo y widgets"), icon: "wallpaper", summary: "wallpaper", detail: qsTr("Fondo de escritorio, visualizador y widgets"),
              keywords: qsTr("fondo wallpaper imagen atenuar oscurecer oscuro brillo rotar rotación automático cambiar orbital escritorio visualizador barras widgets reloj calendario clima batería cpu memoria gpu disco red música nota editar galería"),
              settings: [qsTr("Fondo actual"), qsTr("Elegir otro fondo"), qsTr("Atenuar el fondo"), qsTr("Cambiar el fondo solo"), qsTr("Espacios por monitor"), qsTr("Visualizador de audio"), qsTr("Número de barras"), qsTr("Editar el escritorio"), qsTr("Tipos de widget")] },
            { id: "icons", title: qsTr("Iconos"), icon: "category", summary: "", detail: qsTr("Tema de iconos de GTK y Qt"),
              keywords: qsTr("iconos tema de iconos papirus breeze adwaita gtk qt icon theme"),
              settings: [qsTr("Tema de iconos"), qsTr("Usar el tema del sistema"), qsTr("Conseguir más iconos")] },
            { id: "windows", title: qsTr("Ventanas"), icon: "select_window", summary: "", detail: qsTr("Aspecto, animaciones y qué ventanas no se ven al compartir pantalla"),
              keywords: qsTr("ventanas hyprland gaps separación margen borde esquinas redondeo radio opacidad transparencia desenfoque blur sombra animaciones privadas ocultar compartir pantalla captura privacidad"),
              settings: [qsTr("Separación entre ventanas"), qsTr("Margen hasta el borde de la pantalla"), qsTr("Separación al cambiar de escritorio"), qsTr("Grosor del borde"), qsTr("Radio de las esquinas"), qsTr("Opacidad de las ventanas"), qsTr("Desenfoque detrás de las ventanas"), qsTr("Intensidad del desenfoque"), qsTr("Pasadas del desenfoque"), qsTr("Sombra"), qsTr("Ventanas privadas"), qsTr("Animar ventanas y escritorios"), qsTr("Restablecer el aspecto de las ventanas")] }
        ] },
        { id: "interface", title: qsTr("Escritorio"), icon: "dashboard_customize", keywords: qsTr("interfaz escritorio shell"), pages: [
            { id: "bottomhub", title: qsTr("Hub y paneles"), icon: "dock_to_bottom", summary: "desktop", detail: qsTr("El Hub, el Dashboard y los paneles de los bordes"),
              keywords: qsTr("hub bottom hub barra dock separación espaciado orden reordenar invertir posición borde anclaje lateral arriba abajo izquierda derecha monitor ocultar automáticamente bandeja iconos monocromos espacios estado rueda densidad compacta delgada fina normal variante estilo forma islas banda clásica continua dashboard panel lateral sidebar multimedia clima métricas cpu gpu memoria"),
              settings: [qsTr("Posición"), qsTr("Densidad del Hub"), qsTr("Forma del Hub"), qsTr("Separación entre islas"), qsTr("Orden de las islas"), qsTr("Ocultar automáticamente"), qsTr("Detalle al pulsar un estado"), qsTr("Volumen con la rueda"), qsTr("Modo y espacios"), qsTr("Aplicaciones"), qsTr("Bandeja"), qsTr("Iconos monocromos de la bandeja"), qsTr("Mostrar cantidad de notificaciones"), qsTr("Espacios visibles"), qsTr("Mostrar números"), qsTr("Icono de la aplicación"), qsTr("Dashboard"), qsTr("Abrir al acercar el puntero"), qsTr("Multimedia"), qsTr("Clima"), qsTr("Métricas"), qsTr("Métricas del equipo"), qsTr("Panel de avisos")] },
            { id: "launcher", title: qsTr("Lanzador y Overview"), icon: "apps", summary: "launcher", detail: qsTr("Búsqueda, proveedores, vista general de ventanas y Alt+Tab"),
              keywords: qsTr("launcher lanzador búsqueda aproximada prefijo acciones estilo clásico completo lista variante proveedores overview vista general ventanas super tab columnas tarjetas tamaño separación orden reciente título escritorio pantalla vista previa en vivo captura icono animación alt tab cambiar de ventana tejido iconos proyecto espacio terminal navegador repositorio tmux"),
              settings: [qsTr("Lanzador"), qsTr("Estilo del lanzador"), qsTr("Prefijo de acciones"), qsTr("Al abrir un proyecto"), qsTr("Búsqueda aproximada"), qsTr("Probar el lanzador"), qsTr("Columnas como máximo"), qsTr("Tamaño de las tarjetas"), qsTr("Separación entre tarjetas"), qsTr("Ventanas"), qsTr("Orden"), qsTr("Vista previa de cada ventana"), qsTr("Realzar la tarjeta seleccionada"), qsTr("Restablecer el Overview"), qsTr("Estilo de Alt+Tab")] },
            { id: "notifications", title: qsTr("Notificaciones e indicadores"), icon: "notifications", summary: "notifications", detail: qsTr("No molestar, estilo de los avisos, historial y OSD"),
              keywords: qsTr("notificaciones avisos claude codex agente ia sesión permiso no molestar historial pantalla completa silenciar aplicación app estilo compactos completos variante osd indicadores volumen brillo cápsula flotante"),
              settings: [qsTr("No molestar"), qsTr("Aplicaciones silenciadas"), qsTr("Ocultar en pantalla completa"), qsTr("Cerrar después de"), qsTr("Avisar del modo de juego"), qsTr("Avisar de Bloq Mayús"), qsTr("Avisar si un programa se cierra solo"), qsTr("Agentes que te esperan"), qsTr("Avisar al terminar una orden larga"), qsTr("Estilo de los avisos"), qsTr("Abrir avisos expandidos"), qsTr("Vaciar historial"), qsTr("Estilo del indicador"), qsTr("Duración del OSD")] }
        ] },
        { id: "apps", title: qsTr("Apps y servicios"), icon: "widgets", keywords: qsTr("servicios aplicaciones apps modos"), pages: [
            { id: "capture", title: qsTr("Capturas y grabación"), icon: "screenshot_monitor", summary: "", detail: qsTr("Destino de capturas y vídeos, y las últimas grabaciones"),
              keywords: qsTr("grabador pantalla grabaciones capturas destino carpeta vídeo recientes reproducir"), settings: [qsTr("Carpeta de destino"), qsTr("Grabaciones recientes")] },
            { id: "contexts", title: qsTr("Contextos"), icon: "tune", summary: "", detail: qsTr("Normal, Gaming, Batería, Presentación, Concentración y perfiles propios"),
              keywords: qsTr("contexto perfil universidad desarrollo gaming juego batería ahorro modo concentración distracciones exportar importar duplicar mangohud fps partida rendimiento grabar repetición clip tearing retardo"),
              settings: [qsTr("Contexto activo"), qsTr("Desactivar el contexto"), qsTr("Decir cómo fue la partida"), qsTr("Poder guardar los últimos 30 segundos"), qsTr("Mostrar cada fotograma sin esperar (tearing)"), qsTr("Duplicar"), qsTr("Exportar e importar")] },
            { id: "automation", title: qsTr("Automatización"), icon: "smart_toy", summary: "automation", detail: qsTr("Coordinador, reglas y muestreo de hardware"),
              keywords: qsTr("automatización coordinador reglas modo de juego energía automática muestreo hardware scripts ganchos hooks eventos"),
              settings: [qsTr("Intervalo de actualización"), qsTr("Notificaciones automáticas"), qsTr("Modo de juego automático"), qsTr("Energía automática"), qsTr("Reglas de pantalla"), qsTr("Ejecutar mis scripts"), qsTr("Decisiones recientes")] },
            { id: "privacy", title: qsTr("Privacidad"), icon: "privacy_tip", summary: "", detail: qsTr("Qué se guarda, qué se oculta y qué permisos hay dados"),
              keywords: qsTr("privacidad portapapeles historial clipse permisos portal micrófono cámara compartir pantalla ocultar presentación excluir caducar pausa contraseña"),
              settings: [qsTr("Modo privado"), qsTr("Guardar lo que copio"), qsTr("Permisos concedidos")] },
            { id: "weather", title: qsTr("Clima"), icon: "partly_cloudy_day", summary: "", detail: qsTr("Ubicación y frecuencia del pronóstico"),
              keywords: qsTr("clima pronóstico ciudad ubicación"), settings: [qsTr("Ciudad o coordenadas"), qsTr("Actualizar cada")] },
            { id: "sync", title: qsTr("Integraciones"), icon: "sync", summary: "", detail: qsTr("Hyprland, Kitty, GTK, Qt y servicios externos"),
              keywords: qsTr("sincronización integraciones kitty gtk qt kde hyprland compositor github vercel wallhaven arch tasks"),
              settings: [qsTr("Compositor"), qsTr("Terminal Kitty"), qsTr("GTK"), qsTr("Qt / KDE"), qsTr("Volver a sincronizar"), qsTr("Integraciones")] }
        ] },
        { id: "accessibility", title: qsTr("Accesibilidad"), icon: "accessibility_new", keywords: qsTr("accesibilidad"), pages: [
            { id: "motion", title: qsTr("Movimiento y contraste"), icon: "animation", summary: "", detail: qsTr("Animaciones y bordes"),
              keywords: qsTr("movimiento reducido animación velocidad duración rápido lento contraste bordes"), settings: [qsTr("Reducir movimiento"), qsTr("Duración de las animaciones"), qsTr("Grosor de bordes")] }
        ] },
        { id: "advanced", title: qsTr("Mantenimiento"), icon: "construction", keywords: qsTr("avanzado mantenimiento"), pages: [
            { id: "updates", title: qsTr("Actualizar el sistema"), icon: "system_update_alt", summary: "", detail: qsTr("Paquetes de pacman y AUR"),
              keywords: qsTr("actualizar actualización actualizaciones paquetes pacman yay aur sistema upgrade syu"),
              settings: [qsTr("Buscar actualizaciones"), qsTr("Actualizar todo"), qsTr("Solo repositorios oficiales")] },
            { id: "diagnostics", title: qsTr("Diagnóstico"), icon: "monitor_heart", summary: "", detail: qsTr("Estado de Cortetsu y su generación"),
              keywords: qsTr("diagnóstico estado salud generación"), settings: [qsTr("Estado y diagnóstico")] },
            { id: "profiles", title: qsTr("Perfiles y recuperación"), icon: "settings_backup_restore", summary: "", detail: qsTr("Exportar, importar, deshacer y restaurar el tema"),
              keywords: qsTr("perfil exportar importar restaurar respaldo deshacer recuperar copia"),
              settings: [qsTr("Exportar perfil actual"), qsTr("Importar perfil visual"), qsTr("Deshacer la última importación"), qsTr("Restaurar colores, material y geometría del tema")] },
            { id: "library", title: qsTr("Componentes"), icon: "widgets", summary: "", detail: qsTr("Los controles compartidos en todos sus estados, con el tema activo"),
              keywords: qsTr("biblioteca de componentes galería premium sobria botones filas estados diseño qa"),
              settings: [qsTr("Botones"), qsTr("Filas"), qsTr("Estados de datos")] }
        ] },
        { id: "about", title: qsTr("Acerca de Cortetsu"), icon: "info", pages: [], keywords: qsTr("acerca versión revisión generación créditos documentación licencia") }
    ]

    // Every subpage by id, with the category it belongs to.
    readonly property var pages: {
        const out = ({});
        for (const category of categories)
            for (const page of category.pages)
                out[page.id] = Object.assign({ category: category.id }, page);
        return out;
    }
    // Old destinations keep working: the eight pages and the sections of
    // earlier versions, used by shortcuts, IPC and other surfaces.
    readonly property var legacy: ({
        quick: "themes", general: "sound", bar: "bottomhub", services: "wifi", interface: "launcher",
        appearance: "themes", audio: "sound", wallpaper: "background", desktop: "bottomhub",
        colors: "themes", widgets: "background", panels: "bottomhub", overview: "launcher", indicators: "notifications",
        network: "wifi", automation: "automation", recorder: "capture", screenshot: "capture"
    })

    readonly property var selectedCategory: categories.find(item => item.id === selectedId) ?? null
    readonly property string pageId: subpageId.length > 0 ? subpageId : selectedId
    readonly property var selectedPage: pages[pageId] ?? null
    readonly property var matchingIds: Navigation.matchingIds(categories, search)
    readonly property var results: Navigation.results(categories, search)
    readonly property bool canGoBack: history.length > 0

    // Category, subpage or an old destination, to the page that holds it.
    function resolve(id: string): var {
        if (categories.some(item => item.id === id))
            return { category: id, page: categories.find(item => item.id === id).pages[0]?.id ?? "" };
        const pageId = pages[id] ? id : legacy[id] ?? "";
        return pages[pageId] ? { category: pages[pageId].category, page: pageId } : null;
    }

    function pageForSection(id: string): string {
        const place = resolve(id);
        return place ? (place.page || place.category) : "";
    }

    function go(category: string, page: string, remember: bool): void {
        if (category === selectedId && page === subpageId)
            return;
        if (remember)
            history = history.concat([{ category: selectedId, page: subpageId }]).slice(-32);
        selectedId = category;
        subpageId = page;
    }

    // Opens a destination and keeps the way back.
    function select(id: string): void {
        const place = resolve(id);
        if (place)
            go(place.category, place.page, true);
    }

    // A search result: its page, then the setting itself.
    function openResult(pageId: string, setting: string): void {
        select(pageId);
        reveal = setting;
    }

    function back(): void {
        if (!history.length)
            return;
        const last = history[history.length - 1];
        history = history.slice(0, -1);
        go(last.category, last.page, false);
    }

    // Ctrl+PageUp and PageDown jump between categories; the arrows of the
    // sidebar walk page by page, into and out of each category. Neither wraps.
    function selectNeighbour(delta: int): void {
        const next = Navigation.neighbour(matchingIds, selectedId, delta);
        if (next && next !== selectedId)
            select(next);
    }

    function selectAdjacentPage(delta: int): void {
        const next = Navigation.neighbour(Navigation.pageIds(categories), pageId, delta);
        if (next && next !== pageId)
            select(next);
    }
}
