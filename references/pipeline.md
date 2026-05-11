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
- Per-scene duration: narrative scenes 10–15s; code-walkthrough scenes 12–18s.
- `scenes[].duration_s` sum must equal `total_seconds` ±1.

### Code-walkthrough scenes (v1.1)

The agent emits a `kind: "code-walkthrough"` scene when **all** of:

- Source contains a code block of ≥5 lines
- Tone is `tutorial` (default), OR the user explicitly asked for code walks
- Scene budget allows (≤4 code-walkthrough scenes per video; soft cap)

For each code-walkthrough scene, pick a `render_style`:

- `reveal` for 5–15 line blocks (default, "fresh code being introduced")
- `highlight` for 15–40 line blocks (referenced or assumed-familiar code; requires `focus_lines`)
- `diff` for refactor pairs (before/after; narrow use case)

If unsure, default to `reveal`. Full styles in `references/code-walkthrough.md`.

### B-roll scenes (v1.1)

The agent may flag up to **2** scenes with `accent_visual.kind === "broll"`. Constraints:

- Strict cap: ≤2 per video. A third candidate is demoted to narrative.
- Never the first or final scene.
- Strategic placement: highest-weight scene in middle third + pre-close (3rd from end).

For each B-roll scene, write a `prompt` per the per-tone prefix in `references/style-guide.md#b-roll-prompt-prefixes`. The broll-resolver step (6.5) generates the clip later.

Schema in `references/scene-schema.md#scene-planjson`.

## 6.5 Broll-resolver (NEW in v1.1)

Only runs if any scene in `scene-plan.json` has `accent_visual.kind === "broll"`. Otherwise skip.

1. **Validate the cap.** Count `scenes.filter(s => s.accent_visual?.kind === "broll")`. MUST be ≤ 2. MUST NOT include the first or last scene. Fail loudly if violated.
2. **Check env.** `XAI_API_KEY` must be set. If not, fail loudly: "B-roll requested but XAI_API_KEY is unset. Set it and re-run, or remove accent_visual entries from scene-plan.json."
3. **Check cache.** For each B-roll scene, compute `cache_key = sha256(prompt + duration_s + aspect_ratio + resolution)`. If `assets/grok/.cache/<key>.mp4` exists, copy it to `assets/grok/<scene-id>.mp4` and skip the API call.
4. **Dispatch.** For each remaining scene, POST to `https://api.x.ai/v1/videos/generations` with `model: "grok-imagine-video"` and the scene's prompt/duration/aspect/resolution. Dispatch concurrently (≤2 since cap is 2).
5. **Poll.** GET `https://api.x.ai/v1/videos/{request_id}` every 30s until `status: "done"`. Timeout per clip: 10 min. Total wall-clock budget: 15 min.
6. **Download.** Save each MP4 to `assets/grok/<scene-id>.mp4`. URLs are temporary — download immediately.
7. **Patch.** Update `scene-plan.json#scenes[].accent_visual.asset_path` for each resolved scene with the local path.

**Failure modes:**

| failure                              | branch                                                                              |
|--------------------------------------|-------------------------------------------------------------------------------------|
| `XAI_API_KEY` unset                  | Fail loudly before dispatching                                                       |
| `status: "failed"` or `"expired"`    | Demote that scene to narrative (set `accent_visual = null`), continue with others   |
| Network timeout                      | Fail and let the user retry                                                          |
| 15-min wall-clock exceeded           | Fail with timeout                                                                    |
| Download fails after `status: done`  | Retry download up to 3 times; then demote scene to narrative                         |

Full integration detail in `references/grok-imagine.md`.

## 6.6 Character-kit (NEW in v1.2 — narrator bubble only)

Only runs if `scene-plan.json#narrator_bubble` is populated. Skip otherwise.

1. **Check env.** `XAI_API_KEY` must be set. Fail loudly if not: "Narrator bubble requested but XAI_API_KEY is not set."
2. **Resolve subject prefix** for the seed prompt:
   - If `narrator_bubble.character.seed_descriptor_override` is set, use it verbatim as `subject_prefix`.
   - Else look up `subject_prefix` in `references/style-guide.md#narrator-seed-prompts` by `(tone, gender)`. `gender` defaults to `"female"` if not specified.
