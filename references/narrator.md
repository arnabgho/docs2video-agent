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

Generated via xAI image generation. The prompt is assembled from three pieces (full detail in `style-guide.md#narrator-seed-prompts`):

```
{subject_prefix}, {tone_style_suffix}, {universal_suffix}
```

- **`subject_prefix`** comes from a `(tone × gender)` lookup. `gender` is `"female"` (default) or `"male"`, set on `narrator_bubble.character.gender`.
- **`tone_style_suffix`** is the existing per-tone styling (lighting, backdrop, attire).
- **`universal_suffix`** is the common requirements appended to every seed prompt: `"photorealistic, sharp focus, looking directly at camera, natural smile, no text or logos visible, no other people, no props"`.

#### Gender control

Default is `female` per project direction. Override at invocation:

- "with female narrator" / "female host bubble" → `gender: "female"` (also default)
- "with male narrator" / "male host bubble" → `gender: "male"`
- Free-form override ("with a Black woman in her 50s with short silver hair") → captured as `narrator_bubble.character.seed_descriptor_override` and used verbatim as `subject_prefix`, skipping the `(tone × gender)` lookup.

See `style-guide.md` for the full `(tone × gender)` subject-prefix table.

Output: 1024 × 1024 PNG.

### Framing variants — `assets/characters/host-{framing}.png`

Four framings, all at the same forward-facing pose. Three are generated via `grok-imagine-image-quality` image-editing API; the fourth (`medium`) is a direct copy of the seed.

| framing file        | description                                       | edit prompt                                                                                                   |
|---------------------|---------------------------------------------------|--------------------------------------------------------------------------------------------------------------|
| `host-medium.png`   | head + shoulders (= seed)                          | Copy of `host-seed.png` — no edit call needed                                                                  |
| `host-wide.png`     | head + full shoulders + upper chest                | "the same person in a wider framing, showing head, full shoulders, and upper chest, identical facial features, same hair, same age, same outfit, same background, same lighting, same head pose, same camera angle (facing forward)" |
| `host-close.png`    | head only, minimal shoulders                       | "the same person in a closer framing, head and minimal shoulders only, identical facial features, same hair, same age, same outfit, same background, same lighting, same head pose, same camera angle (facing forward)" |
| `host-tight.png`    | face only, forehead to chin                        | "the same person in a tight close-up, face from forehead to chin only, identical facial features, same hair, same age, same outfit, same background, same lighting, same head pose, same camera angle (facing forward)" |

Two phrases do the heavy lifting:

- **"identical facial features, same hair, same age, same outfit"** — identity anchor (carried over from the rotation design)
- **"same head pose, same camera angle (facing forward)"** — NEW pose anchor. Prevents the model from accidentally rotating the head during a zoom edit. The whole point of framings vs rotations is that the head never turns.

### Cache

Cache key: `sha256(seed_prompt + tone + gender + seed_descriptor_override?)`. Store the 5 PNG files (seed + medium + wide + close + tight) at `assets/characters/.cache/<key>/`. On re-run with the same prompt + gender combination, copy from cache instead of re-generating.

## Identity-drift benchmark

Drift expectations are **much lower** with framings than with rotation angles. Rotations forced the model to predict unseen sides of the head; framings keep the same forward-facing pose and only change the crop. The remaining drift risk is mostly background extension at wider framings or unwanted detail synthesis at the tight close-up.

After generating the 5 images, the skill presents them side-by-side and asks the user to confirm:

```
[character-kit] Generated 5 character images:
  1. assets/characters/host-seed.png   (source for medium)
  2. assets/characters/host-medium.png (= seed copy)
  3. assets/characters/host-wide.png   (zoom out)
  4. assets/characters/host-close.png  (zoom in)
  5. assets/characters/host-tight.png  (face close-up)

Do all 5 look like the same person? [y/regen/single]
```

- **y** → mark `character_kit.identity_benchmark_passed: true`. Proceed with full framing rotation.
- **regen** → regenerate the 3 edited framings (wide / close / tight) with stronger anchors: append "exact same person, identical bone structure, identical hairline". Up to 3 regeneration cycles.
- **single** → mark `character_kit.identity_benchmark_passed: false`. Override all `clips[].character_ref` to `"medium"`. Use the seed image (which is `host-medium.png`) for every clip.

The skill presents the images either via Claude's `Read` tool (returns PNGs for visual inspection) or by writing a small `assets/characters/benchmark.html` file that the user can open locally to see all five side-by-side.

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

## Framing rotation

To avoid the visual monotony of one constant framing, cycle through medium, close, and wide. The `medium` framing is the anchor — return to it regularly.

- Clip 0 (opener): `medium` — direct address at standard framing
- Clip N-1 (closer): `medium` — symmetry with the opener
- Clip 1: `close`
- Clip 2: `medium`
- Clip 3: `wide`
- Clip 4: `medium`
- Clip 5: `close`
- Clip 6: `medium`
- Clip 7: `wide`
- ...continue cycle: close → medium → wide → medium → close → medium → wide → medium → ...

