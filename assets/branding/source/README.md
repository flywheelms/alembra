# Brand asset sources

Everything in `assets/branding/` (and the app icons in `app/web/` and `app/linux/runner/resources/`) is generated. Do not edit generated files by hand.

| File | Purpose |
| :--- | :--- |
| `build.py` | Builds every SVG, PNG, and app icon. Run `python3 assets/branding/source/build.py`. Needs Python 3; PNGs also need ImageMagick with librsvg. |
| `text-outlines.json` | The wordmark and tagline as outlines (Inter Bold 56 px with −0.02em tracking; Inter Regular 15 px). |
| `outline_text.py` | Regenerates `text-outlines.json` when the text changes. Needs `fontTools`, `uharfbuzz`, and Inter 4.x static TTFs: `python3 outline_text.py <dir with Inter-Bold.ttf and Inter-Regular.ttf> > text-outlines.json` |
| `app-icon.svg`, `app-icon-maskable.svg`, `social-preview.svg` | Generated intermediates for the PNGs. |

See [docs/BrandGuidelines.md](../../../docs/BrandGuidelines.md).
