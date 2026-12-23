---
description: Pick a built-in theme (Ay, Ink, Graphite, Mono, System, Light, Dark, CLI, Christmas, Pop) or import an iTerm2 .itermcolors scheme to match your terminal. Use when changing how the popover, menu bar and Settings look.
---

# Themes

A theme sets the look of the popover, the menu bar label and the Settings window: backgrounds, text, accents, fonts and the default status colors.

## Quick start

Settings → **Appearance** → **Theme**, then click one. The change applies straight away.

## Built-in themes

| Theme | Look |
|---|---|
| **Ay** (default) | Warm near-black, white bars, orange when nearly gone |
| **Ink** | Blue-black with periwinkle bars |
| **Graphite** | Neutral greys with blue bars |
| **Mono** | Black and white, amber only when low |
| **System** | Follows macOS appearance: Light in light mode, Dark in dark mode |
| **Light** | Light variant of the glass look |
| **Dark** | Purple-pink glassmorphism |
| **CLI** | Monochrome terminal look with a monospaced font and green accents |
| **Christmas** | Festive colors, snowfall, and a snowflake menu bar icon |
| **Pop** | Cream dotted paper, thick ink outlines, hard shadows, candy-coloured status and chunky numbers |

**Ay is the theme for everyone who never picked one.** A theme you chose stays; if ay-bar no longer has it, you get Ay. Christmas no longer turns itself on in December; pick it like any other.

## Import a terminal theme

Match ay-bar to your terminal with any iTerm2 color scheme:

1. Get a `.itermcolors` file. You can export one from iTerm2 (Settings → Profiles → Colors → Color Presets… → Export), or download one of the 450+ schemes at [iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes/tree/master/schemes).
2. Settings → **Appearance** → **Import a terminal theme** → **Choose file**, and pick it.
3. The theme appears in the grid under the scheme's name. Click it to use it.

- Imported themes are saved in `~/.aybar/themes/` (one JSON file each) and come back after a restart.
- To remove one, use its **Remove** button under **Your own theme**. Built-in themes can't be removed.
- ay-bar keeps the parsed colors, not the file, and rebuilds the theme from them at every launch. So imported themes pick up improvements to the color mapping in later versions.

## Gotchas

- Only `.itermcolors` is supported. Other formats (Alacritty, Kitty, Windows Terminal) need converting first.
- An import fails with "Import failed: …" when the file isn't a property list, or is missing the background, the foreground, or any of the 16 ANSI colors.
- Importing a scheme with the same name as an earlier import replaces it.
- A theme only sets the *default* status colors. Custom status colors and High Contrast sit on top of every theme, imported ones included. See [status colors](../../quota/status-colors/README.md).

## See also

[Status colors](../../quota/status-colors/README.md) · [menu bar](../menu-bar/README.md) · [design.md](design.md) for contributors adding a theme
