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

### Narrator audio (v1.3 — opt-in)

If the user asked for narration ("with narration" / "with voiceover" / "narrated"), populate the top-level `narrator_audio` field on `scene-plan.json`:

```json
"narrator_audio": {
  "voice_id": "rex",       // default from tone — see voice selection in references/style-guide.md
  "language": "en",
  "asset_path": null       // populated by step 6.6
}
```

The narrator-tts-resolver step (6.6) generates the MP3 later. SCRIPT.md is the spoken content.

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

## 6.6 Narrator TTS resolver (v1.3 — replaces v1.2 bubble character-kit + narrator-clip-resolver)

Only runs if `scene-plan.json#narrator_audio` is populated. Skip otherwise.

1. **Check env.** `XAI_API_KEY` must be set. Fail loudly if not: "Narration requested but XAI_API_KEY is not set."
2. **Resolve voice_id.** From the user invocation if explicit; otherwise from the tone-mapped default in `references/style-guide.md#narrator-voice-selection`:
   - corporate → `rex`
   - tutorial → `ara`
   - storytelling → `ara`
   - hype → `eve`
3. **Read SCRIPT.md** and strip:
   - Section H3 markers (`### Why we built this` → just the body)
   - Frontmatter
   - Inline emphasis tags (`<brand>X</brand>` → `X`, same for `<num>`, `<cap>`, `<cta>`)
4. **Validate length.** Stripped text MUST be ≤ 15,000 chars. For 3–5 min videos (typical 2,500–4,500 chars) this is fine. For long-form 10+ min videos: chunk at sentence boundaries into ≤ 15,000-char chunks, dispatch one TTS call per chunk, then concatenate via FFmpeg (`ffmpeg -i "concat:chunk-0.mp3|chunk-1.mp3" -c copy assets/narration/full.mp3`).
5. **Check cache.** `cache_key = sha256(stripped_text + voice_id + language + output_format)`. If `assets/narration/.cache/<key>.mp3` exists, copy to `assets/narration/full.mp3` and skip the API call.
6. **Dispatch.** `POST https://api.x.ai/v1/tts`:
   ```json
   {
     "text": "<stripped SCRIPT.md narration>",
     "voice_id": "rex",
     "language": "en",
     "output_format": {
       "codec": "mp3",
       "sample_rate": 24000,
       "bit_rate": 128000
     }
   }
   ```
   Synchronous; response body is the raw MP3 bytes (~2–5s for 500 words).
7. **Save** the response body to `assets/narration/full.mp3`.
8. **Patch** `narrator_audio.asset_path` in `scene-plan.json` with the local path.

**Failure modes:**

| failure                                   | branch                                                                              |
|-------------------------------------------|-------------------------------------------------------------------------------------|
| `XAI_API_KEY` unset                       | Fail loudly before the API call                                                      |
| Stripped script > 15,000 chars            | Chunk + concat via FFmpeg (one TTS call per chunk)                                  |
| HTTP 4xx (bad voice_id, malformed body)   | Fail loudly with the API error; user fixes voice_id and re-runs                     |
| HTTP 5xx                                  | Retry up to 3 times with 30s backoff; then fail loudly                              |
| Network timeout                           | Fail loudly; user can re-run                                                         |
| MP3 duration ≠ `total_seconds`             | Accept (Hyperframes truncates or pads with silence). v2 captions will surface drift |

Wall-clock for the full step: < 10 seconds (vs ~60 min for the deprecated v1.2 bubble pipeline).

Full integration in `references/narrator.md`.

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
- **Narrator audio track** (top-level `narrator_audio` populated): a single `<audio>` element added as a sibling to the main composition root, on its own track (track-index 11), spanning `data-start="0"` to `data-duration="<total_seconds>"`. No `muted` attribute — narration must be audible. See `references/composition.md#narrator-audio-track` and `references/narrator.md`.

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
| Narrator audio enabled, `XAI_API_KEY` unset | Fail loudly in step 6.6 (narrator-tts-resolver) before the TTS call                                |
| Narrator script > 15,000 chars per TTS call | Chunk at sentence boundaries, dispatch one TTS call per chunk, FFmpeg concat into `full.mp3`        |
| TTS returns 4xx (bad voice_id)              | Fail loudly with the API error; user fixes voice_id and re-runs                                     |
| TTS returns 5xx                             | Retry 3× with 30s backoff; then fail loudly                                                          |
| Narrator clip fails (status `failed`/`expired`) | Demote to placeholder (static front image for 6s, silence); render proceeds                         |
| Bubble wall-clock soft milestone (90 min)     | Log info message, continue (budget not an issue)                                                  |
| SCRIPT.md too short for `total_seconds`        | Pad script with repeated closing thought OR shorten `total_seconds`; warn user                    |
| Legacy `narrator_bubble` field present from older runs | Ignore it; v1.3 uses `narrator_audio` only |
