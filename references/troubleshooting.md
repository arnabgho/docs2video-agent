# troubleshooting

Run `npx hyperframes doctor` first if anything fails — it catches most environment issues.

## Setup / install issues

### `node: command not found` or Node < 22

Hyperframes requires Node ≥ 22 (the upstream `package.json` declares `engines: { node: ">=22" }`).

```bash
# nvm
nvm install 22 && nvm use 22

# Homebrew (macOS)
brew install node@22 && brew link --overwrite node@22
```

### `ffmpeg: command not found`

```bash
# macOS
brew install ffmpeg

# Debian / Ubuntu
sudo apt-get install ffmpeg

# Verify
ffmpeg -version
```

### `npm install -g hyperframes` fails with permission errors

Symptom: `EACCES: permission denied, mkdir '/usr/local/lib/...'`.

Fix the global npm prefix without sudo:

```bash
mkdir -p ~/.npm-global
npm config set prefix ~/.npm-global
export PATH=~/.npm-global/bin:$PATH      # add to your shell rc
```

Re-run the setup script.

## Render issues

### `HeadlessExperiential.beginFrame` not available / chrome-shell errors

Symptom: render fails or produces blank frames; doctor reports issues with chrome-headless-shell.

This is the "OpenClaw" / Chromium upgrade fallout. Two fixes in order:

1. Re-resolve / re-download Chrome:
   ```bash
   npx hyperframes browser clear     # remove cached download
   npx hyperframes browser ensure    # re-fetch
   ```
2. If the issue persists on this Chromium version, Hyperframes auto-falls-back to screenshot mode. This is slower but produces identical frames. No action needed — just expect longer render times.

### Render hangs / times out

Symptom: no progress for >5 min on a small (90s) composition.

- Check `top` — if `chrome_crashpad` is spinning, the chrome-shell crashed. Kill it and retry; doctor will re-validate.
- Memory pressure — Hyperframes needs ~2GB RAM per worker. Reduce concurrency: `npx hyperframes render --workers 1`.
- A specific scene has infinite or huge tween (`repeat: -1` slipped through). Check `lint` output.

### Render produces video but it's blank / black frames only

Symptom: MP4 exists, plays, but has no content.

- The composition `div` is wrapped in a `<template>` at the root. `<template>` hides content. Only sub-compositions use `<template>` — the root `index.html` puts the composition `div` directly in `<body>`.
- The composition root's `data-composition-id` doesn't match the timeline registry key. Check both.
- The timeline isn't on `window.__timelines` (typo, registration didn't run). Open the preview and check the console.

### Render duration is shorter than expected

Symptom: `--quality standard` render is ~30% shorter than `scene-plan.json#total_seconds`.

- A scene's `data-duration` is missing or NaN — defaults to `0` for div/img/composition and the scene is skipped. Run `lint`.
- A scene clip has `data-start` that pushes it past the parent composition's `data-duration` — it's clipped.

## Lint / inspect issues

### `lint` reports "unregistered timeline"

The composition has a `data-composition-id="foo"` but no script registers `window.__timelines["foo"]`.

- Check the timeline's registration line is inside the composition's `<script>` block (or in the root `timeline.js` for the root composition).
- The registry key must EXACTLY match the `data-composition-id`. No typos.

### `lint` reports "overlapping clips on track N"

Two clips with the same `data-track-index` have overlapping time ranges.

Same-track clips cannot overlap. Either move one to a different track OR adjust `data-start` / `data-duration`. `data-track-index` does NOT affect z-order — use CSS `z-index` for visual layering.

### `inspect` reports text overflow but it's intentional

If a headline animates from offscreen via mask-reveal, `inspect` may flag it during entrance frames.

Mark the element or its container with `data-layout-allow-overflow`. Use sparingly — it suppresses real issues too.

If a decorative element should never be audited:

```html
<div class="background-pattern" data-layout-ignore>...</div>
```

## Performance

### Render is slow

- `--workers auto` is usually optimal. If you've manually set workers, try `auto`.
- `--quality draft` is 3–5× faster than `standard`. Use it while iterating.
- 60fps doubles render time vs 30fps. Use 30fps unless final delivery requires 60.
- 1080p is meaningfully slower than 720p. For draft work, scaffold at 720p (`data-width="1280" data-height="720"`).

### Output file is too large

- `--quality high` produces lossless-ish encodes. Use `standard` unless delivering.
- For previews / shares, transcode after render:
  ```bash
  ffmpeg -i out/video.mp4 -c:v libx264 -crf 22 -preset slow out/video-share.mp4
  ```

