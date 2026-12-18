# Brief: camera frame bundles (theme kits) for Eclipse

Paste everything below the line into ChatGPT.

---

You are designing sets of **camera frame overlays** for an app called Eclipse. Please read the whole brief before making anything, and follow the file rules exactly: the files go straight into the app.

## What a frame is

Eclipse puts a phone's live camera on a TV or projector (church services, classes, events, parties). A **frame** is a picture laid on top of the live camera: decorative art around the edges, see-through in the middle so the people on camera show through. Think photo-booth frame, not poster.

The people who use it: churches, teachers and instructors, event AV crews, and families at home. The look should be clean and tasteful enough for a church or a corporate event, and warm enough for a birthday party.

## File rules (must be exact)

| | Landscape | Vertical |
|---|---|---|
| Size in pixels | 1920 × 1080 | 1080 × 1920 |
| Shape | 16:9 | 9:16 |

- **Format:** PNG, 8-bit, sRGB, with a **real transparent background** (alpha channel).
- **Every frame is delivered in both shapes.** The Vertical one is a proper re-layout of the same design, not the Landscape one rotated, stretched or cropped.
- The canvas must be exactly the size above, with the art placed on it. Do not trim away empty transparent space.
- Keep each file under 3 MB.
- Also keep a master of each at double size (3840 × 2160 and 2160 × 3840) in a separate `masters` folder.

### Transparency: check every file

Image generators often paint a grey-and-white checkerboard or a white background instead of making the picture truly see-through. That is a failed file. For each PNG, confirm that:

1. the file really has an alpha channel, and the centre pixels have alpha 0;
2. there is no checkerboard, white or black fill anywhere that should be clear;
3. edges of the art are smooth (no white or dark halo) when placed over both a dark photo and a bright photo.

If you cannot produce true transparency directly, generate the art on a flat colour, cut it out with code, and then run the three checks above.

## Layout rules

- **Keep the middle clear.** In Landscape, art stays in the outer 15% of the width on each side and the outer 18% of the height top and bottom. The central area (about 70% wide × 64% tall) is fully transparent. In Vertical, the same idea: art in the outer 12% of the width and outer 15% of the height.
- **Banner frames** may use a band across the bottom up to 22% of the height. Nothing in the top-centre, where heads are.
- **Edge margin:** keep anything important (words, faces of illustrated figures, fine detail) at least 5% in from every edge. Some TVs cut off the outer edge. Border art may run right to the edge so no gap shows.
- **Soft shadows and glows are fine** as partial transparency. No solid colour wash over the middle.
- It must read from the back of a room: bold shapes, no hairline detail, no tiny text.

## Words on frames

- No names, dates, years, church names or school names painted in. Ever.
- For a frame where words matter (for example "Happy Birthday", "Welcome", "Congratulations"), deliver **two versions**: one with the words and one without. Treat them as two separate frames in the count.
- Words must be spelled correctly and be real, clean lettering. Check every word after generating; image generators often garble text. If the lettering is not perfect, set the words with a real font in code instead.
- English only for now.

## Style rules

- One bundle = one look. Same palette (4–5 colours), same line weight, same illustration style across every frame in the bundle, in both shapes.
- Original art only. No licensed characters, logos, sports team marks, movie or cartoon styles, or recognisable brands.
- No photos of real people. Illustrated figures, if any, should be simple and not the focus.
- Church bundles: warm and reverent, not tied to any one denomination. No scripture verses painted in.
- Avoid large areas of pure white or neon colours; they glare on a projector.

## What is in each bundle

Each bundle has **8 frames**, each in Landscape and Vertical (16 PNGs, plus 16 masters):

1. **Full Border**: art all the way round.
2. **Corners**: art in the four corners only, the rest clear. (This is the most useful one; make it good.)
3. **Top and Bottom**: bands along the top and bottom edges, sides clear.
4. **Banner, with words**: a bottom band with the bundle's phrase.
5. **Banner, no words**: the same band, blank, ready for the app to show its own text over it.
6. **Photo Booth**: a polaroid or photo-strip feel, thicker at the bottom.
7. **Minimal**: thin, elegant, almost just a line and one accent. For formal settings.
8. **Playful**: the most decorated and fun of the set.

## Also in each bundle: the rest of the theme kit

In the app each bundle is a **theme**, shown together with matching backgrounds and title cards. So besides the 8 frames, each bundle also includes:

