# Verse of the Day

An [Omarchy](https://omarchy.org) bar widget that shows today’s Bible verse.

Click the cross icon on the bar (or press your hotkey) to read the full passage. Defaults to **ESV**; cycle to NIV or KJV from the panel or keyboard.

The daily *reference* follows the [YouVersion](https://www.youversion.com/) / Bible App Verse of the Day calendar (so it matches what you see in the app). Verse *text* is loaded separately in your chosen translation.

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

1. Today’s **reference** comes from YouVersion’s public Verse of the Day calendar (day-of-year → USFM refs). This plugin is **not** affiliated with YouVersion or Life.Church; that calendar endpoint is unofficial and could change.
2. The **text** is loaded in your preferred version from [Midvash](https://api.midvash.com/) (ESV, NIV, or KJV). We do not pull copyrighted Bible text from YouVersion.
3. Results are cached under `~/.cache/omarchy-votd/` for that day + version.

## Remove

```bash
omarchy plugin remove bobby.verse-of-day
```

## Requirements

Omarchy with `omarchy-shell`, `curl`, `python3`, and `wl-copy` (already on a normal Omarchy install). Network access to `nodejs.bible.com` (calendar) and `api.midvash.com` (text).

## License

MIT

## Credits

Verse of the Day calendar courtesy of [YouVersion](https://www.youversion.com/) / [Bible.com](https://www.bible.com/). Translation text via [Midvash](https://api.midvash.com/). Not affiliated with YouVersion, Life.Church, or YouVersion’s Bible App.

Inspired by [DHH](https://x.com/dhh) & [NetworkChuck](https://x.com/NetworkChuck).

## Hardening

- Remote fetches use `curl --max-time` / `--max-filesize` plus `head -c` so `StdioCollector` cannot buffer unbounded bodies (64 KiB YouVersion calendar, 16 KiB Midvash). Both URLs are passed as `$1`, not concatenated into the shell string.
- Prefs/cache directories (`~/.local/state/omarchy-votd`, `~/.cache/omarchy-votd`) are created or verified as real directories (not symlinks), owned by the current user, mode `0700`. A symlink or foreign-owned path is refused.
- Writes are no-follow atomic regular-file replaces (temp in the verified dir, then rename). A destination that is a symlink or not a regular file is left alone. Resulting files are mode `0600`.
- Reads are size-capped, no-follow, nonblocking, and regular-file only (`O_NOFOLLOW | O_NONBLOCK`). A planted FIFO cannot hang `open()` before `fstat`. Oversize is judged on that same fd (`fstat` size, then read `max + 1` and fail closed). They do not follow a planted symlink with `test -f` / `wc` / `head`.
- Cache/prefs JSON is passed to `votd-io.py` as an argv argument — never spliced into `bash -c`.
- Prefs/cache are not loaded via `FileView.text()`; FileView only watches for changes (`preload: false`).
- Verse/reference text is sanitized and shown with `textFormat: Text.PlainText` so API content cannot hit QML AutoText/HTML sinks. The bar tooltip strips `&<>` so a reference is not treated as rich text.