## Grok / xAI B-roll issues

### `XAI_API_KEY not set` warning from setup, B-roll skipped on render

B-roll is per-render optional. To enable, set:

```bash
export XAI_API_KEY=xai-...
```

Add to your shell rc (`~/.zshrc` / `~/.bashrc`) to persist. Re-run setup.sh to confirm.

### `401 Unauthorized` or `403 Forbidden` from xAI

- Verify the key is valid and not expired: `curl -H "Authorization: Bearer $XAI_API_KEY" https://api.x.ai/v1/api-key` (or check your xAI console).
- If using a project-scoped key, confirm it has video-generation permission.

### Grok generation returns `status: "failed"` or `"expired"`

`expired` means the request was canceled before completion (typically a 30-min server-side timeout).

`failed` includes an `error` object — check the `code`:

| error code              | meaning + fix                                                                  |
|-------------------------|--------------------------------------------------------------------------------|
| `invalid_argument`      | Prompt violated moderation, duration out of range, or unsupported aspect ratio |
| `permission_denied`     | Account lacks video-generation permission                                       |
| `failed_precondition`   | Conflicting fields (e.g. `image` + `reference_images` both set)                 |
| `internal_error`        | xAI side; retry once after 1 min                                                |

The pipeline auto-demotes the scene to narrative on failure. See `pipeline.md#65-broll-resolver`.

### Generation hangs at `status: "pending"` for >10 min per clip

Per-clip timeout is 10 min in the broll-resolver. After that the clip is dropped. Common causes:

- High xAI load — retry later
- Prompt too long (>200 chars) — shorten
- Unusual aspect ratio — stick to `"16:9"`

### Network errors during dispatch or polling

- Confirm internet connectivity: `curl -I https://api.x.ai`
- If behind a proxy, set `HTTPS_PROXY` env var
- DNS issues: try `nslookup api.x.ai`

### Generated B-roll has visible text or logos

That's a known limitation. xAI's video model is bad at readable text. **Re-prompt without nouns that imply text** — e.g., instead of "developer typing code on a laptop", use "fingers moving over a backlit keyboard, macro shot, shallow depth". The scene's on-canvas text layer handles the readable content.

### B-roll asset shows wrong scene on render

Cache key collision — the broll-resolver caches by `sha256(prompt + duration + aspect + resolution)`. If two scenes have the same parameters, they get the same clip.

- Disambiguate prompts (add scene-specific subject words)
- Or clear cache: `rm -rf assets/grok/.cache/`

## Narrator TTS issues (v1.3)

### `XAI_API_KEY not set` when narration was requested

The narrator-tts-resolver (step 6.6) fails loudly before any API call. Fix:

```bash
export XAI_API_KEY=xai-...
```

Add to your shell rc to persist. Re-invoke the skill.

### `401 Unauthorized` from the TTS endpoint

Same root causes as B-roll: verify the key, confirm video / audio capabilities are enabled on the account. Check the xAI console.

### TTS returns `400 Bad Request` with "invalid voice_id"

The `voice_id` is misspelled or not one of the 5 built-ins. Valid: `eve`, `ara`, `rex`, `sal`, `leo`. Case-insensitive. Custom voice IDs must be alphanumeric and previously cloned via the xAI console.

### TTS returns `400 Bad Request` with "text too long"

The stripped script exceeds 15,000 chars. Two fixes:

1. **Chunk + concat.** Split SCRIPT.md (stripped) at sentence boundaries into ≤ 15k-char chunks, dispatch one TTS call per chunk, concatenate with FFmpeg:
   ```bash
   ffmpeg -i "concat:chunk-0.mp3|chunk-1.mp3|chunk-2.mp3" -c copy assets/narration/full.mp3
   ```
2. **Shorten `total_seconds`.** A 3-min video shouldn't approach the 15k limit; if it does, the script is wordy. Tighten it.

### Generated MP3 sounds different from expected gender

xAI doesn't document voice gender officially. If `voice_id: "eve"` produces a male voice (or vice versa), switch:

- Try `ara` (warm, often female-sounding) instead of `eve` (energetic)
- Try `leo` (authoritative, often male-sounding) instead of `rex` (professional)
- Clone a custom voice with a reference sample for precise control (handled outside this skill, via xAI console)

### MP3 duration is much shorter / longer than `total_seconds`

