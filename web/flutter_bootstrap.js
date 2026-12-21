"use strict";
{{flutter_js}}
{{flutter_build_config}}

// The page's copy of the loading screen (index.html, loading_screen.js)
// stays over the app until the app has drawn its first frame, its own
// loading screen, which looks the same. The app loads the assets it needs
// itself: the page preloads none.
window.addEventListener(
  'flutter-first-frame',
  () => document.getElementById('loading-screen')?.remove(),
  { once: true },
);

_flutter.loader.load();
