# narrator

The Loom-style **narrator bubble overlay** — a circular picture-in-picture of a synthesized host who speaks the SCRIPT.md narration over the entire explainer video. The bubble is **purely additive**: it overlays on top of the existing v1.1 explainer presentation (narrative scenes, B-roll, code walkthroughs) without changing any of it.

## When the bubble triggers

Opt-in. The skill enables the bubble when the invocation includes one of:

- "with narrator bubble"
- "with talking head overlay"
- "Loom-style"
- "as a presented walkthrough"
- "with host narration"
- "make a narrator video from this..."

No auto-detect. Bubble adds ~50–90 min of wall-clock to a 3–5 min video, so it must be an intentional ask.

If the user requests the bubble without `XAI_API_KEY` set, fail loudly before generating any artifacts: "Narrator bubble requested but XAI_API_KEY is not set. Export the key or re-run without the bubble."

## What's added vs v1.1

| Aspect                    | Without bubble (v1.1)        | With bubble (this iteration)                       |
|---------------------------|------------------------------|----------------------------------------------------|
| Scene rendering           | Unchanged                    | Unchanged                                          |
| Narrative scenes          | Text + GSAP                  | Text + GSAP, with bubble overlaid                  |
| Code-walkthrough scenes   | Prism + render style         | Same, with bubble overlaid                         |
| B-roll scenes (≤2)        | Full-frame + dark overlay    | Same, with bubble overlaid (z-index 10 above)      |
| Audio                     | Silent                       | Continuous narration from bubble clips             |
| `scene-plan.json#scenes`  | Same shape                   | Same shape                                          |
| New top-level field       | —                            | `narrator_bubble`                                  |
| New pipeline steps        | —                            | 6.6 (character-kit) + 6.7 (narrator-clip-resolver) |

## Bubble look

- **Shape**: circular (border-radius 50%, overflow hidden)
- **Size**: 320 × 320 px at 1920 × 1080 (~17% of frame width)
- **Position**: bottom-right by default; configurable to any corner via `narrator_bubble.position`
- **Border**: 4 px solid `var(--design-accent)` from DESIGN.md
- **Drop shadow**: `0 8px 32px rgba(0, 0, 0, 0.4)` — subtle separation from the underlying scene
- **Z-index**: 10 — above all scene content (narrative text, code blocks, B-roll, transitions)

For code-walkthrough scenes, the bubble can interfere with code legibility if positioned over the block. v1 keeps the bubble in one position throughout the video; auto-repositioning for code scenes is deferred to v2.

## Character-kit generation

The bubble shows one synthesized character. Generated once per project at step 6.6, cached for re-runs.

### Seed image — `assets/characters/host-seed.png`

Generated via xAI image generation. The prompt is derived from the doc's tone (from DESIGN.md). Tone-specific seed prefixes (also in `style-guide.md#narrator-seed-prompts`):

| tone           | seed prompt prefix                                                                       |
|----------------|------------------------------------------------------------------------------------------|
| `corporate`    | "professional in their 30s, neutral solid backdrop, soft studio lighting, head-and-shoulders framing, business-casual attire" |
| `tutorial`     | "approachable engineer in their 30s, clean studio, head-and-shoulders framing, casual attire" |
| `storytelling` | "warm thoughtful presenter, soft golden lighting, head-and-shoulders framing, comfortable attire" |
| `hype`         | "high-energy presenter in their late 20s, bold solid backdrop, dynamic studio lighting, head-and-shoulders framing, sharp attire" |

Common requirements (appended to every seed prompt):

- "photorealistic, sharp focus, looking directly at camera, natural smile, no text or logos visible, no other people, no props"
- 1024 × 1024 output

### Angle variants — `assets/characters/host-{angle}.png`

Generated via `grok-imagine-image-quality` image-editing API. Source: the seed image. One call per angle.

