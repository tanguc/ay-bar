# Themes — design

> Applies [the design](../../../architecture/ARCHITECTURE.md) to how ay-bar
> looks. Users: [README.md](README.md). The code is the reference for every
> property: `Sources/App/Theme/AppThemeProvider.swift`.

## The shape

- **A theme is a value**, one type implementing `AppThemeProvider`: its colours,
  gradients, corner radii, fonts and default status colours. It registers once
  in `ThemeRegistry.registerBuiltInThemes()`; nothing else lists themes.
- **Views ask the theme, never which theme.** A view reads
  `@Environment(\.appTheme)` and uses its properties — card backgrounds are
  `theme.cardGradient` and `theme.glassBorder`. A view that checks for the CLI
  or Christmas theme is the old system and is replaced, not extended.
- **A new property gets a default** in the protocol extension (`cardBorderWidth`
  is `1`, `cardShadow` is none), so adding one never edits every theme.
- **A block theme is a palette** (`BlockTheme+Presets.swift`): Ay, Ink, Graphite
  and Mono share one type and differ in colours only. A new one is one more
  `Palette` in `BlockTheme.all`.
- **A status has a colour to fill and one to write.** `barColor(for:)` and
  `statusColor(for:)` fill bars and dots; `statusWords(for:)` is for text. Light
  and Christmas give their own, outlined themes write in ink, and a test keeps
  each at 4.4 to 1 or more on its cards.
- **Shared colours live in `BaseTheme`**; a theme takes them by name instead of
  repeating the values.
- **What a theme says and draws is the theme's too**, never a branch on its id:
  whether controls are round or square (`controlCornerRadius`, drawn through
  `controlShape`), the text on an accent fill (`textOnAccent`) and a badge's
  corners (`badgeCornerRadius`). A wrapper such as `StatusColorOverridingTheme`
  forwards every one, or the person's own status colours would quietly drop them.
- **An outlined theme** (`cardBorderWidth` above 1: Pop) prints
  paper cards, inked pills and outlined big numbers — percentages and money
  alike (#499), and badges as round as its pills (`pillCornerRadius`). A
  bundled font is registered through `BundledFont`.
- **Views set text through `theme.font(size:weight:)`**, never
  `.system(…, design: theme.fontDesign)`, so digits line up everywhere.
- **A stored theme that is gone becomes Ay** at the next start
  (`AppSettings.applyDefaultTheme`). An imported one is kept: its file may be
  back later.

## Updates while a window is visible

`WindowFrameTicker` owns periodic view updates: it advances only while the
hosting window is visible and the caller has not paused it. In the popover it
also follows the presentation flag; the notch and Settings use their own
window's visibility. Closing a window with `orderOut` does not reliably call SwiftUI's
`onDisappear`, so the ticker observes the actual window as well. Reopening
starts the clock again with the current time.

Snowfall, loading and sync indicators, shimmer and live time labels use this
clock. Sync indicators pause when syncing ends;
the loading, pulse and shimmer animations also pause with
Reduce Motion. No domain state or provider refresh depends on this clock.

## Imported terminal themes

An `.itermcolors` file becomes a theme in four steps, each its own piece:

| Step | Rule | Piece |
|---|---|---|
| parse | 16 ANSI colours plus background and foreground, or the import fails | `ITermColorsParser` → `TerminalColorScheme` |
| map | red → critical, green → healthy, yellow → warning, cyan and blue → the accents; cards and glass are derived from the background; text tiers from the foreground | `TerminalThemeGenerator` |
| keep | the parsed colours, not the file, as JSON in `~/.aybar/themes/` | `ImportedThemeStore` |
| load | regenerated and registered at every launch, so a better mapping reaches old imports | `ThemeRegistry` |

Another terminal format is one more parser that produces a
`TerminalColorScheme`; the mapping and the theme don't change.

Status colours a person chooses sit on top of every theme:
[status colors design](../../quota/status-colors/design.md).
