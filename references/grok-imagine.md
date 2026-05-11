# grok-imagine

AI-generated visuals via xAI's Grok Imagine APIs. Three uses in docs2video:

- **B-roll** (v1.1) — atmospheric clips, ≤2 per video, via text-to-video. See "B-roll" sections below.
- **Narrator bubble clips** (v1.2) — synthesized host speaking the script in 6s chunks, via image-to-video. See "Image-to-video (narrator bubble)" section.
- **Character-kit framing variants** (v1.2) — generated from the seed character via image-editing: `medium` (= seed copy), `wide`, `close`, `tight`. All face forward; zoom varies. See "Image-editing (character kit)" section.

## API summary

Two endpoints. Async — generation takes minutes; poll until done.

```bash
# Dispatch
curl -X POST https://api.x.ai/v1/videos/generations \
  -H "Authorization: Bearer $XAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "grok-imagine-video",
    "prompt": "cinematic establishing shot of a server room, slow dolly, soft natural lighting, neutral color grade",
    "duration": 6,
    "aspect_ratio": "16:9",
    "resolution": "720p"
  }'
# → { "request_id": "..." }

# Poll
curl -H "Authorization: Bearer $XAI_API_KEY" \
  https://api.x.ai/v1/videos/{request_id}
# → { "status": "pending" | "done" | "failed" | "expired", "video": { "url": "..." } }
```

Polling interval: 30 seconds. Timeout per clip: 10 minutes. If `status === "done"`, download the MP4 from `video.url` immediately — URLs are temporary with unspecified TTL.

### Key parameters

| param          | value                                             | notes                                              |
|----------------|---------------------------------------------------|----------------------------------------------------|
| `model`        | `"grok-imagine-video"`                            | required                                           |
| `prompt`       | string                                            | required; see prompt strategy below                |
| `duration`     | 1–15 (integer seconds)                            | use `6` — fits within the 10–15s scene budget       |
| `aspect_ratio` | `"16:9"` for default explainer; `"9:16"` for vertical | docs2video v1.1 uses `"16:9"` only              |
| `resolution`   | `"720p"` or `"480p"`                              | use `"720p"`; composition scales to 1920×1080      |

## The ≤2 cap

Strict, not a guideline. Enforced at three layers:

1. **Scene-plan generation** — the agent picks at most 2 candidate scenes for B-roll. If a 3rd looks promising, demote to narrative.
2. **scene-plan.json validation** — `scenes.filter(s => s.accent_visual?.kind === "broll").length` MUST be ≤ 2. Validation rejects the plan otherwise.
3. **Render-time guard** — composition step double-counts and refuses to render if budget is tripped (defensive; should never trigger if validation works).

### Why 2

A 3–5 min explainer is text-and-typography led. B-roll punctuates — it doesn't carry the narrative. More than 2 makes the piece feel like a stock-footage reel. 1 atmospheric mid-piece + 1 close-setup is the rhythm.

## Strategic placement

The agent picks B-roll scenes in this order of preference:

1. **Highest-weight scene in the middle third** of the timeline — emphasizes the central concept
2. **Pre-close scene** (3rd from end) — sets up the takeaway with mood

**Never place B-roll on:**

- **Scene 1** — must establish brand identity, title, and tone on canvas type
- **Final scene** — must land the takeaway / CTA on legible text without visual competition

If only one B-roll slot is warranted (e.g., short 3-min video), use the middle-third position.

## Prompt strategy

Prompts are generated from scene context (headline, body, tone) plus a tone-specific prefix.

### Tone prefixes

- **Corporate** — "cinematic establishing shot, [subject], slow dolly, soft natural lighting, neutral color grade"
- **Tutorial** — "macro detail shot, [subject], shallow depth of field, focused, clean lighting"
- **Storytelling** — "documentary-style moment, [subject], handheld feel, warm color"
- **Hype** — "high-energy [subject], dynamic motion, saturated colors, bold lighting"

### Subject extraction

The `[subject]` is derived from the scene's headline (≤8 words). For abstract scenes ("Why we built this"), prompt for an abstract visual: light through glass, paper unfolding, ink in water, code on a screen at 35° angle, etc.