3. **Assemble seed prompt**: `{subject_prefix}, {tone_style_suffix}, {universal_suffix}`. The latter two come from `references/style-guide.md`.
4. **Check cache.** `cache_key = sha256(seed_prompt + tone + gender + seed_descriptor_override?)`. If `assets/characters/.cache/<key>/` exists with all 5 PNGs (seed + medium + wide + close + tight), copy them to `assets/characters/host-*.png` and skip generation.
5. **Generate seed image** via xAI image generation (`POST /v1/images/generations`, model `grok-imagine-image-quality`). Output 1024×1024. Save to `assets/characters/host-seed.png` AND `assets/characters/host-medium.png` (medium = seed copy, no edit call needed).
6. **Generate 3 framing variants** via `grok-imagine-image-quality` image-editing API. For each framing (`wide`, `close`, `tight`), POST to `/v1/images/edits` with the seed as `image` and the framing prompt from `references/grok-imagine.md#image-editing-character-kit--v12`. Save to `assets/characters/host-{framing}.png`. Concurrency 3 (one per framing).
7. **Identity-drift benchmark.** Present the 5 PNGs side-by-side (seed, medium, wide, close, tight) to the user. Either:
   - Read all 5 via Claude's `Read` tool (returns image content for visual inspection); ask user to confirm consistency
   - Write `assets/characters/benchmark.html` showing all 5 in a grid; ask the user to open it
   The user replies `y` / `regen` / `single`. Drift expectations are much lower than the prior rotation design — framings only need different crops of the same forward-facing pose.
8. **If `regen`** (up to 3 cycles): regenerate the 3 framing variants with stronger anchors ("exact same person, identical bone structure, identical hairline" appended to each framing prompt).
9. **If `single`** OR benchmark fails after 3 regen cycles: set `narrator_bubble.character_kit.identity_benchmark_passed: false` and override all `narrator_bubble.clips[].character_ref` to `"medium"`. Use `host-medium.png` (= seed) for every bubble clip.
10. **On accept** (`y`): set `identity_benchmark_passed: true`. Write the cache. Continue.

See `references/narrator.md#character-kit-generation` and `references/narrator.md#identity-drift-benchmark`.

## 6.7 Narrator-clip-resolver (NEW in v1.2 — narrator bubble only)

Only runs if `scene-plan.json#narrator_bubble.clips[]` is populated. Skip otherwise.

1. **Chunk SCRIPT.md.** Strip section H3 markers, frontmatter, and inline emphasis tags (`<brand>`, `<num>`, `<cap>`, `<cta>`). Tokenize into sentences. Greedy-chunk to ≤14 words per chunk at sentence boundaries; single sentences >14 words allowed up to 18; split at commas if longer. Number of chunks = `ceil(total_seconds / 6)`. Pad or truncate the script to fit.
2. **Assign framings** via the rotation pattern in `references/narrator.md#framing-rotation`:
   - Clip 0: `medium` (opener)
   - Clip N-1: `medium` (closer)
   - Middle: cycle `close` → `medium` → `wide` → `medium` (return to `medium` regularly)
   - Sparingly insert `tight` (≤15% of total) for emphasis moments
   - Never the same framing in two consecutive clips
   If `identity_benchmark_passed: false`, override all to `"medium"`.
