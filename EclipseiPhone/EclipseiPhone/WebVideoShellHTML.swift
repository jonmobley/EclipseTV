//
//  WebVideoShellHTML.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//

import Foundation

/// Bare-bones local HTML that hosts a YouTube / Vimeo embed edge-to-edge.
///
/// Loaded via `loadHTMLString(_:baseURL:)` with the provider origin as `baseURL`
/// so the IFrame API's postMessage origin checks succeed (WKWebView's default
/// `null` origin rejects the player API).
enum WebVideoShellHTML {

    /// Full document for `link`, letterboxed unless `fill`. Returns nil for direct files (those use AVPlayer).
    static func document(for link: WebVideoLink, fill: Bool = false) -> String? {
        switch link {
        case .youTube(let id, let startAt):
            return youTubeDocument(videoId: id, startAt: startAt, fill: fill)
        case .vimeo:
            guard let embedURL = link.embedURL else { return nil }
            return vimeoDocument(embedSrc: embedURL.absoluteString, fill: fill)
        case .directFile:
            return nil
        }
    }

    /// Keeps YouTube's own title, logo, play / pause buttons and dimming off the
    /// picture. `controls: 0` no longer does it, and they are drawn inside
    /// YouTube's frame, so this runs as a user script in every frame. Eclipse's
    /// transport is the only control, and nothing on the page can be touched.
    static let hidePlayerChromeJavaScript = """
    (function() {
      if (!/(^|\\.)youtube(-nocookie)?\\.com$/.test(location.hostname)) { return; }
      var style = document.createElement('style');
      style.textContent = [
        '.ytPlayerControlsContainerHost', '.new-controls', '.player-controls-content',
        '.fullscreen-action-menu', '.fullscreen-controls',
        '.ytp-chrome-top', '.ytp-chrome-bottom', '.ytp-gradient-top',
        '.ytp-gradient-bottom', '.ytp-watermark', '.ytp-large-play-button',
        '.ytp-bezel', '.ytp-bezel-text-wrapper', '.ytp-spinner', '.ytp-pause-overlay',
        '.ytp-ce-element', '.ytp-cards-button', '.iv-branding', '.html5-endscreen'
      ].join(',') + '{display:none !important}';
      (document.head || document.documentElement).appendChild(style);
    })();
    """

    /// Fill: the player keeps the video's shape (16:9 unless the page learns
    /// otherwise) and grows past the screen until no bars are left.
    private static let fitCSS = """
    :root { --ar: 1.77778; }
    body.fill #player { inset: auto; left: 50%; top: 50%;
      transform: translate(-50%, -50%);
      width: max(100vw, calc(100vh * var(--ar)));
      height: max(100vh, calc(100vw / var(--ar))); }
    """

    // MARK: - YouTube

    /// YouTube IFrame API shell. Player posts state on `eclipseWebVideo`.
    ///
    /// `YT.Player` creates its own fullscreen iframe. The document must load with
    /// `WebVideoLink.appIdentityURL` as `baseURL`, and `origin` must match it.
    private static func youTubeDocument(
        videoId: String, startAt: TimeInterval, fill: Bool
    ) -> String {
        let start = max(0, Int(startAt))
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
        <style>
          html, body { margin: 0; padding: 0; background: #000; overflow: hidden;
            width: 100%; height: 100%; }
          #player { position: absolute; inset: 0; width: 100%; height: 100%;
            border: 0; }
          \(fitCSS)
        </style>
        </head>
        <body class="\(fill ? "fill" : "")">
        <div id="player"></div>
        <script>
        var tag = document.createElement('script');
        tag.src = 'https://www.youtube.com/iframe_api';
        tag.onerror = function() { post('error', -1); };
        document.head.appendChild(tag);

        var player = null;
        // What Eclipse last asked for, and how long after a scrub a player that
        // stops by itself is started again.
        var wantsPlay = true;
        var resumeUntil = 0;

        function post(action, code) {
          try {
            if (!window.webkit || !webkit.messageHandlers
                || !webkit.messageHandlers.eclipseWebVideo) { return; }
            var payload = {
              action: action,
              code: code || 0,
              currentTime: 0,
              duration: 0,
              paused: true,
              muted: false
            };
            if (player) {
              try { payload.currentTime = player.getCurrentTime() || 0; } catch (e) {}
              try { payload.duration = player.getDuration() || 0; } catch (e) {}
              try {
                var state = player.getPlayerState();
                payload.paused = state !== 1 && state !== 3;
              } catch (e) {}
              try { payload.muted = !!player.isMuted(); } catch (e) {}
            }
            webkit.messageHandlers.eclipseWebVideo.postMessage(payload);
          } catch (e) {}
        }

        // Captions start off. YouTube turns them on by itself for some videos
        // (the uploader's default, a remembered choice, the device's caption
        // setting) and the embed has no parameter that says "off", so the
        // captions module is unloaded each time the player loads it.
        function captionsOff() {
          if (!player) { return; }
          try { player.unloadModule('captions'); } catch (e) {}
          try { player.unloadModule('cc'); } catch (e) {}
        }