- **3 backgrounds**, each in both shapes (1920 × 1080 and 1080 × 1920). These are full pictures with **no transparency**, shown on the TV when nothing else is playing, often with text over them. Make one **Calm** (soft, mostly one tone), one **Rich** (more of the theme's art, kept to the edges) and one **Dark** (for a dim room). No words. Keep the middle quiet enough that white text placed over it stays readable. PNG or high-quality JPG, under 3 MB each.
- **1 cover picture**, 1200 × 675, that represents the theme in a list: a small sample of the art on one of the backgrounds, with no words.
- **palette.json**: the colours and lettering style the app should use for its own text cards in this theme, so they match the art. Use exactly these keys, with hex colours:

```
{
  "theme": "birthday",
  "background": "#1B2A4A",
  "accent": "#F4B942",
  "accent2": "#E8587A",
  "text": "#FFFFFF",
  "textOnAccent": "#1B2A4A",
  "fontStyle": "rounded"
}
```

`fontStyle` is one of `sans`, `serif`, `rounded`, `script`. `text` must be clearly readable on `background`, and `textOnAccent` on `accent`.

## Bundles to make, in this order

Make bundle 1 first and stop for review before going on, so the style and file rules can be confirmed.

| # | Bundle | Phrase for frame 4 | Direction |
|---|---|---|---|
| 1 | **Everyday** | Welcome | Neutral and modern: clean lines, soft gradients, no occasion. Works any week of the year. Offer it in a light and a dark colourway if easy. |
| 2 | **Birthday** | Happy Birthday | Balloons, confetti, streamers. Cheerful, fits any age; nothing babyish and no number candles. |
| 3 | **Easter and Spring** | Happy Easter | Lilies, spring flowers, soft morning light. Frames 1–7 fit a church service; the Playful frame can have eggs and pastels. No cartoon bunnies with faces on frames 1–7. |
| 4 | **Graduation** | Congratulations | Caps, tassels, laurel, diploma scroll. Navy, gold, white. No year. |
| 5 | **Wedding and Anniversary** | Just Married | Florals, greenery, fine gold line. Elegant; photo-booth frame is the star here. Also make a second "with words" banner: Happy Anniversary. |
| 6 | **Awards and Recognition** | Congratulations | Laurels, stars, ribbon, spotlight. Black, gold, deep blue. Suits a banquet, a gala, or student of the month. |
| 7 | **Baptism and Dedication** | Celebrate | Water, dove, light, simple greenery. Calm blues and whites. |
| 8 | **Christmas** | Merry Christmas | Sacred look: star, evergreen, candlelight, gold on deep green or red. No Santa, no cartoon characters. |
| 9 | **Winter Holiday** | Happy Holidays | Non-religious companion to Christmas: snowflakes, pine, lights, ornaments. For schools and company parties. |

Later, if these go well: New Year's, Valentine's, Mother's Day and Father's Day, Fall and Thanksgiving, Halloween, Patriotic, Baby Shower, Back to School, Kids' Camp, Game Day.

## File names and delivery

Name every file like this, all lower case, hyphens inside names, underscores between parts:

```
<bundle>_<number>_<frame>_<shape>.png
```

Examples:

```
birthday_01_full-border_landscape.png
birthday_01_full-border_vertical.png
birthday_04_banner-words_landscape.png
birthday_05_banner-blank_vertical.png
```

For each bundle deliver one zip:

```
birthday.zip
  birthday_01_full-border_landscape.png   (16 files, 1920×1080 / 1080×1920)
  …
  birthday_bg_calm_landscape.png          (6 backgrounds: calm, rich, dark × 2 shapes)
  …
  birthday_cover.jpg                      (1200×675)
  palette.json
  masters/                                (the 16 frames and 6 backgrounds at double size)
  preview_landscape.jpg                   (contact sheet, see below)
  preview_vertical.jpg
  frames.csv
```

- **Contact sheets:** all 8 frames of that shape, each shown twice: over a bright photo of people in a room and over a dark stage photo, so the edges and readability can be judged at a glance.
- **frames.csv:** one row per PNG with columns `file, bundle, kind, display_name, shape, has_words`, where `kind` is `frame` or `background`. `display_name` is what people will see in the app, 40 characters or fewer, for example "Birthday · Corners".

## Final check before you hand over a bundle

- [ ] 16 PNGs, exact pixel sizes, both shapes for every frame
- [ ] Real transparency; centre is clear; no checkerboard, no halo
- [ ] Middle of the picture free of art, per the layout rules
- [ ] Every word spelled correctly; with-words and no-words versions both present
- [ ] One consistent style across the bundle
- [ ] No names, dates, logos or licensed characters
- [ ] File names follow the pattern; each file under 3 MB
- [ ] 6 backgrounds (no transparency, no words), cover picture and palette.json included
- [ ] Contact sheets and frames.csv included