3. **Populate `clips[]`** with `{ id, start_s, duration_s: 6, script, character_ref, asset_path: null }` for each chunk.
4. **Check cache.** Per clip: `cache_key = sha256(prompt + image_hash + duration + aspect + resolution)`. Cache hits → copy MP4 from `assets/grok/.cache/<key>.mp4` to `assets/grok/bubble-<i>.mp4`, skip dispatch.
5. **Dispatch remaining clips.** For each non-cached clip, POST to `https://api.x.ai/v1/videos/generations`:
   ```json
   {
     "model": "grok-imagine-video",
     "prompt": "The same person from the source image, framed head and shoulders, speaking naturally with measured cadence and professional delivery. Subtle head movement, natural blink, lips moving in sync with: \"<script chunk>\". Static camera, soft studio lighting matching the source, neutral solid background unchanged from source. No text on screen. No props. No other people.",
     "image": "<base64 or URL of character_kit.framings[character_ref]>",
     "duration": 6,
     "aspect_ratio": "16:9",
     "resolution": "720p"
   }
   ```
   Concurrency cap: **8** (vs B-roll's 2 — many more clips here).
6. **Poll** each request every 30s until `status: "done"`. Per-clip timeout 15 min. Total wall-clock soft milestone 90 min — log but don't fail.
7. **Download** MP4s to `assets/grok/bubble-<i>.mp4`. URLs are temporary.
8. **Patch** `narrator_bubble.clips[].asset_path` with local paths.

**Failure modes:**

| failure                              | branch                                                                              |
|--------------------------------------|-------------------------------------------------------------------------------------|
| `XAI_API_KEY` unset                  | Fail loudly before any API call                                                      |
| `status: "failed"` / `"expired"`     | Demote that clip to a placeholder (static front image for 6s, silence)              |
| Network timeout                      | Demote clip to placeholder; continue                                                 |
| Wall-clock soft milestone (90 min)   | Log info message, continue                                                           |
| SCRIPT.md too short for `total_seconds` | Pad script with repeated closing thought OR shorten `total_seconds` (warn user)  |
| Clip download fails after `done`     | Retry up to 3 times; then demote to placeholder                                      |

Full integration in `references/narrator.md` and `references/grok-imagine.md`.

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

The composition step renders three scene cases plus an optional overlay:

- **Narrative scene** (`kind === "narrative"`, default): text + GSAP entrances per `references/composition.md`.
- **B-roll scene** (`accent_visual.kind === "broll"` with `asset_path` populated): full-frame video clip with darkening overlay and text on the dark band. Layout in `references/composition.md#b-roll-layout`.
- **Code-walkthrough scene** (`kind === "code-walkthrough"`): Prism.js syntax-highlighted code with reveal/highlight/diff per `references/code-walkthrough.md`.
- **Narrator bubble overlay** (top-level `narrator_bubble` populated): added as a sibling to the main composition root, on its own track (track-index 10) at high z-index. Each `clips[]` entry becomes a `<video>` element scheduled by `data-start` / `data-duration`. **Bubble `<video>` elements are NOT `muted`** — they're the audio source. See `references/composition.md#narrator-bubble-overlay` and `references/narrator.md`.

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
| `accent_visual.kind === "broll"` (v1.1)     | Resolve in step 6.5 via Grok Imagine. Cap ≤2. Never on first/last scene.                       |
| `accent_visual.kind === "narrator"` (v3)    | v1.1 ignores it. Don't fail.                                                                   |
| `XAI_API_KEY` unset but B-roll requested    | Fail loudly in step 6.5 before any API call                                                    |
| Grok Imagine generation `failed`/`expired`  | Demote that scene to narrative; continue. Render proceeds without the failed B-roll.           |
| B-roll on scene 1 or final scene            | Validation error in step 6.5. Move B-roll or remove.                                            |
| More than 2 B-roll scenes in scene-plan     | Validation error in step 6.5. Demote the third+ to narrative before dispatching.               |
| Code block <5 lines                          | Don't emit code-walkthrough scene; the snippet can appear inline within a narrative scene       |
| Code block >40 lines                         | Split into multiple code-walkthrough scenes; use `highlight` style on each                       |
| Unsupported code language                    | Ask the user to pick a supported language for that block, or skip the walkthrough               |
| Code-walkthrough scene with `code === null`  | Validation error; populate `code` or change `kind` to `narrative`                                |
| More than 4 code-walkthrough scenes           | Soft cap warning; agent reviews whether all are needed; tutorial-heavy docs may keep all          |
| Narrator bubble enabled, `XAI_API_KEY` unset | Fail loudly in step 6.6 before any image gen                                                       |
| Narrator bubble identity-drift benchmark fails after 3 regens | Fall back to single-angle (all `clips[].character_ref = "front"`); `identity_benchmark_passed: false` |
| Narrator clip fails (status `failed`/`expired`) | Demote to placeholder (static front image for 6s, silence); render proceeds                         |
| Bubble wall-clock soft milestone (90 min)     | Log info message, continue (budget not an issue)                                                  |
| SCRIPT.md too short for `total_seconds`        | Pad script with repeated closing thought OR shorten `total_seconds`; warn user                    |
| User accidentally requests both `mode: narrator` (deprecated design) and bubble | Use bubble only; narrator-as-scene-kind was rejected in this design |
