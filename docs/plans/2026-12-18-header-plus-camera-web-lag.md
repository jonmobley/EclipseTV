# iPhone/iPad: header "+" audit, Camera switch lag, website card freeze / fullscreen black

Written 2026-12-18 from `origin/main` 090eb75 (TestFlight 2026121601), by reading code only.
Timings are estimates; confirm on a device with Instruments (`PerformanceSignposts.swift`).

## How to work

1. `git fetch && git switch -c fix/header-plus-and-switch-lag origin/main`
   (the local checkout is on the old `fix/camera-card-name` branch; this file is untracked, keep it).
2. Do the parts in order; one commit per part. Build and run the unit tests after each
   (all 1127 passed 2026-10-31). Add tests for the pure logic (search-page chrome, URL matching).
3. Follow CLAUDE.md / AGENTS.md (grid-tile menus use `ScrollSafeMenuButton`, TV overlays attach
   to `stageView`, etc.).
4. Do not upload to TestFlight or merge to main. Finish with a short summary of what changed,
   what was measured, and anything left undone.

## Part 1 — Search page shows the previous page's "+" (owner-reported bug)

Cause: `HomeHeaderBar.applyTrailingChrome()` never checks `isSearching`, and
`showSearchPage(animated:)` (`iPhoneMainViewController+HomePaging.swift`) never calls
`headerBar.setTabPage`, so `tabPage` stays on the page search was opened from. From Music you get
Add Music / New Playlist; from Library, Library's "+"; from Show, the Show "+" plus Lock / Freeze / Blackout.

Fix: while the search page is in front, hide every trailing control (addButton, addMusicButton,
addLibraryButton, newShowButton, lock / freeze / blackout). Give the header an explicit
search-page state (set by `showSearchPage` / `searchPageDidSettle`, cleared by `homeTabDidSettle` /
`endPageSearch`) rather than inferring it. Result filtering on a real page (`searchingTab != nil`)
keeps that page's controls.

## Part 2 — Other "+" menus

- Show "+" (`makeAddMenu`, `iPhoneMainViewController+MediaActions.swift`, also the grid "+" tile via
  `addMenuProvider`): 11+ items flat. Merge Image + Video into "Photos & Videos" (as Library does).
  Group inline: Media (Photos & Videos, Website, PDF, Media Library) · Show tools (Slideshow, Countdown,
  Prompter, Poll, Q&A, Template…) · Restore (removed Camera / Screensaver / Background / PTZ).
  Build it at open time with `UIDeferredMenuElement.uncached` so `openShowId` and the restore list are
  never stale (today it is captured when `refreshLibraryMenu` last ran).
- Fix the doc comment above `makeLibraryAddMenu`, which describes the Show menu.
- Library "+" (`makeLibraryAddMenu`): add Website (saves to Library, not the open Show).
- Music "+" (`AudioLibraryViewController.presentAddMenu`): a `UIAlertController` action sheet; make it
  a `UIMenu` on the header button like the others (Add Music, New Playlist).
- iPad regular width (destination tabs): only the Show "+" exists. Library / Music destinations should
  get their own "+" like the phone pages.

## Part 3 — Camera ⇄ other card switching lag

Causes:
1. Leaving Camera stops capture: `ExternalDisplayManager.tearDown(.camera)` → `CameraManager.stopSession()`.
   Then `cameraDidEndNotification` → `LibraryGridViewController.warmHomeCameraPreview()` →
   `prepareAndStart()` starts it again at once. Every switch = stop + reconfigure + start on
   `sessionQueue`; a quick tap back waits behind it.
2. Back to Camera with the session not running, `startCameraLiveOnOutput`
   (`LibraryGridViewController+OverlayLive.swift`) waits for `prepareAndStart` before switching
   (cold start ~0.5–1.5 s, retry loop up to ~1.8 s more).
3. `AVCaptureVideoPreviewLayer.session` is swapped on the main thread on each switch
   (`HomeCameraTilePreview.unbind`, `PresentationViewController.showCamera/hideCamera` →
   `CameraPreviewView.attach/detach`); each swap rebuilds the capture graph and stalls main.
   `reloadLibraryGrid()` (three `reloadData` + `layoutIfNeeded`) on every card tap re-runs
   `configureCamera` on the tile.

Fix:
- Keep the session running while the open Show has a Camera card (and the app is active). Stop it
  only on leaving the Show, backgrounding, interruption, or the card being removed. `tearDown(.camera)`
  hides the camera layer but does not stop capture in that case.
- Keep the TV's camera preview layer bound; show/hide its container instead of attach/detach.
  Leave detach for real teardown.
- `startCameraLiveOnOutput`: when running, cut immediately (already does); when not, switch right
  away to the last frame and swap to live when the session reports running, instead of waiting.
- Check `CameraLiveViewController.hardwarePreviewPaintDelay` in `finishCommitWhenPrimaryVisible`
  is not adding avoidable hold time.

## Part 4 — Website card freezes / fullscreen black for seconds

Causes:
1. Redirected bookmarks reload from scratch every time. `WarmWebSession.needsLoad` compares
   `web.url.absoluteString` to the saved URL exactly; most sites redirect (https, www, trailing
   slash, params), so it never matches. `presentWebPageLive` and `presentWebPage` both call
   `WarmWebSessionPool.warmIfNeeded(for:)` → `warm(url: page.url)` → full reload, so the fullscreen
   stage is black until it repaints, and any browsing the user did is thrown away.
2. Card tap does all of this on main at once: create the phone WKWebView (if not warm), create a
   second WKWebView for the TV in `installIncomingWeb` (the TV one is destroyed by
   `teardownWeb` when leaving a website, so every return rebuilds it), `reloadLibraryGrid()`,
   and `refreshLiveHeader()` re-attaching the hero preview.
3. Landscape Display Mode fullscreen: `WebRemoteViewController` presents upright, stays black via
   `updateOrientationCover`, and only requests the turn in `viewDidAppear` → present animation +
   rotation + 0.18 s fade, ≥ ~1 s of black by design.

Fix:
- Record the settled URL after the first successful load (`didFinish`) and treat the page as loaded
  when the saved URL is unchanged; only reload when the bookmark's URL itself changed or the view has
  never loaded. Never reset a page the user navigated in just because the card was tapped.
  Add unit tests for the matching (redirect to https / www / trailing slash counts as loaded).
- Replace `reloadLibraryGrid()` on live changes with reconfiguring only the cards whose live state
  changed (old live + new live) — applies to Camera taps too.
- TV side: on leaving a website, hide the TV web view (`hideWeb`) instead of `teardownWeb` so a return
  reuses it (the `webRequestedURL == url` fast path in `installIncomingWeb` then applies). Keep the
  pool's web-view cap in mind; tear down after a timeout or under memory pressure.
- Create web views after the tap's haptic/animation (next runloop) so the tap paints first.
- Fullscreen in Landscape: present already in the Display Mode orientation
  (`preferredInterfaceOrientationForPresentation` with `holdsDisplayModeOrientation = true` before
  presenting), or show the page immediately and let the rotation animate it. Keep the iPad behaviour.

## Done when

- Search page: no "+" (and no Lock/Freeze/Blackout); every other page's "+" unchanged except Part 2.
- Camera → photo → Camera on AirPlay is an immediate cut both ways, no black.
- Tapping a website card never blocks touches; opening fullscreen shows the page (no multi-second
  black) for a redirecting site like `http://apple.com`.
- Unit tests pass; before/after signpost numbers for card tap → live in the summary.
