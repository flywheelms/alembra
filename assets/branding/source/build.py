#!/usr/bin/env python3
"""Builds every Alembra brand asset from one definition (docs/BrandGuidelines.md).

    python3 assets/branding/source/build.py

Writes the SVGs in assets/branding/, the PNGs in assets/branding/png/, and the
app icons in app/web/ and app/linux/. SVGs need only Python 3 (standard library);
PNGs also need ImageMagick (`convert`) with librsvg.

The wordmark and tagline are stored as outlines in text-outlines.json, so no SVG
depends on a font being installed. To change the text, regenerate that file with
outline_text.py (needs fontTools, uharfbuzz, and Inter's static TTFs).
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
BRAND = HERE.parent
REPO = BRAND.parent.parent

# ── Palette (the Roster Palette) ─────────────────────────────────────────────
TEAM = "#2F62F0"  # Team Cobalt: Team LLMs (AlembraTeam / AlembraEnterprise)
LOCAL = "#1FCB95"  # Local Emerald: local open-weight models on your own GPU
FRONTIER = "#DE3F4C"  # Frontier Coral: frontier cloud models
MEMORY = "#F7AA2A"  # Memory Amber: retained memory, Winners (SFT facet)
MEMORY_DEEP = "#CF7A0A"  # Memory Amber Deep: Preference Pairs (DPO facet)
INK = "#0F172A"  # Ink: dark surface, wordmark on light
PAPER = "#FFFFFF"  # Paper: light surface, wordmark on dark
MIST = "#94A3B8"  # Mist: secondary text on Ink
SLATE = "#475569"  # Slate: secondary text on Paper

# ── Mark geometry (120 × 120; the mark spans 12..108, so 12.5% clear space) ──
LEFT_LEG = "48,12 60,44 36,108 12,108"
RIGHT_LEG = "72,12 108,108 84,108 60,44"
APEX_FULL = "48,12 72,12 60,44"
# The apex is inset 3 units from both legs so the three sources read as separate
# shapes, not only separate colors (red-green color blindness).
APEX = "51.2,12 68.8,12 60,35.5"
FRAME = "48,12 72,12 108,108 84,108 60,44 36,108 12,108"
# The memory drop: what is distilled from every Roster Consultation.
DROP = "M60,58 C65,66 71,78 71,89 A11,11 0 0 1 49,89 C49,78 55,66 60,58 Z"
DROP_LEFT = "M60,58 C55,66 49,78 49,89 A11,11 0 0 0 60,100 Z"
DROP_RIGHT = "M60,58 C65,66 71,78 71,89 A11,11 0 0 1 60,100 Z"

TEXT = json.loads((HERE / "text-outlines.json").read_text())
WORDMARK = TEXT["wordmark"]
TAGLINE = TEXT["tagline"]
NAME = "Alembra"
TAG = "Models change. You retain and build on what you learn."


def mark_full() -> str:
    return (
        f'<polygon points="{LEFT_LEG}" fill="{TEAM}"/>'
        f'<polygon points="{RIGHT_LEG}" fill="{LOCAL}"/>'
        f'<polygon points="{APEX}" fill="{FRONTIER}"/>'
        f'<path d="{DROP_LEFT}" fill="{MEMORY}"/>'
        f'<path d="{DROP_RIGHT}" fill="{MEMORY_DEEP}"/>'
    )


def mark_small() -> str:
    """Below 48 px: no gaps, and a one-color drop; the gaps and the drop's two
    facets blur at that size."""
    return (
        f'<polygon points="{LEFT_LEG}" fill="{TEAM}"/>'
        f'<polygon points="{RIGHT_LEG}" fill="{LOCAL}"/>'
        f'<polygon points="{APEX_FULL}" fill="{FRONTIER}"/>'
        f'<path d="{DROP}" fill="{MEMORY}"/>'
    )


def mark_mono(color: str) -> str:
    return f'<polygon points="{FRAME}" fill="{color}"/><path d="{DROP}" fill="{color}"/>'


def svg(width: float, height: float, body: str, label: str) -> str:
    w = f"{width:g}"
    h = f"{height:g}"
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" '
        f'role="img" aria-label="{label}">\n<title>{label}</title>\n{body}\n</svg>\n'
    )


def text_path(outline: dict, x: float, baseline: float, fill: str) -> str:
    return f'<path transform="translate({x:g} {baseline:g})" fill="{fill}" d="{outline["d"]}"/>'


def lockup(text_color: str) -> tuple[float, str]:
    """Mark + wordmark, the wordmark's cap height centered on the mark."""
    x = 132
    baseline = 60 + WORDMARK["capHeight"] / 2
    width = round(x + WORDMARK["width"] + 12)
    return width, f"<g>{mark_full()}</g>\n{text_path(WORDMARK, x, baseline, text_color)}"


