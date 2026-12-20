# Plan: Templates section with themes across kinds

Decided by the owner 2026-12-18: one **Templates** home for ready-made content, organised by **theme**
(Everyday, Birthday, Christmas…) and by **kind** (Text Cards, Camera Frames, Backgrounds), on the Mac
(sidebar) and on iPhone / iPad. Art comes from an outside agent (brief:
`docs/briefs/2026-12-18-camera-frame-bundles-brief.md`).

Phase 1 was built 2026-12-18 on branch `claude/templates-section` (owner's go-ahead, every theme free,
frame limit 60). Real frame art arrived the same day and is built in: Everyday Gradient, Everyday Minimal, Everyday Paper, Birthday and Live (38 frames). Backgrounds are still placeholders; none were delivered. Phases 2–4 are not built.

## What exists today (checked in the code, 2026-12-18)

- **Text cards.** Both apps have the same template list (`OverlayCardTemplate.all`) with category chips
  (Connectivity, Event, Social, Info, Lower Thirds, Scoring). iPhone: Show + → "Template…" opens
  `TemplatePickerView`. Mac: `TextOverlayTemplatePickerView`. Cards sync between the apps.
- **Camera frames.** iPhone: see-through PNGs the person imports, separate lists for Landscape and
  Vertical, at most 20 per list (`CameraFrameStore.maxFrameCount`), drawn fitted over the camera.
  Mac: a frame is a Library picture marked as a frame (`CameraFrameLibraryStore`). The two lists sync
  through iCloud by frame id.
- **Backgrounds.** iPhone: one Background still, with eight colour presets that draw a 1920×1080
  picture (`BackgroundColorPreset`). Mac: the same eight presets, per presentation, not synced.
- **Mac sidebar.** Today it holds Music / Soundboard and Connect. An older "Templates" destination
  ("Lower thirds, titles, and overlays") is retired but still named in `SidebarPanelTab`.
- There is no catalog of ready-made art, no themes, and no way to download content.

## How it should work

- **Templates is a shelf, never a switcher.** Choosing something adds it to your own things: a frame
  goes into your camera frames, a background becomes available as the Show's Background, a text card
  is added to the open Show. Nothing goes on the TV from the Templates screen.
- **Two ways to browse:** theme chips along the top (All, Everyday, Birthday, Easter…) and a kind
  filter (All, Text Cards, Frames, Backgrounds). A theme page shows its whole kit together.
- **Frames add both shapes.** Adding a frame adds its Landscape and its Vertical file, each to its own
  list, so it is there whichever Display Mode the Show uses.
- **Added frames are ordinary frames** afterwards: they can be renamed, saved as a Camera Preset,
  deleted, and they sync to the other device like an imported frame.
- **Themed text cards need no art.** A theme supplies colours and a font choice (a "look") for the
  existing card kinds, so a Christmas lower third is the normal lower third in the theme's colours.
- **Same words on both apps:** Templates, Text Cards, Camera Frames, Backgrounds, and the theme names.

## The catalog

One small list file describes every theme: its name, cover picture, and items (kind, name, files,
shape, whether it has words). Both apps read the same file.

- **Everyday ships inside the app**, so Templates is never empty and works with no internet.
- **Other themes download on first open** from the owner's own hosting (Cloudflare, e.g. under
  eclipseapp.com), then stay on the device. This keeps the app small and lets a new theme (say,
  Easter) appear without an App Store update.
- Art only ever comes from that one address; the apps never load catalog art from anywhere else.

## Phases

1. **iPhone: Templates with kinds, Everyday built in.**
   Catalog format + the built-in Everyday theme; the Template picker gains the kind filter and theme
   chips; "Add" for frames (both shapes) and backgrounds; raise the 20-frame limit (suggest 60 per
   shape) so packs fit. Templates is also reachable from the camera's frame picker ("More Frames…").
   Tests for the catalog and add rules; checked in the simulator.
2. **Downloaded themes.**
   Host the catalog and art; download, keep and show progress; offline and failed-download states;
   a theme can be removed to free space (frames already added stay).
3. **Mac: Templates in the sidebar.**
   Bring back the Templates destination in the Mac sidebar reading the same catalog: text cards as
   today, plus Frames (added to the Mac's frame list) and Backgrounds (applied to the presentation).
   Lives in the eclipsepro repo; needs its own look at how the sidebar is laid out today.
4. **Themed text cards and a seasonal row.**
   Theme looks for text cards on both apps; a "Featured" row that puts the theme in season first
   (Christmas in December, Graduation in May).

Phases 1 and 2 are iPhone only and do not need a matching Mac or Apple TV release: added frames reach
the Mac and the TV the way imported frames already do.

## Owner's decisions still open

- **Free or paid?** Phase 1 was approved with every theme free. Paid packs would add a store step to phase 2.
- **Where the art is hosted** (suggest a Cloudflare bucket under eclipseapp.com).
- **Order after phase 1:** downloads first (more themes on iPhone) or Mac first (same shelf on both).

## Not in this plan

Countdown looks, slideshow styles, people sharing their own templates, and Apple TV changes.
