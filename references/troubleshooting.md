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
