# Eclipse: notes for Claude

- **PTZ Camera** (OBSBOT) comes from the shared package `~/apps/CamTail/Packages/CamTailKit`
  (also used by the CamTail app). All camera-control feature code belongs there, never in
  Eclipse; Eclipse only hosts it (tile `LibraryThumbnailCell+PTZCamera`, hero
  `LiveHeaderView+PTZPreview`, AirPlay `PresentationViewController+PTZCamera`, controls
  `LibraryGridViewController+PTZCamera`). Tile and hero host CamTailKit's status-aware
  `CamTailLivePreview` via `CamTailPreviewHost` (AirPlay keeps the plain picture); a tile tap
  with no camera connected opens the controls, which are CamTailKit's setup screen (2026-11-11). After any CamTailKit change run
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

- Custom screen sizes on iPhone (AirPlay only, 2026-11-11): Settings → Display Mode → Screen Size saves
  named width×height shapes (`ExternalOutputCustomSize`, JSON in UserDefaults). They apply in Landscape only;
  the selection is kept but inactive in Vertical. `PresentationViewController.stageView` is sized by
  `ExternalOutputSettings.outputStageRect` (full screen unless a custom size is active) and every content
  container is constrained to it, so new TV overlays must attach to `stageView`, not `view`. Anything that
  mirrors the TV picture (phone camera / web / prompter stages, `webLogicalSize`, `displayModePanelRect`)
  and `MediaAspect.activeTarget` (Fit/Fill, still Reframe) read `ExternalOutputSettings.outputAspectRatio`; anything that
  rewrites a file (video re-crop) uses `MediaAspect.libraryTarget`. Grid tiles, media buckets and the Apple TV protocol still
  use `orientation` and know nothing about custom sizes.
  Z-order on the TV picture goes through `stageView.bringSubviewToFront` (transition overlay, audio badge);
  `view.bringSubviewToFront` on a stage subview is a no-op.
- Screen Size is per Show (iPhone, 2026-12-11, `ShowScreenSize`, `LibraryGridViewController+ShowScreenSize`): a Show carries its
  own custom width×height (`LocalAlbum.screenSize`, nil = standard; Landscape only), like it carries its orientation.
  `ExternalOutputSettings.selectedCustomSizeID` still shapes the output, so readers of `outputAspectRatio` are unchanged; the grid
  keeps it in step with the open Show: opening a Show sets it from the Show (`applyOpenShowScreenSize`, which adds the shape to this
  phone's saved sizes if missing), and any Screen Size change in Settings while a Show is open is saved to that Show
  (`saveScreenSizeToOpenShow`, from the settings notice). Syncs as Show record fields `screenWidth` / `screenHeight`, written only
  when a Show has a size. Both fields are deployed to Production (CloudKit Console, checked 2026-12-11). The Mac reads and writes them as its Show format (eclipsepro `SyncShow.screenSize`, custom format ↔ size; a Mac build without that ignores them).
  One-time migration: the Landscape Show opened most recently keeps the size that was selected; other Shows start standard.
  New Show is a sheet (`NewShowViewController`): name + Display (Standard 16:9 default, Vertical, saved sizes, Custom Size…).
  A size typed there is held on the sheet until Create, so the open Show's output never moves while the sheet is up.
  Tried in the simulator 2026-12-11 (new Show with 2048×768, a Standard Show beside it, reopening each): works. Not yet tried on a real phone or with iCloud. The Mac side is on eclipsepro main (merged 2026-12-11, eclipsepro#68).
- Odd-shaped external screens (2026-11-22, `ExternalScreenSignal`, `ExternalDisplayManager+ScreenSignal`): for an LED wall
  behind an EDID box that reports its own size (e.g. 2048×768). On attach the manager reads the screen's signal into
  `ExternalOutputSettings.connectedScreenSignal`. When that size is not 16:9 (1% tolerance) and no custom size is chosen,
  `outputAspectRatio` is the screen's own shape in Landscape (so Full Screen fills the wall), and
  `overscanCompensation` is set to `.none` so nothing is shrunk. If a chosen custom size is not 16:9 and the screen offers
  exactly that pixel size, the screen is switched to it. 16:9 screens are never touched. `updateConnectedScreenSignal`
  does not post `didChangeNotification`; the manager posts it on the next main-queue turn and only when the shape
  changed, because it runs inside `attach` and that notification's observers call back into the manager. Settings →
  Display Mode → Connected Screen shows the signal being sent and the other sizes offered. Tests use the pure rules only
  and never set the global signal. Proven on real hardware 2026-11-25 (iPhone 17 Pro → J-Tech EDID box): iOS lists
  every size the box offers and sends the one the app sets, but by itself it starts on the LARGEST offered size, not the
  box's preferred one. So the odd-shaped offered sizes are one-tap "Use W×H" rows (`selectableOffered`; tapping saves or
  reuses a custom size via `useCustomSize`), and saving a size in the editor also calls `refreshScreenSignal()`.
- Show page preview follows the output's shape (2026-11-25): the live hero box and the small "live in another Show" preview
  use `LibraryGridViewController.heroAspect` (= `outputAspectRatio`), not a fixed 16:9 / 9:16. Stacked layout is one rule,
  `StackedHeroMetrics.stackedSize`: full width when no taller than the cap, else capped and centred (so a wide wall is a
  short banner and a tall one looks like Vertical). Everything drawn in the hero fills its box, so the box's shape is what
  makes photos, video, camera, websites and the countdown match the screen. Grid tiles, website tile art and the import
  confirm screens stay library-shaped on purpose.
- Leaving a live countdown (2026-11-13): `endOverlay` moves output state on *before* tearing the overlay down,
  same order as `beginOverlay`. Ending the clock posts its change synchronously, and if `overlaySource` still says
  countdown the grid repaints the hero back onto the frozen clock (countdown posts no end notice to fix it).
- iPhone UI from the AirPlay branch (2026-11-13): the hero's Fit / Fill toggle shows the words, not an icon (menus keep
  icons); tile menus say "Camera Controls" and "PTZ Controls"; Home Recent Shows uses two columns in panes under 500pt.
- Settings notifications are expensive and reach the camera (2026-11-12): `ExternalOutputSettings.didChangeNotification`
  observers re-sync the library, refresh the camera tile (start/stop of the capture session) and re-lay-out every
  `PresentationViewController`. `CameraPreviewView.layoutSubviews` talks to the capture connection, so never force a
  layout pass (`layoutIfNeeded`) from that notification unless a frame really changed; doing so on every post made the
  camera suites crash (`AVCaptureSession.stopRunning` throws on the simulator) or hang under CI's parallel test mode.
  Setters that post it should post only on a real change. CI runs the iPhone unit tests in the default parallel mode,
  which is far more sensitive than the local `-parallel-testing-enabled NO` runs; before pushing anything that touches
  settings observers or test fixtures, run the suite once the CI way (`xcodebuild test … -quiet`, no parallel flag).
  Root cause of those hangs/crashes: on the simulator `AVCaptureVideoPreviewLayer.session = stubSession` waits in a
  nested run loop inside `commitConfiguration`, so other main-actor tests run *inside* a camera test (UIKit animation
  state crashes, `stopRunning` exceptions, or a wait that never ends). `CameraPreviewView.attach` therefore never binds
  the session on the simulator (same as `detach`); keep it that way.
  Any test that writes an `ExternalOutputSettings` value must be `@MainActor` (2026-11-14): the setters post
  `didChangeNotification` on the calling thread, so a nonisolated suite (`AudioAmbientPolicyTests`) ran other suites'
  live view-controller observers off the main thread and segfaulted the parallel CI run. The crash also left a
  custom screen size saved in UserDefaults, which the relaunched test host inherited, so 16:9 suites failed after it.
  `ExternalOutputOrientationFixture` now clears any selected custom size for its body (also covers simulators with a
  size saved by hand). A local test run reading 512×786 / "Lobby wall" comes from that simulator's own saved settings.
- Crash reports: `CrashReporting.swift` in each app sends crashes and freezes to Sentry projects `eclipse-iphone` and `eclipse-appletv` (Release builds only; `scrub` keeps crash type, code location and device model, and drops all free text and activity trails; the `0.0.0.0` user address is what stops Sentry reading a city from the connection, since neither its IP setting nor `infer_ip` did). Upload symbols after each archive so reports are readable. App Privacy answers must list Crash Data and Other Diagnostic Data, not linked to the user, no tracking.
- Music Up Next (iPhone, 2026-11-23, `MusicUpNext`, `AudioQueueActions`): Play Next / Add to Queue on song rows
  (menu + leading swipe), same rules as the Mac's `MusicQueue` (a song at most once; Play Next puts it first, Add to
  Queue last). Offered only while music is loaded (`AudioPlayerController.canQueue`). A queued song playing sets
  `queuedTrackId` and leaves `currentIndex` on the interrupted playlist song, so the playlist resumes at index+1.
  Queued songs play even with Autoplay Next off. Up Next is session-only (cleared by `stop()`), reorderable by drag in
  Now Playing (VoiceOver: Move Up / Move Down). Now Playing reloads its list only when `queueState` changes, since the
  player posts its change notice twice a second while playing (a reload every tick cancelled swipes and drags).
- Music track sorting (iPhone/iPad, 2026-12-19, `MusicTrackSort`, `MusicSectionHeaderView`): the Tracks heading on the
  Music page has a Sort button (Custom Order, Title, Recently Added, Length; remembered on this phone, UserDefaults
  `EclipseTV.music.trackSort`). Custom Order is the stored library order; the others only change what is shown and what
  "play all" follows (`AudioPlayerController.playAll`), never the stored order. Arrange left the song's press-and-hold
  menu (it acted on the whole list) and is "Edit Order" in the Sort menu, offered only in Custom Order. Playlists keep
  their own Arrange. Tried in the iPad simulator 2026-12-20 (button, menu, Title sort, Edit Order, song menu); not yet
  on an upright iPhone or a real device.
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

- Card switching speed (2026-12-18, on main since 2026-12-19): ending Camera on the output keeps capture
  running while the open Show has a Camera card (`ExternalDisplayManager.keepsCameraSessionWarm`, set by the grid; leaving
  the Show, background, or removing the card stops it). A cold Camera go-live switches at once and the output holds the
  last frame until capture runs (`waitUntilCameraRunning`, ≤3.5 s). The TV's camera layer is still attached/detached per
  switch on purpose: a second preview layer steals the session from the tile. Websites: `WarmWebLoadRule` decides
  reloads (a page loaded for that bookmark, or equal up to https / www / trailing slash, is kept), and the TV *parks* a
  website it leaves (`parkWebForReturn`, hidden + media paused, dropped after 3 min or on memory warning) so a return is
  instant. Live changes repaint strokes + hero now and the full grid reload after the frame (`settleGridAfterLiveChange`).
  None of this has been tried on a real phone + AirPlay yet.

