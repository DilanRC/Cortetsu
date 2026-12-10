import QtQuick
import "../components" as Native

// One shared text implementation. Callers whose last directory import
// is modules/ resolve this name here; plain-text rendering,
// role scaling and colour come from the canonical owner.
Native.CortetsuText {}
