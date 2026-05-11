---
name: docs2video
description: |
  Turn a doc, URL, or PDF into a 3–5 minute (180s minimum) explainer video
  using HeyGen Hyperframes. Use when the user says "make a video from this
  doc / blog post / PDF / README", "explain this as a video", "turn <path>
  into a video", or similar. Renders silent MP4 with optional Grok Imagine
  B-roll (≤2 clips per video) and code walkthrough scenes for tutorial-tone
  docs with code blocks. Optional **narrator bubble overlay** (Loom-style
  circular PiP, opt-in via "with narrator bubble" / "Loom-style" / "with
  host narration") adds a synthesized host who speaks the script throughout
  while the main presentation runs underneath. Skip for short social clips
  (<3 min) or live-action edits. Self-contained: bundles all the
  Hyperframes knowledge it needs in `references/`.
---

# docs2video

Turn documentation into explainer videos. The skill is self-contained — all Hyperframes teaching is local under `references/`. The only external runtime dependency is the `hyperframes` npm CLI, which `scripts/setup.sh` installs and pins.

## When to use

Invoke on phrases like:

- "make a video from this README / doc / PDF / blog post / URL"
- "turn `<path>` into a video"
- "explain this as a video"
- "generate an explainer for `<URL>`"

For the narrator bubble overlay (Loom-style PiP — opt-in feature, adds 50–90 min wall-clock per render), invoke with one of:

- "make a Loom-style video from this..."
- "with narrator bubble"
- "with talking head overlay"
- "with host narration"
- "as a presented walkthrough"

Narrator gender defaults to female. To override:

- "with male narrator" / "with a male narrator bubble" → male host
- "with female narrator" / "with a female narrator bubble" → female host (also default)
- Free-form override: "with a narrator who is a [descriptor]" → captured as `seed_descriptor_override`, used verbatim in the seed prompt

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
- **Narrator bubble (when enabled):** `XAI_API_KEY` required; character_kit generated (1 seed + 3 framings via image-edit; medium = seed copy) and identity-benchmarked once per project; bubble `<video>` elements are NOT `muted` (exception to the muted rule); each bubble clip exactly 6s; framings face forward (no rotation); `tight` ≤15% of bubble clips; never same framing two clips in a row; first and last bubble clips use `medium`; narrator `gender` defaults to `"female"`. See `references/narrator.md`.
- **No generic colors or fonts.** `#333`, `#3b82f6`, Roboto, Arial, Helvetica are banned. If you reach for them, you skipped the DESIGN.md gate.
- **Deterministic only.** No `Math.random()`, `Date.now()`, no infinite repeats. Use seeded PRNG if needed.

## Pipeline

Detailed in `references/pipeline.md`. High-level:

1. **Ingest** — URL → `WebFetch`; PDF/local → `Read` (handles PDFs natively).
2. **Tone-detect + DESIGN.md** — derive `Corporate / Tutorial / Storytelling / Hype` tone from the doc; emit `DESIGN.md` with palette, type, mood. If the doc is too ambiguous, ask the user 3 questions: mood, light/dark, brand colors.
3. **Outline** — extract title and 12–25 sections with key points. Schema: `references/scene-schema.md`. Output: `OUTLINE.json`.
4. **Script** — 1–3 sentences per section, ~140 wpm pacing. Apply per-word emphasis rules from `references/style-guide.md` (brands, ALL CAPS, numbers, CTAs). Output: `SCRIPT.md`.
5. **Storyboard** — one paragraph per scene (hero frame, entrance, transition). Output: `STORYBOARD.md`.
6. **Scene plan** — section → 1–3 scenes. Narrative 10–15s, code-walkthrough 12–18s. Target 18–25 scenes for a 3–5 min video, up to ~40 for long. May flag up to **2** scenes for B-roll (`accent_visual.kind === "broll"`, never first/last) and emit `kind: "code-walkthrough"` scenes when source has code blocks ≥5 lines (soft cap ≤4). Pick template per `references/pipeline.md#template-selection`. Output: `scene-plan.json`.
7. **Broll-resolver (only if any B-roll scenes)** — validate the ≤2 cap and first/last constraint; check `XAI_API_KEY`; dispatch Grok Imagine generations concurrently; poll until done (5–15 min wall-clock); download MP4s to `assets/grok/<scene-id>.mp4`; patch scene-plan with local paths. See `references/grok-imagine.md`.
8. **Character-kit (only if narrator bubble enabled)** — generate the seed character via xAI image gen (tone × gender prompt; default female), then 3 framing variants (wide / close / tight) via image-editing API; `medium = seed` is a direct copy. Save to `assets/characters/`. Run the identity-drift benchmark; on failure, fall back to `medium`-only. See `references/narrator.md#character-kit-generation`.
9. **Narrator-clip-resolver (only if narrator bubble enabled)** — chunk SCRIPT.md into ~14-word/6s segments, assign framings via rotation (medium / wide / close / tight, all forward-facing), dispatch image-to-video calls to Grok with the character image and embedded script line (concurrency 8). Poll, download MP4s to `assets/grok/bubble-N.mp4`. Wall-clock 50–90 min for a 3–5 min video. See `references/narrator.md`.
10. **Scaffold the Hyperframes project** — `npx hyperframes init <slug> --example <template> --non-interactive`. See `references/cli.md`.
11. **Build composition** — author `index.html` following `references/composition.md` and `references/gsap.md`. Apply `references/style-guide.md` guardrails. Scene cases handled:
    - **Narrative**: text + GSAP entrances (default)
    - **Code-walkthrough**: Prism.js syntax-highlighted code, render style per content (`reveal` / `highlight` / `diff`), typography-led (no IDE chrome). See `references/code-walkthrough.md`.
    - **B-roll**: full-frame video clip + darkening overlay + text on dark band. See `references/composition.md#b-roll-layout`.
    - **Narrator bubble overlay** (top-level, not per-scene): circular PiP in a corner, sequence of 6s clips with audio. See `references/composition.md#narrator-bubble-overlay` and `references/narrator.md`.
12. **Verify** — `npx hyperframes lint`, then `npx hyperframes inspect`. Both must pass. See checklist in `references/pipeline.md#verification`.
13. **Render** — `npx hyperframes render --quality standard --output out/<slug>.mp4`. Confirm MP4 path and duration ≥180s.

## Output contract

Every successful run leaves these artifacts in the project directory, checked in for review and iterability:

- `DESIGN.md` — brand palette, type, mood
- `OUTLINE.json` — distilled doc structure
- `SCRIPT.md` — narration script with per-word emphasis tags
- `STORYBOARD.md` — one paragraph per scene
- `scene-plan.json` — machine-readable scene plan
- `index.html` (+ optional `compositions/*.html`) — the Hyperframes composition
- `assets/grok/scene-*.mp4` (only when B-roll is used) — generated Grok Imagine clips, gitignored
- `assets/characters/host-*.png` (only when narrator bubble is enabled) — seed + 4 framing variants (medium = seed copy, wide / close / tight), gitignored
- `assets/grok/bubble-*.mp4` (only when narrator bubble is enabled) — sequential bubble clips, gitignored
- `out/<slug>.mp4` — the rendered video

If any of these is missing on a "successful" run, the pipeline is broken.

## Extension points (designed for, not built)

- **Word-level caption sync (v2):** Whisper transcription of bubble clips for word-level caption timing on the main canvas. Today the bubble carries audio but the main canvas has no caption track; v2 adds optional captions synced to actual spoken words.
- **Per-scene bubble suppression / repositioning (v2):** today the bubble is always on, fixed position. v2 lets specific scenes (e.g. code-walkthrough) opt-out or reposition to top-right to free up bottom space.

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
- **`XAI_API_KEY` missing but narrator bubble enabled**: character-kit step fails loudly before any API call. User must set the key or re-invoke without the bubble.
- **Identity-drift benchmark fails after 3 regeneration cycles**: fall back to `medium`-only mode — `identity_benchmark_passed: false`, all `clips[].character_ref` overridden to `"medium"`. Render proceeds with the seed image for every bubble clip.
- **Narrator-clip generation fails** for a bubble clip: log the failure, demote that clip to a placeholder (silent gap of 6s with the bubble showing the static front image). Render proceeds — single-clip failures don't abort the run.
- **Bubble wall-clock exceeds 90 min**: log informational milestone, continue. User said budget isn't an issue.
- **SCRIPT.md is shorter than total_seconds requires**: pad with repeated closing thought or shorten `total_seconds`. Warn the user.

## References (load on demand)

- [`references/pipeline.md`](references/pipeline.md) — full pipeline detail (now 11 steps), artifact gates, edge cases, verification checklist
- [`references/scene-schema.md`](references/scene-schema.md) — JSON shapes for OUTLINE/SCRIPT/STORYBOARD/scene-plan including `kind`, `code`, `accent_visual` constraints
- [`references/composition.md`](references/composition.md) — Hyperframes HTML rules, data attributes, layout-before-animation, B-roll layout
- [`references/cli.md`](references/cli.md) — `init`, `lint`, `inspect`, `preview`, `render` commands docs2video uses
- [`references/gsap.md`](references/gsap.md) — timing patterns for explainer pacing, animation guardrails
- [`references/style-guide.md`](references/style-guide.md) — tone detection table, per-word emphasis, animation guardrails, B-roll prompts, Prism palette derivation, monospace per tone
- [`references/grok-imagine.md`](references/grok-imagine.md) — xAI API integration (video gen, image-to-video, image-editing), B-roll prompt strategy, narrator-bubble integration, ≤2 cap, polling, caching
- [`references/code-walkthrough.md`](references/code-walkthrough.md) — Prism setup, the 3 render styles (`reveal` / `highlight` / `diff`), language detection
- [`references/narrator.md`](references/narrator.md) — narrator bubble overlay design, character-kit gen, script chunking, framing rotation, identity-drift benchmark, gender control, per-clip prompts
- [`references/troubleshooting.md`](references/troubleshooting.md) — chrome-shell, FFmpeg, Grok / xAI, Prism, narrator-bubble, render errors

---

*Hyperframes runtime knowledge in `references/composition.md`, `cli.md`, `gsap.md`, `troubleshooting.md` is distilled from [heygen-com/hyperframes](https://github.com/heygen-com/hyperframes) (Apache-2.0). Pipeline patterns (artifact gates, tone-driven style detection, animation guardrails, verification checklist) are inspired by [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent/tree/main/optional-skills/creative/hyperframes).*
