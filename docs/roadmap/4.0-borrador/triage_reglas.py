"""Veredicto determinista de las filas NUEVA_CAPACIDAD y OPCIONAL_F5 (4.0).

La primera regla que coincide gana. Es un triage por evidencia textual de la
fila (plugin, función, dependencias, motivo), no una verificación de brecha:
CANDIDATA_OWNER solo afirma que el owner citado existe en el árbol.
"""
import re
# Order matters: the first matching rule wins.
API = r'api (remota|http|rest|v\d)|graphql|habitica|uptime kuma|opnsense|aladhan|wallhaven|hassio|home assistant|warp-cli|easytier|codexbar|opencode|nectarlink|oauth|token|cloud|https?\b|spotify|todoist|binance|umami|bitwarden|claude|openai|anthropic|gemini|\bllm|ollama|\bia\b|\bai\b|youtube|yt-music|github|weather|clima|prayer|bangumi|monkeytype|tailscale|taildrop|crypto|steam api|discord|telegram|google|caldav|webdav|\brss (feed|remot)|feed|traduc|translat'
HW = r'\bups\b|nut-|razer|openrazer|impresora|printer|cups|android|\badb\b|kdeconnect|gsconnect|scrcpy|\bals\b|ambient light|sensor de luz|iio|thinkpad|asusctl|framework laptop|fprint|huella'
COMP = r'niri|\bsway\b|mango|mmsg|river|kwin|gnome-shell|labwc|wayfire'
POL = r'\bsh -c|shell arbitrario|comando arbitrario|ejecutable configurado|plugins? ejecutable|\bsudo\b|\beval\b'
OWNERS = [
 (r'pipewire|wireplumber|pactl|audio|volumen|micr[oó]fono|sink|ecualiz', 'cortetsu/services/Audio.qml'),
 (r'mpris|lyrics|letra|reproductor|media|m[uú]sica|playerctl', 'cortetsu/services/Players.qml'),
 (r'brillo|brightness|ddc|backlight', 'cortetsu/services/Brightness.qml'),
 (r'pomodoro|temporizador|timer', 'cortetsu/desktop-runtime-rs/src/pomodoro.rs'),
 (r'idle|swayidle|bloqueo|lock|suspens|logind|loginctl', 'cortetsu/modules/IdleMonitors.qml'),
 (r'actualizac|updates?\b|pacman|yay|paru|flatpak|arch-audit', 'cortetsu/modules/utilities'),
 (r'proces|/proc|pgrep|pkill|kill\b|htop|btop', 'cortetsu/hardware-runtime-rs/src/hardware.rs'),
 (r'nvidia|gpu|nvtop|nvml|vram', 'cortetsu/services/Gpu.qml'),
 (r'gaming|gamemode|gamer|game', 'cortetsu/hardware-runtime-rs/src/gamemode.rs'),
 (r'powerprofiles|bater[ií]a|battery|upower|energ', 'cortetsu/services/CortetsuPower.qml'),
 (r'wallpaper|fondo|swww|hyprpaper', 'cortetsu/desktop-runtime-rs/src/orbital.rs'),
 (r'networkmanager|nmcli|wifi|\bred (local|wi)|vpn|hotspot|bluetooth|bluez', 'cortetsu/services/Connectivity.qml'),
 (r'notific|dnd|no molestar', 'cortetsu/services/Notifs.qml'),
 (r'portapapeles|clipboard|cliphist|wl-copy', 'cortetsu/modules/clipboard'),
 (r'keybind|atajo|keymap|cheatsheet|combinaciones', 'cortetsu/modules/cheatsheet'),
 (r'monitor|pantalla|display|output|hdr|resoluci|escala', 'cortetsu/services/DisplayTransaction.qml'),
 (r'captur|screenshot|grabaci|record|screencast|grim', 'cortetsu/desktop-runtime-rs/src/recorder.rs'),
 (r'calendari|calendar|evento|meeting', 'cortetsu/desktop-runtime-rs/src/calendar.rs'),
 (r'color|paleta|palette|tema|theme', 'cortetsu/desktop-runtime-rs/src/palette.rs'),
 (r'launcher|lanzador|b[uú]squeda|search|aplicaciones|apps', 'cortetsu/modules/launcher'),
 (r'workspace|ventana|window|toplevel|hyprland|hyprctl', 'cortetsu/modules/CortetsuHypr.qml'),
 (r'systemd|systemctl|servicio', 'cortetsu/services/CortetsuSession.qml'),
 (r'cpu|memoria|ram|temperatura|sensor|ventilador|fan', 'cortetsu/hardware-runtime-rs/src/hardware.rs'),
 (r'reloj|clock|fecha|hora', 'cortetsu/modules/CortetsuRegional.qml'),
 (r'emoji|kaomoji', 'cortetsu/modules/launcher/services/Emojis.qml'),
 (r'archivo|file|carpeta|directorio|montar|udisk', 'cortetsu/modules/launcher/services/Files.qml'),
]
def classify(r):
    t = ' '.join(r[k] for k in ('plugin_id','functionality','dependencies','reason')).lower()
    if re.search(COMP, t) and 'hypr' not in t:
        return 'NO_APLICA_COMPOSITOR: solo para otro compositor; Cortetsu es solo Hyprland'
    m = re.search(HW, t)
    if m: return f'NO_APLICA_HW: requiere hardware/dispositivo ausente en el HP Victus ({m.group(0)})'
    m = re.search(API, t)
    if m: return f'REQUIERE_AUTORIZACION_API: depende de servicio externo o credencial ({m.group(0)}); no se construye sin autorización de Dilan por API'
    m = re.search(POL, t)
    if m: return f'DESCARTAR_POLITICA: exige ejecución libre ({m.group(0)}); fuera de política sin sh -c ni plugins ejecutables'
    for pat, owner in OWNERS:
        m = re.search(pat, t)
        if m: return f'CANDIDATA_OWNER: {owner} ({m.group(0)}); principio adoptable en un lote futuro, sin verificar brecha'
    return 'SIN_OWNER: Cortetsu no tiene owner para esta función; crear uno es decisión de producto de Dilan'

