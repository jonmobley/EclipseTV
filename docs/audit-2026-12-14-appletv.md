# Eclipse for Apple TV: full audit (2026-12-14)

First audit of the Apple TV app on its own. Read from GitHub's `main` (`3d2cf8e`), built and run in the
tvOS 27.2 simulator (Xcode 27.2), branch `audit/appletv-2026-12-14`. Pictures: `docs/reviews/2026-12-14-appletv/`.

## Status

- **Health:** builds clean in Debug and Release (four small "old API" warnings). 117 unit tests and 4 UI tests
  pass (111 before this audit, 6 added). The check that the iPhone and TV copies of the pairing code match passes.
  GitHub's automatic tests do build and test the TV app; they were green for the TV on the last run.
- **App Store:** version 1.0 of both apps was **rejected on 2026-12-01** (submitted Nov 23). Apple's emails give
  no reason; it is only on the App Review page in App Store Connect, and nothing in this repo records it.
  This is the main thing between the TV app and the App Store. See "Needs the owner".
- **TestFlight:** the newest TV build is 2026112602 (Nov 26); the iPhone has had builds up to 2026121201.
  The TV code changed very little in between (one Help wording change), so nothing is out of step today, but the
  fixes below only reach a TV once a new TV build is uploaded.
- **Five bugs fixed on this branch**, each with its own commit; listed first below.

## Fixed on this branch

1. **The built-in sample video disappeared after every app update** (High). The TV remembered that video by
   its full address inside the app, and that address changes with every update. After an update the video was
   gone from the grid and the phone was told about a "missing" item. Now it is found again by name, and old
   wrong "missing" entries are cleared on launch. Confirmed by updating the app in the simulator before and
   after the fix. 6 new tests (`AppUpdateSurvivalTests`).
2. **Per-video Loop / Mute choices were lost the same way** (Medium). Same cause, same fix; old saved choices
   are carried over.
3. **Help drew underneath the grid** (High, visible). After showing anything full screen once, opening Help put
   its text behind the tiles, the remote stayed on the grid behind it, and Menu left the app instead of closing
   Help. Now Help is on top, the remote lands on Close, Select or Menu closes it, and Close is readable when
   highlighted (it was white on white). Before / after: `before-help-under-grid.jpg`, `after-help-on-top.jpg`.
4. **The ⋯ Options button could only be reached from the right-hand column** (Medium). Pressing Up from the
   left or middle column did nothing, and Options is the only way to the pairing code and Help. Up now reaches it
   from any column (`after-options-reachable.jpg`).
5. **Pairing code dialog: Select pressed "New Code"** (Medium). The highlighted button was New Code, so one
   press changed the code someone was typing into their phone. Done is now the default.

