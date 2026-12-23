//
//  EclipseWebScrollSync.swift
//  Eclipse
//
//  Copyright © 2026 Moxie LLC. All rights reserved.
//
//  Description: Many sites don't scroll the page itself: the page stays put and a
//               panel inside it scrolls. The web view's scroll view never moves
//               then, so `WebViewportMirror` has nothing to send and the TV stayed
//               at the top. The phone page reports which panel moved and how far
//               (as fractions), and the TV page moves the same panel.
//  Thread Safety: Value type; the scripts run on the web views' main thread.
//

import Foundation

/// Bridges scrolling inside a page's own panels from the phone to the AirPlay page.
enum EclipseWebScrollSync {

    static let messageName = "eclipseScroll"

    /// Which panel moved and where it now sits.
    struct Event: Codable, Equatable {
        /// CSS selector of the panel.
        var path: String
        /// 0 = left edge, 1 = right edge.
        var x: Double
        /// 0 = top, 1 = bottom.
        var y: Double

        init?(messageBody: Any) {
            guard let dict = messageBody as? [String: Any],
                  let path = dict["path"] as? String, !path.isEmpty,
                  let x = dict["x"] as? Double, let y = dict["y"] as? Double
            else { return nil }
            self.path = path
            self.x = min(max(x, 0), 1)
            self.y = min(max(y, 0), 1)
        }
    }

    /// Injected into the phone page. The page's own scroll is left to
    /// `WebViewportMirror`; this only reports panels, at most once a frame each.
    static let reporterJavaScript = """
    (function() {
      if (window.__eclipseScrollInstalled) { return; }
      window.__eclipseScrollInstalled = true;
      var pending = new Set();

      function path(el) {
        var parts = [];
        while (el && el.nodeType === 1 && el !== document.documentElement) {
          if (el.id && window.CSS && CSS.escape) {
            var byId = '#' + CSS.escape(el.id);
            if (document.querySelectorAll(byId).length === 1) {
              parts.unshift(byId);
              return parts.join(' > ');
            }
          }
          var n = 1;
          for (var s = el.previousElementSibling; s; s = s.previousElementSibling) {
            if (s.localName === el.localName) { n += 1; }
          }
          parts.unshift(CSS.escape(el.localName) + ':nth-of-type(' + n + ')');
          el = el.parentElement;
        }
        parts.unshift(':root');
        return parts.join(' > ');
      }

      function flush() {
        pending.forEach(function(el) {
          var maxX = el.scrollWidth - el.clientWidth;
          var maxY = el.scrollHeight - el.clientHeight;
          try {
            webkit.messageHandlers['\(messageName)'].postMessage({
              path: path(el),
              x: maxX > 0 ? el.scrollLeft / maxX : 0,
              y: maxY > 0 ? el.scrollTop / maxY : 0
            });
          } catch (e) {}
        });
        pending.clear();
      }

      document.addEventListener('scroll', function(event) {
        var el = event.target;
        if (!el || el.nodeType !== 1 || el === document.scrollingElement) { return; }
        if (!pending.size) { requestAnimationFrame(flush); }
        pending.add(el);
      }, { capture: true, passive: true });
    })();
    """

    /// JS that moves the same panel on the AirPlay page.
    static func applyJavaScript(for event: Event) -> String? {
        guard let data = try? JSONEncoder().encode(event),
              let json = String(data: data, encoding: .utf8) else { return nil }
        return """
        (function(msg) {
          var el = document.querySelector(msg.path);
          if (!el) { return; }
          el.scrollTo({
            left: msg.x * Math.max(0, el.scrollWidth - el.clientWidth),
            top: msg.y * Math.max(0, el.scrollHeight - el.clientHeight),
            behavior: 'instant'
          });
        })(\(json));
        """
    }
}