| angle file                          | edit prompt                                                                                |
|-------------------------------------|--------------------------------------------------------------------------------------------|
| `host-front.png`                    | (Copy of seed — no edit needed)                                                            |
| `host-tql.png` (three-quarter-left) | "the same person from a three-quarter left view, identical facial features, same hair, same age, same outfit, same background, same lighting" |
| `host-tqr.png` (three-quarter-right)| "the same person from a three-quarter right view, identical facial features..." (mirror)   |
| `host-pl.png` (profile-left)        | "the same person from a left profile view, identical facial features..."                   |
| `host-pr.png` (profile-right)       | "the same person from a right profile view, identical facial features..."                  |

The phrase "identical facial features, same hair, same age, same outfit" is critical — it's the strongest hint we can give the model to preserve identity.

### Cache

Cache key: `sha256(seed_prompt + tone)`. Store the 5 PNG files at `assets/characters/.cache/<key>/`. On re-run with the same prompt, copy from cache instead of re-generating.

## Identity-drift benchmark

The biggest risk. xAI's image-editing API isn't documented as identity-preserving, so angle variants can drift visibly.

After generating the 5 images, the skill presents them side-by-side and asks the user to confirm:

```
[character-kit] Generated 5 character images:
  1. assets/characters/host-seed.png (used as host-front.png)
  2. assets/characters/host-tql.png (three-quarter-left)
  3. assets/characters/host-tqr.png (three-quarter-right)
  4. assets/characters/host-pl.png (profile-left)
  5. assets/characters/host-pr.png (profile-right)

Do all 5 look like the same person? [y/regen/single]
```

- **y** → mark `character_kit.identity_benchmark_passed: true`. Proceed with full angle rotation.
- **regen** → regenerate variants with stronger prompts (append "exact same identity, photograph of the same person from a different angle"). Up to 3 regeneration cycles.
- **single** → mark `character_kit.identity_benchmark_passed: false`. Override all `clips[].character_ref` to `"front"`. Use the seed image for every clip.

The skill can also present images via the existing `Read` tool returning PNGs to Claude for visual inspection, or by writing a small `assets/characters/benchmark.html` file that the user can open locally to see all five side-by-side.

## Script chunking

The bubble narration is the SCRIPT.md content (which already targets ~140 wpm). The narrator-clip-resolver splits this into 6-second chunks for one-clip-per-chunk dispatch.

### Algorithm

1. **Read SCRIPT.md.** Strip frontmatter and section H3 markers (`### Why we built this` → just text).
2. **Strip inline emphasis tags.** `<brand>Anthropic</brand>` → `Anthropic`. Same for `<num>`, `<cap>`, `<cta>`. These are visual treatments, not spoken differently.
3. **Tokenize into sentences.** Period, exclamation, question marks. Each sentence is a candidate split point.
4. **Greedy chunking.** Walk sentences. Accumulate words until the running word count would exceed 14 (≈6 seconds at 140 wpm). If adding the next sentence would overflow, close the current chunk and start a new one. If a single sentence is longer than 14 words, allow it to overflow up to 18 words; if still longer, split mid-sentence at a comma.
5. **Pad to total duration.** Chunk count = `ceil(total_seconds / 6)`. If the script produces fewer chunks (script is shorter than the video), pad the script with natural pauses — repeat the closing thought, or shorten total_seconds. If more chunks, accept the script doesn't fit; truncate the script to match (warn the user the last sentences will be cut).

### Example (10-second script, 2 chunks)

SCRIPT.md (raw):
```
### Why we built this

<brand>Anthropic</brand> shipped <num>10</num> agent templates for finance.
They handle <cap>EVERYTHING</cap> from KYC screening to month-end close.
```

After strip: `Anthropic shipped 10 agent templates for finance. They handle EVERYTHING from KYC screening to month-end close.`

Word count: 17 words → 2 chunks (6 seconds each):

- Chunk 0: `Anthropic shipped 10 agent templates for finance.` (8 words, ~3.4s — short, intentionally; sentence boundary preferred)
- Chunk 1: `They handle EVERYTHING from KYC screening to month-end close.` (9 words, ~3.9s)

Chunks shorter than 6s are fine — Grok generates a 6s clip with natural pauses; the speaker fills the time with measured cadence.

## Per-clip prompt structure

Each clip is generated via the image-to-video endpoint with the appropriate character angle as `image`.

Canonical prompt:

