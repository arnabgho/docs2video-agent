# pipeline

The full docs2video pipeline. Run by Claude when the docs2video skill is invoked. Each step produces an artifact that gates the next — skipping a step results in a loud, recoverable failure rather than silent garbage.

## Artifact-gate state machine

```
ingest                 →   raw_text + metadata        (in-memory)
   ↓
tone-detect            →   tone label                 (in-memory)
   ↓
DESIGN.md              ←   gate: required for outline step? NO — gate for composition
   ↓
outline                →   OUTLINE.json
   ↓
script                 →   SCRIPT.md
   ↓
storyboard             →   STORYBOARD.md
   ↓
scene-plan             →   scene-plan.json
   ↓
DESIGN.md gate ◀━━━━━━━━━ (composition cannot start without it; regenerate from tone if missing)
   ↓
scaffold               →   project dir via `npx hyperframes init`
   ↓
composition            →   index.html (+ compositions/*.html optional)
   ↓
lint + inspect         →   green (or fail loudly)
   ↓
render                 →   out/<slug>.mp4 (duration ≥180s)
```

If any artifact is missing when a downstream step needs it, the step **regenerates it from the latest upstream artifacts** rather than guessing. If the upstream artifacts are also missing, fail with a clear "run from step N" message.

## 1. Ingest

| Input              | Tool       | Notes                                                     |
|--------------------|------------|-----------------------------------------------------------|
| URL                | `WebFetch` | Pass a prompt that extracts content + metadata + headings |
| PDF                | `Read`     | Native PDF support — no extra parser. For >20pp use the `pages` param |
| Local `.md` / `.txt` | `Read`    | Just read the file                                        |

Failure modes:
- 404 / 4xx / 5xx URL → fail loudly with status code
- Paywalled URL (302 to login) → fail loudly with the redirect URL
- Image-only PDF (Read returns empty or near-empty text) → fail loudly; OCR is out of scope

## 2. Tone-detect + `DESIGN.md`

### Tone detection

Read the doc and pick one of four tone labels:

| tone           | signals                                                                                   |
|----------------|-------------------------------------------------------------------------------------------|
| `corporate`    | structured headings, formal voice, statistics, citations, B2B vocabulary                  |
| `tutorial`     | numbered steps, code blocks, "you'll learn", imperative voice, technical depth            |
| `storytelling` | first-person, narrative arc, characters/scenarios, sensory detail                         |
| `hype`         | exclamation marks, short sentences, growth claims, "introducing", "the future of"         |

If signals split evenly across two tones, ask the user to choose between the top two.

### `DESIGN.md` generation

`DESIGN.md` is the brand source of truth. The composition step refuses to write HTML without it. The full tone→design mapping lives in `references/style-guide.md`. Output structure:

```markdown
# DESIGN

## Mood
[one short paragraph]

## Palette
- background: #...
- foreground: #...
- accent: #...
- muted: #...

## Type
- display: [font name] [weight]
- body: [font name] [weight]

## Motion
- entrance ease set: [list of 3+ eases]
- pacing: [seconds/scene target]
- transition family: [shader-wipe | crossfade | reveal]
```

If the doc is too ambiguous for confident tone detection, ask the user 3 questions before writing `DESIGN.md`:

1. Mood (calm / energetic / serious / playful)
2. Light or dark surface
3. Any brand colors or fonts to honor

## 3. Outline → `OUTLINE.json`

Distill the doc into 12–25 sections (12 minimum to support a 3-min video at ~12s/section average; 25 typical for 4–5 min; 40 ceiling for long).

### Density check

Before writing `OUTLINE.json`, count plausible sections you could extract from the source.

- ≥12 plausible sections → proceed
- 6–11 plausible sections → branch (a): expand by splitting key_points into separate sections, only if the source content supports the expansion without padding. If it doesn't, branch (b).
- <6 plausible sections → branch (b): **fail loudly** with "doc is too thin for 3-min minimum (found N plausible sections, need 12+); supply more source material or pick a different doc". Do not pad.

Schema is in `references/scene-schema.md#outlinejson`.

## 4. Script → `SCRIPT.md`

For each section, write 1–3 sentences at ~140 wpm narration pace. Math:

| target duration | total narration words | words/section (avg 15 sections) |
|-----------------|------------------------|----------------------------------|
| 180s (3 min)    | ~420                   | ~28                              |
| 240s (4 min)    | ~560                   | ~37                              |
| 300s (5 min)    | ~700                   | ~47                              |
| 600s (10 min)   | ~1400                  | ~93 (more sections needed)       |

Apply per-word emphasis rules from `references/style-guide.md#per-word-emphasis`:
- Brand names → `<brand>...</brand>`
- Numbers/stats → `<num>...</num>`
- ALL CAPS → `<cap>...</cap>`
- CTAs → `<cta>...</cta>`

## 5. Storyboard → `STORYBOARD.md`

