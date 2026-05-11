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
      "kind": "narrative" | "code-walkthrough",
      "duration_s": 12,
      "headline": "string",
      "body": "string",
      "transition": "shader-wipe-right" | "crossfade" | "reveal-up" | "none",
      "accent_visual": null,
      "code": null,
      "notes": null
    }
  ],
  "narrator_bubble": null
}
```

### `narrator_bubble` (v1.2 — opt-in)

When the user requests the Loom-style overlay, `narrator_bubble` is populated. Otherwise `null`.

```json
{
  "position": "bottom-right" | "bottom-left" | "top-right" | "top-left",
  "diameter_px": 320,
  "character_kit": {
    "seed": "./assets/characters/host-seed.png",
    "angles": {
      "front": "./assets/characters/host-front.png",
      "three-quarter-left": "./assets/characters/host-tql.png",
      "three-quarter-right": "./assets/characters/host-tqr.png",
      "profile-left": "./assets/characters/host-pl.png",
      "profile-right": "./assets/characters/host-pr.png"
    },
    "identity_benchmark_passed": true | false
  },
  "clips": [
    {
      "id": "bubble-0",
      "start_s": 0,
      "duration_s": 6,
      "script": "14-word chunk of SCRIPT.md narration",
      "character_ref": "front" | "three-quarter-left" | "three-quarter-right" | "profile-left" | "profile-right",
      "asset_path": null | "./assets/grok/bubble-0.mp4"
    }
  ]
}
```

#### Constraints (validated at step 6.7)

- `character_kit.angles` keys ∈ {front, three-quarter-left, three-quarter-right, profile-left, profile-right}
- If `identity_benchmark_passed: false`, ALL `clips[].character_ref` MUST be `"front"`
- `clips[]` is non-empty; `clips[i].start_s = i * 6`; every `duration_s` is `6`
- Sum of `clips[].duration_s` equals `total_seconds` ± 1
- First clip `character_ref === "front"`; last clip `character_ref === "front"`
- No two consecutive clips share the same `character_ref`
- `profile-left` + `profile-right` total count ≤ 20% of `clips.length`
- Each `clips[i].script` is the spoken chunk for that 6-second slot
- `clips[i].asset_path` is `null` until the narrator-clip-resolver step downloads the generated MP4

Full design in `references/narrator.md`. v1.2 schema is forward-compatible with future additions (per-scene bubble suppression, alternate diameters, etc.).

Constraints:

- `total_seconds` ≥ 180; aim 180–300; ceiling 600
- `scenes[].duration_s` between 10 and 18 (narrative 10–15; code-walkthrough 12–18)
- `scenes[].duration_s` summed should equal `total_seconds` within ±1
- 18–25 scenes target; up to 40 for long docs
- `template` must match one of the four supported in v1
- Default scene `kind` is `"narrative"` (matches v1 behavior; missing field treated as narrative)
- `kind: "code-walkthrough"` MUST have `code` populated
- `kind: "narrative"` MUST have `code === null`
- Code-walkthrough scenes capped at ≤4 per video (soft; tutorial-heavy docs may approach this)

### `code` (v1.1, populated when `kind === "code-walkthrough"`)

```json
{
  "language": "ts" | "js" | "py" | "bash" | "json" | "html" | "css" | "go" | "rust" | "sql" | "md",
  "content": "string (raw code, preserves newlines)",
  "render_style": "reveal" | "highlight" | "diff",
  "focus_lines": null | [number, ...],
  "focus_lines_to": null | [number, ...]
}
```

- `language` MUST be one of the supported set (each maps to a Prism language pack)
- `content` is the raw source — preserves newlines, no leading whitespace stripping
- `render_style` picked by the agent per content:
  - `reveal` — 5–15 line blocks, fresh code (default if uncertain)
  - `highlight` — 15–40 line blocks, referenced code; requires `focus_lines`
  - `diff` — before/after pair; requires `focus_lines` (old) and `focus_lines_to` (new) and TWO code blocks (provide `content` as the "from" code, with the "to" code carried in a separate field — see `references/code-walkthrough.md#render-style-diff`)
- `focus_lines` is an array of 1-indexed line numbers within `content`

Full rendering detail in `references/code-walkthrough.md`.

### `notes` (v1.1)

Optional free-text notes recorded by pipeline steps for diagnostic purposes. Example: broll-resolver records failed Grok generations here.

```json
"notes": "broll generation failed: invalid_argument (prompt too long)"
```

## `accent_visual`

Two shapes: `broll` (active in v1.1, AI-generated via Grok Imagine) and `narrator` (still deferred to v3). On v1.1 narrative renders, leave it `null`.

### `broll` (active, ≤2 per video)

```json
{
  "kind": "broll",
  "prompt": "string (passed to Grok Imagine video-gen)",
  "duration_s": 6,
  "aspect_ratio": "16:9",
  "resolution": "720p",
  "asset_path": null | "./assets/grok/scene-3.mp4"
}
```

`asset_path` is `null` when the scene-plan is first written; the broll-resolver step (pipeline 6.5) populates it after downloading the generated clip. Composition step refuses to render a `broll` scene with `asset_path === null`.

**Hard constraints — validated before render:**

- Count of scenes with `accent_visual.kind === "broll"` MUST be ≤ 2
- B-roll MUST NOT appear on the first scene (must establish brand on canvas type)
- B-roll MUST NOT appear on the final scene (must land takeaway/CTA on text)
- Strategic placement: prefer the highest-weight scene in the middle third + the pre-close scene (3rd from end)

See `references/grok-imagine.md` for the API integration, prompt strategy, and ≤2-cap enforcement layers.

### `narrator` (deferred — v3)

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

As of v1.1, the composition step renders `broll` scenes (per the layout in `references/composition.md#b-roll-layout`). Scenes with `accent_visual.kind === "narrator"` are still ignored — that path is v3.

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
