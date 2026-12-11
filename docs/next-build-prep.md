# Ready for the next TestFlight build (branch claude/next-build-prep)

Build 2026121101 plus two branches that had never been run. Checked 2026-12-11: builds with Xcode 27.2,
1760 iPhone unit tests pass, both tried by hand in the iPhone 17 simulator.

- claude/keen-pascal-cv276b: hero video controls under the picture. Works in the simulator.
- claude/happy-ptolemy-uyeocn: Screen Size per Show, New Show sheet with a Display choice. Works in the simulator.
  **Before this goes in a TestFlight build**: deploy Show record fields `screenWidth` and `screenHeight` to
  Production in the CloudKit Console (container iCloud.com.mobleypro.eclipse.EclipseiPhone), or Shows with a
  custom size fail to save to iCloud. The Mac's matching change is on eclipsepro branch
  claude/happy-ptolemy-uyeocn, not yet on its main; a Mac without it ignores the size.

Left out: claude/busy-bardeen-swamrn (video links play in the hero). Build 2026121101 already does this through
claude/web-video-preview-fit (which also has Fit / Fill and error messages); the two change the same three files
in different ways. Take anything still wanted from it by hand, do not merge it.

Not checked: a real phone, Vertical, a TV or AirPlay screen connected, iCloud sync of the size.
