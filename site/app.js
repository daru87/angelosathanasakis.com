/* Progressive enhancement only. Every section is readable and navigable
   with this file blocked. No dependencies, no build step. */

(function () {
  'use strict';

  var reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* ---------------------------------------------------------------- theme */

  var toggle = document.querySelector('.theme-btn');

  function currentTheme() {
    var set = document.documentElement.getAttribute('data-theme');
    if (set) return set;
    return window.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark';
  }

  if (toggle) {
    toggle.addEventListener('click', function () {
      var next = currentTheme() === 'dark' ? 'light' : 'dark';
      document.documentElement.setAttribute('data-theme', next);
      toggle.setAttribute('aria-label', 'Switch to ' + (next === 'dark' ? 'light' : 'dark') + ' theme');
      try { localStorage.setItem('theme', next); } catch (e) { /* non-fatal */ }
    });
  }

  /* ------------------------------------------------- nav shadow on scroll */

  var nav = document.querySelector('.nav');

  if (nav) {
    var setScrolled = function () {
      nav.setAttribute('data-scrolled', window.scrollY > 8 ? 'true' : 'false');
    };
    setScrolled();
    window.addEventListener('scroll', setScrolled, { passive: true });
  }

  /* ------------------------------------------------------- scroll progress */

  // Built here rather than in the markup: it is purely decorative, so someone
  // with JavaScript disabled should not have an inert bar sitting in the DOM.
  if (!reduceMotion) {
    var bar = document.createElement('div');
    bar.className = 'progress';
    bar.setAttribute('aria-hidden', 'true');
    document.body.appendChild(bar);

    var ticking = false;

    var drawProgress = function () {
      var max = document.documentElement.scrollHeight - window.innerHeight;
      var ratio = max > 0 ? window.scrollY / max : 0;
      // element.style writes to the CSSOM. That is not an inline style
      // attribute, so style-src 'self' does not block it.
      bar.style.transform = 'scaleX(' + ratio.toFixed(4) + ')';
      ticking = false;
    };

    window.addEventListener('scroll', function () {
      if (ticking) return;
      ticking = true;
      requestAnimationFrame(drawProgress);
    }, { passive: true });

    window.addEventListener('resize', drawProgress, { passive: true });
    drawProgress();
  }

  /* ------------------------------------------- reaching the bottom of a page */

  // Fires once when the reader actually gets to the end, and re-arms only after
  // they have gone a decent way back up, so it is a reward rather than a thing
  // that retriggers every time a rubber-band scroll nudges the last pixel.
  if (!reduceMotion) {
    var celebrated = false;

    var celebrate = function () {
      var wrap = document.createElement('div');
      wrap.className = 'deploy';
      wrap.setAttribute('aria-hidden', 'true');

      // The theme is read exactly once, here, and stamped on as an attribute.
      // Nothing re-reads it, so toggling the theme mid-run leaves this alone
      // and it finishes in the theme it began in.
      wrap.setAttribute('data-theme-lock', currentTheme());

      // Same three stages as the real deploy for this site.
      var stages = ['check', 'build', 'deploy'];
      var at = 60;

      stages.forEach(function (name, i) {
        if (i > 0) {
          var ln = document.createElement('span');
          ln.className = 'ln';
          ln.style.setProperty('--at', at + 'ms');
          wrap.appendChild(ln);
          at += 170;
        }

        var stg = document.createElement('span');
        stg.className = 'stg';
        // Set on the stage, inherited by the dot, so the tick lands with it.
        stg.style.setProperty('--at', at + 'ms');

        var dot = document.createElement('span');
        dot.className = 'dot';
        stg.appendChild(dot);
        stg.appendChild(document.createTextNode(name));

        wrap.appendChild(stg);
        at += 185;
      });

      var done = document.createElement('span');
      done.className = 'done';
      done.style.setProperty('--at', (at + 70) + 'ms');
      done.textContent = 'passed';
      wrap.appendChild(done);

      document.body.appendChild(wrap);
      // Fade-out starts at 2.35s and takes 0.42s, so 2.9s is safely after it.
      window.setTimeout(function () { wrap.remove(); }, 2900);
    };

    var checkBottom = function () {
      var fromBottom = document.documentElement.scrollHeight -
                       (window.scrollY + window.innerHeight);

      if (!celebrated && fromBottom <= 4) {
        celebrated = true;
        celebrate();
      } else if (celebrated && fromBottom > 500) {
        celebrated = false;
      }
    };

    window.addEventListener('scroll', checkBottom, { passive: true });
    window.addEventListener('resize', checkBottom, { passive: true });
  }

  /* ------------------------------------------- keep your place across langs */

  // Switching language is a real navigation to a real URL, which is what keeps
  // both languages indexable. That should not cost the reader their position.
  //
  // Two mechanisms, in order of accuracy:
  //   1. If a section with an id is at the top of the viewport, jump straight
  //      to the same id on the other page. Exact, because the section order is
  //      identical in both languages.
  //   2. Otherwise remember how far down the page you were, as a fraction, and
  //      restore that. Approximate, because Greek runs longer than English,
  //      but far better than landing back at the top.

  var otherLang = document.querySelector('.lang a:not([aria-current])');

  if (otherLang) {
    otherLang.addEventListener('click', function () {
      var anchors = document.querySelectorAll('main [id], section[id]');
      var best = null;

      Array.prototype.forEach.call(anchors, function (el) {
        var t = el.getBoundingClientRect().top;
        // Anything at or just above the top of the viewport is what you are
        // currently reading. Take the lowest such element.
        if (t <= 120 && (!best || t > best.getBoundingClientRect().top)) best = el;
      });

      if (best && best.id) {
        this.href = this.href.split('#')[0] + '#' + best.id;
        return;
      }

      var max = document.documentElement.scrollHeight - window.innerHeight;
      try {
        sessionStorage.setItem('lang-scroll', max > 0 ? (window.scrollY / max).toFixed(4) : '0');
      } catch (e) { /* private browsing */ }
    });
  }

  // Restore the fraction on arrival, unless a hash already decided where to go.
  try {
    var saved = sessionStorage.getItem('lang-scroll');
    if (saved !== null) {
      sessionStorage.removeItem('lang-scroll');
      if (!location.hash && parseFloat(saved) > 0) {
        // DOMContentLoaded rather than load: the layout is settled by then
        // (every image on the page carries width and height) and it happens
        // early enough that the jump is not visible.
        document.addEventListener('DOMContentLoaded', function () {
          var root = document.documentElement;
          var max = root.scrollHeight - window.innerHeight;
          window.scrollTo(0, max * parseFloat(saved));
        });
      }
    }
  } catch (e) { /* private browsing */ }

  /* ---------------------------------------------------------- back to top */

  // An arrow, not the monogram. The control has one job and the icon should
  // say what it does rather than who the site belongs to.
  var top = document.createElement('button');
  top.className = 'totop';
  top.type = 'button';
  top.setAttribute('aria-label', document.documentElement.lang === 'el'
    ? 'Επιστροφή στην κορυφή'
    : 'Back to top');
  top.innerHTML =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.25" ' +
    'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
    '<path d="M12 19V5M5 12l7-7 7 7"/></svg>';
  document.body.appendChild(top);

  top.addEventListener('click', function () {
    window.scrollTo({ top: 0, behavior: reduceMotion ? 'auto' : 'smooth' });
  });

  var showTop = function () {
    top.setAttribute('data-show', window.scrollY > 420 ? 'true' : 'false');
  };
  showTop();
  window.addEventListener('scroll', showTop, { passive: true });

  /* -------------------------------------------------------------- scrollspy */

  var links = Array.prototype.slice.call(document.querySelectorAll('.nav-links a[href^="#"]'));
  var sections = links
    .map(function (a) { return document.querySelector(a.getAttribute('href')); })
    .filter(Boolean);

  if (sections.length && 'IntersectionObserver' in window) {

    var setCurrent = function (href) {
      links.forEach(function (a) {
        a.setAttribute('aria-current', a.getAttribute('href') === href ? 'true' : 'false');
      });
    };

    // The last section can never satisfy the observer band: the page runs out
    // of scroll before its top reaches it, so the final nav item would never
    // light up. Reaching the bottom of the document means you are looking at
    // the last section, whatever the geometry says.
    var atBottom = function () {
      return window.innerHeight + window.scrollY >=
             document.documentElement.scrollHeight - 4;
    };

    var lastHref = links[links.length - 1].getAttribute('href');

    // Band near the top of the viewport, so the highlighted link matches the
    // section actually being read rather than one merely on screen.
    var spy = new IntersectionObserver(function (entries) {
      if (atBottom()) return;              // the bottom rule wins
      entries.forEach(function (entry) {
        if (entry.isIntersecting) setCurrent('#' + entry.target.id);
      });
    }, { rootMargin: '-15% 0px -70% 0px', threshold: 0 });

    sections.forEach(function (s) { spy.observe(s); });

    window.addEventListener('scroll', function () {
      if (atBottom()) setCurrent(lastHref);
    }, { passive: true });
  }

  /* ------------------------------------------------------ reveal on scroll */

  var revealables = document.querySelectorAll('.reveal');

  if (reduceMotion || !('IntersectionObserver' in window)) {
    Array.prototype.forEach.call(revealables, function (el) { el.classList.add('in'); });
  } else {
    var reveal = new IntersectionObserver(function (entries, obs) {
      entries.forEach(function (entry) {
        if (!entry.isIntersecting) return;
        entry.target.classList.add('in');
        obs.unobserve(entry.target); // animate once, then stop watching
      });
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.05 });

    Array.prototype.forEach.call(revealables, function (el) { reveal.observe(el); });
  }

  /* ------------------------------------------------- restore smooth scroll */

  // theme.js disabled it before paint so the arrival at an anchor is instant.
  // Once we are in position, hand smooth scrolling back for in-page links.
  window.addEventListener('load', function () {
    requestAnimationFrame(function () {
      document.documentElement.style.scrollBehavior = '';
    });
  });

  /* -------------------------------------------------------- stat counters */

  var stats = document.querySelectorAll('[data-count]');

  // Follow the page's own language. Hardcoding en-GB rendered 150.000 as
  // "150,000" on the Greek pages, overwriting the correct markup mid-animation.
  var numLocale = document.documentElement.lang === 'el' ? 'el-GR' : 'en-GB';

  function runCount(el) {
    var target = parseFloat(el.getAttribute('data-count'));
    var suffix = el.getAttribute('data-suffix') || '';
    var prefix = el.getAttribute('data-prefix') || '';
    var start = performance.now();
    var dur = 900;

    function frame(now) {
      var p = Math.min((now - start) / dur, 1);
      var eased = 1 - Math.pow(1 - p, 3); // ease-out cubic
      el.textContent = prefix + Math.round(target * eased).toLocaleString(numLocale) + suffix;
      if (p < 1) requestAnimationFrame(frame);
    }
    requestAnimationFrame(frame);
  }

  if (stats.length) {
    if (reduceMotion || !('IntersectionObserver' in window)) {
      // Values are already in the markup; leave them alone.
    } else {
      var counter = new IntersectionObserver(function (entries, obs) {
        entries.forEach(function (entry) {
          if (!entry.isIntersecting) return;
          runCount(entry.target);
          obs.unobserve(entry.target);
        });
      }, { threshold: 0.6 });

      Array.prototype.forEach.call(stats, function (el) { counter.observe(el); });
    }
  }
})();
