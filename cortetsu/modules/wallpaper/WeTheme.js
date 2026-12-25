.pragma library

// Copia de Wallpaper Engine pedida por Dilan: la vista ampliada de SUPER+W
// (Instalados, Descubrir, Workshop) repite la paleta y las medidas de esa
// aplicación, muestreadas en píxeles sobre capturas a 1920x1080. Es una
// excepción deliberada a los tokens de CortetsuDesign, solo para esta
// superficie. Es el ÚNICO sitio con estos colores; los componentes We*.qml
// importan este archivo y no escriben ningún literal de color propio.
// Sin logotipos, nombre de marca ni assets de la aplicación original.

// Colores. Skin «modern» (el que Dilan usa: acento #1976D2, fondo «opal»).
// skinmodern.css toma el fondo y el acento de variables que pone el
// ejecutable, así que los tonos se midieron sobre capturas a 1878x988.
var bgTop = "#15192c";         // «opal»: azul marino arriba
var bg = "#15161c";            // y casi negro abajo; también el pie
var panel = "#0e1a22";         // panel de detalle de la derecha
var gap = "#101218";           // hueco bajo las tarjetas
var accent = "#1976d2";        // primario, selección, slider, casilla, estrellas, línea
var accentHover = "#1565c0";   // hover y pulsado
var accentSoft = "#165886";    // «+ Agregar fondo», botones de acento apagados
var control = "#232c36";       // botón por defecto, chips, paginación, desplegable
var controlHover = "#2c3844";
var controlBorder = "#2f3b47";
var search = "#000000";        // campo de búsqueda
var hint = "#7d8790";          // texto de ayuda
var author = "#4f9be8";        // nombre del autor (acento claro)
var pageActive = "#1976d2";    // página activa
var onFill = "#ffffff";        // texto sobre acento o peligro: con `text` se queda en 3,97:1
var text = "#eeeeee";
var textSecondary = "#c1c8d1";
var textDisabled = "#6b737b";
var filtered = "#e0a040";      // «(Filtrado)»
var heart = "#ff36d2";         // favorito
var trophy = "#bfffb3";        // reproducible / recomendado
var fieldset = "#2a3340";      // marco de «Mostrar solo» y de los grupos
var captionBand = "#80000000"; // leyenda de la tarjeta
var iconPlate = "#80000000";   // placa bajo los iconos de la tarjeta
var hoverBorder = "#cc4f9be8"; // anillo de la tarjeta bajo el puntero
var danger = "#de6460";
// Elegir pantalla: an empty monitor tile, its number badge and the size label behind text.
var screenEmpty = "#e6e6e6";
var screenBadge = "#666666";
var screenLabel = "#99000000";
var dangerFill = "#c9302c";    // botón; `danger` solo es texto sobre oscuro
var dangerFillHover = "#ac2925";
var scrollbar = "#1976d2";
var rowDivider = "#1976d2";    // línea de las cabeceras de sección
var popupBg = "#2b3644";       // desplegable abierto
var scrim = "#b3000000";       // velo bajo los diálogos

// Medidas (px sobre la ventana de 1920x1080).
var margin = 20;
var headerHeight = 160;        // la rejilla empieza aquí
var tabHeight = 30;
var controlHeight = 30;
var tileTarget = 185;          // paso de la rejilla (miniatura + hueco)
var tileGap = 7;
var sidebarWidth = 210;
var detailWidth = 385;
var footerHeight = 50;
var pagerHeight = 37;
var radius = 2;                // esquinas rectas: 0-2 px

// Tipografía (px). Pasan por CortetsuText, que respeta el tamaño de texto del usuario.
var fontTitle = 30;
var fontLarge = 22;
var fontMedium = 17;
var fontNormal = 13;
var fontSmall = 11;

// Columnas de la rejilla para un ancho dado: 8 sin barra lateral, 7 con ella.
function columns(width) {
    return Math.max(2, Math.round(width / tileTarget));
}

// Lado de una miniatura cuadrada para ese ancho y ese número de columnas.
function tileSide(width, count) {
    return Math.floor((width - (count - 1) * tileGap) / count);
}

function sizeText(bytes) {
    if (!(bytes > 0)) return "";
    var units = ["B", "KB", "MB", "GB"];
    var i = 0;
    while (bytes >= 1024 && i < units.length - 1) { bytes /= 1024; i++; }
    return bytes.toFixed(i > 1 ? 1 : 0) + " " + units[i];
}
