.pragma library

// One table for every wallpaper type, built once for the whole shell:
// SUPER+W's library and Descubrir (and the cards in both) read it through
// the same relative URL ("WallpaperKind.js"), so there is a single instance.
// Labels are Spanish literals: a JS library has no qsTr, and the app ships
// in Spanish only. "Web" and "Anime"-style proper names stay untranslated.
var kinds = {
    image: { label: "Imagen", icon: "image" },
    scene: { label: "Escena", icon: "layers" },
    video: { label: "Vídeo", icon: "movie" },
    web: { label: "Web", icon: "language" },
    application: { label: "Aplicación", icon: "apps" },
    preset: { label: "Preajuste", icon: "tune" }
};
var other = { label: "Otro", icon: "help" };

function info(type) {
    return kinds[type] ?? other;
}
