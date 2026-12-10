# TravelMate icon design

TravelMate uses **Altered Icons — Chubby line** consistently for its own interface
icons. Navigation, Home categories/search, forms, place actions, trip controls,
profile, Settings, placeholders, and the welcome guide share this family.

57 SVG assets are bundled locally: 40 original Altered Icons and 17 TravelMate
additions for symbols missing upstream, including mountains, waterfalls, hotels,
beaches, routes and phone. The additions follow the same 24×24 grid, 1.5px stroke,
round caps and joins. They are identified separately in `sources.json` and are
not represented as upstream artwork.

The upstream repository is pinned to
`95749c12f460284501a97b9b7647fbd8283a6927`:
https://github.com/dot-alter/Altered-Icons

## Rendering and theme

- `lib/core/widgets/app_icons.dart` provides the shared icon names and asset paths.
- `lib/core/widgets/app_icon.dart` renders them through `flutter_svg` 2.5.0,
  inheriting size, color, and disabled opacity from `IconTheme`. Decorative SVGs
  are excluded from semantics; explicit labels and button tooltips are retained.
- Directional back/forward icons mirror in right-to-left layouts.
- `lib/core/theme/app_theme.dart` supplies light/dark colors, framework back/close
  icon builders, and rounded checkbox outlines. Dropdowns, expansion arrows and
  date/time entry-mode buttons use the same icon family.

Operating-system UI and Google account-selection dialogs retain their platform
appearance. Flutter's built-in calendar/time controls keep internal symbols that
have no supported override; app-provided controls use the SVG family. No Flutter
SDK files or platform components are patched.

## Source and license

`config/altered-icons.json` maps app meanings to asset names.
`assets/icons/altered/sources.json` records the source of each SVG. Original
geometry is preserved and tinted at render time. The upstream ISC license and
notice are bundled in `assets/icons/altered/`; the license is also registered for
Flutter's About → View licenses page.

To regenerate assets or deliberately update the source revision:

```powershell
& .\.tools\node-v22.23.5-win-x64\node.exe scripts/create-travel-icons.cjs
& .\.tools\node-v22.23.5-win-x64\node.exe scripts/sync-altered-icons.cjs
dart format lib/core/widgets/app_icons.dart
flutter test --no-pub test/app_icons_test.dart
```

The renderer tests decode all 57 assets, verify actual painted pixels at small
sizes in light/dark palettes, check inherited colors/opacity/semantics, and verify
RTL back arrows. A review sheet is written to `build/altered-icons-preview.png`.
All 62 Flutter tests, analysis, and the Android debug APK build passed.
