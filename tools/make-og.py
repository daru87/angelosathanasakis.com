"""
Generate the Open Graph share cards.

Every page gets its own 1200x630 PNG. A shared case study should not preview as
the home page, because the preview is the only thing most people will read.

Why a generated PNG and not the SVG the rest of the site uses: LinkedIn and
Facebook do not render SVG for og:image. It has to be raster, and it has to be
an absolute URL.

Cards are built from the same tokens as styles.css, so the preview and the page
it opens look like the same site. If the palette moves, move it here too.

Usage:
    python tools/make-og.py

Output: site/assets/og/*.png
"""

import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    sys.exit("Pillow is required: python -m pip install pillow")

W, H = 1200, 630
REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "site" / "assets" / "og"

# Straight from the night theme in styles.css.
BG        = (13, 20, 32)
BG_GLOW   = (16, 29, 51)
BRAND     = (245, 159, 26)
TEXT      = (233, 238, 246)
TEXT_DIM  = (181, 195, 214)
MUTED     = (131, 149, 173)
HAIRLINE  = (46, 61, 85)

FONTS = "C:/Windows/Fonts"
def font(name, size):
    return ImageFont.truetype(f"{FONTS}/{name}", size)

BOLD, SEMI, REG = "segoeuib.ttf", "seguisb.ttf", "segoeui.ttf"

# page path -> (eyebrow, headline, footnote)
CARDS = {
    "home": ("SOLUTIONS ARCHITECT · GENAI & AWS",
             "Angelos Athanasakis",
             "Three GenAI systems live in production · 11x AWS Certified"),
    "about": ("ABOUT",
              "Fifteen years before the first line of Terraform",
              "Hospitality to production GenAI on AWS"),
    "case-catalogue": ("CASE STUDY",
                       "Natural-language search across a 150,000-SKU catalogue",
                       "Amazon Bedrock · RAG · fully serverless"),
    "case-hr": ("CASE STUDY",
                "Candidate screening, from hours to minutes",
                "1,000 CVs · retrieval agent · private VPC over client VPN"),
    "case-manuals": ("CASE STUDY",
                     "Making 500 pages of accounting policy answerable",
                     "Grounded answers, every one cited to its source page"),
    "case-observability": ("CASE STUDY",
                           "Observability across 100 AWS accounts",
                           "EventBridge · Lambda · alarms that attach themselves"),

    "el/home": ("SOLUTIONS ARCHITECT · GENAI & AWS",
                "Άγγελος Αθανασάκης",
                "Τρία συστήματα GenAI σε παραγωγή · 11x AWS Certified"),
    "el/about": ("ΣΧΕΤΙΚΑ",
                 "Δεκαπέντε χρόνια πριν την πρώτη γραμμή Terraform",
                 "Από τον τουρισμό στο production GenAI πάνω σε AWS"),
    "el/case-catalogue": ("CASE STUDY",
                          "Αναζήτηση σε φυσική γλώσσα σε κατάλογο 150.000 SKU",
                          "Amazon Bedrock · RAG · πλήρως serverless"),
    "el/case-hr": ("CASE STUDY",
                   "Αξιολόγηση υποψηφίων, από ώρες σε λεπτά",
                   "1.000 βιογραφικά · retrieval agent · ιδιωτικό VPC μέσω VPN"),
    "el/case-manuals": ("CASE STUDY",
                        "500 σελίδες λογιστικής πολιτικής, με απαντήσεις",
                        "Κάθε απάντηση με παραπομπή στη σελίδα προέλευσης"),
    "el/case-observability": ("CASE STUDY",
                              "Observability σε 100 AWS accounts",
                              "EventBridge · Lambda · alarms που μπαίνουν μόνα τους"),
}


def wrap(draw, text, fnt, max_width):
    words, lines, line = text.split(), [], ""
    for w in words:
        trial = f"{line} {w}".strip()
        if draw.textlength(trial, font=fnt) <= max_width:
            line = trial
        else:
            if line:
                lines.append(line)
            line = w
    if line:
        lines.append(line)
    return lines


def background():
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img, "RGBA")

    # Two offset washes rather than one, the same trick the page uses to give
    # the dark surface some depth instead of a flat block.
    for r, a in ((520, 26), (360, 22), (220, 20)):
        d.ellipse([W - 300 - r, -200 - r, W - 300 + r, -200 + r],
                  fill=(*BG_GLOW, a))
    for r, a in ((460, 22), (300, 18)):
        d.ellipse([180 - r, H + 120 - r, 180 + r, H + 120 + r],
                  fill=(*BRAND, a // 3))

    # Dot grid, matching the page texture.
    for y in range(0, H, 26):
        for x in range(0, W, 26):
            d.point((x, y), fill=(255, 255, 255, 10))

    # Brand rule down the left edge. The card should be recognisable as this
    # site from across a feed, before anyone reads a word of it.
    d.rectangle([0, 0, 9, H], fill=BRAND)
    return img


def build(name, eyebrow, headline, footnote):
    img = background()
    d = ImageDraw.Draw(img, "RGBA")

    x = 88
    right = W - 88
    maxw = right - x

    d.text((x, 92), eyebrow, font=font(SEMI, 25), fill=BRAND)

    # Shrink to fit rather than truncate. A cut-off headline in a preview reads
    # as a broken page.
    for size in (74, 66, 60, 54, 48, 44):
        f = font(BOLD, size)
        lines = wrap(d, headline, f, maxw)
        if len(lines) <= 3:
            break
    y = 168
    for line in lines:
        d.text((x, y), line, font=f, fill=TEXT)
        y += int(size * 1.16)

    d.line([x, H - 176, x + 132, H - 176], fill=BRAND, width=4)

    fn = font(REG, 29)
    for line in wrap(d, footnote, fn, maxw)[:2]:
        d.text((x, H - 148), line, font=fn, fill=TEXT_DIM)

    d.line([x, H - 92, right, H - 92], fill=HAIRLINE, width=1)
    d.text((x, H - 68), "angelosathanasakis.com", font=font(SEMI, 26), fill=MUTED)

    # The Greek tree is a real translation, not a toggle, so the card follows.
    label = "Αθήνα, Ελλάδα" if name.startswith("el/") else "Athens, Greece"
    lf = font(REG, 26)
    d.text((right - d.textlength(label, font=lf), H - 68), label, font=lf, fill=MUTED)

    path = OUT / f"{name.replace('/', '-')}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG", optimize=True)
    return path


def main():
    made = []
    for name, (eyebrow, headline, footnote) in CARDS.items():
        p = build(name, eyebrow, headline, footnote)
        made.append(p)
        print(f"  {p.relative_to(REPO).as_posix():44s} {p.stat().st_size // 1024:>4d} KB")
    print(f"\n{len(made)} cards written to {OUT.relative_to(REPO).as_posix()}")
    print("Now run the meta-tag step, then ./deploy.ps1")


if __name__ == "__main__":
    raise SystemExit(main())
