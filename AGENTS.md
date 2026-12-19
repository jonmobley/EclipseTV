# Eclipse: notes for Codex

- **PTZ Camera** (OBSBOT) comes from the shared package `~/apps/CamTail/Packages/CamTailKit`
  (also used by the CamTail app). All camera-control feature code belongs there, never in
  Eclipse; Eclipse only hosts it (tile `LibraryThumbnailCell+PTZCamera`, hero
  `LiveHeaderView+PTZPreview`, AirPlay `PresentationViewController+PTZCamera`, controls
  `LibraryGridViewController+PTZCamera`). After any CamTailKit change run
  `~/apps/CamTail/tools/build_all.sh`, which builds and tests both apps.
- Device builds need the NDI SDK at `/Library/NDI SDK for Apple` (linker flags in the
  EclipseiPhone target, `[sdk=iphoneos*]` only).
- All unit tests pass (1127, 2026-10-31). `snapshotView(afterScreenUpdates:)` can return
  nil on iOS 26; LiveHeaderView falls back to a rendered still so dissolves don't hard-cut.
- Menus on grid tiles (⋯, full-tile Add) use `ScrollSafeMenuButton`, never a plain `UIButton`
  with `showsMenuAsPrimaryAction`: UIKit opens those on touch-down, so starting a scroll on ⋯
  popped the menu (2026-10-19). It opens on a clean tap, ignores taps mid-glide, and lets drags
  that start on it scroll the grid.
- **Blackout White + Freeze** (2026-11-25, match the Mac): long-press the moon picks Black / White
  (`OutputBlankKind`, remembered). White reaches the TV as `set_idle_mode` `"black"` + `color: "white"`,
  so older TV builds still go black; AirPlay gets a white cover over the `.black` source
  (`ExternalDisplayManager+Covers`). Freeze (snowflake) brings Lock's hold, pauses video (TV via the
  plain pause command, AirPlay player) or lays a still over AirPlay; Lock while frozen = moving Lock,
  Blackout ends Freeze. Show Live carries `isFrozen` / `blankKind` (optional, legacy-safe).
