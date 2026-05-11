---
name: docs2video
description: |
  Turn a doc, URL, or PDF into a 3–5 minute (180s minimum) explainer video
  using HeyGen Hyperframes. Use when the user says "make a video from this
  doc / blog post / PDF / README", "explain this as a video", "turn <path>
  into a video", or similar. Renders silent MP4 with optional Grok Imagine
  B-roll (≤2 clips per video) and code walkthrough scenes for tutorial-tone
  docs with code blocks. Optional **narrator audio track** (xAI TTS, opt-in
  via "with narration" / "with voiceover" / "narrated") adds a single
  continuous voice-over MP3 over the existing presentation. Skip for short
  social clips (<3 min) or live-action edits. Self-contained: bundles all
  the Hyperframes knowledge it needs in `references/`.
---

# docs2video

Turn documentation into explainer videos. The skill is self-contained — all Hyperframes teaching is local under `references/`. The only external runtime dependency is the `hyperframes` npm CLI, which `scripts/setup.sh` installs and pins.

## When to use

Invoke on phrases like:

- "make a video from this README / doc / PDF / blog post / URL"
- "turn `<path>` into a video"
- "explain this as a video"
- "generate an explainer for `<URL>`"

For the narrator audio track (xAI TTS voice-over — opt-in feature, adds ~5 seconds wall-clock per render), invoke with one of:

- "with narration"
- "with voiceover"
- "narrated"
- "with TTS narration"
- "with a voiceover"

Voice selection picks from the doc's tone by default (corporate → `rex`, tutorial/storytelling → `ara`, hype → `eve`). Override:

- "with TTS voice <id>" → `voice_id: "<id>"` (any of `eve` / `ara` / `rex` / `sal` / `leo`, case-insensitive)
- "with male voice" → `rex` (or `leo` for "authoritative")
- "with female voice" → `ara` (warm) or `eve` (energetic)
- "with custom voice <alphanumeric>" → cloned voice ID

