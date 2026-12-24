pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// A section that is off: what it would give, what it would touch and the one
// button. Nothing of the integration has been loaded to draw this.
FocusScope {
    id: root

    required property var center
    property var section: null

    // what, reads, writes: the three things to know before saying yes.
    readonly property var facts: ({
        github: { what: qsTr("Repositorios, PR, issues y ejecuciones de CI, con el fallo y su reintento."), reads: qsTr("Con la sesión que ya tienes en gh. Cortetsu no ve el token."), writes: qsTr("Reintentar una ejecución y empezar una rama, siempre con el plan delante.") },
        vercel: { what: qsTr("Proyectos y despliegues, con el registro del que falló."), reads: qsTr("Con la sesión que ya tienes en vercel. Cortetsu no ve el token."), writes: qsTr("Volver a desplegar, siempre con el plan delante.") },
        calendar: { what: qsTr("Tu Google Calendar por semana, día o agenda."), reads: qsTr("Pide permiso de solo lectura al iniciar sesión."), writes: qsTr("Nada, salvo que luego permitas crear y editar.") },
        tasks: { what: qsTr("Tus listas de Google Tasks en columnas."), reads: qsTr("Usa la sesión del Calendario; pide leer las tareas."), writes: qsTr("Nada, salvo que luego permitas crear y editar.") },
        aur: { what: qsTr("Buscar en el AUR y ver lo que tienes instalado de ahí."), reads: qsTr("La web pública del AUR y tu lista de paquetes. Sin cuenta."), writes: qsTr("Nada.") },
        security: { what: qsTr("Los avisos de seguridad de Arch que tocan lo que tienes instalado."), reads: qsTr("La web pública de Arch. Sin cuenta; tu lista de paquetes no sale del equipo."), writes: qsTr("Nada.") },
        news: { what: qsTr("Las noticias de Arch, señalando las que nombran algo instalado."), reads: qsTr("La web pública de Arch. Sin cuenta."), writes: qsTr("Nada.") },
        sync: { what: qsTr("Exportar tu configuración y ver las diferencias antes de importar otra."), reads: qsTr("Solo archivos de este equipo. Sin red."), writes: qsTr("Un archivo donde digas. Importar guarda antes una copia.") },
        tailscale: { what: qsTr("Las máquinas de tu red, con su IP y su estado."), reads: qsTr("El servicio tailscale de este equipo."), writes: qsTr("Conectar o desconectar, solo si lo pides. Activarla no toca la red.") },
        warp: { what: qsTr("El estado de WARP y su modo."), reads: qsTr("El servicio warp de este equipo."), writes: qsTr("Conectar o cambiar de modo, solo si lo pides. Activarla no toca la red.") },
        weather: { what: qsTr("El pronóstico por horas y días, y un mapa donde buscar un lugar."), reads: qsTr("Open-Meteo y OpenStreetMap reciben las coordenadas o el lugar que busques. Sin cuenta."), writes: qsTr("Nada.") },
        climate: { what: qsTr("Un fondo para cada cielo, que cambia con el pronóstico."), reads: qsTr("El pronóstico de Open-Meteo, que se activa con ella."), writes: qsTr("Copia las imágenes que elijas a tu carpeta de fondos.") },
        workshop: { what: qsTr("Explorar los fondos de Wallpaper Engine y suscribirte."), reads: qsTr("Las páginas públicas de Steam. Sin cuenta."), writes: qsTr("Suscribirte lo haces tú, en Steam.") }
    })
    readonly property var fact: facts[section?.id] ?? null

    Column {
        anchors.centerIn: parent
        width: Math.min(480, parent.width - 32)
        spacing: CortetsuDesign.spacingComfortable

        CortetsuIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.section?.icon ?? ""
            iconSize: CortetsuTypography.iconHeroPx
            color: CortetsuDesign.colorOnSurfaceVariant
        }
        CortetsuText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("%1 está apagada").arg(root.section?.title ?? "")
            textSize: CortetsuTypography.titleLargePx
            font.weight: Font.DemiBold
        }
        CortetsuText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.fact?.what ?? ""
        }
        Column {
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            Repeater {
                model: [{ icon: "visibility", label: qsTr("Lee"), text: root.fact?.reads ?? "" }, { icon: "edit", label: qsTr("Escribe"), text: root.fact?.writes ?? "" }]
                Row {
                    id: line
                    required property var modelData
                    width: parent.width
                    spacing: CortetsuDesign.spacingCompact
                    CortetsuIcon { id: glyph; text: line.modelData.icon; iconSize: CortetsuTypography.iconSmallPx; color: CortetsuDesign.colorOnSurfaceVariant }
                    CortetsuText { width: parent.width - glyph.width - parent.spacing; wrapMode: Text.WordWrap; text: `${line.modelData.label}: ${line.modelData.text}`; color: CortetsuDesign.colorOnSurfaceVariant }
                }
            }
        }
        CortetsuButton {
            objectName: "centerTurnOn"
            anchors.horizontalCenter: parent.horizontalCenter
            focus: true
            active: true
            icon: "toggle_on"
            label: qsTr("Activar %1").arg(root.section?.title ?? "")
            onClicked: root.center.turnOn(root.section.ids[0])
        }
    }
}