- First-launch welcome (iPhone/iPad, 2026-12-21, `Welcome/`): three screens (Make a Show · Put it on a TV · No TV yet?
  Practice), Skip on each, shown once by `iPhoneMainViewController.presentWelcomeIfNeeded` (from `viewDidAppear`) to
  someone with no Shows who has never seen it (`WelcomeRule`, UserDefaults `EclipseTV.welcome.seen`; someone who already
  has Shows is marked seen and never greeted). Never during tests (XCTest check); the UI walkthrough also passes
  `-EclipseTV.welcome.seen YES`. The last button, "Create Your First Show", closes it and opens the New Show sheet
  (`promptNewAlbum`). Settings → Help → Show Welcome Again replays it ending in "Done". The words are in `WelcomePage.all`.
  VoiceOver's "screen changed" is posted only after Next's slide ends: posted mid-slide, the system scrolled one screen
  too far. Seen in a clean iPhone 17 simulator; not yet on iPad, a real phone or with large text.
  Words (2026-12-22, owner): say "screen", not "TV", and name the device (`WelcomePage.all(deviceName:)`, iPad / iPhone).
  Motion: the pictures follow the pager frame by frame (`WelcomeArtView.setScrollPosition`, layered drift + fade), and
  only the first picture rises in, hidden before the sheet slides up. Before, the next picture was visible mid-swipe,
  then vanished and bounced back in once the swipe ended, which looked awkward. Seen on the iPad simulator (words, each
  screen at rest); the swipe itself could not be filmed there.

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

- Apple TV is its own App Store Connect app, "EclipseTV" (id 6741536265), so it has its own TestFlight testers.
  Until 2026-11-30 it had only an external group with an un-sent invite, so the TV's TestFlight showed just the iPhone
  app. It now has internal group "VIP" (all builds, automatic) with the owner's two Apple IDs; new TV uploads reach it
  with no review. Internal testers are added with `POST /v1/betaTesters` (email + group); linking an existing tester
  id to the group returns 409 "Tester(s) cannot be assigned".
- The iPhone project reads LivePollKit / EclipsePhoneCameraClient from `../../eclipsepro/Packages` (and CamTailKit from `../../CamTail`), i.e. whatever branch `~/apps/eclipsepro` has checked out. To archive against eclipsepro `main` without touching that checkout, lay out worktrees side by side in a scratch dir (`<dir>/EclipseTV`, `<dir>/eclipsepro`, `<dir>/CamTail` symlink) and archive from there.
- Build numbers: current scheme is `YYYYMMDDNN`; pass it explicitly (`Scripts/set_build_number.sh 2026101801`) since the script's default `YYYYMMDD.minute` sorts below it.
- Upload from the CLI (2026-11-14): `xcodebuild archive … -allowProvisioningUpdates`, then
  `Scripts/upload_testflight.sh <archive>` (`--validate-only` for a dry run). It signs with this Mac's own
  Apple Distribution certificate (cert 9W52VA48F9, login keychain, expires 2027-11-14) and the App Store
  profile "Eclipse iPhone App Store (Mac CLI)", then uploads with the vault's `Moxie Builder` key, so
  Xcode's Apple sign-in is no longer needed (it lapsed every few hours: "Failed to Use Accounts").
  Cert + key backup: vault Moxie `APPLE_DISTRIBUTION_2YBTPD32DW_P12_B64` / `_P12_PASSWORD`; that key can
  also create certificates and profiles through the App Store Connect API. Works for both apps: the script
  reads the bundle ID from the archive and picks the iPhone profile or "Eclipse Apple TV App Store (Mac CLI)"
  (archive the Apple TV with `-scheme EclipseAppleTV -destination 'generic/platform=tvOS'`). Upload crash
  symbols with `sentry-cli` (projects `eclipse-iphone` / `eclipse-appletv`).
