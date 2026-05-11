# narrator

Voice-over narration via xAI Text-to-Speech (`POST /v1/tts`). One synchronous call against SCRIPT.md produces a single MP3 that plays as a continuous audio track on top of the unchanged v1.1 explainer presentation. No visual host, no PiP bubble — just an audible narrator over slides, code walkthroughs, and B-roll.

## When the narration triggers

Opt-in. The skill enables narration when the invocation includes one of:

- "with narration"
- "with voiceover"
- "narrated"
- "with TTS narration"
- "with a voiceover"

Default: silent video (no narration), same as v1.1 today.

`XAI_API_KEY` must be set when narration is enabled. The narrator-tts-resolver pipeline step fails loudly before any API call if the key is missing.

## What's added vs. v1.1

| Aspect                  | Without narration (v1.1) | With narration (v1.3) |
|-------------------------|--------------------------|-----------------------|
| Scene rendering         | Unchanged                | Unchanged             |
| Main video audio        | Silent                   | TTS narration         |
| New top-level field     | —                        | `narrator_audio`      |
| New pipeline step       | —                        | 6.6 narrator-tts-resolver |
| New asset file          | —                        | `assets/narration/full.mp3` |
| Wall-clock added        | —                        | ~2–5 seconds          |
| External API calls      | (depends on B-roll)      | + 1 TTS call          |

## Voice selection

Five built-in voices from xAI TTS. Default per tone:

| tone           | default `voice_id` | xAI description                       |
|----------------|--------------------|---------------------------------------|
| `corporate`    | `rex`              | confident, clear, professional        |
| `tutorial`     | `ara`              | warm, friendly, conversational        |
| `storytelling` | `ara`              | warm, friendly, conversational        |
| `hype`         | `eve`              | energetic, upbeat                     |

Other built-ins:

- `sal` — smooth, balanced, versatile (good general-purpose voice)
- `leo` — authoritative, strong (good for instructional / commanding tone)

User overrides at invocation:

- `"with TTS voice <id>"` → uses `<id>` directly (any of the 5 built-ins, case-insensitive)
- `"with male voice"` → `rex` (default) or `leo` if user adds "authoritative"
- `"with female voice"` → `ara` (warm) or `eve` if user adds "energetic"
- `"with custom voice <alphanumeric>"` → cloned voice ID (assumes user already cloned via xAI console; we don't manage cloning here)

xAI doesn't document voice gender officially. The mapping above is best-effort based on the voice names and the published character descriptions.

## The TTS call

After SCRIPT.md is written (step 5), the narrator-tts-resolver step (6.6):

1. Reads SCRIPT.md
2. Strips section H3 markers (`### Why we built this` → just the body text below)
3. Strips inline emphasis tags: `<brand>X</brand>` → `X`, same for `<num>`, `<cap>`, `<cta>`
4. Concatenates the cleaned prose into a single string
5. Validates length ≤ 15,000 chars (xAI's limit per TTS call)

Then dispatch:

```bash
curl -X POST https://api.x.ai/v1/tts \
  -H "Authorization: Bearer $XAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "text": "<stripped SCRIPT.md narration>",
    "voice_id": "rex",
    "language": "en",
    "output_format": {
      "codec": "mp3",
      "sample_rate": 24000,
      "bit_rate": 128000
    }
  }' \
  --output assets/narration/full.mp3
```

The response body IS the raw MP3 — pipe directly to a file. Synchronous, returns in ~2–5 seconds for ~500 words.

## Long-form chunking (>15k chars)

Rare for 3–5 min videos (typical script: 2,500–4,500 chars). Only needed for 10+ min long-form. Strategy:

1. Split stripped script at sentence boundaries into ≤ 15,000-char chunks
2. One TTS call per chunk; save each to `assets/narration/.parts/chunk-N.mp3`
3. Concatenate via FFmpeg (byte-level concat works because all chunks share codec / rate / bitrate):
   ```bash
   ffmpeg -i "concat:chunk-0.mp3|chunk-1.mp3|chunk-2.mp3" -c copy assets/narration/full.mp3
   ```
4. Remove `assets/narration/.parts/` after the concat succeeds

## Composition wiring

The audio track lives as a sibling to the main composition root, on its own Hyperframes track:

```html
<body>
  <div data-composition-id="main" data-width="1920" data-height="1080">
    <!-- scenes here -->
  </div>

  <audio
    data-start="0"
    data-duration="240"
    data-track-index="11"
    src="assets/narration/full.mp3"
    data-volume="1.0"
  ></audio>

  <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
  <script src="timeline.js"></script>
</body>
```

- `data-duration` matches `scene-plan.json#total_seconds`. If the MP3 is slightly longer, Hyperframes truncates. If shorter, the tail is silent. Both acceptable for v1.3.
- `data-track-index="11"` keeps narrator audio on its own track. Other tracks: B-roll videos on 0, scene content on 1–2, code on 3.
- No `muted` attribute — narrator audio must be audible.
- Other videos (B-roll) remain `muted` per the standard composition rule.

## Caching

Cache key: `sha256(stripped_text + voice_id + language + output_format)`. Stored at `assets/narration/.cache/<key>.mp3`.

On dispatch: check the cache first. If hit, copy to `assets/narration/full.mp3` and skip the API call. Identical re-runs do not re-bill xAI.

## Wall-clock

| Step              | Time            |
|-------------------|-----------------|
| TTS API call      | 2–5 seconds     |
| MP3 download      | 1–2 seconds     |
| Total narration   | < 10 seconds    |

A narrated render's total wall-clock is now the same as a non-narrated render plus a few seconds. No polling waves, no minutes-per-clip generation.

## Risks

1. **Voice gender mismatch.** xAI doesn't document voice gender. If `voice_id` produces an unexpected gender, override explicitly with another voice (e.g. switch `eve` → `ara` or vice versa).
2. **TTS service down.** If the TTS call fails, the resolver fails loudly. User can re-run, or remove `narrator_audio` from `scene-plan.json` to render silent.
3. **Audio length mismatch with scene timing.** TTS pace varies by voice and content; the MP3 may be ±5% off from `total_seconds`. Hyperframes handles this by truncating or padding with silence at the end. For tighter sync, run Whisper transcription post-TTS (v2 work).
4. **Script written for 140 wpm, voice runs at a different rate.** If the TTS voice runs faster or slower than 140 wpm, narration can run ahead of or behind scenes. v1.3 accepts the drift; v2 captions will make any drift visible.

## Anti-patterns

- ❌ Passing emphasis tags into the TTS text — `<brand>Anthropic</brand>` would be spoken as "brand Anthropic brand". Strip them in step 3.
- ❌ Per-scene TTS calls — one continuous track is simpler, cheaper, and sounds more natural. xAI's 15k-char limit covers the typical case.
- ❌ Calling TTS with the raw SCRIPT.md markdown — strip H3 markers and emphasis tags first.
- ❌ Setting `narrator_audio.voice_id` to an undocumented ID — the call will return an error. Stick to the 5 built-ins or a known custom voice ID.
- ❌ Trying to use the v1.2 bubble pipeline alongside narration — the bubble is removed entirely in v1.3.
- ❌ Adding `muted` to the narrator `<audio>` element — defeats the entire feature.

---

*xAI TTS endpoint: `POST https://api.x.ai/v1/tts`, synchronous, MP3 default, 5 built-in voices (eve / ara / rex / sal / leo), 15,000-char limit per call. This iteration replaces the v1.2 narrator bubble apparatus entirely; bubble code is removed rather than deprecated.*