Sparingly insert `tight` (≤15% of all clips):

- After a clip that lands an important stat or claim, swap the next `close` for `tight` to emphasize the host's reaction
- `tight` reads more dramatic — the face fills the bubble — so reserve it for emphasis

### Hard constraints

- **Never the same framing in two consecutive clips.**
- **`tight` ≤ 15% of total clips.**
- **First and last clips MUST be `medium`** — opening and closing at standard framing.
- **All clips face forward** — no rotation, only zoom variation.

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
[character-kit] Generating seed image (female / corporate)...
[character-kit] Copying seed → host-medium.png
[character-kit] Generating framing: wide
[character-kit] Generating framing: close
[character-kit] Generating framing: tight
[character-kit] Done. 5 images at assets/characters/.

[narrator-clip-resolver] Chunking SCRIPT.md... 40 chunks identified.
[narrator-clip-resolver] Dispatching 40 clips (wave 1 of 5, concurrency 8)...
[narrator-clip-resolver] bubble-0 (medium, 6s): done (cached)
[narrator-clip-resolver] bubble-1 (close,  6s): polling (7m elapsed)
[narrator-clip-resolver] bubble-2 (medium, 6s): polling (5m elapsed)
...
[narrator-clip-resolver] Wave 1 complete (8/40). Starting wave 2...
[narrator-clip-resolver] All 40 clips resolved in 49m 18s.
```

## Cost notes

xAI pricing for image generation, image editing, and image-to-video is not documented publicly. With the user's "budget is not an issue" direction, no hard budget guard is enforced. The skill logs an info message at 60 min wall-clock and at 90 min as soft milestones, but does not abort.

If pricing becomes published, add a per-render USD estimate computed from clip count × per-clip price.

## Risks

1. **Identity drift across framings.** Lower-risk than the previous rotation-based design (no unseen head sides to invent), but still possible. Mitigations: side-by-side benchmark, regeneration loop with stronger anchors, single-framing fallback to `medium` (= seed).
2. **Audio quality variance.** Grok's voice characteristics may differ between clips even with identical prompts. v1 accepts this; v2 could rerun outliers or use cross-fade at clip boundaries. Voice gender is driven by the seed prompt's perceived gender (`gender: "female"` → "professional woman in her 30s" → Grok produces a female voice).
3. **Cut artifacts at clip boundaries.** Every 6s there's a visual cut (potentially different framing) and an audio cut. The framing rotation cadence intentionally aligns with the cuts to make them feel like editorial choices (zoom in/out) rather than glitches. Use crossfade transitions on each clip's entry: `tl.from('video[src*="bubble-N"]', { autoAlpha: 0, duration: 0.3 }, start_s)`.
4. **Background drift at wide framing.** A `wide` crop reveals more background than the seed. The model has to invent the additional background area, which can drift. The "same background unchanged from source" prompt anchor minimizes this.
5. **Speech intelligibility.** Prompt-driven audio may have unusual cadence or pronunciation. Pre-render listen-through is recommended.
6. **Bubble obscures content.** Bottom-right is the standard Loom position because it rarely overlaps key UI elements. For docs2video, narrative scenes have content centered, so bottom-right is safe. Code-walkthrough scenes may have code extending to the bottom-right — v1 accepts the occasional overlap; v2 can auto-reposition.
7. **Gender voice mismatch.** If `gender: "female"` is requested but Grok produces a male voice (or vice versa), the prompt's gendered language wasn't strong enough. Regenerate seed with the `seed_descriptor_override` set to a more explicit gendered descriptor.

## Anti-patterns

- ❌ Reusing `character_kit` across different doc projects without regeneration — characters should match the doc's tone; a corporate kit looks weird on a hype doc.
- ❌ Requesting >50 clips in one render — wall-clock becomes punishing. Split into multiple shorter videos instead.
- ❌ Manually editing `clips[].character_ref` to use framings not in `character_kit.framings` — composition will fail (no source image).
- ❌ Setting `narrator_bubble: {}` without `character_kit` — schema validation rejects.
- ❌ Removing `playsinline` from bubble video tags — required for Safari and for Hyperframes' seek behavior.
- ❌ Adding `muted` to bubble video tags — removes the only audio in the video.
- ❌ Reverting to rotation-based angles (3qL, 3qR, profile) — the framing design replaces them entirely; mixing both is forbidden.
- ❌ Setting `gender: "female"` and then a `seed_descriptor_override` describing a man — the override always wins; the `gender` field is ignored when the override is present.

---

*xAI Grok Imagine video output is assumed to include audio with prompt-driven lipsync per the user's direct testing; public docs at docs.x.ai don't currently document audio output. The bubble overlay is purely additive to v1.1's existing explainer pipeline; main scene rendering is unchanged.*
