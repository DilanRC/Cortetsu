import QtQuick
import "../components" as Native

// One shared surface implementation. Callers whose last directory import
// is modules/ resolve this name here; colours, per-screen
// transparency and the focus ring come from the canonical owner.
Native.CortetsuSurface {}
