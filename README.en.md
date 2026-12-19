# FX Thumb Browser for REAPER

[中文](README.md) | [English](README.en.md)

A dockable ReaImGui visual plug-in browser for REAPER. Replace memorizing plug-in names with thumbnail cards, and click a card to insert it on the selected track. When floating, the browser stays above the REAPER main window even when REAPER is maximized or in native full-screen; when docked in REAPER's Docker it follows the Docker layout.

> macOS top-most note: the source package ships a small native extension `native/reaper_fxthumb_window_arm64.dylib`. It adds the window to the current macOS full-screen Space (`NSWindowCollectionBehaviorCanJoinAllSpaces | FullScreenAuxiliary`) and uses a floating window level, so REAPER can enter native full-screen without pushing the browser to the desktop Space. `scripts/install.sh` copies the extension to REAPER's `UserPlugins/`; **restart REAPER after the first install or an extension update**. If the extension is not loaded, the script falls back to ReaImGui's normal top-most flag.

Environment: macOS Tahoe 26.7.3 / REAPER 7.86 / ReaImGui installed / js_ReaScriptAPI optional. Automatic capture is currently macOS-only; Windows and Linux can still browse, insert, filter, and paste thumbnails manually.

## Screenshots

![Main window](docs/screenshots/main.webp)

![Browser settings](docs/screenshots/settings.webp)

![Command dropdown](docs/screenshots/commands.webp)

## Installation

1. Copy the entire `FXThumbBrowser` folder to:
   `~/Library/Application Support/REAPER/Scripts/`
2. In REAPER: Actions → Show action list → New action → Load ReaScript…
3. Select `FXThumbBrowser.lua` and run it.
4. Optional: right-click the toolbar → Customize toolbar → Add… to add this action as a button.

On macOS, run `./scripts/install.sh` from the project folder to copy the script and native extension, then restart REAPER once.

## First Use

- The browser lists all installed plug-ins. Cards show the plug-in name, type, format, and vendor; thumbnails are shown when available.
- Search matches aliases, plug-in names, vendors, function types, and use cases. The × at the end of the search field clears the current query. The Favorites button, Vendor/Use filter dropdowns, and Format dropdown filter the grid.
- The fixed left sidebar filters by **Function type** (EQ / Compressor / Saturator / Distortion / Reverb / Delay, etc.), **Use case** (Guitar & Bass / Vocals / Mastering / Mixing, etc.), and **Vendor**, with counts. Sidebar sections collapse; the vendor list supports keyword search. The **View** menu in the filter bar switches grouping, sorting, and Browse/Manage mode. The Vendor dropdown supports direct selection and search.
- Quick access is collapsed by default; expanded it contains All Plugins / Recent / Frequent / Missing Thumbnail / Needs Category chips. The sidebar can be collapsed from its top-left button. Settings control skipped items (all/hide/only-show), Show merged hidden formats, and Auto-merge multiple formats of the same plug-in.
- When formats of the same plug-in are auto-merged, the representative format follows a fixed priority: `AU > AUi > VST3 > VST3i > VSTi > VST > CLAP > JS > Other`; ties keep scan order. Manual merge groups also use this rule, and hidden formats remain available through the card right-click menu's "Insert other formats".
- Two orthogonal dimensions: **Function type** describes what the plug-in does; **Use case** describes where it belongs. Names are matched by word-boundary and phrase rules covering vocal / vox / singer / de-esser, drum / kick / snare / percussion / 808/909, guitar / gtr / bass / amp / cab / pedal, synth / keys / keyboard / organ / hammond / rhodes / mellotron, piano / strings / brass, etc., including common abbreviations and ambiguities such as `Vox` as a brand vs. `vox` as vocals, and `organic` vs. `organ`. Name rules take priority over REAPER metadata and page text. Priority order: manual override > vendor-site structured category > local deterministic name rules (e.g., Waves product families, specific models/brands) > REAPER `reaper-fxtags.ini` (`[category]`) > online product title/description > fallback text keywords. One plug-in can match multiple function types and use cases.
- **Click a card** to insert on the selected track; if no track is selected, a new track is created automatically. Shift-click always inserts on a new track. Settings can change the insert target (Selected track / First track / New track every time). The small dot at the top-right toggles Favorites without inserting. Quarantined plug-ins remain visible but cards are dimmed with a red border and a "Quarantined" badge; insertion via click, Enter, or context menu is blocked. Use the card context menu to manually quarantine or unquarantine.
- **Multi-select and Manage mode**: switch to Manage from the top Mode dropdown, then click cards to select several for batch tags, adding to collections, merging/unmerging, and undo. Collections and tags appear as small colored dots at the bottom-right of a card's preview.
- **Right-click a card**:
  - Favorite / Unfavorite
  - Plug-in type / Use case: manually assign a function type or use case, or restore auto-detection
  - Online type / Use case detection: search the vendor site and product page to correct the classification
  - Recapture this card's thumbnail (opens a temporary track, loads the plug-in, screenshots it)
  - Paste image from clipboard (copy a screenshot first, then paste it here)
  - Clear thumbnail
  - Skip during batch capture
  - Set alias (your own mnemonic name)
  - Merge selected plug-ins / Unmerge
  - Insert on new track / Insert other formats (within a merge group)
  - Edit tags, add to / remove from collections