- UI tests: if the iPhone simulator refuses to launch the test runner ("request was denied
  by service delegate"), run them on another simulator; it's a simulator state problem.
- **Scan the TV to connect** (2026-12-15): the Apple TV's "Link your iPhone" QR code is
  `https://moxieapps.io/eclipse/iphone#c=<code>&tv=<TV name>` (`EmptyStateView.connectURL`, redrawn in
  `setPairingCode` whenever the code changes; the code is after the `#`, so the web server never sees it).
  The iPhone app has `applinks:moxieapps.io` and reads it with `TVConnectLink` (also `eclipse://tv?c=…&tv=…`);
  `confirmTVLink` asks "Connect to <TV>?" first (a link from a page or message must never switch TVs mid-show by itself), then `connect(using:)` in `iPhoneMainViewController+TVLink.swift` does what typing the code does, and
  `TVLinkTarget` keeps auto-connect on that one TV until it connects. moxieapps.io serves
  `/.well-known/apple-app-site-association` (moxie-site) for `/eclipse/iphone` links with `#c=…` only, so the
  plain page (older TV builds) still opens in Safari. Both encode the name the same way (all but A–Z a–z 0–9 - . _ ~).
- **Pairing protocol is `EclipseShare/v3`** (2026-10-15): each iPhone sends a random device key
  (Keychain `pairing.deviceKey`); the TV remembers phones by its SHA-256, never by device name
  (iOS 16+ names are all "iPhone"). iPhone and Apple TV builds must ship together. Known limit:
  the key travels in the Multipeer invitation, so a fake TV on the same Wi-Fi could capture it.
- For 1.0, "Albums by code" / "Enter Share Code" are hidden (`AlbumConfig.offersAccountCodeEntry`);
  the TV re-syncs albums every 5 min instead of a Supabase Realtime socket (no Lovable dependency
  except the aircamtv.com manifest).
  **Owner wants both back after 1.0 is approved** (decided 2026-10-18): instant album updates and
  a way to create albums. They were turned off only for App Review (a code screen with no public
  way to get a code is a dead end; realtime tied the TV to the Lovable Supabase project). Plan:
  move albums off Lovable (e.g. the owner's iCloud, like Mac Show sync), let people create albums
  in the iPhone app, then flip `offersAccountCodeEntry` on (both apps) and restore instant updates.
  The old realtime code is in git before 277d4f2 (`RealtimeAlbumNotifier.swift`).
- App Store screenshots (Apple TV, 2026-10-15): build Release for a throwaway tvOS simulator, copy media into
  `Library/Caches/Media/Landscape`, and set the library list with
  `simctl spawn <udid> defaults write <container>/Library/Preferences/com.mobleypro.eclipse.EclipseTV EclipseTV.recentImagesKey.landscape -array a.jpg …`
  (a plain domain write or editing the plist directly is ignored, and the app then deletes the files as orphans).
  Drive the remote with osascript key codes to Simulator (123/124 arrows, 36 select, 53 Menu).

- Crash reports: `CrashReporting.swift` in each app sends crashes and freezes to Sentry projects `eclipse-iphone` and `eclipse-appletv` (Release builds only; `scrub` keeps crash type, code location and device model, and drops all free text and activity trails; the `0.0.0.0` user address is what stops Sentry reading a city from the connection, since neither its IP setting nor `infer_ip` did). Upload symbols after each archive so reports are readable. App Privacy answers must list Crash Data and Other Diagnostic Data, not linked to the user, no tracking.
- TV-run slideshows + idle screen (2026-11-25, branch claude/p5-tv-slides-idle): the TV lists `capabilities: ["slideshow"]`
  in its library manifest; only then does the phone send `play_slideshow` (slides + seconds/Loop/Crossfade/per-slide
  Fit/Fill) and `slideshow_control` (goto id / stop), else it sends one `playRequest` per slide as before
  (`SlideshowTVHandoff`, `AppleTVCapabilities`). Slides that live only on the phone (captures) always go photo by photo.
  On the TV, `TVSlideshowPlayer` keeps time; a play request, park, display-mode switch or the remote's left/right/Menu
  stops it. New shared file `EclipseShareProtocol+Slideshow.swift` is checked by `verify_shared_sources.sh` and must be
  listed in both build phases' input files (script sandboxing). Idle screen (`IdleScreenRules`, `IdleScreenView`): the
  bundled Eclipse loop over the grid once a phone has paired, at launch / after disconnect; Select opens the grid, Menu
  there returns to idle, hold Select opens Options. To see it on a fresh simulator, seed a paired phone:
  `defaults write <container>/Library/Preferences/com.mobleypro.eclipse.EclipseTV EclipseTV.pairing.pairedDevices -data <hex of {"x":"iPhone"}>`.

## Names (owner approved 2026-12-15)

Use these in everything a person reads (UI text, alerts, help, accessibility labels, release notes,
these notes). Code identifiers, file names, bundle ids, URLs (`screens.eclipseapp.com`, `/api/screens`),
JSON fields, settings keys and the pairing protocol keep their old names (`EclipseTV.…`, `Screens…`,
`QuestPoll…`); older dated notes in this file are left as written.

- **Eclipse TV** (two words): the always-on TV product: the management website, the Android box player,
  and in time the Apple TV app. Replaces "Eclipse Screens", "Eclipse Screen" and "Eclipse Box". The
  hardware is an "Eclipse TV box".
- One managed television is **a TV** (not "a Screen"): "Add a TV", "TVs", "this TV".
- "screen" keeps only its ordinary meanings: Connected Screen, Screen Size, external screen,
  Screensaver, full screen, Home screen, connect screen, screen mirroring, Lock Screen.
- **Apple TV**, not "EclipseTV" (one word), for the Apple TV app and the iPhone's link to it:
  "Connect Apple TV…", "Apple TV Not Linked", "Apple TV link". iPhone Settings has one heading
  **Eclipse TV** holding the rows "Apple TV" and (where offered) "TVs".
- **Eclipse Remote** / "Remote". Off Wi-Fi it is **Remote from anywhere**. The Mac Settings page is
  **Connect**.
- **EclipseCast** (Mac app, one word): "Add a Viewer", "viewers".
- **Eclipse Mirror**: screen sharing into the Mac show ("AirPlay" stays where it tells people what to pick).
- **Queso**: polls (not "Eclipse Polls", "QuestPoll", "Quest").
- **Blackout**: the control that hides the picture (Black / White stay as colour choices).
- A set of cards is a **Show**; what an Eclipse TV loops is a **Playlist**. **Publish** is the verb on
  the Eclipse TV website; the planned app feature is **Send to TV**.
- The family and each app are **Eclipse**: "Eclipse for Mac", "Eclipse for PC", "Eclipse for iPhone and
  iPad", "Eclipse for Apple TV" (not "EclipsePro").
- Still open: camera naming (Phone Camera / Camera Mode / Eclipse Cam). The Apple TV app still says
  "albums" for Shows from the phone.

## TestFlight builds

- The iPhone project reads LivePollKit / EclipsePhoneCameraClient from `../../eclipsepro/Packages` (and CamTailKit from `../../CamTail`), i.e. whatever branch `~/apps/eclipsepro` has checked out. To archive against eclipsepro `main` without touching that checkout, lay out worktrees side by side in a scratch dir (`<dir>/EclipseTV`, `<dir>/eclipsepro`, `<dir>/CamTail` symlink) and archive from there.
- Build numbers: current scheme is `YYYYMMDDNN`; pass it explicitly (`Scripts/set_build_number.sh 2026101801`) since the script's default `YYYYMMDD.minute` sorts below it.
- Upload from the CLI: `xcodebuild archive … -allowProvisioningUpdates`, then `xcodebuild -exportArchive` with `method=app-store-connect`, `destination=upload`, team `2YBTPD32DW`. Xcode's signed-in account is enough; the WebRTC "Upload Symbols Failed" warning is expected.
- Note cards: tap expands or collapses, and the pencil edits (2026-10-31).
- Note editor on iPhone is a full-height sheet only: a medium detent gets pushed to large by the keyboard, which looks like a stall halfway up (2026-11-01). The text stops at `keyboardLayoutGuide`, and Hide Keyboard shows while editing because Done closes the editor.
