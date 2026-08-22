# Verse of the Day

An [Omarchy](https://omarchy.org) bar widget that shows today’s Bible verse.

Click the book icon (or press your hotkey) to read the full passage. Defaults to **ESV**; you can cycle to NIV or KJV from the panel or keyboard.

![preview](preview.png)

## Install

```bash
omarchy plugin add https://github.com/BobbyBrooksATX/omarchy-verse-of-day.git --enable
```

The widget lands in the **left** section by default (between the Omarchy menu and workspaces). Move it with:

```bash
omarchy bar move bobby.verse-of-day --section left --after omarchy.menu
```

## Hotkey (optional)

Install does **not** claim a hotkey. Super+B is free on stock Omarchy (browser is Super+Shift+B), so it’s a nice personal bind if you want one:

```lua
-- ~/.config/hypr/bindings.lua
o.bind("SUPER + B", "Verse of the Day", "omarchy-shell shell toggle bobby.verse-of-day")
```

Pick any unused combo if you already use Super+B.

## Use

### Keyboard (panel open)

| Shortcut | What it does |
|----------|----------------|
| Super+B (if bound) | Open or close the panel |
| Ctrl+C | Copy verse + reference |
| Ctrl+V | Cycle version: ESV → NIV → KJV → ESV |
| Ctrl+O | Open on Bible.com |
| Ctrl+R | Force refresh |
| Escape | Close |

### Mouse / trackpad (bar icon)

| Action | What it does |
|--------|----------------|
| Left click | Open or close the panel |
| Right click | Copy verse + reference |
| Middle click | Force refresh |

In the open panel, the version button (labeled ESV / NIV / KJV) does the same cycle as Ctrl+V. Your choice is remembered in `~/.local/state/omarchy-votd/prefs.json`.

## How it works

1. Today’s **reference** comes from [OurManna](https://www.ourmanna.com/).
2. The **text** is loaded in your preferred version from [Midvash](https://api.midvash.com/) (ESV, NIV, or KJV).
3. Results are cached under `~/.cache/omarchy-votd/` for that day + version.

## Remove

```bash
omarchy plugin remove bobby.verse-of-day
```

## Requirements

Omarchy with `omarchy-shell`, `curl`, and `wl-copy` (already on a normal Omarchy install).

## License

MIT

## Credits

Daily verse selection provided by [OurManna](https://www.ourmanna.com/). Translation text via [Midvash](https://api.midvash.com/). Not affiliated with YouVersion or Life.Church.

Inspired by [DHH](https://x.com/dhh) & [NetworkChuck](https://x.com/NetworkChuck).
