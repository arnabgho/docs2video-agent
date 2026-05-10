---
name: docs2video
description: |
  Turn a doc, URL, or PDF into a 3–5 minute (180s minimum) explainer video
  using HeyGen Hyperframes. Use when the user says "make a video from this
  doc / blog post / PDF / README", "explain this as a video", "turn <path>
  into a video", or similar. Renders silent MP4 in v1 (narration v2, AI
  visuals v3). Skip for short social clips (<3 min) or live-action edits.
  Self-contained: bundles all the Hyperframes knowledge it needs in
  `references/`.
---

# docs2video

Turn documentation into explainer videos. The skill is self-contained — all Hyperframes teaching is local under `references/`. The only external runtime dependency is the `hyperframes` npm CLI, which `scripts/setup.sh` installs and pins.

## When to use

Invoke on phrases like:

- "make a video from this README / doc / PDF / blog post / URL"
- "turn `<path>` into a video"
- "explain this as a video"
- "generate an explainer for `<URL>`"

Skip for: short social clips (use Hyperframes' product-promo template directly), live-action edits, or anything <3 min target.

## Prerequisites

Once per machine: `bash scripts/setup.sh` (run from the skill root). Verifies Node ≥22 and FFmpeg, installs a pinned hyperframes version, pre-caches chrome-headless-shell, runs `npx hyperframes doctor`.

Thereafter: `npx hyperframes --version` should print a version. No other skills required — this skill bundles its own Hyperframes knowledge in `references/`.

## Hard rules (non-negotiable)

Surface failures of any of these *before* generating HTML — they are tells that an earlier step was skipped:

- **`DESIGN.md` must exist** before any composition HTML is written. (See `references/pipeline.md#designmd-gate`.)
- **`STORYBOARD.md` must exist** before composition; one paragraph per scene.
- **Layout before animation**: write static CSS for each scene's hero frame first; only then add `gsap.from()` entrances. See `references/composition.md#layout-before-animation`.
- **Pacing**: 10–15s per scene, total ≥180s. Target 180–300s. Ceiling ~600s for long docs.
- **No generic colors or fonts.** `#333`, `#3b82f6`, Roboto, Arial, Helvetica are banned. If you reach for them, you skipped the DESIGN.md gate.
- **Deterministic only.** No `Math.random()`, `Date.now()`, no infinite repeats. Use seeded PRNG if needed.

## Pipeline

Detailed in `references/pipeline.md`. High-level:

1. **Ingest** — URL → `WebFetch`; PDF/local → `Read` (handles PDFs natively).
2. **Tone-detect + DESIGN.md** — derive `Corporate / Tutorial / Storytelling / Hype` tone from the doc; emit `DESIGN.md` with palette, type, mood. If the doc is too ambiguous, ask the user 3 questions: mood, light/dark, brand colors.
3. **Outline** — extract title and 12–25 sections with key points. Schema: `references/scene-schema.md`. Output: `OUTLINE.json`.
4. **Script** — 1–3 sentences per section, ~140 wpm pacing. Apply per-word emphasis rules from `references/style-guide.md` (brands, ALL CAPS, numbers, CTAs). Output: `SCRIPT.md`.
5. **Storyboard** — one paragraph per scene (hero frame, entrance, transition). Output: `STORYBOARD.md`.
6. **Scene plan** — section → 1–3 scenes (10–15s each). Target 18–25 scenes for a 3–5 min video, up to ~40 for long. Pick template per `references/pipeline.md#template-selection`. Output: `scene-plan.json`.
7. **Scaffold the Hyperframes project** — `npx hyperframes init <slug> --example <template> --non-interactive`. See `references/cli.md`.
8. **Build composition** — author `index.html` following `references/composition.md` and `references/gsap.md`. Apply `references/style-guide.md` guardrails.
9. **Verify** — `npx hyperframes lint`, then `npx hyperframes inspect`. Both must pass. See checklist in `references/pipeline.md#verification`.
10. **Render** — `npx hyperframes render --quality standard --output out/<slug>.mp4`. Confirm MP4 path and duration ≥180s.

## Output contract

Every successful run leaves these artifacts in the project directory, checked in for review and iterability:

- `DESIGN.md` — brand palette, type, mood
- `OUTLINE.json` — distilled doc structure
- `SCRIPT.md` — narration script with per-word emphasis tags
- `STORYBOARD.md` — one paragraph per scene
- `scene-plan.json` — machine-readable scene plan
- `index.html` (+ optional `compositions/*.html`) — the Hyperframes composition
- `out/<slug>.mp4` — the rendered video

If any of these is missing on a "successful" run, the pipeline is broken.

## Extension points (designed for, not built)

- **Narration (v2):** Kokoro TTS over `SCRIPT.md`, Whisper word-level timestamps for caption sync, caption exit guarantee (`tl.set(group, {opacity:0, visibility:"hidden"}, group.end)`).
- **AI visuals (v3):** `scene-plan.json` already declares an optional `accent_visual` field (see schema). Two modes: `broll` (atmospheric short Grok Imagine clips) and `narrator` (multi-angle talking head, ~6s clips stitched). Also `character_kit` for v3 narrator mode. v1 must tolerate `accent_visual` set but ignore it during composition. `assets/grok/` and `assets/characters/` paths are reserved.

## Edge cases

- **Doc too thin for 3 min** (~<600 words after distillation, or fewer than ~10 plausible sections): fail loudly. Suggest the user provide more source material or pick a different doc — do NOT pad.
- **Doc too long** (>15k words): force the user to choose a chapter / section before proceeding.
- **Paywalled or 404 URL**: fail loudly with the redirect URL or status code.
- **Corrupt PDF / image-only PDF**: fail loudly. OCR is out of scope.
- **DESIGN.md gate skipped** (caught by lint of color/font choices): regenerate `DESIGN.md` from doc tone and rerun composition.

## References (load on demand)

- [`references/pipeline.md`](references/pipeline.md) — full pipeline detail, artifact gates, edge cases, verification checklist
- [`references/scene-schema.md`](references/scene-schema.md) — JSON shapes for OUTLINE/SCRIPT/STORYBOARD/scene-plan
- [`references/composition.md`](references/composition.md) — Hyperframes HTML rules, data attributes, layout-before-animation
- [`references/cli.md`](references/cli.md) — `init`, `lint`, `inspect`, `preview`, `render` commands docs2video uses
- [`references/gsap.md`](references/gsap.md) — timing patterns for explainer pacing, animation guardrails
- [`references/style-guide.md`](references/style-guide.md) — tone detection table, per-word emphasis, animation guardrails, non-negotiables
- [`references/troubleshooting.md`](references/troubleshooting.md) — chrome-shell, FFmpeg, render errors

---

*Hyperframes runtime knowledge in `references/composition.md`, `cli.md`, `gsap.md`, `troubleshooting.md` is distilled from [heygen-com/hyperframes](https://github.com/heygen-com/hyperframes) (Apache-2.0). Pipeline patterns (artifact gates, tone-driven style detection, animation guardrails, verification checklist) are inspired by [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent/tree/main/optional-skills/creative/hyperframes).*