TTS pace varies. ±5% is normal. Hyperframes accepts the mismatch (truncates excess audio, pads short audio with silence). For tighter sync:

- Adjust SCRIPT.md word count to match expected duration (≈140 wpm)
- Or run Whisper transcription post-TTS to get word-level timestamps (v2 work)

### Narration cuts out before the video ends

The MP3 finished playback before `total_seconds`. Either the script was too short or the voice ran fast. Fix by either:

- Extending the script (add more sentences, ideally before the last scene)
- Shortening `scene-plan.json#total_seconds` to match the actual narration length
- Or accept the trailing silence — sometimes a quiet outro is intentional

### Narration runs past the video end

The MP3 is longer than `total_seconds` — Hyperframes truncates and the last sentences get cut. Fix:

- Shorten the script
- Or extend `total_seconds` (and pad scenes accordingly)

### TTS endpoint timeouts / 5xx errors

Retry up to 3 times with 30s backoff (handled by the resolver). If still failing, check xAI status. Worst case: render without narration by removing `narrator_audio` from `scene-plan.json`.

### Wall-clock observed >30 seconds for a single TTS call

That's unusual — typical is 2–5 seconds. Likely causes:

- Long text near the 15k char limit
- xAI side load spike — try again later
- Network latency

If consistently slow, switch to the streaming WebSocket endpoint (out of scope for v1.3).

## Prism / code-walkthrough issues

### Code renders but no syntax colors

- Confirm Prism's language pack is loaded for that language: check `<script src=".../prism-LANG.min.js">` in `index.html`
- Check the `<code>` element has `class="language-LANG"` (Prism reads class to know the language)
- Open the preview in browser, inspect the element, confirm `.token.keyword` etc. are applied

### Code renders with default Prism colors (not DESIGN.md palette)

The CSS that maps Prism tokens to `--design-*` custom properties isn't loaded.

- Confirm the generated `:root { --design-accent: ... }` block is at the top of `<head>`
- Confirm the Prism overrides block (e.g., `.token.keyword { color: var(--design-accent); }`) is in the composition's `<style>`
- The Prism default theme stylesheet may be overriding — ensure your overrides have `!important` for background or come later in cascade

### `Prism is not defined` console error

The Prism core script didn't load before composition scripts.

- Load order: Prism core → language packs → composition scripts
- Check CDN URL: `https://cdn.jsdelivr.net/npm/prismjs@1.29.0/components/prism-core.min.js`

### Line-stagger reveal looks wrong (some lines flicker)

`Prism.highlightAll()` mutates the DOM. If your line-wrapping pass runs before Prism, lines get re-tokenized and lose the wrappers.

Fix the order: Prism first, then wrap, then animate. Document at `references/code-walkthrough.md#render-style-reveal`.

### Highlight band misaligned with focus lines

`.cw-highlight`'s `top` is computed as `(line_index - 1) * line_height_px`. If the code has variable line heights (e.g., word wrap), the math breaks.

- Force single-line-per-line: `pre { white-space: pre; overflow-x: visible; }` (no wrap)
- Or shorten lines (split at logical points)

### Diff renders but `.diff-add` / `.diff-remove` classes don't appear

The composition step didn't apply per-line classes. The reveal/highlight styles don't need them, but diff does:

```js
codeEl.querySelectorAll(".cw-line").forEach((line, i) => {
  if (scene.code.focus_lines.includes(i + 1)) line.classList.add("diff-remove");
});
```

Same on the "to" block with `focus_lines_to` → `diff-add`.

## Skill-level issues

### docs2video isn't being invoked when expected

- For Claude Code to discover the skill, install it under `~/.claude/skills/docs2video/` (global) or `<project>/.claude/skills/docs2video/` (project-local). From this repo: `npx skills add <github-org>/docs2video-agent`, or symlink the repo root into one of those paths.
- The frontmatter `name` field must be `docs2video` exactly.
- Try invoking explicitly: `/docs2video`.

### The composition uses Roboto / `#333` / `Inter` despite DESIGN.md being present

The composition step skipped the DESIGN.md gate. Re-run from step 8 (Composition) — `pipeline.md` covers the regeneration loop.

If this happens repeatedly, the DESIGN.md may not be specific enough. Add explicit `font-family` declarations and accent hex values, then regenerate the composition.

---

*Distilled from heygen-com/hyperframes upstream `hyperframes-cli` (doctor / browser sections), Hermes troubleshooting patterns, and the upstream chrome-shell / OpenClaw guidance.*