def banner(text_color: str, tag_color: str) -> tuple[float, str]:
    """Mark + wordmark + tagline, for large banners only."""
    x = 132
    width = round(x + max(WORDMARK["width"], TAGLINE["width"]) + 12)
    body = (
        f"<g>{mark_full()}</g>\n{text_path(WORDMARK, x, 66, text_color)}\n"
        f"{text_path(TAGLINE, x + 2, 96, tag_color)}"
    )
    return width, body


def write(name: str, content: str) -> Path:
    path = BRAND / name
    path.write_text(content)
    print(f"wrote {path.relative_to(REPO)}")
    return path


def build_svgs() -> None:
    write("alembra-mark.svg", svg(120, 120, mark_full(), NAME))
    write("alembra-mark-small.svg", svg(120, 120, mark_small(), NAME))
    write("alembra-mark-black.svg", svg(120, 120, mark_mono(INK), NAME))
    write("alembra-mark-white.svg", svg(120, 120, mark_mono(PAPER), NAME))
    for theme, text, tag in (("dark", PAPER, MIST), ("light", INK, SLATE)):
        w, body = lockup(text)
        write(f"alembra-lockup-{theme}.svg", svg(w, 120, body, NAME))
        w, body = banner(text, tag)
        write(f"alembra-banner-{theme}.svg", svg(w, 120, body, f"{NAME}: {TAG}"))

    # App icon: the mark on an Ink rounded square (desktop and PWA "any" icon).
    write(
        "source/app-icon.svg",
        svg(
            512,
            512,
            f'<rect width="512" height="512" rx="112" fill="{INK}"/>'
            f'<g transform="translate(46 46) scale(3.5)">{mark_full()}</g>',
            NAME,
        ),
    )
    # Maskable PWA icon: full-bleed Ink; the mark stays inside the 80% safe circle.
    write(
        "source/app-icon-maskable.svg",
        svg(
            512,
            512,
            f'<rect width="512" height="512" fill="{INK}"/>'
            f'<g transform="translate(112 112) scale(2.4)">{mark_full()}</g>',
            NAME,
        ),
    )
    # GitHub social preview (Settings > General > Social preview), 1280 × 640.
    bw, bbody = banner(PAPER, MIST)
    scale = 1.9
    x = (1280 - bw * scale) / 2
    y = (640 - 120 * scale) / 2
    write(
        "source/social-preview.svg",
        svg(
            1280,
            640,
            f'<rect width="1280" height="640" fill="{INK}"/>'
            f'<g transform="translate({x:.1f} {y:.1f}) scale({scale})">{bbody}</g>',
            f"{NAME}: {TAG}",
        ),
    )


# Strip timestamps and metadata so rebuilding produces identical files.
_REPRODUCIBLE = ["-strip", "-define", "png:exclude-chunks=date,time"]


def render(src: Path, dest: Path, size: int, height: int | None = None) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    geometry = f"{size}x{height or size}"
    subprocess.run(
        ["convert", "-background", "none", "-density", "600", str(src), "-resize", geometry, *_REPRODUCIBLE, str(dest)],
        check=True,
    )
    print(f"wrote {dest.relative_to(REPO)}")


def build_pngs() -> None:
    if shutil.which("convert") is None:
        print("ImageMagick not found: skipped PNGs")
        return
    png = BRAND / "png"
    mark, small = BRAND / "alembra-mark.svg", BRAND / "alembra-mark-small.svg"
    icon, maskable = HERE / "app-icon.svg", HERE / "app-icon-maskable.svg"
    for size in (16, 32, 48):
        render(small, png / f"alembra-mark-{size}.png", size)
    for size in (64, 128, 256, 512):
        render(mark, png / f"alembra-mark-{size}.png", size)
    for size in (192, 512):
        render(icon, png / f"alembra-app-icon-{size}.png", size)
    render(HERE / "social-preview.svg", png / "alembra-social-preview.png", 1280, 640)
    subprocess.run(
        ["convert", *(str(png / f"alembra-mark-{s}.png") for s in (16, 32, 48)), "-strip", str(png / "favicon.ico")],
        check=True,
    )
    print(f"wrote {(png / 'favicon.ico').relative_to(REPO)}")

    # The Flutter app's own icons.
    web = REPO / "app" / "web"
    render(small, web / "favicon.png", 32)
    render(icon, web / "icons" / "Icon-192.png", 192)
    render(icon, web / "icons" / "Icon-512.png", 512)
    render(maskable, web / "icons" / "Icon-maskable-192.png", 192)
    render(maskable, web / "icons" / "Icon-maskable-512.png", 512)
    render(icon, REPO / "app" / "linux" / "runner" / "resources" / "app_icon.png", 256)


if __name__ == "__main__":
    build_svgs()
    build_pngs()
