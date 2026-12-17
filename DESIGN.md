# DESIGN.md — أوتار / Awtar

Read this before changing any screen. If a screen needs something new, propose the change here first.

## Concept (one sentence)

A luthier's bench late at night: deep charcoal-green ground, one warm amber accent, brass fittings,
six strings as the structural motif, and paper white reserved for the tab because that is what
people actually read.

* **Product:** a free browser guitar workbench — tuner, audio → chords with tempo and bars, sheet or audio → tab, maqam reference.
* **Audience:** Arabic-speaking guitarists (Egypt first), beginner to intermediate, mostly on phones, often on limited data. Also a five-piece band that reads plain-text tab.
* **Tone:** warm, plain-spoken, craftsmanlike. Never corporate, never neon-tech, never oversells.
* **The one thing to remember:** every answer shows how sure it is. Confidence is a first-class visual element, not a footnote.

## Colour tokens

| Token | Value | Role |
| --- | --- | --- |
| `--ink-900` | `#0e1411` | page ground (charcoal green, not black) |
| `--ink-800` | `#121a16` | raised surface (cards, stats, dropzones) |
| `--ink-700` | `#17211c` | control surface (buttons, inputs) |
| `--ink-600` | `#1e2a24` | hover / pressed control |
| `--line` | `#33443b` | borders that must be seen |
| `--line-soft` | `#22302a` | dividers, hairlines |
| `--paper` | `#ece7db` | primary text |
| `--paper-dim` | `#c3cbbf` | secondary text |
| `--muted` | `#94a89b` | labels, hints |
| `--brass` | `#e0a54a` | the one accent: focus, active station, needle, links |
| `--brass-deep` | `#a97c34` | accent borders |
| `--brass-soft` | `rgba(224,165,74,.13)` | accent wash (active station, target string) |
| `--ok` | `#86c79a` | in tune, confident chord |
| `--warn` | `#e0a54a` | medium confidence, unsteady tempo |
| `--err` | `#e37f6b` | errors, low confidence |
| `--info` | `#93b8d9` | neutral information banners |
| tab paper | `#f2efe6` on `#0a100d` | the tab block only |

Light theme overrides the same token names (`html[data-theme="light"]`) — no component knows the theme.

## Type

| Role | Family | Notes |
| --- | --- | --- |
| Display (Arabic) | **Reem Kufi** 400/600/700 | Arabic-first geometric Kufi, real weights, self-hosted |
| Display (Latin) | **Space Grotesk** 500/700 | matches Reem Kufi's x-height, used for Latin headings only |
| Body | **IBM Plex Sans Arabic** 400/500/600/700 | Arabic + Latin body, line-height 1.7 for Arabic |
| Tab / numerals | **JetBrains Mono** 400/700 | tab must be monospaced; also used for bar numbers and BPM |

Scale (fluid, `clamp`): `--step--1` 0.78–0.86 · `--step-0` 0.94–1.0 · `--step-1` 1.06–1.2 ·
`--step-2` 1.3–1.6 · `--step-3` 1.7–2.3 · `--step-4` 2.3–3.6 · `--step-5` 3.1–5.6 (tuner note letter).

## Spacing, radius, elevation

* Spacing scale `--s-1` 4 · `--s-2` 8 · `--s-3` 12 · `--s-4` 16 · `--s-5` 24 · `--s-6` 32 · `--s-7` 48 · `--s-8` 72.
* Radius `--r-1` 4 (bars, pills inside cards) · `--r-2` 8 (controls, cards) · `--r-3` 14 (gauge, dropzone) · `--r-pill` 999.
* Elevation: `--shadow-2` only on the gauge and the settings sheet. Nothing else floats.

## Motion

* One orchestrated moment: when analysis finishes, the bars resolve start-to-end in a single stagger
  (`--i * 22ms`), then the confidence strips appear. Nothing else animates on entry.
