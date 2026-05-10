# scene-schema

JSON shapes for the intermediate artifacts produced by the docs2video pipeline. Each artifact is a file in the project root, checked in for review.

## `OUTLINE.json`

The distilled structure of the source doc. 12–25 sections for a 3–5 min video, up to ~40 for long docs. Every section becomes 1–3 scenes in `scene-plan.json`.

```json
{
  "title": "string",
  "summary": "string (1–2 sentence overview)",
  "source": {
    "kind": "url" | "pdf" | "markdown",
    "uri": "string"
  },
  "tone": "corporate" | "tutorial" | "storytelling" | "hype",
  "sections": [
    {
      "id": "section-1",
      "heading": "string",
      "summary": "string (1 sentence)",
      "key_points": ["string", "..."],
      "source_anchor": "string (heading or paragraph ID from source, for traceability)",
      "weight": 1 | 2 | 3
    }
  ]
}
```

`weight` controls how many scenes the section produces:

| weight | scenes | when |
|--------|--------|------|
| 1      | 1      | side point, single key_point |
| 2      | 2      | important section, 2–3 key_points |
| 3      | 3      | central concept, 4+ key_points, needs unpacking |

## `SCRIPT.md`

Markdown. One H3 per section, body paragraphs target ~140 wpm. Inline tags mark per-word emphasis for the composition step:

- `<brand>Anthropic</brand>` — product/company names, accent color and slight size boost
- `<num>3x</num>` — numbers, statistics, percentages; bold + accent
- `<cap>FAST</cap>` — explicit ALL-CAPS emphasis; scale boost
- `<cta>Try it now</cta>` — calls to action; highlight box

Example:

```markdown
### Why we built this

<brand>Anthropic</brand> shipped <num>10</num> agent templates for finance.
They handle <cap>EVERYTHING</cap> from KYC screening to month-end close.

<cta>Read the announcement</cta> for the full list.
```

The composition step parses these tags and applies the styles defined in `references/style-guide.md#per-word-emphasis`.

## `STORYBOARD.md`

Markdown. One H3 per scene (numbered to match `scene-plan.json` ids). Each body is exactly one paragraph describing:

- **Hero frame** — what is visible when the scene is at its most-visible moment (the layout target per `references/composition.md#layout-before-animation`)
- **Entrance** — how elements arrive (which appears first, what tween)
- **Transition** — how this scene gives way to the next

Example:

```markdown
### scene-3 (12s)

Hero frame: large stat "10 agents" centered, supporting label "for financial services" below in smaller weight, subtle grid background. Entrance: stat scales in from 0.8 with a back ease at 0.2s, label fades up 30px at 0.4s, grid lines wipe in left-to-right behind both at 0s. Transition: shader wipe right to the next scene.
```

## `scene-plan.json`

The machine-readable scene plan. Composition step reads this to author HTML.

```json
{
  "slug": "string (kebab-case)",
  "template": "swiss-grid" | "vignelli" | "nyt-graph" | "kinetic-type",
  "design_ref": "./DESIGN.md",
  "total_seconds": 240,
  "fps": 30,
  "resolution": { "width": 1920, "height": 1080 },
  "scenes": [
    {
      "id": "scene-1",
      "section_id": "section-1",
      "duration_s": 12,
      "headline": "string",
      "body": "string",
      "transition": "shader-wipe-right" | "crossfade" | "reveal-up" | "none",
      "accent_visual": null
    }
  ],
  "character_kit": null
}
```

Constraints:

- `total_seconds` ≥ 180; aim 180–300; ceiling 600
- `scenes[].duration_s` between 10 and 15 (inclusive)
- `scenes[].duration_s` summed should equal `total_seconds` within ±1
- 18–25 scenes target; up to 40 for long docs
- `template` must match one of the four supported in v1

## `accent_visual` (v3 hook — always `null` in v1)

When v3 ships, `accent_visual` becomes an object with one of two shapes.

### `broll`

```json
{
  "kind": "broll",
  "prompt": "string (passed to Grok Imagine video-gen)",
  "duration_s": 6,
  "aspect_ratio": "16:9",
  "resolution": "720p",
  "asset_path": "./assets/grok/scene-3.mp4"
}
```

### `narrator`

```json
{
  "kind": "narrator",
  "prompt": "string (script line spoken in clip)",
  "duration_s": 6,
  "aspect_ratio": "16:9",
  "resolution": "720p",
  "angle": "front" | "three-quarter-left" | "three-quarter-right" | "profile-left" | "profile-right",
  "character_ref": "./assets/characters/host-front.png",
  "asset_path": "./assets/grok/scene-3.mp4"
}
```

When `narrator` is used, the top-level `character_kit` must be populated:

```json
{
  "character_kit": {
    "seed": "./assets/characters/host-seed.png",
    "angles": {
      "front": "./assets/characters/host-front.png",
      "three-quarter-left": "./assets/characters/host-tql.png",
      "three-quarter-right": "./assets/characters/host-tqr.png",
      "profile-left": "./assets/characters/host-pl.png",
      "profile-right": "./assets/characters/host-pr.png"
    },
    "identity_benchmark_passed": true
  }
}
```

v1 composition step must tolerate `accent_visual` being set on input but is free to ignore it — the field is forward-compat only.

## Reserved paths

The pipeline reserves these paths in every project so v2/v3 have stable homes:

```
<project>/
├── DESIGN.md
├── OUTLINE.json
├── SCRIPT.md
├── STORYBOARD.md
├── scene-plan.json
├── index.html
├── compositions/                 # optional sub-comps
├── assets/
│   ├── audio/                    # v2: TTS narration WAVs
│   ├── grok/                     # v3: downloaded Grok clips
│   └── characters/               # v3: character_kit images
└── out/
    └── <slug>.mp4
```
