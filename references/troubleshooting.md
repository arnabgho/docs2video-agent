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

## Narrator bubble issues

### `XAI_API_KEY not set` when bubble was requested

Step 6.6 fails loudly before any API call. Fix:

```bash
export XAI_API_KEY=xai-...
```

Add to your shell rc to persist. Re-invoke the skill.

### Identity-drift benchmark fails repeatedly

Symptom: the 5 character images don't look like the same person, even after 2–3 regeneration cycles.

Options:

1. **Accept single-framing fallback.** Reply `single` at the prompt; the skill uses `host-medium.png` (= seed) for every clip. Less visual variety; identity guaranteed.
2. **Hand-tune the seed prompt.** Edit `assets/characters/host-seed.png` manually (or supply your own photo), then re-run starting from step 6.6 with cache invalidated (`rm -rf assets/characters/.cache/`).
3. **Tighten the framing prompts.** Edit `references/grok-imagine.md#identity--and-pose-preserving-prompts` to add stronger "identical" anchors. Then regenerate.

### Bubble clip generates but has no audio

This shouldn't happen if Grok Imagine outputs audio as expected. If `ffprobe assets/grok/bubble-N.mp4` shows no audio stream:

- Confirm xAI service status (degraded service can return silent video)
- Re-dispatch the specific clip with the same prompt — sometimes audio renders inconsistently
- If all clips are silent, file a support ticket with xAI; the docs don't currently mention audio output
- As a temporary workaround, the user could run a TTS pass externally (Kokoro / ElevenLabs) and mux audio onto the silent bubble clips with `ffmpeg -i bubble-N.mp4 -i narration.wav -c:v copy -c:a aac out.mp4`

### Bubble mouth movement doesn't match spoken words

Prompt-driven lipsync is approximate. Mitigations:

- Use shorter chunks (10 words instead of 14) so each clip has tighter prompt control
- Add "lips clearly forming each word" to the per-clip prompt (already in the canonical template)
- Accept the imperfection — the 6s cuts and framing rotation are designed to hide it (zoom in/out cuts feel like editorial choices)

### Bubble video plays without audio in preview / render

Confirm `<video>` tags in the bubble do NOT have `muted` set. This is the most common cause — copy-paste from B-roll patterns leaves `muted` on the bubble.

```html
<!-- WRONG: bubble is silent -->
<video data-start="0" data-duration="6" src="bubble-0.mp4" muted playsinline></video>

<!-- RIGHT: bubble has audio -->
<video data-start="0" data-duration="6" src="bubble-0.mp4" playsinline></video>
```

### Audio is choppy at every 6 seconds

Each clip is independent, so clip boundaries can produce audio cuts. Mitigations:

- Chunk SCRIPT.md at sentence boundaries (not mid-sentence) so each clip ends on a natural pause
- Crossfade clip entries with GSAP: `tl.from('video[src*="bubble-N"]', { autoAlpha: 0, duration: 0.3 }, start_s)` — softens the visual cut; audio cut is shorter than the crossfade
- v2 will add audio crossfade via WebAudio API or `<audio>` element overlap

### Concurrent API requests hit rate limits

Symptom: some clips return `429 Too Many Requests` or fail with "rate limit exceeded".

xAI rate limits aren't documented publicly. Mitigations:

- Lower the concurrency cap in step 6.7 from 8 to 4 (edit `references/pipeline.md` instance and rerun)
- Pace dispatch — wait 30s between waves
- File a support ticket to request higher limits

### Bubble obscures key content in the main scene

Default bubble position (bottom-right) may overlap with B-roll text-overlay bands or code-walkthrough scenes' bottom edge.

Mitigations (manual, v1):

- Change `narrator_bubble.position` to a different corner (top-right is often best for code-heavy videos)
- Edit the bubble CSS in `index.html` to use a smaller `width` / `height` (e.g. 280px)
- Move the bubble container further from the edge (e.g. `bottom: 120px; right: 120px;`)

Automatic per-scene repositioning is deferred to v2.

### Wall-clock exceeds 90 minutes

Logged as a soft milestone; the skill continues. For 5-min+ videos at concurrency 8, total can exceed 2 hours. No fix needed — the user said budget isn't an issue. If wall-clock becomes a constraint, lower target `total_seconds` or split into shorter videos.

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
