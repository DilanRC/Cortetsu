.pragma library

// Authors write some property labels as Wallpaper Engine string keys
// ("ui_browse_properties_scheme_color"); the application translates them.
// The Spanish of those generic keys, so the row reads «Color del tema».
// Anything else is the author's own text, shown as plain text without HTML.
var spanish = {
    "accent_color": "Color secundario",
    "alignment": "Posicionamiento",
    "alignment_center": "Centrar",
    "alignment_cover": "Cubrir",
    "alignment_fill": "Ajustar",
    "alignment_flip_horizontally": "Invertir",
    "alignment_free": "A tu gusto",
    "alignment_horizontal": "Horizontal",
    "alignment_position": "Posición",
    "alignment_stretch": "Extender",
    "alignment_vertical": "Vertical",
    "alignment_zoom": "Zoom",
    "audio_recording": "Grabación de audio",
    "background_color": "Color de fondo",
    "brightness": "Brillo",
    "car_body_color": "Color del coche",
    "car_stripes_color": "Color de las rayas del coche",
    "clouds": "Nubes",
    "contrast": "Contraste",
    "count": "Recuento",
    "filter_strength": "Intensidad del filtro",
    "glow": "Resplandor",
    "grid_background": "Fondo de cuadrícula",
    "grid_far": "Cuadrícula lejana",
    "grid_near": "Cuadrícula cercana",
    "horizon": "Horizonte",
    "hue_shift": "Tono",
    "image_filter": "Filtro de imagen",
    "image_filter_none": "Ninguno",
    "large": "Grande",
    "mountain_scale": "Dimensión de la montaña",
    "mouse_parallax": "Paralaje del ratón",
    "noise_fx": "Efectos de ruido",
    "parallax": "Reacción al movimiento",
    "parallax_disabled": "Desactivado",
    "parallax_gyro": "Movimiento del dispositivo",
    "parallax_scroll": "Desplazamiento de la pantalla de inicio",
    "parallax_strength": "Potencia del movimiento",
    "pixel_art_optimization": "Optimización de pixel art",
    "playback_rate": "Velocidad",
    "rims_color": "Color de las llantas",
    "saturation": "Saturación",
    "scheme_color": "Color del tema",
    "shading": "Sombreado",
    "show_color_options": "Mostrar opciones de color",
    "small": "Pequeño",
    "style": "Estilo",
    "sun_bottom": "Sol (parte baja)",
    "sun_top": "Sol (parte alta)",
    "volume": "Volumen",
    "volume_disabled": "Audio deshabilitado en ajustes generales",
    "volume_disabled_monitor": "Audio deshabilitado en ajustes de pantalla"
};

function label(text) {
    var plain = String(text === undefined || text === null ? "" : text).replace(/<[^>]*>/g, "").trim();
    var match = /^ui_browse_properties_(.+)$/.exec(plain);
    if (!match) return plain;
    return spanish[match[1]] || match[1].replace(/_/g, " ").replace(/^./, function (c) { return c.toUpperCase(); });
}