- **Keyboard**: `/` or `Ctrl+F` focuses search; arrow keys move grid focus; `Enter` inserts (or toggles selection in Manage mode); `Space` toggles favorite; `Ctrl+K` opens the command dropdown; `F5` refreshes the plug-in list; `Delete` clears multi-selection; `Ctrl+Z` undoes the last action. The command dropdown contains seven commands: refresh, reset filters, toggle mode, open settings, manage collections, undo, and clear selection. It is anchored under the top toolbar's command icon and closes on an outside click or `Esc`.
- **Data backup**: Settings can export/import favorites, aliases, overrides, usage stats, collections, tags, merges, and skip list. Import asks for confirmation and automatically restores the original data if writing fails. Search, aliases, tags, and collection names fully support Chinese and UTF-8; alias, tag, collection, and settings popups close on outside clicks or `Esc`.
- **Browser Settings**: the top-right vector gear button opens a non-modal settings popup with a vertical "General / Display / Data / Quarantine" navigation on the left and a bordered, scrollable content area on the right. Options use aligned equal-width grids; click outside or press `Esc` to close. The Quarantine tab lists crash-quarantined plug-ins from the capture log, built-in known-crash plug-ins (such as En-Space control), and manually quarantined plug-ins, each with an Unquarantine action. Data is written atomically; capture and online logs rotate after 1 MB. "Clear usage stats" is also undoable. To split an auto-merged group, turn off "Auto-merge multiple formats of the same plug-in" in Settings first; manual groups can be split from the card context menu.
- **Language**: General → Interface language switches immediately between 中文 and English. UI text, buttons, hints, settings, and the command dropdown update together. The choice is stored in ExtState `FXThumbBrowser / language` and restored on next launch.

## Type Corrections and Online Detection

- Manual type overrides have the highest priority and are saved in `data/kind_overrides.txt`; they survive restarts and refreshes. Different formats of the same plug-in share one manual type.
- Manual use-case overrides are saved in `data/use_case_overrides.txt` and are likewise shared across formats. Priority: manual > vendor structured categories > strong local name rules > REAPER metadata > online title/description > fallback keywords. Ordinary page text does not override strong local rules (for example, Ampeg models remain Amp/Cab and Waves families keep their official product names).
- "Online type / use-case detection" searches the vendor's website for product pages, preferring Shopify product JSON, Waves search JSON, Waves/FabFilter/Soundtoys search pages, vendor JSON-LD/category/description, and finally Bing. Results are cached in `data/online_kinds.txt` (currently cache v4; v3 and older expire automatically and need re-running).
- The toolbar's Online detection button sits beside the Capture dropdown and detects all plug-ins. While running the button becomes Stop online detection, and progress appears in the right status area. Results refresh filters and groups; same-named formats are updated together.
- Online detection only reads public vendor pages and does not upload plug-in data.

## Interface and Color