### Hard anti-patterns (never in prompts)

- **No people speaking** — Grok has no lip-sync; speaking shots look broken
- **No readable text on objects** — text drifts and warps; looks AI-generated
- **No branded logos** — copyright drift; can produce garbled brand marks
- **No specific public figures** — identity drift makes this unreliable and may violate policy

### Length

Keep prompts under 200 characters. Long prompts cause Grok to under-emphasize the leading style words.

## Fallback when generation fails

If a Grok request returns `status: "failed"` or `"expired"`, OR if the download fails, OR if the network times out:

1. Log the failure with the API error message
2. Demote that scene from `accent_visual.kind === "broll"` to `accent_visual: null`
3. Record the failure in `scene-plan.json#scenes[N].notes` (string field — add to schema if not present)
4. Continue the pipeline — render proceeds without the failed B-roll

Do NOT retry within the same render. The user can re-run the skill if they want to try again.

## Wall-clock expectations

- Each clip: 5–15 minutes generation time (typically ~8 min)
- Concurrency: dispatch both clips in parallel — total wall-clock ≈ slowest of the two
- Total impact on render: 8–15 min added vs silent v1 render

The skill should print clear progress messages during the wait:

```
[broll-resolver] Dispatching 2 Grok requests...
[broll-resolver] scene-7: status=pending (1m elapsed)
[broll-resolver] scene-7: status=pending (2m elapsed)
...
[broll-resolver] scene-7: status=done. Downloading to assets/grok/scene-7.mp4
[broll-resolver] scene-15: status=done. Downloading to assets/grok/scene-15.mp4
[broll-resolver] All B-roll resolved in 7m 24s.
```

## Caching

Cache key: `sha256(prompt + duration + aspect_ratio + resolution)`. Stored at `assets/grok/.cache/<key>.mp4`.

On dispatch: check the cache first. If hit, copy to `assets/grok/<scene-id>.mp4` and skip the API call.

Re-running the same scene-plan should not re-bill xAI.

## Cost notes

xAI's pricing for `grok-imagine-video` is **not documented in the API docs**. Treat each clip as "minutes of compute". With a ≤2 cap, the per-render budget is bounded — the bigger ask is wall-clock, not dollars. Set user expectations accordingly.

If pricing becomes published, add a budget guard:

```bash
DOCS2VIDEO_GROK_BUDGET_USD=5    # fail loudly if estimated cost > this
```

For v1.1: assume budget is fine since clip count is hard-capped at 2.

## Env vars

| var                  | required                    | notes                                          |
|----------------------|-----------------------------|------------------------------------------------|
| `XAI_API_KEY`        | yes (when broll is requested) | `setup.sh` warns if unset                      |

## Image-to-video (narrator bubble — v1.2)

Same `/v1/videos/generations` endpoint, same model (`grok-imagine-video`), but with the `image` field populated to switch the model into image-to-video mode.

```bash
curl -X POST https://api.x.ai/v1/videos/generations \
  -H "Authorization: Bearer $XAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "grok-imagine-video",
    "prompt": "<narrator bubble prompt with embedded script chunk>",
    "image": "data:image/png;base64,...",
    "duration": 6,
    "aspect_ratio": "16:9",
    "resolution": "720p"
  }'
```

### `image` field

The character angle PNG (from `assets/characters/host-{angle}.png`), supplied as either a public URL or a base64 data URI (`data:image/png;base64,...`). The model uses this as the visual anchor and produces a 6-second video starting from this still.

Cannot combine `image` and `reference_images` — pick one. For narrator clips, always use `image` (anchors more strongly on identity than `reference_images` would).

### Prompt template

```
The same person from the source image, framed head and shoulders, speaking
naturally with measured cadence and professional delivery. Subtle head movement,
natural blink, lips moving in sync with: "<script_chunk>"

Static camera, soft studio lighting matching the source, neutral solid background
unchanged from source. No text on screen. No props. No other people.
```

Substitute `<script_chunk>` verbatim. Keep the full prompt under 500 chars; the typical bubble prompt lands at ~400 chars.

