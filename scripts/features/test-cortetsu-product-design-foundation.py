from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
design = (ROOT / "cortetsu/theme/CortetsuDesignDefaults.js").read_text(encoding="utf-8")
brand = ROOT / "cortetsu/assets/branding/cortetsu-mark-ascended.svg"
doc = (ROOT / "DESIGN.md").read_text(encoding="utf-8")

assert brand.is_file(), "Cortetsu mark is missing"
svg = brand.read_text(encoding="utf-8")
assert "data:image/png;base64" in svg
assert "Evolving Mark" in svg and "Ascended" in svg
assert "Caelestia" not in svg
for name, value in (("spacingUnit", 4), ("spacingCompact", 8), ("spacingStandard", 12),
                    ("spacingComfortable", 16), ("spacingSpacious", 24), ("spacingSection", 32),
                    ("radiusSmall", 8), ("radiusMedium", 12), ("radiusLarge", 20), ("radiusSurface", 28),
                    ("controlHeightPrimary", 40), ("motionFastMs", 120),
                    ("motionStandardMs", 180), ("motionDeliberateMs", 240)):
    assert re.search(rf"var {name} = {value}(?:\D|$)", design), f"missing design token {name}={value}"
assert re.search(r"var bottomHubHeight = 66(?:\D|$)", design), "missing BottomHub clearance token"
# One design source: DESIGN.md quotes the compiled palette and no other design
# document lives outside docs/history.
for token, name in (("sumi", "colorSumi"), ("tetsu", "colorTetsu"), ("washi", "colorWashi"), ("muted", "colorMuted"),
                    ("on-surface-muted", "colorOnSurfaceMuted"), ("indigo", "colorIndigo"), ("vermillion", "colorVermillion")):
    value = re.search(rf'var {name} = "(#[0-9A-Fa-f]{{6}})"', design).group(1)
    assert f'{token}: "{value}"' in doc, f"DESIGN.md says another {token}; ui.toml compiles to {value}"
strays = [p.name for p in (ROOT / "docs").glob("*DESIGN*.md")]
assert not strays, f"a second design document: {strays}"
print("PASS: Cortetsu product foundation defines brand mark, tokens, motion, and design record")
