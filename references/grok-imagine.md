# grok-imagine

AI-generated visuals via xAI's Grok Imagine APIs. **One use in docs2video as of v1.3:**

- **B-roll** (v1.1) — atmospheric clips, ≤2 per video, via text-to-video. See sections below.

The narrator bubble path (v1.2 — image-to-video for talking head clips + image-editing for character framings) was removed in v1.3. Narration is now produced via xAI Text-to-Speech instead; see `references/narrator.md`.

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

## Removed in v1.3

The v1.2 narrator-bubble pipeline used three more xAI surfaces beyond B-roll text-to-video:

- `/v1/videos/generations` with `image` set (image-to-video) for ~40 talking-head clips per 3-min video
- `/v1/images/edits` (image-editing, model `grok-imagine-image-quality`) for character framing variants
- `/v1/images/generations` (image generation, same model) for the seed character

All three are no longer used by docs2video. Narration is now produced via xAI Text-to-Speech (`POST /v1/tts`) — see `references/narrator.md`.

If a future iteration revives image-based narrator visuals, the request shapes for those endpoints live in xAI's docs at docs.x.ai.

## Troubleshooting

See `troubleshooting.md#grok--xai-issues` (B-roll) and `troubleshooting.md#narrator-tts-issues` (xAI TTS).

---

*xAI API documented at docs.x.ai. Pricing and rate limits are not in the public docs; observed behavior summarized here.*