Skip for: short social clips (use Hyperframes' product-promo template directly), live-action edits, or anything <3 min target.

## Prerequisites

Once per machine: `bash scripts/setup.sh` (run from the skill root). Verifies Node ≥22 and FFmpeg, installs a pinned hyperframes version, pre-caches chrome-headless-shell, runs `npx hyperframes doctor`.

Thereafter: `npx hyperframes --version` should print a version. No other skills required — this skill bundles its own Hyperframes knowledge in `references/`.

## Hard rules (non-negotiable)

Surface failures of any of these *before* generating HTML — they are tells that an earlier step was skipped:

- **`DESIGN.md` must exist** before any composition HTML is written. (See `references/pipeline.md#designmd-gate`.)
- **`STORYBOARD.md` must exist** before composition; one paragraph per scene.
- **Layout before animation**: write static CSS for each scene's hero frame first; only then add `gsap.from()` entrances. See `references/composition.md#layout-before-animation`.
- **Pacing**: narrative 10–15s, code-walkthrough 12–18s. Total ≥180s. Target 180–300s. Ceiling ~600s for long docs.
- **≤2 B-roll clips per video.** Never on first or final scene. See `references/grok-imagine.md`.
- **Narrator audio (when enabled):** `XAI_API_KEY` required; one TTS call produces a single `assets/narration/full.mp3`; `voice_id` defaults from tone (`rex` / `ara` / `ara` / `eve`) and can be overridden; stripped script must be ≤15,000 chars per TTS call (chunk + concat if longer). See `references/narrator.md`.
- **No generic colors or fonts.** `#333`, `#3b82f6`, Roboto, Arial, Helvetica are banned. If you reach for them, you skipped the DESIGN.md gate.
- **Deterministic only.** No `Math.random()`, `Date.now()`, no infinite repeats. Use seeded PRNG if needed.

## Pipeline

Detailed in `references/pipeline.md`. High-level:

1. **Ingest** — URL → `WebFetch`; PDF/local → `Read` (handles PDFs natively).
2. **Tone-detect + DESIGN.md** — derive `Corporate / Tutorial / Storytelling / Hype` tone from the doc; emit `DESIGN.md` with palette, type, mood. If the doc is too ambiguous, ask the user 3 questions: mood, light/dark, brand colors.
3. **Outline** — extract title and 12–25 sections with key points. Schema: `references/scene-schema.md`. Output: `OUTLINE.json`.
4. **Script** — 1–3 sentences per section, ~140 wpm pacing. Apply per-word emphasis rules from `references/style-guide.md` (brands, ALL CAPS, numbers, CTAs). Output: `SCRIPT.md`.
5. **Storyboard** — one paragraph per scene (hero frame, entrance, transition). Output: `STORYBOARD.md`.
6. **Scene plan** — section → 1–3 scenes. Narrative 10–15s, code-walkthrough 12–18s. Target 18–25 scenes for a 3–5 min video, up to ~40 for long. May flag up to **2** scenes for B-roll (`accent_visual.kind === "broll"`, never first/last) and emit `kind: "code-walkthrough"` scenes when source has code blocks ≥5 lines (soft cap ≤4). If user asked for narration, populate top-level `narrator_audio` with `voice_id` (tone-mapped) and `language: "en"`. Pick template per `references/pipeline.md#template-selection`. Output: `scene-plan.json`.
7. **Broll-resolver (only if any B-roll scenes)** — validate the ≤2 cap and first/last constraint; check `XAI_API_KEY`; dispatch Grok Imagine generations concurrently; poll until done (5–15 min wall-clock); download MP4s to `assets/grok/<scene-id>.mp4`; patch scene-plan with local paths. See `references/grok-imagine.md`.
8. **Narrator-tts-resolver (only if narrator_audio enabled)** — read SCRIPT.md, strip H3 markers and inline emphasis tags, validate ≤15,000 chars (chunk + FFmpeg concat if longer), `POST https://api.x.ai/v1/tts` with `{ text, voice_id, language, output_format }`, save response bytes to `assets/narration/full.mp3`, patch `narrator_audio.asset_path`. Wall-clock < 10 seconds. See `references/narrator.md`.
9. **Scaffold the Hyperframes project** — `npx hyperframes init <slug> --example <template> --non-interactive`. See `references/cli.md`.
10. **Build composition** — author `index.html` following `references/composition.md` and `references/gsap.md`. Apply `references/style-guide.md` guardrails. Scene cases handled:
    - **Narrative**: text + GSAP entrances (default)
    - **Code-walkthrough**: Prism.js syntax-highlighted code, render style per content (`reveal` / `highlight` / `diff`), typography-led (no IDE chrome). See `references/code-walkthrough.md`.
    - **B-roll**: full-frame video clip + darkening overlay + text on dark band. See `references/composition.md#b-roll-layout`.
    - **Narrator audio track** (top-level, not per-scene): single `<audio>` element on its own track spanning the whole video, unmuted, source `assets/narration/full.mp3`. See `references/composition.md#narrator-audio-track`.
11. **Verify** — `npx hyperframes lint`, then `npx hyperframes inspect`. Both must pass. See checklist in `references/pipeline.md#verification`.
12. **Render** — `npx hyperframes render --quality standard --output out/<slug>.mp4`. Confirm MP4 path and duration ≥180s.

## Output contract

Every successful run leaves these artifacts in the project directory, checked in for review and iterability:

- `DESIGN.md` — brand palette, type, mood
- `OUTLINE.json` — distilled doc structure
- `SCRIPT.md` — narration script with per-word emphasis tags
- `STORYBOARD.md` — one paragraph per scene
- `scene-plan.json` — machine-readable scene plan
- `index.html` (+ optional `compositions/*.html`) — the Hyperframes composition
- `assets/grok/scene-*.mp4` (only when B-roll is used) — generated Grok Imagine clips, gitignored
- `assets/narration/full.mp3` (only when narration is enabled) — TTS voice-over track, gitignored
- `out/<slug>.mp4` — the rendered video

If any of these is missing on a "successful" run, the pipeline is broken.

## Extension points (designed for, not built)

- **Word-level caption sync (v2):** Whisper transcription of `assets/narration/full.mp3` for caption timing on the main canvas. With the bubble removed, captions are the only on-screen channel for what's being said — more valuable than ever.
- **Background music (v2):** a second `<audio>` element ducked under the narrator track for ambient under-score during opening / closing scenes.
- **Streaming TTS over WebSocket (v3):** for very long videos where the unary 15k-char limit forces chunking, the streaming endpoint at `wss://api.x.ai/v1/tts` is simpler.

## Edge cases

- **Doc too thin for 3 min** (~<600 words after distillation, or fewer than ~10 plausible sections): fail loudly. Suggest the user provide more source material or pick a different doc — do NOT pad.
- **Doc too long** (>15k words): force the user to choose a chapter / section before proceeding.
- **Paywalled or 404 URL**: fail loudly with the redirect URL or status code.
- **Corrupt PDF / image-only PDF**: fail loudly. OCR is out of scope.
- **DESIGN.md gate skipped** (caught by lint of color/font choices): regenerate `DESIGN.md` from doc tone and rerun composition.
- **`XAI_API_KEY` missing but B-roll requested**: broll-resolver fails loudly before any API call. User can re-run after setting the key, or remove `accent_visual` entries from `scene-plan.json` to render without B-roll.
- **Grok generation fails** for a B-roll scene: that scene auto-demotes to narrative (`accent_visual = null`, failure recorded in `scenes[].notes`). Render proceeds.
- **Code block <5 lines**: don't emit a code-walkthrough scene; the snippet can appear inline within a narrative scene.
- **Code block >40 lines**: split into multiple code-walkthrough scenes using `highlight` style.
- **`XAI_API_KEY` missing but narration enabled**: narrator-tts-resolver fails loudly before the TTS call. User must set the key or re-invoke without narration.
- **TTS returns 4xx (bad voice_id, unsupported language)**: fail loudly with the API error message; user fixes invocation and re-runs.
- **TTS returns 5xx**: retry up to 3 times with 30s backoff; then fail loudly.
- **Stripped SCRIPT.md > 15,000 chars (long-form 10+ min videos)**: chunk at sentence boundaries, one TTS call per chunk, concatenate via FFmpeg.
- **MP3 duration differs from `total_seconds`**: Hyperframes truncates if longer, pads with silence if shorter. v1.3 accepts the drift; v2 captions will surface it.

## References (load on demand)

- [`references/pipeline.md`](references/pipeline.md) — full pipeline detail, artifact gates, edge cases, verification checklist
- [`references/scene-schema.md`](references/scene-schema.md) — JSON shapes for OUTLINE/SCRIPT/STORYBOARD/scene-plan including `kind`, `code`, `accent_visual`, `narrator_audio`
- [`references/composition.md`](references/composition.md) — Hyperframes HTML rules, data attributes, layout-before-animation, B-roll layout, narrator audio track
- [`references/cli.md`](references/cli.md) — `init`, `lint`, `inspect`, `preview`, `render` commands docs2video uses
- [`references/gsap.md`](references/gsap.md) — timing patterns for explainer pacing, animation guardrails
- [`references/style-guide.md`](references/style-guide.md) — tone detection table, per-word emphasis, animation guardrails, B-roll prompts, Prism palette derivation, monospace per tone, narrator voice selection
- [`references/grok-imagine.md`](references/grok-imagine.md) — xAI API integration for B-roll (text-to-video); v1.2 narrator-bubble surfaces (image-to-video, image-editing) removed in v1.3
- [`references/code-walkthrough.md`](references/code-walkthrough.md) — Prism setup, the 3 render styles (`reveal` / `highlight` / `diff`), language detection
- [`references/narrator.md`](references/narrator.md) — narrator audio track via xAI TTS: voice selection, the single API call, long-form chunking, composition wiring
- [`references/troubleshooting.md`](references/troubleshooting.md) — chrome-shell, FFmpeg, Grok / xAI B-roll, narrator TTS, Prism, render errors

---

*Hyperframes runtime knowledge in `references/composition.md`, `cli.md`, `gsap.md`, `troubleshooting.md` is distilled from [heygen-com/hyperframes](https://github.com/heygen-com/hyperframes) (Apache-2.0). Pipeline patterns (artifact gates, tone-driven style detection, animation guardrails, verification checklist) are inspired by [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent/tree/main/optional-skills/creative/hyperframes).*