- Website fullscreen on iPhone/iPad (`WebRemoteViewController`, 2026-11-04): every website card of the
  open Show is a tab (`BrowserTabList`, strip above the card, shown with 2+ tabs); the TV follows the
  active tab. Windows a site opens (`window.open`, sign-in) are phone-only tabs until "Send to TV".
  Landscape buttons (Close · history · Refresh, then ⊕ only with a single tab, Send to TV / Back only
  when they apply) sit in a column beside the card on a phone; with 2+ tabs ⊕ ends the tab chips
  instead (`BrowserTabStripView.newTabButton`). The clock button opens Websites (named History until 2026-11-23; the owner found
  "History" + "Saved" confusing): on iPhone a drawer (`WebHistoryDrawerView`, from the right in Landscape, from the
  bottom in Vertical) with My Websites (the library's website cards) and Recently Visited; on iPad a pop-up menu with the same two sections. The Mac uses the same words (eclipsepro, 2026-11-23): browser-window list My Websites / Recently
  Visited, main-window list My Websites / Recently Live (it also holds photos and videos that went live); same clock icon on both apps. Recent is the last 30 pages
  the phone finished loading in a tab (`WebHistoryStore`, UserDefaults `EclipseTV.web.recentPages`, phone only), and
  picking one loads it in the active tab. The overlay buttons are re-raised on every layout, so the drawer is re-raised after them.
  Website Auto Scroll was removed (2026-11-13); `ScrollSpeedSlider` now serves only the Prompter. iPad gets a browser-style top bar (chips left, buttons top right)
  in both orientations, since iPadOS ignores the orientation lock while the app supports Split View.
  The website card matches the hero preview: 16pt corners and a 1pt `separator` hairline (2026-11-13).
  Zoom mirrors to the TV (2026-11-23, `WebViewportMirror`): pinch zoom plus position across and down, sent as zoom +
  0…1 fractions (not points) on every scroll/zoom. A pinch can't shrink the page below fit (`fitScale`: 1, or a wide
  page's own width), so no empty background ever shows on either screen. Not yet tried on a real TV.
- Seeding a simulator with websites/Shows for a visual check: the stores are JSON blobs in
  UserDefaults (`EclipseTV.pages.items`, `EclipseTV.localAlbums.items`); write them with
  `simctl spawn <udid> defaults write <container>/Library/Preferences/com.mobleypro.eclipse.EclipseiPhone.plist <key> -data <hex-json>`
  (dates are seconds since 2001). Open a website fullscreen by tapping its card, then the hero's expand arrows.
- Show grid scrolling (2026-11-07): `openShowGridItems` is rebuilt on every read and is read several
  times per tile, so anything it calls must be cheap. Look up library items with `store.item(id:)`
  (O(1) index), never `store.items.first(where:)`, and resolve the rows once before looping over paths.
- Adding content never changes live output (2026-11-10). History opens a website phone-only
  (`WebRemoteViewController(previewOnly:)`); Send to TV is the explicit go-live. Feedback review and
  phased plan: `docs/reviews/2026-11-10-iphone-feedback-review.md`.
- Show website card tap (2026-11-13): only puts the site live (hero shows it); the hero tap / expand arrows or ⋯ Preview open
  the fullscreen browser. Closing it leaves the site live on whatever page it was on, and re-tapping the live card changes nothing.
  With no destination (or output locked) the tap still opens the browser as a phone preview.
- Web Video in the + menu (iPhone, 2026-12-14): "Web Video" (the Mac's words) sits after Website in the Show + and the Library + and opens
  `AddWebsiteViewController(kind: .webVideo)`: the same sheet, titled "Add Web Video", with a Paste Link row, only
  video links under "Recent Web Videos", and no History button. A web video is still a website card (`WebPage`; the
  kind comes from the URL), so nothing new is stored or synced. A good address that is not a video asks "Add as
  Website" instead of refusing. Loom / Wistia are not video on the phone yet (the Mac plays them). Builds and tests
  only on CI so far; never run on a phone.
- Note cards: tap expands or collapses, and the pencil edits (2026-10-31).
- Note editor on iPhone is a full-height sheet only: a medium detent gets pushed to large by the keyboard, which looks like a stall halfway up (2026-11-01). The text stops at `keyboardLayoutGuide`, and Hide Keyboard shows while editing because Done closes the editor.
- Screensaver fallback tile (2026-11-26): with nothing picked, the TV / Practice shows the Screensaver and the hero
  mirrors it, so the Screensaver tile gets the blue live outline too (`isScreensaverFallbackOnProgram`, used only by
  `isShowGridItemLive`; the program resolver and operator snapshots are unchanged).
- Hero labels with nothing connected (2026-11-26): the plain LIVE badge hides when no TV is connected (Practice Mode),
  but BLACK / WHITE SCREEN, FREEZE FRAME and LOCKED SCREEN always show (`LiveHeaderView.applyHoldBadgeVisibility`,
  re-applied after every hero refresh and on each Freeze / Lock toggle).
- Blackout hold (iPhone, 2026-11-13, `LibraryGridViewController+BlackoutHold.swift`): while Blackout is on the TV stays
  black and the phone stays usable. Tile taps open a private Preview in the hero (`prefersPhonePreviewOnTap(isBlackoutHolding:)`, see Hero phone preview),
  the held video scrubs muted in the hero, and ⋯ › Show After Blackout cues what follows (`blackoutCue`, "UP NEXT" pill).
  Ending Blackout puts the cue live (videos paused), else restores what was live (video paused at the scrub, slideshow
  on its slide). Operators are never held. Tools with no private Preview (camera, poll, countdown, prompter, slideshows)
  show a toast instead. Apple TV gets paused video via the optional `startsPaused` field on `play_request`; older TV
  builds ignore it and just play, so ship iPhone and Apple TV together.
- Hero phone preview (iPhone, 2026-11-22, `HeroPhonePreview` + `LibraryGridViewController+HeroPhonePreview`): while
  Live Lock or Blackout holds the TV, tapping a photo, video, website, PDF, Background or Screensaver tile shows it in the
  hero on the phone only (grey PREVIEW badge, "Back to Live" / "Back to Blackout"), instead of opening fullscreen.
  Tapping the previewed tile again, or the hero's expand control, opens it fullscreen; tapping the live (or held) tile,
  the return button, toggling Lock or starting Blackout drops the preview. Nothing connected / operators keep the old
  fullscreen Preview. While previewing, hero transport only drives the hero's own muted player, and Screen Fit, hero
  swipe, slideshow and camera-capture buttons are hidden (they act on program). A held Blackout video's scrub is kept in
  `blackoutHeldScrubPosition` while a preview borrows the hero player. Any new hero chrome that acts on program must
  check `heroPhonePreview == nil`.
- Several Prompters per Show (2026-11-13): the first keeps token `__eclipse.tool.prompter` and the
  Show-id script (`prompter-<showId>`, which the Mac reads too); extras are
  `__eclipse.tool.prompter.<nonce>` whose script id is `ShowToolToken.extraPrompterScriptId(nonce:showId:)`
  (SHA-256 of Show id + nonce, shaped as a version-8 UUID). So a token only ever reaches its own
  Show's scripts, wherever it is planted, and never a Show's own (version-4) id. Records reuse the
  `Prompter` type, so no iCloud schema or Mac change. `PrompterScript.showId` is really the script
  key. Copy to Show makes a new Prompter with a copy of the text. There is one `PrompterController`,
  so the TV shows whatever script is bound; opening a different Prompter while one is live asks first.
- Prompter shape (2026-11-23): the Prompter always takes the display's shape (`ExternalOutputSettings.outputAspectRatio`,
  Vertical only when Display Mode is Vertical). The owner removed the Prompter's own Landscape / Vertical menu
  ("it should just match the Show's screen"). The phone turns freely on the Prompter screen (`.allButUpsideDown`, no
  forced rotation): on its side the card is large with one control row, upright it is smaller with the controls
  stacked. Use `PrompterController.isVertical` / `canvasAspectRatio` for prompter layout.
  The blue reading-guide lines were removed (2026-11-13, owner found them confusing); the line read sits mid-stage.
- Camera Presets (2026-11-13): a Show tile = phone camera + one saved frame. Stored only as the surface token
  `__eclipse.tool.cameraPreset.<frameUUID>` (`ShowCameraPresetToken`, counts as a tool), so it syncs with the Show and
  older builds keep it. Saved from the Camera tile ⋯ → Save as Camera Preset, or by holding a frame in full-screen Camera.
  While the camera is live, `ShowProgram.itemId` carries the selected frame id so the matching preset (not the plain
  Camera tile) gets the live stroke; the plain Camera tile drops a preset's frame when tapped. Deleting a frame removes its
  presets. Tiles show a still (last camera picture + frame): the one live preview layer belongs to the Camera tile.
- Frame names (2026-11-14): `CameraFrame.name` (optional, ≤40 chars); `CameraFrameStore.displayName(for:)` falls back to
  "Frame N" by creation order. Renamed from a preset tile's ⋯ → Rename Frame or by holding a frame in full-screen Camera.
  Preset tiles show the name (or "Camera Preset"). Syncs as CloudKit field `CameraFrame.name`, written only when a frame
  has a name. The field is deployed to Production (checked in the CloudKit Console 2026-11-29), so names sync in
  TestFlight/App Store builds.
- Other apps' music (2026-11-14, `AppAudioSession.swift`): Eclipse must never stop Spotify etc. just by being open.
  Launch sets `.ambient`; audible video uses `.playback` + `.mixWithOthers` (non-mixing only when Pause Music for
  Video is on); the camera has `automaticallyConfiguresApplicationAudioSession = false`, records with
  `.playAndRecord` + `.mixWithOthers`. The mic is attached when the full-screen camera opens and removed when it
  closes (`armRecordingAudio` / `disarmRecordingAudio`), never at record start/stop: turning the mic on or off
  re-routes audio and cuts other apps' music for a moment (2026-11-15). Eclipse's own Background
  Music still takes over audio when the user presses play (normal for a music player).
- Camera tile colors (2026-11-23): blue (`liveStroke`) means "on the TV" and nothing else. Blackout keeps the camera running
  underneath (`beginBlackout`), so the Camera card and round button drop their blue then (2026-12-24, owner's call; read
  `ExternalDisplayManager.isCameraOnScreen`, not `isCameraLive`, for anything that means "the audience sees the camera"). A frame switched on over the
  camera gets the "✓ ON" badge (`CameraFrameOnBadge`, check only on small ribbon thumbs; the badge itself is blue since
  2026-12-19, owner's call), never the blue outline, in the
  full-screen camera, the Pictures sheet and the Show camera ribbon. Background / Quick Change tiles are blue while parked on
  program, and the camera can always go live, TV or not (`canGoLiveFromCamera` is always true since 2026-11-26: opened from the
  round Camera button on any tab it used to say "Preview only · No TV connected" and refuse, which the owner rejected). The header hint says only what a tap does: "Tap to Go Live", or "Tap for Camera" while a
  still holds the TV (owner's call 2026-12-21, "something more simple"; the blue card already says what the TV shows).
- Camera's first card (2026-11-26, `CameraLiveViewController+LiveOutput`): whatever was live in the Show as the camera
  opened (`entryLiveSource`, also with no TV). Before the camera goes live it is a blue LIVE card and a tap does nothing;
  while the camera (or a parked still) holds the TV it shows that item without blue, and a tap puts it back
  (`returnToEntryLive`: websites / PDFs as the same card via `entryLiveOwnerId`). Since 2026-12-22 (owner's call) the
  camera screen then stays open on the preview (`keepsOpenWhenCameraEnds` stops `cameraEndedExternally` closing it; the
  restart cancels the pending handoff stop, so capture never stops); a movie from Always Record When Live ends, a
  hand-started one keeps rolling. Captured cards follow the same rule (they used to close the screen too). The hint ("Tap to Go Live" / "Tap for Camera")
  is a dark pill over the top of the camera picture (2026-12-22; it was in the header between Back and the gear), and
  the white photo button sits right of Record (Flip's side). Seen in the simulator; not yet on a real phone + TV.
- Camera frames order (2026-11-15): `CameraFrameStore.frames` is newest-first by `createdAt` and never reorders on a tap
  (sorting by `lastUsedAt` made a tapped frame jump in the camera ribbon). The camera header shows only the LIVE pill;
  the PRACTICE pill was removed at the owner's request. Buttons placed inside a `UIImageView` need
  `isUserInteractionEnabled = true` on the image view, or they never get taps (Camera Frames ⋯).
- Camera tile ⋯ and Save Preset (2026-11-15): Show-sized camera grid tiles have a ⋯ (`CameraTileMoreButton`): frames get
  Rename / Save as Preset…, quick-change stills Replace… / Delete (small in-panel ribbon thumbs keep press-and-hold only).
  A bookmark left of the gear (`savePresetButton`) shows only while a frame is on the camera and Camera came from a Show;
  it asks "Save as preset?" / "Adds camera and frame as preset to your show." (all save paths use that prompt) and turns
  filled once saved.
- Live camera on the Show screen (2026-11-15): while the phone camera owns the hero, the docked ribbon under it shows
  the camera's frames, Background and quick-change stills (`LibraryGridViewController+CameraRibbon`, hooked into the
  slideshow/Live Poll ribbon like Live Poll), and the hero has Take Photo / Record bottom-left
  (`LiveHeaderView+CameraCapture`). Captures file through `CameraCaptureFiling` (shared with fullscreen). The mic is
  armed per owner (`armRecordingAudio(owner:)`: "fullscreen", "showHero"), so it stays on while the camera hero is up.
  Hero expand control is a 36pt circle. `CameraMirrorView` flushes its renderer when it re-enters a window or reports
  it needs a flush: a fullscreen presentation stalled it and left the hero black after closing the camera.
- Interactive PDF in the hero (iPhone/iPad, 2026-11-26, `LiveHeaderView+PDFPreview`, `PDFReaderDriver`): a Show PDF card
  tap puts the PDF live in the hero as a real `PDFView` (sharp, scrolls and pinches in place); only the hero's expand
  control (or ⋯ Preview) opens the full-screen reader. Both views share one `PDFReaderDriver` design and show the same
  icon row top right (`PDFViewOptionsBar`: Fit · Fill · 2 Pages, then Page by Page; same words, defaults and Page by
  Page icon `book.pages` as the Mac's presets. Fit / Fill icons differ on purpose (owner's call, 2026-11-26): iPhone uses
  `rectangle.arrowtriangle.2.inward` / `.outward` because the Mac's shrink/expand arrows match the hero's expand control;
  the Mac keeps the arrows because the triangle pair looked alike at its 12 pt size). Only one driver moves the TV at a
  time (`PDFReaderDriver.active`): the reader takes over while open and hands back on close (`didResignNotification`).
  The shared view (`PDFLiveViewState`: page, 0…1 scroll fractions, zoom relative to fit, two-up, preset, snapping) lives on
  `ExternalDisplayManager.pdfViewState` and the TV applies it whole (`applyPDFViewState`). A reader on a PDF that is not
  live never moves the TV. Page by Page: on finger lift a pan target picks the next row stop (`PDFViewMath.snapOffset`);
  a row taller than the screen (zoomed in) scrolls freely and stops at its edge. A pinch clears the lit preset.
  Default is Fit with natural scrolling. PDF tile pictures are 960 on the long side (`PDFThumbnailStore.renderSize`, `<id>-v2.jpg`).
  A hero refresh can un-hide the still picture (e.g. `clearWebPreview`), so `showPDFPreview` re-hides it every time.
- Interactive website in the hero (iPhone/iPad, 2026-11-26, `HeroWebViewportSync`, `LibraryGridViewController+HeroWebInteraction`):
  the live website scrolls and pinches in place in the hero and the TV follows (same `WebViewportMirror` as the full browser,
  sent only for the operator's own drags/pinches, never below fit). Links and buttons don't work there
  (`WarmWebSession.setPreviewInteraction` turns off touches on the page's content view, keeping the scroll view's pan
  and pinch), so the hero can never show a different page from the TV; a tap opens the full browser. Same off-rules as
  DirectAdjust (Live Lock, Blackout hold, phone Preview, another Show live, remote operator, tucked hero). The browser
  is presented inside a nav controller, so its `viewWillDisappear` must also check `navigationController?.isBeingDismissed`:
  without that it never handed the warm page back and the hero showed a still after Close.
- PDF reader shape (2026-11-29, `PDFReaderViewportLayout.panelRect(mirrorsScreen:)`): the full-screen reader (⋯ Preview,
  hero expand) fills the whole screen. Only while it is the live PDF on an attached AirPlay / HDMI screen
  (`ExternalDisplayManager.isConnected`) is the page boxed to the output shape with the dimmed surround and outline. The owner
  found the box wrong for reading: a wide custom size (LED wall) left a thin strip in a mostly black screen.
- PDF reader zoom snap (2026-11-14): pinching in `PDFRemoteViewController` catches where the current page exactly fills
  the audience frame's width and where it fills its height (`PDFZoomSnap`, ±4% hold band, light haptic on entry). It
  rides the scroll view's own pinch recognizer (added target, never the delegate). Holding sets the zoom, and the scroll
  view then pinches on *from the held zoom*, so a slow pinch stayed caught for good (found 2026-11-19). Once a pinch has
  held, the reader drives the zoom from finger spread (`PDFZoomSnap.fingerScale`). Only snap sizes inside the reader's
  zoom range count: a portrait page in a 16:9 frame only gets the fill-width catch.
- Practice Mode is always on (2026-11-25, owner's call: "the Mac app has no such setting"). Inside any open Show,
  nothing connected behaves like a TV is connected: taps put cards in the hero, Lock / Blackout show, Prompter /
  Countdown / QuestPoll / websites can go live (`prefersDisconnectedLivePreview == isShowMode`). Home is unchanged.
  The per-Show switch is gone from Settings; the old `previewsWhenDisconnected` key is still written as `true`
  (JSON and CloudKit) because older builds read it as their switch.
- Hero video controls fade like a video player (2026-11-25, `LiveHeaderView+TransportAutoHide`): only when the hero plays
  the video itself (nothing connected / Practice Mode, or a phone Preview). They fade 3s into playback; a tap on the
  picture shows them, a tap while they show hides them (it no longer toggles play/pause; the button does). They stay up
  while paused, while scrubbing and with VoiceOver on. A TV-driven hero (AirPlay / Eclipse TV) is a remote and never hides.
- Hero video controls under the picture (2026-12-11, `LibraryGridViewController+HeroTransportBar`,
  `LiveHeaderView+DetachedTransport`): when the hero plays the video itself, the transport is a one-row bar
  (`PlaybackControlsView(style: .bar)`, 52pt) docked between the hero and the ribbon, so nothing covers the picture and
  the fade rules above no longer apply. They still apply when the hero is under 300pt wide (Vertical on a phone), which
  keeps the on-picture panel. A TV-driven hero keeps the on-picture panel too (owner's call). The hero reports the need
  from `applyCollapseChrome`; the grid re-lays-out a main-queue turn later. Tried in the simulator 2026-12-11 (phone-played video in a wide Show: bar shows, plays, scrubs, leaves when another card goes live); not yet on a real phone, in Vertical or with a TV connected.
- Live overlays move on the hero (2026-11-26, `LiveHeaderView+OverlayAdjust`, `OverlayAdjustSession`): one-finger drag
  moves a live template card or photo/video overlay, pinch resizes it (cards 0.25–3×, media 10–100% width, the Mac's
  ranges), snapping to the centerlines with a tick. The TV follows through `LiveOverlayController.setAdjusting` (no
  `didChangeNotification` per frame); lift saves: a card's `placement` via `TemplateCardStore.update` (syncs to the Mac,
  editor Position then reads Custom), media via `MediaOverlayStore.update` (phone only). Hit-testing uses frames each
  overlay reports into `LiveOverlayHostView.frames`. Off when locked, Blackout, phone Preview, other Show, remote operator.
- Live preview (hero) takes pinch and drag directly (2026-11-04, `LiveHeaderView+DirectAdjust`):
  countdown pinch resizes / drag on the clock moves it (live through `CountdownClockLayoutPreview`,
  saved on lift); stills pinch-zoom into a crop (`StillFramingGesture`, saved via `applyFraming`
  when fingers lift, snapping to Fill/Fit within 3%). Like Photos: at plain Fit/Fill a swipe browses,
  once cropped a one-finger drag pans. The Fit/Fill corner button turns into ↺ (reset) while adjusted.
  Browse swipes and the home pager `require(toFail:)` the adjust pan, which fails at once when
  there's nothing to drag. Off for video, overlays, locked output, remote operators.
- iPad (2026-11-19, audit `docs/audit-2026-11-19-ipad-and-mac.md`): every alert with a text field calls
  `alert.preferConfirmAction()` before it is presented; without a preferred action UIKit sends a keyboard's
  Return to Cancel. The camera and QR scanner sessions set `isMultitaskingCameraAccessEnabled` so the camera
  keeps running in Split View / resized windows (unconfirmed on a real iPad).
- Polls naming (2026-11-23): the owner dropped the QuestPoll brand. On screen, the thing on stage is a "Poll", and the
  web account/service is "Eclipse Polls" at polls.eclipseapp.com (Q&A audience link ask.eclipseapp.com/CODE).
  questpoll.com / quest.eclipseapp.com still answer the API and forward pages. Code names (QuestPoll*, LivePoll*) stay.
- Polls are made and edited in the app (iPhone/iPad, 2026-11-22): `QuestPollEditorViewController` (name, Poll / Quiz,
  time per question, question list) → `QuestPollQuestionEditorViewController` (text, 2–5 answers, right answer in a quiz).
  Reached from the poll list's + and pencil (`QuestPollPickerViewController`, also Settings → QuestPoll → My Polls in
  `.manage` mode) and a card's ⋯ → Edit Poll…. `QuestPollDraft` holds the unsaved poll and its limits (mirrors
  `quest-relay/src/limits.ts`); saving and deleting go through LivePollKit's `saveDeck` / `deleteDeck` (`POST` / `PUT` / `DELETE /api/polls`, the same calls
  the website editor and the Mac use). A new poll made while
  choosing one for a Show is picked automatically. A running room keeps its own copy, so edits show on the next start.
  questpoll.com has no test copy: never save/delete polls against it to try things out. Check the screens with a stub
  `URLProtocol` client instead (see `QuestPollEditorTests`).
- Home screen pages and text tabs (iPhone / narrow iPad windows, 2026-11-25, `HomeTabStrip.swift`, `HomeTabPages.swift`,
  `iPhoneMainViewController+HomePaging.swift`): the pager has four pages, Home · Library · Show · Music (`HomeTab`), named by
  text tabs under the header row (inside the row in phone landscape) with a line under the current one. Home and Show are still
  one screen in two modes (`LibraryGridViewController`), so the grid *moves* between the Home slot and the Show slot; Library
  sits between them, so the two slots are never on screen together and the grid changes mode as soon as a finger swipe brings
  the other slot into view (`moveGrid(into:)`: Home closes the Show, Show reopens `lastOpenShowId` or the most recent Show of
  the current Display Mode, else the "No Show open" page). Only a finger swipe does that: tab slides and layout passes never
  change the grid's mode (a layout pass that snapped the offset mid-slide once closed the Show). `HomePagerScrollView` ignores
  `scrollRectToVisible`, or focusing a text field nudges the pager sideways. The header (`HomeHeaderBar`) stays on every page
  and swaps its right-hand buttons by page (`setTabPage`): Library gets "+" (Photos & Videos / PDF into the Library only,
  never the open Show: `makeLibraryAddMenu`, `pendingPDFLibraryOnly`, 2026-11-26), Music gets "+", and Library and Music hide their
  own navigation bar at the root (`HomeTabPageNavigationController`; it returns for a playlist or reordering).
  The dropdown says "Eclipse" on Home (no "Home": that is a tab) and has no Library / Music entries or back chevron there.
  Search is the first item on the tab row, left of Home (owner's call 2026-11-26); Settings has no icon on the paging home screen and
  is in the dropdown instead, with or without a Show open (owner's calls, 2026-11-26). Camera is a round button in the
  bottom-leading corner (`HomeCameraButton`, owner's call 2026-11-26, after a word on the tab row): it mirrors the Music
  circle (same size and insets), is dark grey, and solid blue while the phone camera is live (blue means "on the TV"; owner's call 2026-12-19,
  replacing a thin ring that was easy to miss; `ExternalDisplayManager.cameraLiveDidChangeNotification` updates it at once),
  and is on iPhone and iPad alike. It fades out while the music card would cover it (an upright phone; a wider screen keeps
  it), while tiles are arranged or selected, and while a search field is up (`HomeCameraButton.shouldHide`,
  `refreshHomeCameraButton`). The Show's bottom banners (iCloud, swipe hint) keep clear of it
  (`bottomChromeCameraClearance`). A floating bottom bar and an iOS-style glass footer were both tried and rejected: do not
  bring a footer back. Camera opens the full-screen camera (`presentCameraLive`). Search works on
  Library, Music's list and an open Show (elsewhere, and while arranging, the icon stays put, dimmed and inactive, so the
  tabs never shift). Its field replaces the tab row until Cancel (`beginPageSearch` / `endPageSearch`; the header keeps
  its height) and
  filters the page in front by name: Show cards (`ShowGridItem.searchTitle`, `showSearchQuery`), tracks and playlists,
  Library titles. The filter ends when the page or the Show changes, and arranging ends it first, because arrange
  positions are positions in the whole Show (a filtered grid would save the wrong order). The pushed Library page keeps
  its own search field. The music player (blue circle + card) is untouched and must stay as it is: a replacement strip
  was tried and the owner wanted the old player back. A tab's slide always ends on the tapped tab
  (`scrollViewDidEndScrollingAnimation` never reads the offset).
  The Library *tab* only browses and previews; adding to a Show is still the pushed Library page from the Show's "+".
  Regular width (full iPad, big phones in landscape) is unchanged: `HomeHeaderNavTabs`, Music drawer, pushed Library.
- Content icons match the Mac app (2026-11-22): `ThumbnailTypeIcon.systemName` is the one place a content kind's SF Symbol is named
  (Website `globe`, PDF `doc.text`, Prompter `text.viewfinder`, Slideshow `photo.on.rectangle.angled`, same as the Mac's
  `AddMediaList` / `MediaTypeVisual`). Every screen reads it; never write those symbol names inline. `safari` stays only on
  "Open questpoll.com" (it opens Safari) and `rectangle.stack` / `.fill` means a Show, not a slideshow. Tiles no longer draw
  the top-left type disc (`ThumbnailTypeIconView.showsOnTiles = false`, owner's call: the Mac has none); VoiceOver still speaks the kind.
  Review and before/after pictures: `docs/reviews/2026-11-22-polish/`.
- iPad Library tab (2026-11-22): on a full iPad canvas the Media Library page shows its own copy of the Home / Show / Library
  tabs (Library lit) in place of Back and the centred title (`MediaLibraryPickerViewController.refreshLeadingBarItem`,
  `HomeHeaderNavSelection.isLibrary`). Home or Show closes the page first, then acts. iPhone and narrow iPad windows keep Back.
  The page still covers the Music button.
- Titles over pictures (2026-11-22): white titles on Home Recent tiles, the Continue card and Library/Show tile captions sit on
  `GradientView.titleScrimColors` (three stops, about 62% black where the words start). A plain clear-to-dark ramp was half
  strength at the title and unreadable on a white website thumbnail; keep the three-stop shade for any new title over art.
- Shows list (2026-11-22): presented as a form sheet (compact centred sheet on iPad, like Settings); its filter says
  "Landscape", the same word as Display Mode, never "Horizontal".
- Card pictures for websites, video links and PDFs (audit 2026-11-26): website cards are captured from the warm web view
  0.5s after load and again 2.5s later (`WarmWebSession.scheduleThumbnailCapture`; sites that fade in, like github.com, were
  blank white at 0.5s). Video-link posters (`WebVideoPosterFetcher`) crop from the middle (`saveSnapshot(_:for:centered:)`;
  YouTube's 4:3 `hqdefault` fallback has bars), ask Vimeo oEmbed for `width=1280` (default is 295×166), and direct
  `.mp4`/`.mov` links get a still from `VideoPosterFrame` (HLS `.m3u8` can't be sampled and keeps the icon). Posters saved
  before these rules are fetched once more (`EclipseTV.webVideoPoster.v2Ids`). PDF pictures render into 960×960
  (`PDFThumbnailStore.renderSize`, files `<id>-v2.jpg`, NSCache-bounded); older 360 px files are rebuilt on first read.
- Background colors (2026-11-22, `BackgroundColorPreset`): the Background tile's ⋯ menu has a "Color" row with the Mac's
  eight presets (same names, order, stops and `eclipse://builtin/gradient/<name>` URL as eclipsepro's
  `BackgroundGradientPreset`; keep them in step). Picking one draws a 1920×1080 picture and stores it as the Background
  still (`LogoStore.apply(_:)`), so tile, hero, AirPlay/HDMI and iCloud use the existing picture path; it replaces a
  custom picture, like the Mac. Which preset is chosen is remembered on this device only (UserDefaults
  `EclipseTV.background.colorPreset`): other iPhones receive the picture without the name, since the iCloud Background
  record has no field for it. The Mac does not sync its Background (it is per presentation there).
- Music sync (2026-11-23, with the Mac): songs are `AudioTrack` records `audio-<UUID>`, playlists `AudioPlaylist`
  records `playlist-<UUID>`, never parented, last writer wins on `modifiedAt` (tie → remote). Protected items
  (Background Music + Chill Low Fi) never sync; `caf` and files over 200 MB stay on the phone. Clocks and
  acknowledgements live in `MusicSyncLedger`, not in the saved track/playlist format. Playlists keep song ids the
  phone has no file for yet (`MusicSyncPolicy.mergeOrder` on reorder). Both record types are deployed to
  Production (checked 2026-11-29). A new CloudKit field or record type still needs Deploy Schema Changes in the
  Console (container iCloud.com.mobleypro.eclipse.EclipseiPhone) before release builds can save it.
- Mac remote on iPhone/iPad is the Mac's own page (2026-11-25, `MacRemote/`): Settings → Connect to Mac (or an
  `eclipse://mac-remote` QR / link) finds the Mac, then `MacRemoteWebViewController` shows the remote page that Eclipse
  on the Mac serves (eclipsepro `EclipsePro/RemoteControl/WebRemote`). There is no second, hand-built remote screen any
  more (owner's call: browser and app must look and behave the same), so **new remote controls are built once, in the
  Mac's page**, never in this app. The app only adds a Back arrow to the page's header (`MacRemotePage.backArrowScript`;
  its own Back button stands in while the page loads, while the page's PIN card covers the header, or if the header is
  ever missing), keeps the page on the Mac it opened (`allowsNavigation`), and keeps the remote's sign-in in its own
  cookie store, apart from the website browser. Sign-in (link secret or PIN) is the page's job. To look at it without a
  Mac, serve the three `WebRemote` files from a small local stand-in and open
  `eclipse://mac-remote?h=127.0.0.1&p=<port>#t=x` in the simulator.
- Music bar on iPhone (2026-11-25, `AudioMiniPlayerView`): two rows. Song name (one line, chevron hints the tap opens Now
  Playing) over four round buttons in the owner's order: mic duck, Pause / Play, Stop, Next. The Music circle sits in the
  card's bottom trailing corner, level with the buttons (`controlRowHeight` = `AudioMiniPlayerBubbleView.side`; the card
  is `preferredHeight` = button row + title row). Next dims when there is nowhere to go (`AudioPlayerController.hasNextSong`:
  one song, nothing in Up Next). A very narrow window shrinks the four buttons evenly instead of clipping one.
  (2026-12-22) Buttons sit 10pt from the card's leading and bottom edges (`controlChromeInset`, 44pt buttons), and the
  title row has the time left ("−1:12", `AudioMiniPlayerProgress`) and a thin progress line that ends at the Next button,
  clear of the Music circle; both hide while the song's length is unknown. The pager's Library page leaves room under its
  last row for the card (`MediaLibraryPickerViewController.miniPlayerBottomInset`), like the grid and Music list.
- Second-phone remote ("Show Live", `ShowLive*`, 2026-11-25): a second iPhone on the same iCloud account with the same Show
  open becomes a remote of the phone that owns the TV, only while `ShowLiveRouting.directorAppliesSelects` is true. That flag
  was false from 2026-09-07 to 2026-11-25, so in every build of that period the remote never engaged and all
  `isRemoteOperator` paths were dead code; check the flag before describing how the remote behaves. Never run on two real
  phones since it was turned back on. The remote reads the live slideshow through `liveSlideshowView` (own player, or the
  director's snapshot), never `SlideshowPlaybackController` directly, and the hero Fit / Fill rule is `liveScreenFitChrome()`
  for both the button and the snapshot. New snapshot fields must be optional and new commands new verbs: an older build
  ignores unknown fields but drops a whole message whose verb or item kind it cannot decode (which is why PTZ Camera and
  Prompter are still sent as "nothing live"). Not done on the remote: turning PDF pages, scrolling a website, Prompter and
  PTZ go-live, the live camera's frames and capture, pinch-to-crop.
- Header search is app-wide (iPhone / narrow iPad tab header, owner's call 2026-11-26: "Search should always be for entire
  app"). The magnifier works on every page, Home included (off only while arranging / selecting). Typing lists Shows, the
  open Show's cards ("In “<Show>”"), Library (media + PDFs) and Music in `AppSearchResultsView` (rules in `AppSearch`,
  wiring `iPhoneMainViewController+AppSearch`). Tapping a Show opens it; anything else goes to its page with the typed text
  applied as that page's own filter (`searchingTab`), and typing again returns to the whole-app list. Known limits: only the
  open Show's cards are searched (other Shows by name only), and the Library page's type filter still applies.
- Ribbon swipes never turn the home pager (2026-12-19, `HomePagerScrollView.gestureRecognizerShouldBegin`,
  `HomePagerSwipeRule`): a swipe that starts on anything that scrolls sideways by itself (a Show's docked ribbon, a Home
  row, a zoomed website / PDF in the hero) stays with it. Before, reaching the end of a ribbon nudged the whole page.
  Swipe on the grid, hero or empty space to change page. Its tests pass (full suite, 2026-12-19, shipped in TestFlight 2026121901); not yet tried by hand.
- Web videos (2026-12-08, `WebVideoHeroPlayer`, `LiveHeaderView+WebVideo`): with nothing connected, a live YouTube / Vimeo /
  direct-file link plays in the hero, in the library video's slot, so transport, Freeze and teardown are shared
  (`libraryVideoPlaybackState` etc. answer for both). Fit (default) / Fill is ⋯ › Screen Fit on the card, stored in
  `MediaFitSettings` under the page id, this phone only; the hero poster follows it. The YouTube shell loads as
  `https://<bundle id>` (`WebVideoLink.appIdentityURL`), YouTube's rule for apps, never as youtube.com. Player errors
  show as a toast (`WebVideoFailure`). Fill assumes YouTube videos are 16:9.
- iPad header tabs look like the iPhone's (2026-12-22, owner's call, `HomeHeaderNavTabs`): text tabs in
  `HomeTabStripView.tabFont` with a 2 pt line under the current one, order Home · Library · Show (was a bordered box
  with a grey pill, order Home · Show · Library). The Show tab still shows the open Show's name. Music stays the blue
  circle and side panel (no tab). The Library page's copy sits 8 pt in so "Home" lines up with the page margin.
  Seen in the iPad simulator (Show, Library page); not on a real iPad.
- Search on a full iPad canvas (2026-12-22, `iPhoneMainViewController+CanvasSearch`): a magnifier left of the
  Home / Show / Library tabs (`HomeHeaderBar.canvasSearchButton`, `hasSearch`). The field takes the tabs' place and the
  same `AppSearch` list covers the page under the header (`canvasSearchResultsView`; VoiceOver skips the page beneath).
  A Show opens it; a card filters the open Show and a song filters the Music drawer (opened), both keeping the field
  up until Cancel; Library opens the Library page with its own search field holding the words (`showSearch`), since
  that page covers the header. Seen in the iPad simulator (Show, card, Music, Cancel); the Library result was not
  tried (empty library there). The pushed Library page keeps its own Library-only search.
- Search is a pager page of its own, one swipe left of Home (owner's call 2026-12-11: swipe from Home to search and back,
  like the other tabs). `HomeTab` is unchanged (no tab for it): positions still count from Home = 0, search is -1, and every
  pager offset goes through `HomeTabPaging.offset(of:pageWidth:)` / `position(forOffset:pageWidth:)`, never `rawValue * width`.
  `isSearchPageInFront` says the pager rests there while `homeTab` keeps the page search was opened from (Cancel returns to
  it; a swipe back lands on Home and closes the search in `homeTabDidSettle`). `AppSearchResultsView` is that page, inside
  the pager, not an overlay. The icon is drawn in the tabs' own type (`HomeTabStripView.tabFont`), grey like an unselected
  tab, with its glass on the 16 pt page margin; the tab line slides under it (`searchSlotFrame`).
- YouTube captions start off (2026-12-11, `WebVideoShellHTML.captionsOff`): the embed has no "captions off" parameter
  and YouTube can turn them on by itself, so the page unloads the player's captions module on ready, on `onApiChange`
  and when playback starts. The player has `controls: 0`, so there is no CC button; a captions switch would have to be
  Eclipse's own. Checked in the simulator by forcing captions on (`cc_load_policy: 1`): shown without the unload, gone with it.
- Scrub preview (2026-12-11, `ScrubPreview.swift`, `PlaybackControlsView.scrubPreviewURL`): dragging the transport's knob
  shows a small frame + time above it for library videos (a file on the phone), on the docked bar and the on-picture
  transport, also when the TV / AirPlay plays the video. The bubble lives in the window because the bar and hero clip.
  `LiveHeaderView.configure(with:)` hands the file over through `pendingScrubPreviewURL`; any other content clears it.
  No preview for YouTube / Vimeo (their players give apps no frames) or direct-file video links (not wired).
- Eclipse Screens page (2026-12-15, `EclipseiPhone/Screens/`): Settings → Eclipse Screens lists the Eclipse Box screens
  (`ScreensViewController`), a screen opens its remote (`ScreenRemoteViewController`: arrows, OK, Back, Blackout, the
  published Menu as Play Now rows), the bell is Notify for one screen or all (`ScreenNotifyViewController`). It uses the
  website's own server calls (repo `~/apps/eclipse-screens`, shapes in its `src/shared/api.ts`; keep `ScreensModels` in
  step, new fields optional). **Debug and TestFlight builds only** (`ScreensConfig.isOffered`): Screens has no accounts
  and no live copy, only the test copy at screens.eclipseapp.com behind one shared passcode, typed once and kept in the
  Keychain (`screens.passcode`, sent as a bearer token). Do not offer it in App Store builds until accounts exist (owner's
  call). To try it against a server on this Mac: launch with `-EclipseScreens.serverURL http://localhost:<port>` (a
  local copy has no passcode unless `.dev.vars` sets SITE_PASSCODE, read at `vite build`). The remote says "still open"
  every 2 s, so the box asks for presses often; bar buttons are rebuilt only when their inputs change, because the list
  refreshes every 5 s and a rebuild closes an open menu. Not built yet: add a screen (the box's connect screen already
  says "Open Eclipse on your Mac, iPhone or iPad… Add Screen"), upload from the phone, Publish, playlists, schedule.
- Camera polish (2026-12-19): recording time is one clock, `CameraManager.recordingStartedAt` (set in `publishRecording`),
  shown as a dark pill top centre of the Show hero (`LiveHeaderView.setCameraRecordingTime`) and in the full-screen camera,
  so a movie started on the Show screen keeps its time when full screen opens. Only one blue card at a time in the
  full-screen camera: while a Background / Quick Change still holds the TV and there is no earlier item to return to, the
  first card is the camera without blue and a tap returns to the camera (`showsCameraBehindStill`). Save-as-preset uses the
  save icon (`square.and.arrow.down`), not a bookmark. A tile's placeholder icon is dead centre when its name is drawn
  under the card (`moveTitleBelowIfNeeded`). The Camera Frames sheet is gone: the Pictures sheet lists every frame
  (hidden ones dimmed) and each own frame / picture has ⋯ (Hide from Camera / Show on Camera, Rename, Rotate, Delete;
  pictures Replace… / Delete); + also has Frame from Files. The simulator has no camera, so recording (and the time pill)
  can only be seen on a real phone.
- Camera leaving the TV never stops capture on the spot (2026-12-21, `CameraManager.stopSessionAfterHandoff`): tapping the
  first card in the full-screen camera froze the app for several seconds before the screen closed. `stopRunning` holds the
  session for a second or more, and binding or clearing a preview layer on the main thread meanwhile waits for it; the old
  order was stop, then the camera screen, the TV and the Show's Camera tile each touched a preview layer, then the tile
  started capture again. Now the stop comes 1.5 s later and is called off if a Camera tile wants the picture
  (`keepSessionIfStopPending`), and the camera screen lets go of its preview *before* the switch
  (`releaseCameraBeforeClosing`; `isReleasingCamera` stops anything re-binding it while it closes). Keep that order in any
  new path that ends the camera. In landscape the frames row and the pictures row clip once they scroll
  (`ribbonClips`); unclipped, a frame card lay over the Background card. Simulator has no camera, so the freeze fix is
  proven only by reasoning and tests: not yet tried on a real phone.
- Camera capture buttons when the phone is sideways (`CaptureDockEdge`, since 2026-09-11): Frame · photo · record · Flip stay
  on the phone's upright bottom edge, so they are on the right when the phone is turned counterclockwise and on the left
  when it is turned clockwise (like Apple's Camera). The owner asked about it on 2026-12-22 and chose to keep it this way: do
  not pin them to the right.
- Camera grid tabs (iPhone, 2026-12-21, `CameraLiveViewController+GridTabs`, `CameraGridFilter`): the upright full-screen
  camera (cards under the picture) has All · Frames · Pictures · Captured above the cards; the sideways layout keeps its one
  row and has no tabs. The first card (what the TV shows) stays on every tab; + sits with Pictures and comes last on All.
  Captured is offered only when the camera came from a Show and lists what was shot into that Show (newest first, 40 at
  most); a tap puts it on the TV through the Show's own `presentMedia` (`onShowCapture`), which ends the camera; the screen
  stays open on the preview, like the first card (2026-12-22). The tab starts on All each time the camera opens. Seen in the simulator: All, Frames (with
  its empty words) and Pictures; Captured needs a real camera, so it has never been seen or tapped.
- Playlist page buttons (iPhone, 2026-12-21, `AudioPlaylistDetailViewController`, `PlaylistSongPickerViewController`): the
  Home header's Music "+" (Add Music / New Playlist) is hidden while a playlist is open, so the playlist's own bar has a
  "+" = Add Songs: a sheet of every song in Music, ticked when in the playlist; a tap adds or takes out at once
  (`PlaylistSongPickRule`; a built-in song stays in the built-in playlist). Edit shows a red Remove button per song plus
  the reorder handles, and is hidden when it would have nothing to do (empty playlist, or only the built-in song in
  Background Music: before, Edit there changed nothing on screen). Tried in the iPhone simulator; not on a real phone or iPad.
- Library tile pictures (2026-12-19, `TVLibraryStore`, `VideoPosterFrame`): a video that is dark all the way through gets
  its brightest sampled frame as poster instead of none (those tiles stayed on the film icon and re-ran the whole poster
  search on every redraw, holding up other tiles). A dark poster is trusted only with a `<hash>.keep` marker beside its
  JPEG (hand-picked in Choose Thumbnail, or the best the video has); without it a dark poster is rebuilt from the file.
  After three failed tries an id goes in `failedDiskLoads` and is not asked for again until a file or picture arrives, the
  library switches, or the app comes back to the front; the Library page then labels the tile "On Apple TV" or
  "File Missing". "When Video Ends" is off the Library menu (owner's call; it is still stored per video, so a Show card's
  choice follows the video into every Show). Choose Thumbnail makes one frame at a time with a 0.2 s seek tolerance
  (unlimited tolerance always landed on a short clip's first frame), and shows no instruction or format text.
  The full test suite passes with it (1849, 2026-12-19, TestFlight 2026121901); a look at the screens is still owed.
- Library tiles that stayed blank (2026-12-21, `MediaLibraryPickerViewController.configureTile`): UIKit makes a tile a
  moment before it scrolls in, and a picture that finished loading in that gap found no tile on screen and was never
  drawn; in a big library (more pictures than the memory cache keeps) most scrolls left blank tiles until something
  redrew the page (a delete did). Now `willDisplay` fills a tile that is still blank, and the thumbnail notice carries
  the picture (`TVLibraryStore.thumbnailImageKey`) so the page paints it without reading the purgeable cache back.
  To see it with a small library, shrink the cache for a test run (`ThumbnailMemoryCache(megabyteLimit: 1, countLimit: 3)`).
  Seen fixed in the simulator that way; not yet on a real phone with a big library.
- Library page filters and sort (iPhone/iPad, 2026-12-21, `LibrarySort`): filters are All · Video · Image · PDF (the
  Mac Library's order; its Overlay / Frames / Slideshow / Lyrics pills are left out because the phone's Library lists
  only photos, videos and PDFs). A Sort button beside the filters offers Library Order (the stored order, default),
  Recently Added and Title (A–Z), remembered on this phone (UserDefaults `EclipseTV.library.sort`); nothing stored is
  reordered. Media has no added date, so Recently Added uses the local file's creation date; items with no file here
  (Apple TV only) go last. Title puts named items first; untitled media keeps library order. Website and Web Video are
  off the Library's + (owner's call: the Library does not list websites, same as the Mac); they are added from a Show's +.
  Unit tests pass; the Sort button and menu have not been looked at on screen yet (the Mac was too loaded to start a simulator).
  (2026-12-22, owner) On the home pager's Library page, Sort sits in the header left of the Library "+"
  (`HomeHeaderBar.setLibrarySortMenu`, shown exactly when that "+" is), and the filters stretch across the whole row; the page
  hands its menu up through `MediaLibraryPickerViewController.onSortMenuChange`. The pushed Library page (Show's "+",
  full iPad) keeps Sort beside the filters. Seen working in the iPhone simulator.
- Camera Roll in the Library (iPhone/iPad, 2026-12-21, `LibraryCameraRoll`): the Library's filter row is
  All · Video · Image · PDF · Camera Roll (Camera Roll last, after the Library sort work's Mac order). Camera Roll shows only what Eclipse's own camera took (anything with a
  `CaptureStore` record), newest first; those items still appear under All / Image / Video, where a small dark camera
  disc in the tile's top-leading corner marks them (`setCameraRollMark`, Library page only, not Show grids). Nothing new
  is stored or synced. The page builds `captureDates` once per reload; never ask `CaptureStore.record(id:)` per tile
  (it walks the whole list). A capture taken from a Show still lands in that Show. Not built: a shortcut from the
  full-screen camera to Camera Roll. The name "Camera Roll" is the owner's; "Captures" was the alternative.
- AirPlay on iOS 27 (2026-12-20, `ExternalDisplaySceneAccessory`): iOS 27 only gives the app the external screen after it
  registers a `UISceneAccessory` (`UISceneAccessory.externalNonInteractive(sceneConfiguration:)` +
  `registerSceneAccessory`, done in `SceneDelegate`, see below); otherwise AirPlay / HDMI mirrors the phone.
  Until this date the registration used method names guessed before the SDK shipped, so on iOS 27 phones the TV showed a
  mirror. To check without a TV: `xcrun simctl io <udid> screenConfig --display external power on`, then
  `simctl io <udid> screenshot --display external out.png` (app picture with the fix, black without). Not yet tried on a
  real phone + Apple TV.
  iOS 27 also shows the external scene only while the registered view controller is on screen, and **every change of
  registration makes it drop the external scene and build a new one (a black flash on the TV)**. So there is exactly one
  registration, held by an empty window behind the app's own (`ExternalDisplaySceneAccessory.register(in:)`, from
  `SceneDelegate`); it is never covered, so full-screen and pushed pages need nothing. Never register on a presented
  page. (2026-12-20 to 12-23 every presented view controller got its own, and every menu, sheet and page flashed the TV.)
  Checked 2026-12-23 in the iOS 27.2 simulator: menus, Add Website, full-screen Preview, Camera and its alerts keep the
  picture with no reconnect. Check it with `log stream` on scene connect / disconnect plus an external screenshot.
  With the app in the background the external screen goes blank in the simulator; what a real TV shows then (and whether
  iOS 26 differed) is unknown. iOS 27 audit 2026-12-20: no other guessed system calls and no iOS / tvOS 27 deprecation
  warnings in either app.
- iPhone Duo (folding iPhone, 2026-12-20): checked in the simulator ("iPhone Duo", needs the iOS 27.3 simulator
  software; drive the hinge with the simulator tool's `set_posture`). Closed is a phone layout (the system reserves the
  right edge beside the clock); open is 1314×924, regular width and height, so it uses the iPad layout. Two fixes:
  (1) on the open Duo the app's own scene is on a screen that is not `UIScreen.main`, so `extraScreenWindowScene`
  took it for a TV and laid the TV picture over the app; `ExternalDisplayManager.canBeExtraScreenRole` now rules out
  `.windowApplication`. (2) Unfolding while running left the header without its Home / Show / Library tabs:
  `HomeHeaderBar.applyLeadingNavChrome` wrote `isHidden` on stack-view children several times inside the resize
  animation; it now writes only on a change and outside the animation. Seen working: Home, New Show sheet and a Show
  page, closed ↔ open, started in either position, and a simulated TV still gets the picture. (3) (2026-12-21) on the closed Duo the Music list stopped a second strip short of the clock: UIKit works a
  pager page's safe area out only when the page is laid out, and Library / Music are laid out past the trailing edge, so
  they kept the whole trailing inset after sliding into view. `refreshPagerPageSafeAreas` (rule `PagerPageSafeArea`)
  re-asks as the pager moves; it does nothing where no side edge is reserved (an upright iPhone). Negative
  `additionalSafeAreaInsets` do not cancel that inset. Also looked at 2026-12-21, closed and open, all fine: Settings,
  Library, Music (pager and drawer), Camera (no picture in the simulator), Add Website, the full-screen browser (turns
  the closed screen sideways, like any phone), the PDF reader, Files picker. Buttons sitting in the strip under the
  clock (Settings Done, the reader's Close, the drawer's +) are the system's own placement; Apple's Files picker does
  the same. Never run on a real Duo.
- Templates with themes (iPhone, 2026-12-18, `Templates/`, plan `docs/plans/2026-12-18-templates-section.md`): the Templates
  sheet (`TemplatePickerView`) has kind chips: Text Cards (the old picker, with its category chips), Camera Frames and
  Backgrounds. Frames and backgrounds come from `TemplateCatalog` (themes → items; `TemplateCatalog.json` + art in
  `Templates/Art`, flat in the app bundle, so every file name starts `tpl_<theme>_`). Five themes ship with the
  delivered frame art (2026-12-18): Everyday Gradient, Everyday Minimal, Everyday Paper, Birthday (6 frames, no Corners /
  Playful), Live. New art is brought in with `Scripts/import_template_bundles.py <Bundles folder>` (reads each bundle's
  `frames.csv`, copies files as `tpl_<name>`, rewrites the catalog's frames, keeps backgrounds). No backgrounds, covers or
  palettes were delivered: the only three backgrounds (under Everyday Gradient) are still **script-drawn placeholders**.
  With 2+ themes a second chip row filters by theme. An added frame is named `frameName` ("Birthday · Full Border"), since
  the camera lists every theme's frames together; the grid shows the short `name`. Brief:
  `docs/briefs/2026-12-18-camera-frame-bundles-brief.md`. Templates is a shelf: `TemplateArtAdder.addFrame` adds the Landscape and the
  Vertical picture to their own frame lists (both must fit or neither is added; named after the item; pinned to the camera
  ribbon but never switched on), and `useAsBackground` replaces the one Background after a confirm (it uses the picture for
  the Display Mode that is on). Which frames came from which item is remembered on this phone only
  (`EclipseTV.templates.addedFrameIds`), for the green "added" mark. Frame limit is 60 per shape (was 20). Opened from
  Show + → Template… (starts on Text Cards) and the camera's + → Frame from Templates… (no Show, so no Text Cards; hidden
  while additions go to the Mac's Camera Kit). The catalog skips items of a kind it does not know and ignores a list with a
  higher `version`, ready for downloaded themes. Not built: downloaded themes, the Mac's Templates section, themed text
  cards. Same words on the Mac when it gets there: Templates, Text Cards, Camera Frames, Backgrounds.
- Merged text cards (iPhone, 2026-12-22, `OverlayCardGallery.swift`, same as the Mac's file): the Text Cards grid shows
  `OverlayCardTemplate.gallery` (13 tiles), not `.all`. Near-copies are options in the editor
  (`TemplateEditorView+Options`): Scoreboard has Count, Period and Clock (`TwoTeamBoardOptions` picks the saved kind); Name &
  Role has the colored band (saves `lowerThirdBanner`); Title & Subtitle and Social Handle have Icon and Small Line, kept in
  the card's `fields` as `icon` (SF Symbol name) and `smallLine` = `above`. Never remove a kind or rename a key: cards sync
  with the Mac. A new template must look clearly different, else make it an option. Searching a Show finds a card by its
  template's old and new names too. Picked team colors (`player1Color`, `player2Color`, "RRGGBB") are drawn on two-team
  boards but can only be picked on the Mac; Team Tiles and Race still draw the usual slot colors here.
- Use as Overlay keeps the picture as it was (2026-12-25, `MediaOverlayPlacement.matchingLive`): a new photo / video
  overlay starts at the spot and width it has when shown live (Fit, Fill or custom framing); smaller sizes are the ⋯ menu's
  choice. Saved stills with see-through pixels are PNG, never JPEG, which flattened them onto white
  (`MediaValidator.stillData`): use it for any new path that saves a user's picture. Pictures imported before this are
  already flattened and must be added again. On the iPhone's preview and AirPlay / HDMI the overlay layer sits above
  every kind of content (hidden by Blackout); the Apple TV app is not sent overlays.
- Screenshot button (iPhone/iPad, 2026-12-21, `LiveScreenshot`, `LibraryGridViewController+Screenshot`): the Mac's
  feature, same word and icon (camera in frame corners, `camera.viewfinder`, owner's pick 2026-12-21; was the plain camera, which matched the round Camera button). It sits left of Lock / Freeze / Blackout in the header at the same 6 pt
  spacing and 1 pt lower (a wider 14 pt gap looked detached, owner 2026-12-22), shows whenever they do, and never lights up: it changes nothing on the TV. A tap saves
  what the audience sees as a new photo card in the open Show and the Library (`CameraCaptureFiling.fileStill`), blinks
  the hero and says "Screenshot saved". Where the picture comes from is one rule, `LiveScreenshot.plan(for:)`: Blackout
  gives a plain black / white picture; the live phone camera takes a real photo (the hero's Take Photo); a library
  video gives the file's frame at the current position (the frame alone, no overlays, not Fit / Fill shaped); an
  attached AirPlay / HDMI screen is drawn from its own window; otherwise the hero is drawn without its badges and
  buttons (`LiveHeaderView.audienceStill`, 1920 on the long side). New hero views that are part of the audience
  picture must be added to `audiencePictureViews`, or they are left out of screenshots. Not offered to a second-phone
  remote, or while a phone Preview has the hero and no screen is attached. The card has no name (photo cards have
  none; the Mac's is called "Screenshot"). YouTube / Vimeo in the hero may come out black.
- Apple TV audit (2026-12-14, `docs/audit-2026-12-14-appletv.md`). Lessons: (1) never save a full file path on the
  Apple TV: the app's own folder and its data folder both get a new address on every update. Bundled files are
  re-found by name (`ShippedVideo.bundledPath(forFileName:)`), per-video settings are keyed by file name
  (`AppState.storageKey(forPath:)`). (2) `showGridView` re-raises the grid, so any full-screen layer over it (Help)
  must be brought to front each time it is shown, and must take focus (`isHelpShowing`, `preferredFocusEnvironments`),
  or Menu acts on the grid behind it. (3) The ⋯ Options button needs the focus guide across the top of the grid;
  without it only the right-hand column reaches it. (4) In the tvOS 27.2 simulator full-screen video is black
  (grid preview and idle loop play); check video on a real Apple TV. Drive the simulator with the iOS Simulator
  tool's `press_key` (return = Select) and `button BACK` (= Menu), one key per call; `xcodebuild test` without
  `-parallel-testing-enabled NO` leaves "Clone N of …" simulators behind, delete them afterwards.
  (5) Both 1.0 versions were rejected by App Review on 2026-12-01; Apple's email has no reason, only the App Review
  page in App Store Connect does (not readable through the API key).
- One main window on iPad (2026-12-22, `SingleMainWindow`): `UIApplicationSupportsMultipleScenes` must stay on, because
  the TV picture is its own scene (with the key off UIKit makes no second scene at all). So `SceneDelegate` turns away a
  second *main* window: it closes at once, the first is brought forward, and a link it was opened with goes to the first.
  Main windows can't shrink below 375×500 (`sizeRestrictions`). Rule unit-tested; the refusal and the minimum have not
  been tried by hand (the simulator offers no easy New Window / window drag).
- Home's Continue card (2026-12-22): a Show with no cover (a new Show leads with tool tiles, which have no picture) shows
  its own `ShowCoverGradient` colours and a Show icon, like its Recent tile; a cover that loads late is repainted through
  the thumbnail pin path (`thumbnailPinId` answers for `.hero` on Home). Before, the big card was a blank grey panel.
  Seen on the iPad simulator.
- YouTube playback (2026-12-23): YouTube's newer player ignores `controls: 0` and draws title, logo, centre play/pause
  and a dark shade (pausing looked almost black). `WebVideoShellHTML.hidePlayerChromeJavaScript` hides them with a user
  script in every frame (`WebVideoPlayerBridge.makeConfiguration`, used by all three video web views). It depends on
  YouTube's class names, so if the chrome returns, check those first. Hiding it goes against YouTube's player terms
  (told the owner). The transition's web view is already loaded and playing: `showWebVideo` must not load it again
  (`incomingWebVideoLink`), which stopped autoplay. After a scrub the shell restarts a player that stops by itself
  unless Eclipse paused it (`wantsPlay`). The simulator's external screen can't capture video frames (black).
  A light way to see the real player: load the shell in a macOS `WKWebView` script and `takeSnapshot`.
- Score buttons (iPhone/iPad, 2026-12-24, `HeroScoreBoard`, `HeroScoreRowView`, `LibraryGridViewController+HeroScoreRow`):
  while a scoreboard card of the open Show is on screen, a row under the preview has − / + per team (0…999; series boards
  change wins; leaderboards list only named players). It docks and leaves with the ribbon's animation, so the cards slide.
  Scores are saved in the card (`TemplateCardStore.update`) and stay until the card's ⋯ → Clear Scores… (confirmed).
  Off wherever hero overlay adjusting is off (Lock, Blackout, phone Preview, other Show, remote operator). Seen in the
  iPhone simulator; not yet on a real phone, iPad or TV.
- Scrolling inside a page's own panels (2026-12-23, `EclipseWebScrollSync`): many sites keep the page still and scroll a
  panel inside it, which `WebViewportMirror` (the page's scroll view only) never sees, so the TV stayed at the top.
  The phone page reports the panel (CSS selector + 0…1 fractions) and the TV page scrolls the same one. Frames inside a
  page are not covered, and the hero preview does not scroll panels. While the browser turns to the Display Mode's
  orientation only its buttons are hidden, never the page (hiding it showed about a second of black).
- Camera and the TV, no blinking (2026-12-23): changing the running capture session (adding or removing the mic) or
  re-showing the camera on the TV (a transition covered by a still) blinks the external screen. So
  `armRecordingAudio` configures only when the movie output or mic is missing, the mic stays on while the camera is on
  AirPlay / HDMI (`CameraManager.setCameraOnExternalScreen`), and `PresentationViewController` skips re-showing a camera
  (and, on re-assertion, a still / black / PDF) that is already up. Not yet tried on a real phone with a TV.
- Camera audio and AirPlay (2027-01-01, `AppAudioSession.recordingOptions`): `.playAndRecord` must include
  `.allowAirPlay`, or turning the mic on takes sound off the TV and the AirPlay link renegotiating delays the camera,
  blacks the screen on leaving and stalls the next video. With an AirPlay / HDMI screen attached the mic is no longer
  armed when the camera opens (only at Record). `endRecording` restores the old category only if the session is still
  `.playAndRecord`. Not yet tried on a real phone with AirPlay.
- Camera header + (2026-12-23, owner): the Pictures button by the shutter is gone. Header + (left of the gear) opens the
  add choices plus "All Pictures…" (the sheet with hide / rename / rotate / delete); Save as Preset moved beside Back.
  The first card shows the camera icon when it stands for the camera, as the Show's Camera card does.
- Library Select (iPhone/iPad, 2026-12-23, `MediaLibraryPickerViewController+Select`): a tile's ⋯ (and long-press) menu has
  "Select…", as in a Show: check circles, then Actions = Add to Show / Delete (one confirm, one Undo for all). On the
  Library tab the Home header draws Done and Actions; the pushed page puts them in its bar. Not offered while adding
  to a Show. Xcode's live tools cannot build while another workspace (a worktree) holds the same local packages
  ("Missing package product"); use the simulator tool's `build`.
- All / "N Live" row on a Show (iPhone/iPad, 2026-12-24, `LibraryGridViewController+LiveFilter`, `HeroLiveRowView`):
  with two or more live (blue) cards, a row just above the cards shows **All** and **N Live**, styled like the Mac's card
  tabs (`ShowCardTabRow`; centred when the phone is sideways, clear of the Camera button). It replaced a floating pill
  that covered the cards (owner). It never opens for one card scrolled out of view: the cards would move mid-scroll.
  A card turned off stays until the filter ends. It ends on All, a second tap, Arrange, Select, search, a card being
  added, or leaving the Show. `openShowGridItems` is what the grid shows (filtered); anything about the Show itself,
  such as what plays after a video or countdown, must read `allShowItems`. Owner also wants a Live tab on the Mac.
- Prompter card tap (2026-12-23, `PrompterCardTap`): like website and PDF cards, a tap puts the script live and the hero
  shows it; the hero's expand arrows or ⋯ Open open the full-screen Prompter. The tap only opens that screen (never
  touching output) when there is no script yet, output is locked, nothing can show it (only the Apple TV app), or this
  phone is a second-phone remote. Re-tapping the live card changes nothing. Built; tests not run and not seen on screen.
- Picking up where the app was left (2026-12-23, `LiveResume`, `iPhoneMainViewController+LiveResume`): iOS closes a
  backgrounded app at will, so on resign-active the open Show, the live item, Blackout and the full-screen page (camera,
  browser, PDF reader) are saved on this phone and put back on the next launch, within 4 hours. A video comes back paused.
  Countdowns, slideshows, polls, PTZ and the Prompter are not restarted. Separately, a TV scene that drops while the app
  is not in front no longer clears the live item at once (`isDisconnectAwaitingReturn`): it is decided 3 s after return.
- Syncing icon (iPhone/iPad, 2026-12-25, `CloudSyncActivity`, `SyncSpinnerView`): turning arrows in the header while
  content is arriving from iCloud (both sync engines' fetches, file copies, on-demand downloads; uploads are not
  counted), Show pages only (`showsShowChrome`). It waits 0.7 s before showing, so empty checks stay quiet, and stays
  at least 1.5 s. Upright phone: right end of the tabs row (beside the Show name it squeezed the name away on a narrow
  phone); otherwise left of the trailing buttons. Tests and a rendered header only; not yet seen with a real iCloud sync.
- Add drawer and live-controls row (2026-12-25, owner): a Show's grid always ends in a "+" card (hidden while arranging,
  selecting, searching or filtered to Live); it and the header "+" open `AddDrawerViewController`, a bottom sheet with every
  add choice. New add choices go in `addDrawerGroups()`. On iPhone, Screenshot / Lock / Freeze / Blackout sit on their own
  row above the preview, upright and sideways (`LibraryGridViewController+LiveControls`, the header still owns the buttons);
  iPad keeps them in the header. Anything that positions the preview from the top must add `liveControlsExtent`, and the
  row must be raised above `heroSpacer`.
- Adding runs in the background (iPhone/iPad, 2026-12-25): a small bar (`MediaImportProgressView`) replaced the blocking
  overlay. Every Photos import goes through `enqueueImport` (one at a time, one progress session). Batch items are added
  as each is ready: photos in pick order, then videos (`PhotoImportOrder`), so a mixed batch no longer lands interleaved.
  The library only writes to the Display Mode that is on, so switching mid-import makes it wait
  (`waitForLibraryMode`). Anything a background add needs must be captured at pick time, never read from `pending…`
  later. Video pickers use `.current` so Photos does not convert videos first.
- The external screen holds the current picture until the next one is ready (2026-12-25, owner's rule; `TransitionDeadline`,
  `PresentationViewController+Transition`). Never show a spinner or an empty screen there while something loads. A slow item
  waits (web: once it is drawing; web video: when the player says it is playing); after 30 s, or if it can't load, the old
  picture stays and the phone says so. Content being left (website, PDF, countdown, Prompter) is retired with
  `retireAfterHandoff`, never hidden before the next item commits. AirPlay / HDMI only, not the Apple TV app.
- **Slide designer on iPhone** (2026-12-30, `SlideDesigner/`, `iPhoneMainViewController+Slide.swift`): + ▸ Slide and a designed
  slide's card menu (Edit Slide…, Duplicate Slide; Show page only). A slide is an ordinary PNG whose design (JSON, pictures
  included) sits in a private chunk `ecSd` right after IHDR: the same file format as the Mac (eclipsepro
  `Templates/SlideDesigner`; `SlideDesign*.swift` and `SlideDesignerModel*` are copies, keep them in step). The file must
  keep its bytes and its `.png` name: go through `addMedia(localURL:)`, never a `UIImage` path (`MediaValidator.stillData`
  re-encodes and drops the design). An edit is saved as a NEW picture swapped into the old one's place
  (`LocalAlbumStore.replaceItem`), because other devices never re-download a picture id they already have; the old picture is
  deleted unless another Show or a slideshow still uses it. With an Apple TV linked, a live slide keeps the old picture until
  its card is tapped again. Exports strip the design (`SlideCards.exportCopy`). Saved templates (2026-12-30, `SlideTemplateStore`, JSON files in Application Support/SlideTemplates, this device only, like the Mac: no sync): designer ⋯ ▸ Save as Template…; + ▸ Slide shows a chooser (Start Blank + Your Templates) only once a template exists. Tried in the simulator; not yet tried with
  iCloud against the Mac, on AirPlay, or with an Apple TV. Not on iPhone: copy and paste between slides.
- Words on the live controls (iPhone, 2027-01-01, owner): the row above the preview reads Screenshot · Lock · Freeze ·
  Black (White when that colour is picked), in the tabs' type with smaller icons; the control is still called Blackout
  elsewhere. In the sideways column the words are 2 pt smaller (`LiveControlsRowView`); the row swipes sideways if
  large text makes it too wide. iPad keeps icons in the header. Seen on an iPhone 17e simulator, not a real phone.
- Screen Fit on an overlay (2027-01-01): Fit / Fill show for every overlay, even one shaped like the screen (the way back to
  full screen after Size shrinks it), and Fit / Fill / Custom move the overlay (`realignMediaOverlay`).