* Curves: `--ease-spring` `cubic-bezier(.2,.9,.2,1)` for controls and the needle, `--ease-out`
  `cubic-bezier(.16,1,.3,1)` for reveals. Never linear.
* Durations: `--t-fast` 140ms (hover, press), `--t-med` 260ms (panel enter), needle 120ms.
* `prefers-reduced-motion: reduce` collapses everything to one fade; the Settings switch
  (`html[data-reduced="true"]`) does the same on demand.
* Station switches use the View Transitions API when the browser has it.

## Components and states

| Component | States |
| --- | --- |
| `.rail-item` | default, hover, active (`is-active`, brass wash + brass border), focus-visible |
| `.btn` | default, hover, active (1px press), disabled, primary (brass fill), danger (error border), ghost (mono label) |
| `.dropzone` | default, hover, focus-visible, `is-drag`, file-too-long (banner below) |
| `.bar` | default, hover (lift 2px), `is-playing` (brass border), `is-unsure` (dashed border), confidence strip: solid = sure, hatched = unsure, dotted = guessing |
| `.chip` | `is-high` (ok), `is-mid` (warn), `is-low` (err) |
| `.progress` | hidden, running (bar + mono label), done (bar full, then hidden) |
| `.banner` | `banner-warn` (offline / limits), `banner-error` (role=alert), `banner-info` |
| `.gauge` | mic off, listening, too quiet, in tune (ok), sharp/flat |
| `.switch` | `aria-checked` true/false, focus-visible |
| library item | empty (hint line), populated, delete |

Every screen has designed empty, loading, error, success and offline states; the offline banner is
the only global state, driven by `navigator.onLine`.

## RTL rules

* `dir` is set on `<html>` from the language; layout uses logical properties
  (`inset-inline-start`, `margin-block`, `border-inline-start`) so nothing needs a mirrored stylesheet.
* Icons that carry direction (none today) must be mirrored; the upload arrow is vertical, so it is safe.
* Numerals inside Arabic text stay Latin (`440 Hz`, `M1`, `90 BPM`) and are wrapped in mono spans so bidi does not reorder them.
* The tab block is `direction: ltr; unicode-bidi: isolate` — tab is always LTR even in Arabic UI.
* Mixed strings are tested in both languages (see `bench/screens/`).

## Microcopy voice

Short, plain Egyptian Arabic in the Arabic UI; plain English in the English UI. Say what happened,
say what it costs, never promise accuracy that was not measured.

1. «اضغط واسمح للميكروفون، واضرب الوتر.» — instruction, no filler.
2. «الصوت بيتحلل على جهازك بس. مفيش تسجيل بيتبعت لأي مكان.» — privacy stated as fact.
3. «الإيقاع مش ثابت — البارات تقريبية.» — uncertainty named before the result.
4. «صور الشيت و PDF لسه مش مدعومة… ومش هنوعد بحاجة مش شغالة.» — a missing feature stated once, no apology theatre.
5. «١٦ بار ثقتها ضعيفة» — numbers first, plain words after.

## Do / Don't

| Do | Don't |
| --- | --- |
| Keep one accent (brass) and let the tab be the only paper-white surface | Add a second accent colour for "variety" |
| Show confidence on every chord and every tempo | Print a clean bar chart that hides uncertainty |
| Use the mono face for anything a musician will copy | Set tab in the body face |
| Let the timeline scroll horizontally on mobile (the only horizontal scroller) | Make the whole page scroll sideways |
| Tokenise every colour, duration and radius used twice | Hard-code `#e0a54a` or `260ms` inside a component |

## Known hard-coded values to tokenise

* Tuner needle rotation range (45°) and the ±50 cent clamp — `js/app.js` (`onTunerUpdate`).
* Bar chart stagger (`--i * 22ms`) — `css/app.css` `.bar` animation-delay.
* Gauge SVG geometry (200×120 viewBox, hub at 100,105) — `index.html`.