Added 2026-12-15 (owner's go-ahead):

6. **Pairing code is now a full screen, readable across a room** (`after-pairing-screen.jpg`): "Link your
   iPhone", the steps, the code in very large type, Done (highlighted) and New Code. Menu closes it.
7. **Pairing wording matches the iPhone.** Every place now says "open Eclipse and go to Settings → EclipseTV →
   Connect" (the iPhone's real path) instead of "choose Connect" (`PairingCopy.swift`, with tests).
8. **First-launch hint** (`after-first-launch-hint.jpg`): until a phone has paired, the grid shows "Link your
   iPhone: in Eclipse, open Settings → EclipseTV and enter 323 795" along the bottom. It goes away once a phone
   pairs and comes back after Forget Paired iPhones.

Also: the TV stopped announcing itself cleanly on shutdown (it used to stop and start again), and one check
that did nothing was removed.

**One behaviour change to confirm (your call):** a Blackout could only be lifted from the phone. If the phone
left (battery, out of range) during Blackout, the TV stayed black until the app was force-quit. On this branch,
Menu lifts the Blackout **only when no phone is connected**. Say so if you would rather it stayed black.

## Findings not changed (need a decision or a matching iPhone build)

### Medium

- ~~Small pairing code, mismatched wording, no first-launch hint~~: fixed, items 6–8 above
  (before: `before-pairing-dialog.jpg`).
- **Help text uses insider words** ("Eclipse parks black while AirPlay owns those overlays", "sync imported
  media"). Worth a plain rewrite.
- **Messages meant for the operator appear on the audience's screen**, e.g. "Selection updated from
  companion". Suggest hiding these while something is showing full screen, or dropping them.
- **No size limit on files the TV accepts.** A paired phone (or album) can send any size; a full Apple TV then
  reports the failure as a "permission" problem. Suggest a clear "Apple TV is full" message.
- **Files that arrive while a menu or Move mode is open on the TV are held in memory only.** If the phone
  plays one before the menu closes, the TV says it is "no longer available". Rare, but confusing mid-show.

### Low

- Two phones asking to pair in the same instant could both be let in on one code (needs both to know the
  code; very unlikely).
- A phone whose pairing attempt fails stays on a short internal "accepted" list until the app restarts.
- Holding Select on the idle screen opens a second, older Options sheet with a stale "Remove From Recents" item.
- A hidden label still reads "Press Menu button to access sample images" (old behaviour; never shown today).
- The grid's background is rebuilt on every layout pass, and a frame-rate monitor runs in the shipped app.
  Neither is visible; both are small waste.
- Unused leftovers: two old "save received file" routines, a few empty handlers. Safe to delete later.
- `Scripts/AppStoreReviewNotes.txt` is out of date (says "Queso", "tap the connection pill", and has an
  "[OWNER TO FILL IN]" line). The text actually sent to Apple is in `docs/app-store-1.0-prep-2026-11-23.md`.
- The privacy file lists "Other User Content" as collected. Check it matches the App Privacy answers in
  App Store Connect (crash data and diagnostics only, per CLAUDE.md).
- One video start-up path could, in theory, raise an error if a video is slow to become ready. Not seen;
  could not check crash reports (see "Not verified").

## Checked and fine

- **Security of pairing and incoming files:** connection is encrypted; a 6-digit code with a lock-out after
  5 wrong tries (new code each time); phones are remembered by a private key, not by name; incoming file names
  are cleaned so a file cannot be written outside the media folder; only real pictures and videos are accepted
  (checked by content, not just by name); album downloads are HTTPS only. The known limit in CLAUDE.md (a fake
  TV on the same Wi-Fi could capture a phone's key) still stands.
- **iPhone ↔ TV commands:** every command the iPhone sends has a handler on the TV (play, delete, move,
  reorder, video settings, Fit / Fill, Blackout black / white, display mode, transitions, slideshows, albums).
  The TV says it can run slideshows; older TVs get photo-by-photo. Website zoom is AirPlay only, as designed.
- **Screens:** first launch, grid, photo full screen, Options, pairing code, Help, empty state, idle screen
  (`idle-screen.jpg`). Text is large enough for a TV and inside the safe edges. The grid looks the same at 4K
  and 1080p (`grid-1080p.jpg`); other screens were looked at in 4K only (they use the same layout rules).
- **Menu button:** leaves full screen, closes dialogs and Help, and exits to the Apple TV home from the grid,
  which is what Apple expects.
- **Albums by code** really are hidden for 1.0; the demo album exists only in test builds.
- **Crash reporting:** shipped builds only; names, text and activity trails are stripped before sending.
- **App icon and Top Shelf pictures:** every required size is present.
- **Purged files:** when the Apple TV clears storage, the TV tells the phone which items are gone and leaves
  bundled items alone (now covered by tests).

## Not verified

- **A real Apple TV with a real iPhone over Wi-Fi.** Everything about pairing, sending files, slideshows and
  Blackout from the phone was read in code and covered by tests, not run on hardware.
- **Full-screen video.** In the tvOS 27.2 simulator it shows black (`simulator-video-black.jpg`) while the grid
  preview and idle-screen loop play fine. This looks like a simulator limit in the crossfade-loop path, but it
  should be watched on a real Apple TV before the next submission.
- **The Blackout escape** (needs a phone to start a Blackout). Owner chose to keep it (2026-12-15).
- **Select on the idle screen.** In the simulator, Select (keyboard Return) did not open the library from the
  idle screen; Play/Pause did. The code handles Select on release, so this may be how the simulator sends the
  key. Try it once with a real Siri Remote.
- **Crash reports in Sentry.** The Sentry connection is not signed in and the command-line key cannot read
  issues, so open crashes for `eclipse-appletv` were not looked at.
- **App Store screenshots** against today's app (8 are uploaded; not compared).
- Move mode, delete and album screens were read in code but not driven in the simulator.

## Needs the owner

1. **Read Apple's rejection** for both apps: App Store Connect → Apps → EclipseTV → App Review (and the same
   for Eclipse | Screen Control). Paste or screenshot the message into a session and the fix can be planned.
   (Claude's Chrome extension was not connected, so it could not be read for you.)
2. Decided 2026-12-15: keep the Blackout escape; pairing screen, wording and first-launch hint done.
   Still open, lower priority: Help rewrite and operator messages on the audience screen.
3. When ready: merge this branch and cut a new Apple TV build together with the next iPhone build.