- The default theme is a content-first, near-black graphite dark system: the chrome recedes into neutral low-saturation colors and thumbnails plus type colors become the visual focus. Blue is the primary accent; green/red/amber are semantic states; favorites are gold; collections/tags use deterministic colored dots. Settings → Display → Interface skin switches among six themes: Default, Liquid Glass · Light, Liquid Glass · Dark, Hardware · Warm Grey Panel, Hardware · Dark Rack, and Classic Pro Tools. Skins change colors, radii, borders, and decorative layers without moving controls or changing interactions (Classic Pro Tools is slightly more compact but keeps the grid, sidebar width, and card layout constrained).
- Layout is **left category sidebar + fixed top area + scrollable grid below**. The sidebar has a fixed title, quick chips, and scrollable Function type / Use case / searchable Vendor groups; group headers stick to the top and stay clickable while scrolling. The top row has the brand title, search, count, favorites, and vector-drawn Settings/Command icons (no font glyph dependency). The second row has Format / Vendor / Use filters, the View menu, and Reset, with the Capture dropdown, online button, and Refresh on the right. Card-level recapture and clipboard paste live only in the card context menu. Status messages appear only under the toolbar when present. The top and left stay visible while scrolling. All toolbar controls share one height and baseline; the grid uses equal-width cards and manual row layout instead of ImGui tables, equal horizontal margins, and the last column is not clipped.
- Card thumbnails are shown at their original aspect ratio (contain), centered, never cropped or stretched, and not upscaled whenever possible. Cards use a consistent radius, 1 px border, a top-left type badge, and a 2 px blue hover outline. After about 0.3 s of hover, a detail card opens (full name, aligned type badge and format/vendor, proportional preview, and click hints). When a card title or detail title overflows, hovering the card or title scrolls it back and forth, returning to the start when the pointer leaves; the detail card disappears when the pointer leaves. Spacing follows a 4 pt grid.
- All skins share one interaction-feedback token set: hover, pressed, selected, keyboard focus, menu item, and scrollbar each have distinct colors. Sidebar rows/groups, cards, toolbar buttons, menu items, and scrollbars switch to a darker or more saturated pressed background and outline when pressed, then restore on release without changing layout or positions.
- Type scale has six levels: micro / small / normal / bold / title / hero. Default font is macOS Hiragino Sans GB; Settings can switch 90% / 100% / 115% font scale. Skins add restrained motion: Liquid Glass has slow low-contrast ambient light and card-edge hover highlights, Hardware has gentle LED breathing, and Classic Pro Tools has no ambient animation, keeping bevels and static rack texture. Skin choice is stored in ExtState `FXThumbBrowser / ui_skin`. If font rendering is abnormal, set ExtState `FXThumbBrowser / custom_font` to `0` and restart the script.
- Design references: Apple HIG (dark, not pure black; reduced fatigue), Material 3 / Fluent (shared tokens and semantic colors), Spotify's content-first dark UI, Plugin Dex grid browsing, and 4 pt grid / type scale / contrast / component-state methods.

## Performance and Text Safety

- All text is UTF-8 validated and invalid bytes are replaced before reaching ImGui. Measurement, truncation, and title marquee operate on whole code points, so Chinese text and unusual search results are not split by byte.
- Text width, `fit_text` results, type badge sizes, image sizes, and missing-image state are cached. Caches include font, scale, skin, or data-version context and invalidate on font changes.
- The card grid draws only rows near the current viewport instead of creating widgets for every plug-in. Focus movement still scrolls to the target row. Search input has 120 ms debounce and samples input time only when no rescan/filter task is pending, avoiding long-list rebuild stutter on every keystroke.
- Marquee and card text use clip rects instead of rebuilding strings every frame; clipping is enabled only when `ImGui_DrawList_PushClipRect` exists, otherwise it falls back to static truncation.

## Permissions (macOS)

Capture uses system capabilities. On first use, grant REAPER:

- System Settings → Privacy & Security → **Screen Recording**: enable REAPER.
- System Settings → Privacy & Security → **Accessibility**: enable REAPER (used to read floating FX window bounds).
- If `js_ReaScriptAPI` (ReaPack) is installed, the script prefers it for window rectangles, so Accessibility permission is optional.

## Data Locations

All data lives under `~/Library/Application Support/REAPER/Scripts/FXThumbBrowser/`:

- `thumbs/`: generated PNG thumbnails
- `data/favorites.txt`: favorites
- `data/aliases.txt`: aliases, `ident<TAB>alias`
- `data/skip.txt`: batch-capture skip list
- `data/kind_overrides.txt`: manual function types
- `data/use_case_overrides.txt`: manual use cases
- `data/online_kinds.txt`: online detection cache (v4, including type, use case, source, URL, confidence; v3 and older plus low-confidence results are not used directly and need re-running)
- `data/overrides.txt`: manual thumbnail paths
- `data/external_dirs.txt`: external thumbnail search folders; defaults include REAPER / ReaPrettyBrowser thumbnail folders and Steinberg snapshot folders. Settings can rebuild the external index or import thumbnails by plug-in name without overwriting local ones
- `data/batch_progress.txt`: batch capture checkpoint
- `data/recapture_requested.txt`: one-shot upgrade marker; when present, the next load automatically recaptures existing thumbnails after playback stops, then deletes the file
- `data/window_debug.log`: window collapse/expand and size restore diagnostics
- `data/capture_debug.log`: thumbnail capture diagnostics
- `data/capture_attempt.log`: record written before loading a plug-in during capture (used to identify crash culprits)
- `data/crash_quarantine.txt`: crash quarantine list (plug-ins that exit REAPER during loading with a reason; users can also manually quarantine from a card context menu, with reasons starting with "Manual quarantine"). Built-in known-crash plug-ins (En-Space control, L-ISA Group/Source Control) also appear in Settings → Quarantine and can be removed, recorded in `data/crash_builtin_off.txt`
- `data/window_lookup.js`, `data/image_check.js`: runtime helpers for window lookup and screenshot validation