### Output

- MP4 with embedded audio matching the spoken line (prompt-driven approximate lipsync, per user-confirmed behavior; xAI's public docs don't currently document the audio channel)
- 720p, 6 seconds, 16:9
- Audio cadence: model decides; "measured cadence" hint gives a steady delivery

### Concurrency for narrator clips

8 concurrent (vs B-roll's 2). A 3-min video needs ~40 clips; dispatched 8 at a time = 5 waves × ~10 min = ~50 min wall-clock for narrator generation.

Per-clip cache key: `sha256(prompt + image_hash + duration + aspect + resolution)`. Identical re-runs reuse cached MP4s.

## Image-editing (character kit — v1.2)

For generating framing variants of the seed character (zoom in/out), used by step 6.6 (character-kit generation). Three calls per kit: `wide`, `close`, `tight`. The `medium` framing is a direct copy of the seed — no image-edit call.

```bash
curl -X POST https://api.x.ai/v1/images/edits \
  -H "Authorization: Bearer $XAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "grok-imagine-image-quality",
    "prompt": "the same person in a closer framing, head and minimal shoulders only, identical facial features, same hair, same age, same outfit, same background, same lighting, same head pose, same camera angle (facing forward)",
    "image": { "url": "data:image/png;base64,...", "type": "image_url" }
  }'
```

### Identity- and pose-preserving prompts

Two phrases do the heavy lifting:

- **"identical facial features, same hair, same age, same outfit, same background, same lighting"** — identity anchor (carried over from the rotation design)
- **"same head pose, same camera angle (facing forward)"** — NEW pose anchor. Prevents the model from accidentally rotating during a zoom edit. Framings are zoom variations, not rotations — the head must stay facing forward.

Standard framing prompts (used by step 6.6):

- **`wide`**: "the same person in a wider framing, showing head, full shoulders, and upper chest, identical facial features, same hair, same age, same outfit, same background, same lighting, same head pose, same camera angle (facing forward)"
- **`close`**: "the same person in a closer framing, head and minimal shoulders only, identical facial features, same hair, same age, same outfit, same background, same lighting, same head pose, same camera angle (facing forward)"
- **`tight`**: "the same person in a tight close-up, face from forehead to chin only, identical facial features, same hair, same age, same outfit, same background, same lighting, same head pose, same camera angle (facing forward)"

For the regeneration loop (when identity-benchmark fails): append "exact same person, identical bone structure, identical hairline" to each framing prompt.

### Why framings instead of rotation angles

The earlier rotation design (v1.2 initial) asked the model for three-quarter and profile views. That required the model to predict unseen parts of the head, which produced visible identity drift across the kit. Framings keep the same forward pose and only change the crop — the model just has to extend or trim the visible area. Drift is much lower.

### Output

PNG, same resolution as input (1024×1024 in our case).

### Concurrency for character-kit

3 concurrent (only 3 calls total — one each for `wide`, `close`, `tight`; `medium` is the seed copy).

Cache key for the kit: `sha256(seed_prompt + tone + gender + seed_descriptor_override?)`. Identical reruns reuse the kit, including the same gender / descriptor combination.

## Seed image generation (character kit — v1.2)

For the seed character itself (used by step 6.6 before the angle edits).

```bash
curl -X POST https://api.x.ai/v1/images/generations \
  -H "Authorization: Bearer $XAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "grok-imagine-image-quality",
    "prompt": "professional in their 30s, neutral solid backdrop, soft studio lighting, head-and-shoulders framing, business-casual attire, photorealistic, sharp focus, looking directly at camera, natural smile, no text or logos visible, no other people, no props",
    "size": "1024x1024"
  }'
```

Tone-specific seed prefixes live in `references/style-guide.md#narrator-seed-prompts`.

## Troubleshooting

See `troubleshooting.md#grok--xai-issues` (B-roll) and `troubleshooting.md#narrator-bubble-issues` (image-to-video, image-editing, identity drift).

---

*xAI API documented at docs.x.ai. Pricing and rate limits are not in the public docs; observed behavior summarized here.*