# F4 · dominio y veredicto de las filas P2/P3 que la F0 marcó EXCLUIDA_F4.
# Es una heurística por texto de la fila, no una lectura del código: separa
# lo que cae en los dominios de la fase (pantalla y escala, energía) de lo
# que es una mejora opcional de la F5, y descarta lo que no puede probarse
# sin API externa, hardware ausente o ejecución libre.
DOM_DISPLAY = r'monitor(?! ia)|pantallas?\b|display|escala|espejo|duplicaci|extensi[oó]n por salida|salida de v[ií]deo|hdmi|wallpaper|fondos? |orbital|shader|oled|resoluci|hdr|mpvpaper|gslapper'
DOM_POWER = r'bater[ií]a|energ|power|tapa\b|\blid\b|suspens|idle|consumo|\bcpu\b|\bgpu\b|60 ?hz|frecuencia|t[eé]rmic|temperatura|umbral|polling|sondeo|ventilador|\bfan\b'
HW_F4 = r'\bals\b|ambient light|mouse|rat[oó]n|aerox|mx-?control|mxmouse|\bhid\b|\bds4\b|gamepad|mando|rog-|tablet|auricular|buds|\bear\b|perif[eé]rico|webcam|vial|encobuds|ampere'
def classify_f4(r):
    """(dominio, veredicto, regla) de una fila; la primera regla que coincide gana."""
    t = ' '.join(r[k] for k in ('plugin_id', 'functionality', 'dependencies', 'reason')).lower()
    f = ' '.join(r[k] for k in ('plugin_id', 'functionality')).lower()
    # El dominio sale solo de plugin y función; el motivo cita demasiados términos de pasada.
    dom = 'display' if re.search(DOM_DISPLAY, f) else 'energia' if re.search(DOM_POWER, f) else 'otros'
    m = re.search(COMP, t)
    if m and 'hypr' not in t:
        return dom, 'NO_APLICA', f'solo para otro compositor ({m.group(0)})'
    m = re.search(HW + '|' + HW_F4, t)
    if m:
        return dom, 'NO_APLICA_HW', f'hardware ausente en el HP Victus o sin owner ({m.group(0)})'
    m = re.search(API, t)
    if m:
        return dom, 'REQUIERE_AUTORIZACION_API', f'servicio externo o credencial ({m.group(0)})'
    m = re.search(POL, t)
    if m:
        return dom, 'DESCARTAR_POLITICA', f'ejecución libre ({m.group(0)})'
    if dom == 'otros':
        return dom, 'OPCIONAL_F5', 'mejora opcional fuera de pantalla y energía; la adopta Dilan en F5'
    return dom, 'CANDIDATA_F4', f'cae en el dominio {dom}; requiere lectura individual antes de proponer'
