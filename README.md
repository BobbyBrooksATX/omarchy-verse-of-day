# Verse of the Day

An [Omarchy](https://omarchy.org) bar widget that shows today’s Bible verse.

Click the book icon (or press your hotkey) to read the full passage. Right-click copies it. Middle-click refreshes.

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

| Action | What it does |
|--------|----------------|
| Left click / Super+B | Open or close the panel |
| Right click | Copy verse + reference |
| Middle click | Force refresh |
| Ctrl+C in panel | Copy |
| Ctrl+O in panel | Open on Bible.com |
| Ctrl+R in panel | Refresh |
| Escape | Close |

The verse is fetched once per day from [OurManna](https://www.ourmanna.com/) (NIV) and cached under `~/.cache/omarchy-votd/`. Offline, yesterday’s cache is not reused across days; open the panel when online to refill.

## Remove

```bash
omarchy plugin remove bobby.verse-of-day
```

## Requirements

Omarchy with `omarchy-shell`, `curl`, and `wl-copy` (already on a normal Omarchy install).

## License

MIT

## Credits

Daily verse selection provided by [OurManna](https://www.ourmanna.com/). Not affiliated with YouVersion or Life.Church.
