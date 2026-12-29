# Alembra — Brand Guidelines

> **Models change. You retain and build on what you learn.**

*Version 1.2, 2026-12-19 (updates licensing and trademark guidance to BSL 1.1). Maintained by the Alembra project maintainers; questions go to [GitHub issues](https://github.com/flywheelms/alembra/issues).*

These guidelines are short on purpose: the brand should be easy to use correctly. If you only read one section, read [Quick start](#1-quick-start).

## 1. Quick start

| You need | Use |
| :--- | :--- |
| The logo in a README, website header, or slide | `alembra-lockup-light.svg` on light backgrounds, `alembra-lockup-dark.svg` on dark ones |
| An icon or avatar | `alembra-mark.svg` (48 px and up) or `alembra-mark-small.svg` (below 48 px) |
| A PNG | `assets/branding/png/` (marks, app icons, favicon, social preview) |
| One color only | `alembra-mark-black.svg` or `alembra-mark-white.svg` |

Theme-aware README embed (GitHub shows the right version for light and dark mode; other sites get the light version):

```html
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/branding/alembra-lockup-dark.svg">
  <img alt="Alembra" src="assets/branding/alembra-lockup-light.svg" width="300">
</picture>
```

Using the name or logo in your own project, talk, or package? See [Trademark use](#9-trademark-use): most uses need no permission.

## 2. The mark

The mark is an **A** formed by three of the model categories (`LLM_type`) in a Roster Consultation, distilling a drop of retained memory.

| Part | Color | Meaning |
| :--- | :--- | :--- |
| Left leg | Team Cobalt | **Shared Knowledge Cloud**: a hosted LLM continually trained on your team's or organization's judgment |
| Right leg | Local Emerald | **On Device Knowledge Cloud**: open-weight models on your own GPU workstation |
| Apex | Frontier Coral | **Frontier Models**: third-party hosted frontier models |
| Drop | Memory Amber | **Retained memory**: what is distilled from every Refinement you create |
| Drop, left facet | Memory Amber | Refinements, the supervised fine-tuning (SFT) signal |
| Drop, right facet | Memory Amber Deep | Preference Pairs (your Refinement against each response), the DPO signal |

The drop also nods to the name: *Alembra* recalls the *alembic*, a distillation still, and *lembrar*, Portuguese for "to remember" (see [Naming.md](Naming.md)).

The apex is separated from both legs by a small gap, so the three categories read as separate shapes and not only as separate colors. The fourth category, **Personal Knowledge Cloud** (Personal Violet), is not part of the mark: the mark keeps its original geometry and colors.

## 3. Assets

All files live in [`assets/branding/`](../assets/branding/). Text in every SVG is converted to outlines, so the files look the same on every machine, with or without the Inter font installed.

| File | Use |
| :--- | :--- |
| `alembra-lockup-light.svg` / `-dark.svg` | **Primary logo**: mark + wordmark |
| `alembra-banner-light.svg` / `-dark.svg` | Mark + wordmark + tagline, for large banners and title slides only |
| `alembra-mark.svg` | Full-color mark, 48 px and up |
| `alembra-mark-small.svg` | Favicons and icons below 48 px: no gaps, and a one-color Memory Amber drop, because the gaps and the drop's two facets blur at small sizes |
| `alembra-mark-black.svg` / `-white.svg` | One-color mark for print, engraving, watermarks, and single-color UI |
| `png/alembra-mark-{16…512}.png` | Raster marks (16–48 px use the small mark) |
| `png/alembra-app-icon-{192,512}.png` | App icon: the mark on an Ink rounded square |
| `png/favicon.ico` | Favicon with 16, 32, and 48 px images |
| `png/alembra-social-preview.png` | 1280 × 640 image for GitHub (Settings > General > Social preview) and link previews |

The Flutter app's icons (`app/web/favicon.png`, `app/web/icons/`, `app/linux/runner/resources/app_icon.png`) are generated from the same source. The maskable PWA icon keeps the mark inside the central 80% safe zone on a full-bleed Ink background.

**Changing an asset:** edit [`assets/branding/source/build.py`](../assets/branding/source/build.py) and run `python3 assets/branding/source/build.py`. It regenerates every SVG, PNG, and app icon from one definition. Never edit the generated files by hand.

## 4. Color: the Roster Palette

Every model in the Model Inventory has a model category, stored as its `LLM_type` (see [CoreLexicon.md](CoreLexicon.md#model-categories)). Each category has one color:

| Category | What it is | Color |
| :--- | :--- | :--- |
| **Frontier Models** | A third-party provider's hosted model (Claude, Gemini, GPT, Muse via LiteLLM, with your own account) | Frontier Coral |
| **Personal Knowledge Cloud** | Your own hosted LLM, continually trained with the knowledge acquired during your Roster Consultations | Personal Violet |
| **On Device Knowledge Cloud** | Your own GPU workstation (open-weight models through Ollama) | Local Emerald |
| **Shared Knowledge Cloud** | A hosted LLM shared by your team or organization, continually trained with the knowledge acquired during its members' Roster Consultations | Team Cobalt |

| Token | Name | Hex | Use |
| :--- | :--- | :--- | :--- |
| `alembra-frontier` | Frontier Coral | `#DE3F4C` | **Frontier Models** |
| `alembra-personal` | Personal Violet | `#7C3AED` | **Personal Knowledge Cloud** models (fills). Not part of the mark |
| `alembra-local` | Local Emerald | `#1FCB95` | **On Device Knowledge Cloud** models, offline-ready indicators |
| `alembra-team` | Team Cobalt | `#2F62F0` | **Shared Knowledge Cloud** models (fills) |
| `alembra-memory` | Memory Amber | `#F7AA2A` | Reserved for retained memory, saved Refinements, and primary actions such as **Consult**; the app's seed color. Never use it for a model category |
| `alembra-memory-deep` | Memory Amber Deep | `#CF7A0A` | The drop's second facet; amber on light backgrounds |
| `alembra-red` | Alembra Red | `#FF0033` | **The brand red, and the color of every error:** the theme's error color, so solid error squares, failed or interrupted consultation steps (a response's square, the Models and Distillation icons), the Local Device Doctor's problems, failed smoke tests and error text all use it, as do costs that have passed their budget. A deep, saturated red, kept distinct from Frontier Coral. Never use it for a model category |
| `alembra-red-deep` | Alembra Red Deep | `#5C0012` | The background of error banners |
| `alembra-red-pale` | Alembra Red Pale | `#FFD6DC` | Text and icons on Alembra Red Deep (10.9:1) |
| `alembra-ink` | Ink | `#0F172A` | Dark surfaces; wordmark on light backgrounds |
| `alembra-paper` | Paper | `#FFFFFF` | Light surfaces; wordmark on dark backgrounds |
| `alembra-mist` | Mist | `#94A3B8` | Secondary text on Ink |
| `alembra-slate` | Slate | `#475569` | Secondary text on Paper |

**Dark-surface outline tints.** Personal Violet and Team Cobalt are too dark for thin lines and small icons on Ink, so outlines and icons on dark surfaces use a lighter tint. Frontier Coral and Local Emerald are used as they are.

| Token | Tint | Hex | Use |
| :--- | :--- | :--- | :--- |
| `alembra-personal` | Personal Violet outline | `#9B6BFF` | Personal Knowledge Cloud outlines and icons on dark surfaces |
| `alembra-team` | Team Cobalt outline | `#4B7BF5` | Shared Knowledge Cloud outlines and icons on dark surfaces |

Each color keeps one meaning everywhere: in the mark, in the app (Active Roster chips use the color of the model's category), and in documentation.

### Contrast

Logos are exempt from contrast requirements; these rules apply when a brand color carries information, such as text, icons, or status indicators. WCAG 2.2 asks for **4.5:1** for normal text, **3:1** for large text (24 px, or 19 px bold), and **3:1** for icons and UI shapes.

| Color | On Ink | On Paper |
| :--- | :--- | :--- |
| Team Cobalt | 3.5:1: icons and large text only | 5.1:1: any use |
| Team Cobalt outline (`#4B7BF5`) | 4.6:1: any use | 3.9:1: icons and large text only |
| Personal Violet | 3.1:1: icons and large text only | 5.7:1: any use |
| Personal Violet outline (`#9B6BFF`) | 5.1:1: any use | 3.5:1: icons and large text only |
| Local Emerald | 8.5:1: any use | 2.1:1: decoration only |
| Frontier Coral | 4.2:1: icons and large text only | 4.3:1: icons and large text only |
| Memory Amber | 9.1:1: any use | 2.0:1: decoration only; use Memory Amber Deep |
| Memory Amber Deep | 5.5:1: any use | 3.3:1: icons and large text only |
| Mist / Slate | Mist 7.0:1 | Slate 7.6:1 |

The "On Paper" column also gives the contrast of white text on a fill of that color, and the "On Ink" column gives Ink text on it. So white is right on Personal Violet (5.7:1) and Team Cobalt (5.1:1), and Ink is required on Local Emerald (8.5:1; white would be 2.1:1). White on Frontier Coral is 4.3:1, just under 4.5:1 for normal text; see [In the app](#8-in-the-app).

Never let color be the only signal: pair it with an icon, a label, or a shape (as the app does with each category's icon).

## 5. Typography

* **Brand typeface:** [Inter](https://rsms.me/inter/) (SIL Open Font License 1.1). Use it for the website, documentation graphics, and slides. Fallback: `-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif`.
* **Wordmark:** `Alembra` in Inter Bold, tracking −0.02em, title case. Always use the outlined SVGs; never retype the wordmark.
* **In the app:** the Flutter client uses the platform's Material font (Roboto on Linux and the web) to keep downloads small. The outlined wordmark means no font needs to ship with the app.
* **Product name:** there is one product, `Alembra`, never `ALEMBRA` or `alembra` in prose (lowercase is fine in code, URLs, and package names). The retired edition names AlembraPro, AlembraTeam, and AlembraEnterprise are no longer used.
* **Model categories** are written in title case: Frontier Models, On Device Knowledge Cloud, Personal Knowledge Cloud, Shared Knowledge Cloud.

## 6. Clear space and minimum size

* **Clear space:** at least 12.5% of the mark's width on every side. It is built into every SVG, so no extra margin is needed when you place a file as is.
* **Minimum sizes:**

| Asset | Minimum |
| :--- | :--- |
| Full-color mark | 48 px (below that, use the small mark) |
| Small mark | 16 px |
| Lockup | 150 px wide (keeps the mark at 48 px) |
| Banner (with tagline) | 400 px wide, so the tagline stays at least 11 px tall |

## 7. Backgrounds and incorrect use

* Use the light lockup on white or light backgrounds and the dark lockup on Ink, black, or dark photos. On busy photos or brand colors, use the one-color mark in white or Ink, or place the logo on an Ink or Paper panel.
* **Do not:** recolor the mark or reassign its colors; rotate, skew, stretch, or outline it; add shadows, gradients, or effects; remove or move the drop; rearrange the mark and wordmark; place the full-color mark on Team Cobalt, Local Emerald, Frontier Coral, or Memory Amber backgrounds; or create a new logo for a feature or model category (use the lockup and write the name next to it).

## 8. In the app

* **The app is dark only**, so these chip colors, which are specified for dark surfaces, always apply. There is no light theme or theme setting.
* The Flutter theme is generated from **Memory Amber** (`ColorScheme.fromSeed`), so saved Refinements, primary actions (such as **Consult**), and the status bar share the memory color. No model category uses Memory Amber.
* **Active Roster chips** use the color of the model's category, and always show its icon too (Frontier Models: cloud, Personal Knowledge Cloud: person, On Device Knowledge Cloud: computer, Shared Knowledge Cloud: group), so color is never the only signal:

| Category | Selected: solid fill | Unselected: outline (dark surfaces) |
| :--- | :--- | :--- |
| Frontier Models | Fill `#DE3F4C` · text and icon `#FFFFFF` | Border `#DE3F4C` · icon `#DE3F4C` · text `#F8FAFC` |
| Personal Knowledge Cloud | Fill `#7C3AED` · text and icon `#FFFFFF` | Border `#9B6BFF` · icon `#9B6BFF` · text `#F8FAFC` |
| On Device Knowledge Cloud | Fill `#1FCB95` · text and icon `#0F172A` (Ink) | Border `#1FCB95` · icon `#1FCB95` · text `#F8FAFC` |
| Shared Knowledge Cloud | Fill `#2F62F0` · text and icon `#FFFFFF` | Border `#4B7BF5` · icon `#4B7BF5` · text `#F8FAFC` |

  * Only models checked in the Roster column of the Model Inventory appear in the Model Roster.
  * **Selected** (in the Active Roster): a solid fill in the category's base color, with high-contrast text and icon. Selected **On Device Knowledge Cloud** chips use Ink (`#0F172A`), because white on Local Emerald fails WCAG contrast.
  * **Unselected**: a transparent background, a `1.5px` border and icon in the category's outline color, and an off-white `#F8FAFC` label so model names stay legible on dark surfaces.
  * **Blocked by Offline Lock:** a lock icon replaces the category icon and the chip is disabled.
  * **Unreachable:** a solid square after the model name, in the label's color.
* **Status is monochrome.** Connection health, the Gateway, response, Preference Pair, Eval Gate, fit badge, smoke test and download status use a distinct shape per state in the normal text color, never a status color. Green and red would read as Local Emerald and Frontier Coral, and the four category colors must keep their one meaning. Each shape has one meaning everywhere (D40):

  | Shape | Meaning | Examples |
  | :--- | :--- | :--- |
  | Solid circle | OK | Online model, complete response, Fits GPU, a passed smoke test |
  | Solid triangle | Warning: usable, with a caveat | A Local Device Doctor warning, Tight fit, No GPU, a license that limits training |
  | Solid square | Error: cannot be used | Unreachable model, failed response, a Local Device Doctor problem, a failed smoke test, not enough disk for a download |
  | Empty circle | Not running, or skipped | Offline model, a skipped Doctor check |

  * The selected Frontier Model label is white on Frontier Coral (4.3:1), slightly below the 4.5:1 that WCAG asks for normal-size text. It passes for icons and large text.
* **The Refinement drop.** The Refinement's glyph is the logo's drop, drawn by `RefinementIcon` (`app/lib/ui/widgets/refinement_icon.dart`) on Material's 24-unit grid with 2-unit strokes, like the outlined icons beside it. It is always Memory Amber, the color of retained memory, because the Refinement is the value the app exists to create. Its state is also shown by shape, so color is never the only signal: an **outline divided down the middle** (where the logo's two facets meet) until a Refinement is saved, then **filled** with the two facets, Memory Amber (Refinements, the SFT signal) and Memory Amber Deep (Preference Pairs, the DPO signal). It appears on the Refinement vertical tab, on refined turns in Panel 2, at the head of the Refinement tab, and on the chosen side of a Preference Pair in the Dataset view.
* **The Distillation rings.** The Distillation's glyph is two overlapping rings with the lens where they meet filled: several responses, and the knowledge they share distilled from them. `DistillationIcon` (`app/lib/ui/widgets/distillation_icon.dart`) draws it on the 24-unit grid with 2-unit strokes. Unlike the Refinement drop it is monochrome and takes the color of the icons beside it, because a Distillation is model output, never training material (D47). It appears on the Distillation Configuration glyph in Panel 1, directly below Consultation; on the Distillation vertical tab and at the head of the Distillation tab; and on the Model Inventory header button that opens the configuration.
* The mark is drawn natively by `AlembraMark` in `app/lib/ui/brand.dart` (same geometry as the SVG, no SVG package needed) and appears on the loading screen.
* Palette constants live in `AlembraColors` in the same file; keep the mark's colors in step with `build.py`. The `LlmTypeBrand` extension on `LlmType` gives each category's `fillColor`, `selectedForegroundColor`, `outlineColor`, and `icon`.

## 9. Trademark use

Alembra's code and these asset files are source-available under the [Business Source License 1.1 (BSL 1.1)](../LICENSE.md), with an Additional Use Grant permitting free production use for individuals, internal teams, and commercially hosted **Alembra Knowledge Clouds** running the official Alembra client. Building a commercial competing UX or white-labeled client requires a separate Commercial License (`licensing@alembra.org`). Trademarks are reserved separately (see [LicenseConsiderations.md](LicenseConsiderations.md)): we want the community and Knowledge Cloud hosts to use the Alembra name freely while keeping it a reliable signal of the official project.

**No permission needed:**

* Saying truthfully that your project works with, integrates with, or is built on Alembra ("works with Alembra", "an Alembra plugin", or "Alembra Knowledge Cloud hosting").
* Using the unmodified logo to link to the project, or in articles, tutorials, talks, videos, and courses about Alembra.
* Distributing unmodified official releases, including in package managers and Linux distributions, under the Alembra name.
* Naming a non-commercial community group or event after Alembra ("Alembra Meetup Berlin"), as long as it is clear it is not run by the project.

**Ask first** (open a GitHub issue, or email `licensing@alembra.org` for commercial requests):

* Product, service, company, or domain names that contain "Alembra".
* Merchandise for sale.
* Distributing a modified version under the Alembra name.
* Commercial competing user interfaces or white-labeled clients (requires a Commercial License).

**Not allowed:**

* Implying that the project endorses or certifies your product, service, or fork.
* Naming a fork or derivative "Alembra" or anything confusingly similar: rename it, and you may say it is "based on Alembra".
* Altered versions of the logo, or marks that use the same or similar colors or could be confused with it.

*This policy is guidance, not legal advice. The name has not yet been registered; see [Naming.md](Naming.md).*