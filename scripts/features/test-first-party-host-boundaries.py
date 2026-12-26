#!/usr/bin/env python3
"""Guard the import boundary of Cortetsu's visible overlay hosts."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HOSTS = {
    "LauncherHost.qml": ("../components/containers", "../services", "."),
    "DashboardHost.qml": ("../components", "../components/containers", "../services", "."),
    "SessionHost.qml": ("../components", "../components/containers", ".", "session"),
    "RetainedSurfacesHost.qml": (
        "../components",
        "../components/containers",
        ".",
        "overview",
        "clipboard",
        "display",
        "claude",
        "calendar",
    ),
}

for name in ("SettingsHost.qml", "SurfaceWindowsHost.qml"):
    source = (ROOT / "cortetsu/modules" / name).read_text(encoding="utf-8")
    assert "FloatingWindow" in source, name
    for foreign in ("PanelWindow", "import qs.", "import Caelestia"):
        assert foreign not in source, f"{name}: {foreign}"

for name, imports in HOSTS.items():
    path = ROOT / "cortetsu/modules" / name
    source = path.read_text(encoding="utf-8")
    assert "import qs." not in source, f"{name} reintroduced a compatibility import"
    assert "import Caelestia" not in source, f"{name} imports legacy ownership"
    for directory in imports:
        assert f'import "{directory}"' in source, f"{name} missing relative boundary {directory}"
    for marker in ("Variants {", "model: CortetsuScreens.screens", "WlrLayer.Overlay"):
        assert marker in source, f"{name} lost monitor-local overlay ownership: {marker}"

print(f"PASS: {len(HOSTS)} layer hosts and the FloatingWindow hosts use explicit Cortetsu boundaries")
