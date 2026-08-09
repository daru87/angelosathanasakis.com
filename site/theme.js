/* Loaded synchronously in <head>, before paint, so a stored theme preference
   never flashes the wrong colours. Deliberately tiny and dependency-free. */
(function () {
  document.documentElement.classList.remove('no-js');

  // scroll-behavior: smooth makes the browser *animate* its jump to a #hash on
  // load, which reads as the page opening at the top and then scrolling down.
  // Switched off here, before first paint, so arriving at an anchor is
  // instantaneous. app.js turns it back on once the page has settled, which
  // keeps smooth scrolling for in-page links.
  document.documentElement.style.scrollBehavior = 'auto';
  try {
    var t = localStorage.getItem('theme');
    if (t === 'dark' || t === 'light') {
      document.documentElement.setAttribute('data-theme', t);
    }
  } catch (e) {
    /* Private browsing can throw on localStorage access. The system
       preference still applies via prefers-color-scheme, so do nothing. */
  }
})();
