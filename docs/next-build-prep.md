# Ready for the next TestFlight build (branch claude/next-build-prep)

Build 2026121102 (see docs/testflight-2026121102.md) plus the two branches below. Checked 2026-12-12: builds with
Xcode 27.2, 1768 iPhone unit tests pass on this exact set. The owner asked for both in the next build (2026-12-12).
Nothing here has been uploaded.

- claude/youtube-captions-off (3438085): YouTube videos start with captions off. Tried in the iPhone 17 Pro simulator
  on its own branch: with captions forced on they show without the fix and are gone with it.
- claude/scrub-preview (5699e50): dragging the video scrubber shows a small picture and the time above the knob, for
  library videos (a file on the phone). Tried in the simulator on its own branch with the phone playing the video.
  No preview for YouTube / Vimeo or direct-file video links.

Not checked: a real phone; the two together by hand (tests only); the scrub preview with a TV or AirPlay screen
playing the video, in Vertical, or with a long, heavy video.