```
The same person from the source image, framed head and shoulders, speaking
naturally with measured cadence and professional delivery. Subtle head movement,
natural blink, lips moving in sync with: "{{script_chunk}}"

Static camera, soft studio lighting matching the source, neutral solid
background unchanged from source. No text on screen. No props. No other people.
```

Substitute `{{script_chunk}}` with the chunk's text verbatim (no quotes inside).

### Anti-patterns

- ❌ "The speaker says..." or "the narrator says..." — refer to the source image directly with "the same person from the source image"
- ❌ Stage directions like "cuts to" or "fades in" — Grok renders a single static-camera shot
- ❌ Speaking-rate hints ("speaks quickly", "slow down") — Grok decides; consistency comes from "measured cadence"
- ❌ Background changes ("standing outdoors") — anchors away from the source image
- ❌ Outfit changes — same anchoring problem
- ❌ Multi-line scripts with newlines — flatten to a single line; Grok parses it as one speech act
- ❌ Markdown emphasis (`**word**`, `_word_`) — strip before prompting

### Length cap

Keep the full prompt (including the chunk) under 500 characters. If the chunk is too long, re-split with smaller granularity at the chunking step.

## Angle rotation

To avoid the visual monotony of one constant angle:

- Clip 0 (opener): `front` — direct address opens the video
- Clip N-1 (closer): `front` — direct address closes the video
- Clip 1: `three-quarter-left`
- Clip 2: `three-quarter-right`
- Clip 3: `front`
- Clip 4: `three-quarter-left`
- Clip 5: `three-quarter-right`
- ...continue cycle: 3qL → 3qR → front → 3qL → 3qR → front → ...

Sparingly insert profiles (≤20% of all clips):

- Every ~5 clips, swap a `three-quarter-*` for `profile-*` if the profile angle hasn't been used recently
- Profiles read more dramatically; use for emphasis moments (e.g. the chunk after a stat)

### Hard constraints

- **Never the same angle in two consecutive clips.**
- **Profiles ≤ 20% of total clips.**
- **First and last clips MUST be `front`** — opening and closing direct-address.

## Composition wiring

Bubble HTML lives in the root `index.html`, as a sibling of the main composition div, after all scene content. Each clip is a `<video>` element with `data-start`, `data-duration`, and a high `data-track-index` (10).

```html
<body>
  <!-- Main composition (unchanged from v1.1) -->
  <div data-composition-id="main" data-width="1920" data-height="1080">
    <!-- scenes here -->
  </div>

  <!-- Narrator bubble overlay -->
  <div class="narrator-bubble">
    <video data-start="0"   data-duration="6" data-track-index="10" src="assets/grok/bubble-0.mp4"  playsinline></video>
    <video data-start="6"   data-duration="6" data-track-index="10" src="assets/grok/bubble-1.mp4"  playsinline></video>
    <video data-start="12"  data-duration="6" data-track-index="10" src="assets/grok/bubble-2.mp4"  playsinline></video>
    <!-- one per clip ... -->
  </div>

  <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
  <script src="timeline.js"></script>
</body>
```

```css
.narrator-bubble {
  position: absolute;
  bottom: 80px;
  right: 80px;
  width: 320px;
  height: 320px;
  border-radius: 50%;
  overflow: hidden;
  border: 4px solid var(--design-accent);
  box-shadow: 0 8px 32px rgba(0, 0, 0, 0.4);
  z-index: 10;
}
.narrator-bubble video {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  object-fit: cover;
  /* IMPORTANT: NOT muted — bubble audio is the only audio in the video */
}
```

### Unmuted-video exception

`composition.md` says all `<video>` elements MUST be `muted playsinline`. The bubble breaks this rule intentionally: bubble clips ARE the audio source. They are `playsinline` but NOT `muted`.

All other videos in the composition (B-roll, etc.) remain muted.

### Track-index choice

Track 10 keeps the bubble clips on a separate track from any scene-level video clips (B-roll uses track 0, scene content uses tracks 1-2). Hyperframes' track-index doesn't affect z-order — z-order comes from CSS `z-index` on the bubble container.

## Wall-clock expectations

For a 3-min video (40 chunks of 6s = 240s):