REAPER ExtState stores search text, format filter, type filter, vendor filter, grouping, column count, dock ID, and UI skin/language/font scale. Phase 2 data files: `data/usage.tsv` (recent/frequent usage), `data/collections.tsv` (collections), `data/tags.tsv` (tags), `data/merges.tsv` (manual merge groups). All are covered by Settings → Data backup / import-export.

## Batch Capture

Choose "Batch capture missing thumbnails" from the Capture dropdown. The script loads plug-ins one by one on a temporary track, opens the floating window, screenshots it, scales it to at most 960 px, saves a PNG, then removes the temporary track and restores the original selection. Capture runs as a background task so the UI stays responsive. While capturing, the main button changes to Pause capture and a Skip current control appears. Screenshots target the individual FX window (not other desktop windows), wait for readiness and stability, and validate the image before writing; black, blank, or too-small results retry automatically. Failed recaptures keep the old thumbnail; successful ones refresh the card immediately. Existing thumbnails can be recaptured at the new resolution from the Capture dropdown (skipped plug-ins are excluded).

- Use an idle project if possible; the script refuses to start while playback/recording is active.
- After interruption, choose Resume capture in the Capture dropdown to continue from `batch_progress.txt`. If loading a plug-in crashes REAPER, the next script startup adds it to crash quarantine and continues from the checkpoint to avoid repeated crashes (for example, En-Space control aborts in VST3 `createInstance`; L-ISA Group/Source Control and the VST2 version of TBTECH Cenozoix Compressor are also on the built-in isolation list; Cenozoix VST3 is unaffected). Crash quarantine (automatic, built-in, manual) is managed separately from ordinary skipping. View reasons and unquarantine in Settings → Quarantine. A leftover `__FXThumb` temporary track is cleaned up on the next launch.
- For plug-ins that cannot be captured or crash REAPER, add them to the skip list from the card context menu.

## Known Limitations

- This is a standalone dockable panel and does not modify REAPER's native FX browser.
- AUv3, bridged, or GPU-rendered interfaces may capture as black; use "Paste image from clipboard" as a fallback.
- Function type / use case / vendor classification depends on `reaper-fxtags.ini`, vendor structured data, and page text; unlabeled and unrecognized plug-ins can still fall back to Other or an empty use case.
- Online detection depends on vendor page structure; site changes, offline networks, or unsupported vendors fall back to keyword results, and manual type/use-case overrides remain available from the card context menu.
- On macOS, capture prefers native window APIs + `screencapture` when `js_ReaScriptAPI` is installed; window lookup and screenshot validation use the built-in JXA/AppKit (which writes `data/window_lookup.js` and `data/image_check.js` on first run).
- Automatic screenshots, AppleScript window positioning, and clipboard image reading are macOS-only; platform capabilities are centralized in `fxthumb_platform.lua`. Other platforms can still run the UI and fall back to manual thumbnails.

## Development and Tests

- All modules live in `modules/`; tests live in `tests/`. From the project root, `./tests/run_all.sh` runs the full regression suite.
- `scripts/install.sh` syncs project files to REAPER's `Scripts/FXThumbBrowser`; `scripts/check_install.sh` verifies the installed copy.
- Main modules: `FXThumbBrowser.lua` (entry), `fxthumb_i18n` (Chinese/English UI dictionary and display wrappers), `fxthumb_text` (UTF-8 validation, measurement, truncation), `fxthumb_ui` (main UI, popups, context menus), `fxthumb_ui_common` (shared ImGui widgets and text measurement), `fxthumb_ui_sidebar` (sidebar and quick filters), `fxthumb_ui_toolbar` (title/filter/action bars), `fxthumb_ui_grid` (cards, grid, hover preview), `fxthumb_shortcuts` (keyboard), `fxthumb_window` (window state), `fxthumb_layout` / `fxthumb_theme` / `fxthumb_skin_palettes` / `fxthumb_skin` (layout, theme, skin palettes, decoration), `fxthumb_catalog` / `fxthumb_catalog_overrides` / `fxthumb_catalog_cache` (scanning, overrides, online cache), `fxthumb_view` (filtered view), `fxthumb_capture` / `fxthumb_online` / `fxthumb_tasklock` (background tasks), `fxthumb_platform` (platform/command adapter), `fxthumb_import` (external thumbnail import), `fxthumb_collections` / `fxthumb_tags` / `fxthumb_merges` / `fxthumb_dataio` / `fxthumb_usage` (data models).
- Repository: https://github.com/HUnDunRunRun/FXThumbBrowser
- Tests: `./tests/run_all.sh`; install and verification: `./scripts/install.sh`, `./scripts/check_install.sh`.
