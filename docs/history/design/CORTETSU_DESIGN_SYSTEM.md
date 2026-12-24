# Cortetsu visual system

> Histórico desde el 2026-12-24. La única fuente de diseño vigente es [DESIGN.md](../../../DESIGN.md);
> donde este texto diga otra cosa, manda aquella.

Cortetsu uses a restrained iron-and-washi palette: `colorSumi` is the desktop
void, `colorTetsu` is the base surface, `colorWashi` is primary text, indigo
is the interaction accent, and vermillion is reserved for attention and danger.

## Surface rules

- Use `CortetsuSurface` for every owned card, popup and interactive container.
- Use `CortetsuPopupHost` for surfaces that need a scrim, focus, Escape and
  outside-click dismissal. A popup must not implement a second focus policy.
- Use `colorSurfaceGlass` for floating controls and
  `colorSurfaceGlassStrong` for tracks and nested controls.
- Keep scrim opacity at or below `scrimOpacity` unless the surface is modal.

## Component rules

`CortetsuButton`, `CortetsuToggle`, `CortetsuSlider`, `CortetsuListRow`,
`CortetsuChoiceCard`, `CortetsuActionTile`, `CortetsuActionRow`, `CortetsuTab` and
`CortetsuSectionHeader` define the shared interaction states. They expose
signals instead of reaching into services, so a popup can bind them to the
existing first-party backend without coupling presentation and capability.

Every interactive component has a disabled state, hover state, pressed state,
and a visible selected/active state where applicable. `CortetsuButton`,
`CortetsuListRow`, `CortetsuChoiceCard`, `CortetsuActionTile` and
`CortetsuActionRow` and `CortetsuTab` also opt into tab focus and activate with Enter, Return or
Space. `CortetsuActionTile` additionally supports a status-only mode through
`clickable: false`, preserving the same visual state contract without claiming
an unavailable backend action. `CortetsuActionRow` exposes danger and selected
states for confirm-before-destructive actions.
Popup hosts still own Escape and outside-click dismissal.

## Density and motion

The base grid is four pixels. Rows are 52 px, ordinary controls are 36 px, and
large surfaces use the 14/22 px radius pair. Motion is short and uses the
`easeOut`, `easeInOut` and `easeDrawer` bezier tokens; exits are shorter than
entries, presses scale painted content to `pressScale` (0.97) in 120 ms, and no
visual state depends on animation completing. `CortetsuDesign.reducedMotion`
(Settings > Appearance) zeroes every `motion*Ms` token. The full table is in
`DESIGN.md`; `scripts/verification/qml-design-lint.py` checks the rules.

## Typography and icon font contract

- UI text asks for `Rubik`. On systems where Rubik is not installed Qt uses
  its configured sans-serif fallback; this is intentional and is not reported
  as a falsely installed Rubik font.
- Icon ligatures require **Material Symbols Rounded**, not `ttf-material-icons`
  (that legacy package provides a different family). For Arch/CachyOS the
  official package is `ttf-material-symbols-variable` from **extra**.
- `packages/arch.toml` lists it as a required shell runtime dependency;
  Cortetsu never installs system packages automatically.

Verification (does not change the system):

```sh
pacman -Q ttf-material-symbols-variable fontconfig
fc-match --format='%{family[0]}\\n' 'Material Symbols Rounded'
fc-match --format='%{family[0]}\\n' Rubik
```

The first `fc-match` must return **Material Symbols Rounded**; any different
family is fallback and would turn icons like `wifi` into literal words.
The second reports the real text font used (Rubik or a fallback). GitHub Actions
installs the icon package and verifies the family before recording synthetic
visual screenshots; missing-font snapshots are not representative UI evidence.