- Character-kit (step 6.6): 5 image calls = ~5 min
- Bubble clips (step 6.7): 40 image-to-video calls, dispatched 8 concurrent
  - Per-clip: 5–15 min (median ~8 min)
  - Waves: 5 × ~10 min = ~50 min
- Compose + render (steps 7–11): ~5 min
- **Total: ~60 min wall-clock**

For 5-min video (50 clips): ~90 min total.

For 10-min video (100 clips): ~3 hr.

The skill prints structured progress through the wait:

```
[character-kit] Generating seed image...
[character-kit] Generating angle: three-quarter-left
[character-kit] Generating angle: three-quarter-right
[character-kit] Generating angle: profile-left
[character-kit] Generating angle: profile-right
[character-kit] Done. 5 images at assets/characters/.

[narrator-clip-resolver] Chunking SCRIPT.md... 40 chunks identified.
[narrator-clip-resolver] Dispatching 40 clips (wave 1 of 5, concurrency 8)...
[narrator-clip-resolver] bubble-0 (front, 6s): done (cached)
[narrator-clip-resolver] bubble-1 (3q-left, 6s): polling (7m elapsed)
[narrator-clip-resolver] bubble-2 (3q-right, 6s): polling (5m elapsed)
...
[narrator-clip-resolver] Wave 1 complete (8/40). Starting wave 2...
[narrator-clip-resolver] All 40 clips resolved in 49m 18s.
```

## Cost notes

xAI pricing for image generation, image editing, and image-to-video is not documented publicly. With the user's "budget is not an issue" direction, no hard budget guard is enforced. The skill logs an info message at 60 min wall-clock and at 90 min as soft milestones, but does not abort.

If pricing becomes published, add a per-render USD estimate computed from clip count × per-clip price.

## Risks

1. **Identity drift across angles.** The biggest visible risk. Mitigations: side-by-side benchmark, regeneration loop, single-angle fallback (see Identity-drift benchmark above).
2. **Audio quality variance.** Grok's voice characteristics may differ between clips even with identical prompts. v1 accepts this; v2 could rerun outliers or use cross-fade at clip boundaries.
3. **Cut artifacts at clip boundaries.** Every 6s there's a visual cut (potentially different angle) and an audio cut. The angle-rotation cadence intentionally aligns with the cuts to make them feel like editorial choices rather than glitches. Use crossfade transitions on each clip's entry: `tl.from('video[src*="bubble-N"]', { autoAlpha: 0, duration: 0.3 }, start_s)`.
4. **Background drift.** Even with "background unchanged from source" in the prompt, the model may introduce subtle background variations. Acceptable since the bubble is circular-cropped and small.
5. **Speech intelligibility.** Prompt-driven audio may have unusual cadence or pronunciation. Pre-render listen-through is recommended.
6. **Bubble obscures content.** Bottom-right is the standard Loom position because it rarely overlaps key UI elements. For docs2video, narrative scenes have content centered, so bottom-right is safe. Code-walkthrough scenes may have code extending to the bottom-right — v1 accepts the occasional overlap; v2 can auto-reposition.

## Anti-patterns

- ❌ Reusing `character_kit` across different doc projects without regeneration — characters should match the doc's tone; a corporate kit looks weird on a hype doc.
- ❌ Requesting >50 clips in one render — wall-clock becomes punishing. Split into multiple shorter videos instead.
- ❌ Manually editing `clips[].character_ref` to use angles not in `character_kit.angles` — composition will fail (no source image).
- ❌ Setting `narrator_bubble: {}` without `character_kit` — schema validation rejects.
- ❌ Removing `playsinline` from bubble video tags — required for Safari and for Hyperframes' seek behavior.
- ❌ Adding `muted` to bubble video tags — removes the only audio in the video.
- ❌ Mixing bubble and standalone `kind: "narrator"` scenes (the deprecated v3 design) — the bubble is the only narrator mechanic in this iteration.

---

*xAI Grok Imagine video output is assumed to include audio with prompt-driven lipsync per the user's direct testing; public docs at docs.x.ai don't currently document audio output. The bubble overlay is purely additive to v1.1's existing explainer pipeline; main scene rendering is unchanged.*