One paragraph per scene (not per section — there can be 1–3 scenes per section). Each paragraph: hero frame, entrance, transition. Schema and example in `references/scene-schema.md#storyboardmd`.

The storyboard is the bridge between narrative intent and HTML. Reviewing `STORYBOARD.md` should make the video imaginable without seeing it.

## 6. Scene plan → `scene-plan.json`

### Template selection

Pick exactly one of:

| template       | when                                                     | pacing      |
|----------------|----------------------------------------------------------|-------------|
| `swiss-grid`   | balanced narrative, mix of text + stats                  | 11–13s/scene|
| `vignelli`     | strong typography lead, minimal supporting visuals       | 10–12s/scene|
| `nyt-graph`    | data-heavy doc with multiple charts/numbers              | 13–15s/scene|
| `kinetic-type` | typography-led, energetic, short punchy lines            | 10–12s/scene|

Default to `swiss-grid` if uncertain.

### Scene plan math

- Number of scenes = sum over sections of `weight` (where weight ∈ {1,2,3} from `OUTLINE.json`)
- Target duration band: 180–300s (3–5 min). Ceiling 600s.
- Per-scene duration: 10–15s. Adjust scene count or duration to fit the target band.
- `scenes[].duration_s` sum must equal `total_seconds` ±1.

Schema in `references/scene-schema.md#scene-planjson`.

## 7. Scaffold

Use `npx hyperframes init` to create the project structure rather than crafting files by hand. See `references/cli.md#init`.

```bash
npx hyperframes init <slug> --example <template> --non-interactive
```

Where `<slug>` matches `scene-plan.json#slug` and `<template>` matches `scene-plan.json#template`. After scaffolding, copy the intermediate artifacts (`DESIGN.md`, `OUTLINE.json`, etc.) into the new project directory.

## 8. Composition

Author `index.html` (and optional `compositions/<id>.html` sub-comps) per `references/composition.md`. Apply:

- Layout-before-animation discipline (`references/composition.md#layout-before-animation`)
- GSAP timing patterns and animation guardrails (`references/gsap.md`)
- DESIGN.md palette and type — no hard-coded generic colors/fonts
- Per-word emphasis rules from `references/style-guide.md`

The composition step **must** tolerate (and ignore) `accent_visual` on scenes if present — it is the v3 hook.

## 9. Verification

Before rendering:

```bash
npx hyperframes lint              # gate: must be green
npx hyperframes inspect           # gate: no overflow errors
```

If `inspect` reports text overflow that is intentional for entrance/exit motion, mark the element with `data-layout-allow-overflow`. If a decorative is over-audited, mark with `data-layout-ignore`.

### Verification checklist

After render, verify:

- [ ] `out/<slug>.mp4` exists and plays
- [ ] Duration is ≥180s and within ±2s of `scene-plan.json#total_seconds`
- [ ] No overflowing text or clipped containers (re-run `inspect` if needed)
- [ ] `DESIGN.md` palette is present in the rendered frames (eyeball)
- [ ] No generic colors (`#333`, `#3b82f6`) or generic fonts (Roboto, Arial, Helvetica) visible

## 10. Render

```bash
npx hyperframes render --quality standard --output out/<slug>.mp4
```

Quality flags:
- `--quality draft` while iterating
- `--quality standard` for review (default)
- `--quality high --fps 60` for final delivery (doubles render time)

If `--strict` or `--strict-all` are appropriate, add them after lint passes cleanly.

## Edge cases — full table

| condition                                  | branch                                                                                       |
|--------------------------------------------|----------------------------------------------------------------------------------------------|
| Doc <600 words after distillation          | Fail loudly: "too thin for 3-min minimum". Suggest the user supply more source.              |
| Doc 600–1500 words                          | Proceed but warn — video will land closer to 3 min floor; consider supplementing             |
| Doc 1500–15000 words                        | Default path                                                                                  |
| Doc >15000 words                            | Force the user to choose a chapter/section before continuing                                 |
| URL returns 4xx/5xx                         | Fail loudly with status code and URL                                                          |
| URL is paywalled (302 to login)             | Fail loudly with the redirect URL                                                             |
| PDF returns empty text (image-only)         | Fail loudly. OCR is out of scope.                                                             |
| Tone signals ambiguous (split 50/50)        | Ask user to pick between the top two tones                                                   |
| User has no brand colors / fonts            | Generate DESIGN.md from the tone's palette family (`references/style-guide.md`)              |
| `lint` fails                                | Fix the reported issues; do NOT render. Common: missing `data-composition-id`, track overlap |
| `inspect` reports overflow                  | Either fix the layout or mark intentional overflow per the upstream pattern                  |
| Render duration <180s                       | Extend the weakest scene(s) up to 15s each; if still short, add another section from outline |
| Render duration >600s                       | Shorten by dropping the lowest-weight scenes                                                  |
| `accent_visual` set on input (v3)           | v1 ignores it. Don't fail.                                                                    |
