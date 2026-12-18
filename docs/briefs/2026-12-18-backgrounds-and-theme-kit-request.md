# Follow-up request: backgrounds, covers and palettes for the five delivered themes

The camera frames you delivered are in the app and passed every check (right size, truly
transparent, clear middle). Thank you. This request is for the parts of each theme kit that
were in the original brief but did not arrive, plus two missing Birthday frames.

Please make **Everyday Gradient first and stop for review** before doing the other four.

## Themes to cover

Use the same folder names as before, and add the new files into each folder:

| Folder | Look to match |
|---|---|
| `everyday-gradient` | the blue to pink gradient of its frames |
| `everyday-minimal` | thin lines, lots of quiet space, near-neutral colours |
| `everyday-paper` | cream torn paper and tape |
| `birthday` | balloons, confetti, bunting on navy and warm brights |
| `live` | red and charcoal broadcast look |

Each theme's backgrounds must clearly belong with that theme's frames: same colours, same
texture, same mood.

## 1. Backgrounds (3 per theme, each in 2 shapes = 6 files per theme)

A background fills the whole TV when nothing else is showing (before a service, between
items) and sometimes sits behind a text card. It is seen across a room, often a dark one.

Three per theme:

- **Calm**: the lightest and quietest. Soft, low contrast.
- **Rich**: the theme's colours at full strength.
- **Dark**: mostly dark, suited to a dim room or a stage. Never pure black.

Rules:

- Sizes: **1920 × 1080** (landscape) and **1080 × 1920** (vertical). Design the vertical one
  properly; do not rotate or stretch the landscape one.
- **Fully opaque.** No transparency anywhere.
- **No words, no logos, no people, no faces.** (For `live`, no "LIVE" text either.)
- Keep the **middle 60% calm and even** so text placed on top stays readable. Decoration
  belongs toward the edges and corners.
- No pure white (#FFFFFF) areas larger than small details; it glares in a dark room.
- Smooth gradients must not show stripes (banding). Add a very light grain if needed.
- Nothing important within 5% of any edge (some TVs crop the edges).
- Format: **JPG**, sRGB, high quality, each file under about 700 KB.

File names:

```
<folder>_bg_calm_landscape.jpg     <folder>_bg_calm_vertical.jpg
<folder>_bg_rich_landscape.jpg     <folder>_bg_rich_vertical.jpg
<folder>_bg_dark_landscape.jpg     <folder>_bg_dark_vertical.jpg
```

Example: `birthday_bg_rich_vertical.jpg`.

## 2. Cover picture (1 per theme)

A small picture that represents the theme in a list.

- **1200 × 675**, JPG, opaque.
- Show the theme at a glance: its colours and one or two of its signature decorations.
- The theme's name may appear once, large and readable. No other words.
- File name: `<folder>_cover.jpg`

## 3. Palette (1 per theme)

A file named `palette.json` in each folder, with the colours actually used in that theme's
frames, as hex values:

```json
{
  "theme": "birthday",
  "background": "#1B2340",
  "accent": "#FF5E7A",
  "accent2": "#2EC4B6",
  "text": "#FFFFFF",
  "textOnAccent": "#1B2340",
  "fontStyle": "rounded"
}
```

- `background`: the colour a text card's panel should use.
- `accent`, `accent2`: the two strongest theme colours.
- `text`: readable on `background`. `textOnAccent`: readable on `accent`.
- `fontStyle`: one of `rounded`, `serif`, `sans`, `handwritten`, `condensed`.

(The values above are only an example of the shape. Use the real colours.)

## 4. Two missing Birthday frames

Birthday arrived with 6 frames; the other sets have 8. Please add, in the same style and
with the same rules as the frames you already made (PNG, real transparency, clear middle,
both shapes):

```
birthday_02_corners_landscape.png      birthday_02_corners_vertical.png
birthday_08_playful_landscape.png      birthday_08_playful_vertical.png
```

Add their four rows to Birthday's `frames.csv` (display names "Birthday · Corners" and
"Birthday · Playful").

## 5. A list of the new files

In each folder add `backgrounds.csv`:

```
file,bundle,display_name,shape
birthday_bg_calm_landscape.jpg,birthday,Birthday · Calm,landscape
birthday_bg_calm_vertical.jpg,birthday,Birthday · Calm,vertical
...
```

## 6. Preview sheets

As before, one preview picture per theme showing all three backgrounds in both shapes, each
with a sample line of white text and a sample line of dark text laid over the middle, so
readability can be judged at a glance. Name them `<folder>-backgrounds.jpg` in `Previews`.

## Checklist before sending

- [ ] 6 backgrounds per theme, exact pixel sizes, opaque JPG
- [ ] No words, logos or people on any background
- [ ] Middle of every background is calm enough to read text on
- [ ] No banding in gradients
- [ ] 1 cover (1200 × 675) and 1 `palette.json` per theme
- [ ] `backgrounds.csv` in every folder
- [ ] Birthday has frames 02 and 08 in both shapes, and `frames.csv` lists them
- [ ] File names match this document exactly (lower case, hyphens inside the folder name,
      underscores between parts)

## After this

Once these five are approved, the remaining themes from the original brief come next, each
as a complete kit (8 frames, 3 backgrounds, cover, palette) in this order: Easter and
Spring, Graduation, Wedding and Anniversary, Awards and Recognition, Baptism and
Dedication, Christmas, Winter Holiday.
