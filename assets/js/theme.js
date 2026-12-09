// Loaded render-blocking in <head>, before the stylesheet, so a visitor who prefers Night never
// sees a Day first frame: the main bundle is deferred, and the CSP allows no inline script. It does
// only what initDarkMode() in app.js does on load; the toggle stays there.
(function () {
  var root = document.documentElement;
  var prefersDark = false;
  var saved = null;
  try {
    prefersDark = window.matchMedia("(prefers-color-scheme: dark)").matches;
    saved = "theme" in localStorage ? localStorage.theme : null;
  } catch (_e) {
    // Storage can be blocked (privacy settings); the system preference still applies.
  }
  var dark = saved === "dark" || (saved === null && prefersDark);
  root.classList.toggle("dark", dark);
  root.classList.toggle("cc--darkmode", dark);
})();