        function onYouTubeIframeAPIReady() {
          player = new YT.Player('player', {
            width: '100%',
            height: '100%',
            videoId: '\(videoId)',
            playerVars: {
              autoplay: 1,
              playsinline: 1,
              rel: 0,
              modestbranding: 1,
              controls: 0,
              enablejsapi: 1,
              origin: window.location.origin,
              widget_referrer: window.location.href,
              start: \(start)
            },
            events: {
              onError: function(e) { post('error', e.data); },
              onReady: function(e) {
                // `autoplay` alone is sometimes ignored; asking is not.
                e.target.playVideo();
                captionsOff();
                post('ready');
                setInterval(function() {
                  if (!player) { return; }
                  try {
                    if (player.getPlayerState() === 1) { post('timeupdate'); }
                  } catch (err) {}
                }, 500);
              },
              onApiChange: function() { captionsOff(); },
              onStateChange: function(e) {
                // Seeking can leave YouTube unstarted (-1), paused (2) or cued (5).
                if (wantsPlay && Date.now() < resumeUntil
                    && (e.data === -1 || e.data === 2 || e.data === 5)) {
                  e.target.playVideo();
                }
                if (e.data === 1) { captionsOff(); }
                var map = { '-1': 'unstarted', 0: 'ended', 1: 'play',
                  2: 'pause', 3: 'buffering', 5: 'cued' };
                post(map[String(e.data)] || 'state');
              }
            }
          });
        }
        window.onYouTubeIframeAPIReady = onYouTubeIframeAPIReady;

        window.__eclipseWebVideo = {
          play: function() {
            wantsPlay = true;
            try { player && player.playVideo(); } catch (e) {}
          },
          pause: function() {
            wantsPlay = false;
            try { player && player.pauseVideo(); } catch (e) {}
          },
          seek: function(t) {
            try {
              if (!player) { return; }
              // A scrub must not leave a playing video stopped.
              resumeUntil = Date.now() + 8000;
              player.seekTo(t, true);
              if (wantsPlay) { player.playVideo(); }
            } catch (e) {}
          },
          mute: function(m) {
            try {
              if (!player) { return; }
              if (m) { player.mute(); } else { player.unMute(); }
            } catch (e) {}
          }
        };
        </script>
        </body>
        </html>
        """
    }

    // MARK: - Vimeo

    /// Vimeo Player.js shell. Same message shape as the YouTube path.
    private static func vimeoDocument(embedSrc: String, fill: Bool) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
        <style>
          html, body { margin: 0; padding: 0; background: #000; overflow: hidden;
            width: 100%; height: 100%; }
          iframe { position: absolute; inset: 0; width: 100%; height: 100%;
            border: 0; }
          \(fitCSS)
        </style>
        </head>
        <body class="\(fill ? "fill" : "")">
        <iframe id="player"
          src="\(embedSrc)"
          allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
          allowfullscreen></iframe>
        <script src="https://player.vimeo.com/api/player.js"></script>
        <script>
        var iframe = document.getElementById('player');
        var player = new Vimeo.Player(iframe);

        function post(action) {
          Promise.all([
            player.getCurrentTime().catch(function() { return 0; }),
            player.getDuration().catch(function() { return 0; }),
            player.getPaused().catch(function() { return true; }),
            player.getMuted().catch(function() { return false; })
          ]).then(function(vals) {
            try {
              if (!window.webkit || !webkit.messageHandlers
                  || !webkit.messageHandlers.eclipseWebVideo) { return; }
              webkit.messageHandlers.eclipseWebVideo.postMessage({
                action: action,
                currentTime: vals[0] || 0,
                duration: vals[1] || 0,
                paused: !!vals[2],
                muted: !!vals[3]
              });
            } catch (e) {}
          });
        }

        player.on('play', function() { post('play'); });
        player.on('pause', function() { post('pause'); });
        player.on('ended', function() { post('ended'); });
        player.on('timeupdate', function() { post('timeupdate'); });
        function fail(code) {
          try {
            webkit.messageHandlers.eclipseWebVideo.postMessage(
              { action: 'error', code: code });
          } catch (e) {}
        }
        // Only these mean the video won't play; others are one failed command.
        player.on('error', function(e) {
          if (e && (e.name === 'PrivacyError' || e.name === 'PasswordError')) { fail(101); }
          if (e && e.name === 'NotFoundError') { fail(100); }
        });
        player.ready().then(function() {
          post('ready');
          Promise.all([player.getVideoWidth(), player.getVideoHeight()]).then(function(s) {
            if (s[0] > 0 && s[1] > 0) {
              document.documentElement.style.setProperty('--ar', s[0] / s[1]);
            }
          }).catch(function() {});
        }).catch(function() { fail(0); });

        window.__eclipseWebVideo = {
          play: function() { player.play().catch(function() {}); },
          pause: function() { player.pause().catch(function() {}); },
          seek: function(t) { player.setCurrentTime(t).catch(function() {}); },
          mute: function(m) { player.setMuted(!!m).catch(function() {}); }
        };
        </script>
        </body>
        </html>
        """
    }
}
