ASSETS FOR angelosathanasakis.com
=================================

Drop files here using exactly these names. Each one replaces a dashed
placeholder box on the site; both language versions share the same file, so
you only supply each asset once.

`./tools/check.ps1` fails at launch while any placeholder survives, and it
also fails any <img> missing width, height or alt.


⚠ ONE RULE BEFORE ANYTHING ELSE
-------------------------------

DO NOT SCREENSHOT THE REAL CLIENT SYSTEMS.

A screenshot of the live catalogue assistant shows real SKUs, real prices and
a real client's interface. The HR one shows real candidates. That is a far
bigger disclosure than any sentence on the page, and it cannot be taken back
once it is on a public URL and in someone's cache.

Build a sanitised mock instead: same layout, invented products, invented
names. It communicates the identical thing and discloses nothing.

If a mock is too much work, skip the UI images entirely. The architecture
diagrams carry more weight with the people you are trying to reach anyway.


PORTRAIT
--------

angelos.jpg              1200 × 1500  (4:5 portrait)
    Used twice: home hero, and the about page.

    Getting a usable one on a phone:
      - Face a window, no flash. Overhead office lighting is the enemy.
      - Plain wall, or a background far enough behind you to blur.
      - Chest-up. Slight angle to the camera, eyes to the lens.
      - Plain clothing, no logos or fine patterns.
      - Portrait mode is fine. You do not need a studio.
      - Take thirty, keep one.
      - Use the SAME photo on LinkedIn. Being recognisable across both is
        worth more than either photo being perfect.

story.jpg                 800 × 800   (square), OPTIONAL
    Home page, next to the hospitality section. A hotel, Athens, something
    from the previous career. Delete the placeholder if you skip it.


CASE STUDY CARD IMAGES
----------------------

1200 × 675 (16:9). These appear on the home page grid. Abstract or
diagrammatic is fine, since they are visual anchors, not documentation.

case-catalogue.jpg
case-hr.jpg
case-manuals.jpg
case-observability.jpg


ARCHITECTURE DIAGRAMS
---------------------

1600 × 800. SVG preferred, because it stays sharp and scales without a second file.

catalogue-architecture.svg
hr-architecture.svg
manuals-architecture.svg
observability-architecture.svg

    Draw them in Excalidraw or draw.io with the official AWS icons.
    Keep each to a single screen: boxes, arrows, no clutter. The flow
    diagrams already on the page are the content, and these are the richer
    version of the same thing.

    Export at 2x if you use PNG instead.


UI IMAGES: SANITISED MOCKS ONLY
--------------------------------

1600 × 900. See the rule at the top of this file.

catalogue-ui.png
hr-ui.png
manuals-ui.png


WHEN YOU ADD THEM
-----------------

- width and height attributes on every <img>, AND height:auto in CSS.
  The attributes reserve space and stop layout shift, but they map to the
  CSS width/height properties, so with max-width:100% capping the width, the
  height stays pinned at the attribute value and the image stretches. The
  two always go together.

- loading="lazy" on everything below the fold and NOTHING above it. Decide
  per role, not per filename: the same asset can be a small card image on
  one page and the hero on another. Lazy-loading an LCP image makes things
  worse.

- alt text that describes the content. Empty alt="" only for genuinely
  decorative images, with a comment saying why.

- WebP or AVIF with a JPEG fallback. Export at 2x for retina, then compress.
  Nothing here should exceed ~200 KB.
