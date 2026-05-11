# composition

Distilled from `heygen-com/hyperframes` upstream skills, scoped to what docs2video v1 needs (silent explainer using bundled templates, no captions/TTS/audio-reactive yet).

## Foundation

HTML is the source of truth. A composition is one HTML file with:

1. `data-*` attributes for timing and layout
2. A GSAP timeline registered on `window.__timelines`
3. CSS for appearance

Hyperframes seeks the timeline frame-by-frame and renders to MP4. It does **not** play back in real time during render.

## File layout

Standalone `index.html` (the root composition) puts the composition `div` directly in `<body>`:

```html
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <link rel="stylesheet" href="styles.css" />
    <link rel="preload" as="font" href="fonts/display.woff2" crossorigin />
  </head>
  <body>
    <div data-composition-id="main" data-width="1920" data-height="1080">
      <!-- scenes go here -->
    </div>
    <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
    <script src="timeline.js"></script>
  </body>
</html>
```

Sub-compositions (loaded via `data-composition-src`) wrap their content in a `<template>` element. **Do not wrap the root `index.html` in `<template>`** — that hides everything from the browser.

```html
<!-- compositions/intro.html — sub-composition -->
<template id="intro-template">
  <div data-composition-id="intro" data-width="1920" data-height="1080">
    <!-- content -->
    <style>
      [data-composition-id="intro"] { /* scoped styles */ }
    </style>
    <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
    <script>
      window.__timelines = window.__timelines || {};
      const tl = gsap.timeline({ paused: true });
      // tweens...
      window.__timelines["intro"] = tl;
    </script>
  </div>
</template>
```

Mount in root: `<div data-composition-id="intro" data-composition-src="compositions/intro.html" data-start="0" data-duration="12" data-track-index="1"></div>`.

## Data attributes

### All clips

| Attribute          | Required | Notes                                                                       |
|--------------------|----------|-----------------------------------------------------------------------------|
| `id`               | yes      | Unique identifier                                                           |
| `data-start`       | yes      | Seconds, or a reference like `"el-1 + 2"` (start of `el-1` + 2s)            |
| `data-duration`    | yes for div/img/composition; defaults to media length for video/audio | seconds |
| `data-track-index` | yes      | Integer. Same-track clips cannot overlap in time. Does NOT affect z-order — use CSS `z-index` for layering. |
| `data-media-start` | no       | Trim offset into source video/audio                                         |
| `data-volume`      | no       | 0–1 (default 1) for audio                                                   |

### Composition clips

| Attribute               | Required | Notes                                          |
|-------------------------|----------|------------------------------------------------|
| `data-composition-id`   | yes      | Unique composition id                          |
| `data-start`            | yes      | Root composition: `"0"`                        |
| `data-duration`         | yes      | Takes precedence over GSAP timeline duration   |
| `data-width`            | yes      | Pixel width (e.g. 1920)                        |
| `data-height`           | yes      | Pixel height (e.g. 1080)                       |
| `data-composition-src`  | no       | Relative path to external `<template>`-wrapped HTML |

For docs2video v1 use 1920×1080 (16:9) unless the doc explicitly targets another aspect ratio.

## Layout before animation

The most important rule. Position every element at its **hero frame** — the moment when it's fully entered, correctly placed, not yet exiting — in static CSS. Then add motion that animates *into* that position with `gsap.from()`.

If you instead position elements at their animated start state (offscreen, opacity 0, scale 0) and tween them to where you *think* they should land, you're guessing the final layout. Overlaps and misalignments are invisible until render.

### Process

1. **Identify the hero frame** per scene — the moment with the most simultaneously-visible elements
2. **Write static CSS** for that frame. The container that holds scene content MUST fill the scene:
   ```css
   .scene-content {
     width: 100%;
     height: 100%;
     padding: 120px 160px;       /* push content inward — do NOT use absolute top/left */
     display: flex;
     flex-direction: column;
     gap: 24px;
     box-sizing: border-box;
   }
   ```
   Reserve `position: absolute` for decoratives (backgrounds, accent shapes) — never for content containers, because absolute content overflows when content is taller than the remaining space.
3. **Add entrances with `gsap.from()`** — animate FROM offscreen/invisible TO the static CSS position. The CSS position is the ground truth; the tween describes the journey to get there.
4. **Add exits with `gsap.to()`** — animate TO offscreen/invisible FROM the CSS position.

### Example

```css
.scene-content {
  width: 100%;
  height: 100%;
  padding: 120px 160px;
  display: flex;
  flex-direction: column;
  justify-content: center;
  gap: 24px;
  box-sizing: border-box;
}
.title    { font-size: 120px; }
.subtitle { font-size: 42px; }
```

```js
// Entrances — animate INTO position
tl.from(".title",    { y: 60, autoAlpha: 0, duration: 0.6, ease: "power3.out" }, 0);
tl.from(".subtitle", { y: 40, autoAlpha: 0, duration: 0.5, ease: "power3.out" }, 0.2);
tl.from(".logo",     { scale: 0.8, autoAlpha: 0, duration: 0.4, ease: "power2.out" }, 0.3);

// Exits — animate OUT from position
tl.to(".title",      { y: -40, autoAlpha: 0, duration: 0.4, ease: "power2.in" }, 9);
tl.to(".subtitle",   { y: -30, autoAlpha: 0, duration: 0.3, ease: "power2.in" }, 9.1);
```

### Wrong

```css
.scene-content {
  position: absolute;       /* ✗ content container */
  top: 200px; left: 160px;  /* ✗ guessed coordinates */
  width: 1920px;            /* ✗ hardcoded composition size */
}
```

## Timeline contract

- Every timeline starts `paused: true`. Hyperframes drives playback by seeking.
- Register on `window.__timelines["<composition-id>"]` — the key must equal the composition root's `data-composition-id`.
- Hyperframes auto-nests sub-comp timelines — do NOT manually `.add()` them to the parent.
- Duration is `data-duration`, not GSAP timeline length.
- Never create empty tweens just to set duration.

## Transitions

docs2video v1 uses three transition families. Pick per scene (recorded in `STORYBOARD.md` and `scene-plan.json#scenes[].transition`):

- **shader-wipe-right / shader-wipe-left** — sharp directional cuts; works for narrative pacing. Use sparingly (≤30% of scenes).
- **crossfade** — soft blend; default safe choice.
- **reveal-up / reveal-down** — content slides in from below/above; good for stat-emphasis scenes.

Implement transitions on the **next** scene's entrance, not the current scene's exit (per the Hermes pattern: "always entrance animations, never exit animations except for the final scene"). The exception is the final scene which gets a fade-to-black exit.

## Non-negotiables

- **Deterministic.** No `Math.random()`, `Date.now()`, no infinite repeats (`repeat: -1`). Seeded PRNG if needed.
- **GSAP visual properties only.** Animate `opacity`/`autoAlpha`, `x`/`y`, `scale`, `rotation`, `color`, `backgroundColor`, `borderRadius`, transforms. Do NOT animate `visibility` or `display`, do NOT call `video.play()` or `audio.play()`.
- **Video tags must be `muted playsinline`.** Audio is always a separate `<audio>` element on its own track. **Exception**: narrator bubble overlay `<video>` elements (v1.2) are `playsinline` but NOT `muted` — they carry the bubble audio. All other videos remain muted.
- **No generic colors or fonts.** Pull palette and type from `DESIGN.md`. `#333`, `#3b82f6`, Roboto, Arial, Helvetica are banned.
- **Layout before animation.** Hero-frame CSS first, then `gsap.from()`. Never the inverse.

## B-roll layout (v1.1)

For scenes with `accent_visual.kind === "broll"` and `asset_path` populated, the layout is **full-frame B-roll with a darkening overlay and text on the dark band**. Other layouts (lower-third PiP, side-by-side) are not implemented in v1.1.

### Structure

```html
<div class="scene scene-broll" id="scene-7">
  <video
    id="el-broll-7"
    class="broll-video"
    data-start="0"
    data-duration="12"
    data-track-index="0"
    src="assets/grok/scene-7.mp4"
    muted playsinline
  ></video>
  <div class="broll-overlay" data-start="0" data-duration="12" data-track-index="1"></div>
  <div class="scene-content" data-start="0" data-duration="12" data-track-index="2">
    <h2 class="headline">Why we built this</h2>
    <p class="body">Anthropic shipped 10 agent templates for finance.</p>
  </div>
</div>
```

### CSS

```css
.scene-broll {
  position: relative;
  width: 100%;
  height: 100%;
}
.broll-video {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  object-fit: cover;        /* Grok clips are 720p; scale to fit 1920×1080 */
  transform: scale(1.04);   /* slight scale to hide any edge artifacts */
  z-index: 0;
}
.broll-overlay {
  position: absolute;
  inset: 0;
  background: linear-gradient(
    180deg,
    rgba(0, 0, 0, 0) 0%,
    rgba(0, 0, 0, 0) 55%,
    rgba(0, 0, 0, 0.6) 100%
  );
  z-index: 1;
}
.scene-broll .scene-content {
  position: relative;
  z-index: 2;
  /* Bottom-anchored content over the darkening band */
  justify-content: flex-end;
  padding-bottom: 100px;
}
.scene-broll .headline {
  color: var(--design-background);   /* white-ish, even on light themes */
}
.scene-broll .body {
  color: var(--design-background);
  opacity: 0.85;
}
```

### Timeline

The B-roll video plays automatically — Hyperframes seeks the clip alongside the timeline. Apply entrance tweens to text only:

```js
tl.from(`#scene-7 .headline`, { y: 30, autoAlpha: 0, duration: 0.6, ease: "power3.out" }, 0.4);
tl.from(`#scene-7 .body`,     { y: 20, autoAlpha: 0, duration: 0.5, ease: "power3.out" }, 0.7);
```

Do NOT animate the video element itself. Hyperframes handles its playback deterministically via timeline seek.

### Rules

- B-roll video MUST be `muted playsinline` (per `Non-negotiables` above)
- Grok clips are 720p — `object-fit: cover` + `transform: scale(1.04)` hide any edge artifacts when scaled to 1920×1080
- Text MUST sit on the dark band (bottom third) — readers can't reliably parse text over arbitrary B-roll
- Use the `--design-background` for text color so the band → text contrast is maximized
- B-roll scene `data-duration` MUST equal the video's actual duration (default 6s, but check the clip's `data-duration` or media metadata)

Full B-roll integration (when it triggers, prompt strategy, ≤2 cap) in `references/grok-imagine.md`.

## Narrator bubble overlay (v1.2)

Opt-in Loom-style circular PiP of a synthesized host. The bubble is a **top-level overlay**, not a per-scene field — it lives as a sibling to the main composition root and runs for the full video duration.

### Structure

```html
<body>
  <!-- Main composition (unchanged from v1.1) -->
  <div data-composition-id="main" data-width="1920" data-height="1080">
    <!-- scenes here -->
  </div>

  <!-- Narrator bubble overlay -->
  <div class="narrator-bubble">
    <video data-start="0"   data-duration="6" data-track-index="10"
           src="assets/grok/bubble-0.mp4" playsinline></video>
    <video data-start="6"   data-duration="6" data-track-index="10"
           src="assets/grok/bubble-1.mp4" playsinline></video>
    <video data-start="12"  data-duration="6" data-track-index="10"
           src="assets/grok/bubble-2.mp4" playsinline></video>
    <!-- one per clip ... -->
  </div>

  <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
  <script src="timeline.js"></script>
</body>
```

### CSS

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

### Position alternatives

`narrator_bubble.position` controls which corner. Just swap the corresponding CSS:

```css
/* bottom-left */  bottom: 80px; left: 80px;
/* top-right   */  top:    80px; right: 80px;
/* top-left    */  top:    80px; left: 80px;
```

### Rules

- Bubble `<video>` elements are `playsinline` but **NOT** `muted` — they're the only audio source in the final video
- All other videos in the composition (B-roll, etc.) remain `muted` per the standard rule
- Track-index `10` keeps bubble clips on their own Hyperframes track (separated from scene-level video clips on tracks 0–2)
- z-index 10 on `.narrator-bubble` keeps the bubble visually on top of every scene
- Crossfade each bubble clip's entry to soften the 6s cuts: `tl.from('video[src*="bubble-N"]', { autoAlpha: 0, duration: 0.3 }, start_s)`
- Bubble runs for the full `total_seconds`; sum of `narrator_bubble.clips[].duration_s` must equal `total_seconds` (±1)
- `data-start` for each clip is cumulative — clip 0 starts at 0, clip 1 at 6, clip 2 at 12, etc.

Full design in `references/narrator.md`.

## Code walkthrough scenes (v1.1)

Stub here — full detail in `references/code-walkthrough.md`. Brief summary:

- Scene `kind: "code-walkthrough"` renders code with [Prism.js](https://prismjs.com/) syntax highlighting
- Typography-led, no IDE chrome (no window bar, no line numbers, no file tree)
- Three render styles, picked per content: `reveal` (lines stagger in), `highlight` (sweep), `diff` (before/after crossfade)
- Monospace font and Prism token colors derived from `DESIGN.md` via CSS custom properties
- Layout: headline above, code block centered (`top: 35%`), one-line body below

Read `references/code-walkthrough.md` before authoring any code-walkthrough scene.

## Captions (v2 stub)

In v2, captions are added via word-level Whisper timestamps and require a caption exit guarantee: `tl.set(groupEl, { autoAlpha: 0, visibility: "hidden" }, group.end)` to prevent groups bleeding into later scenes. Not used in v1.

---

*Distilled from heygen-com/hyperframes upstream skills (`hyperframes`, `gsap`) — Apache-2.0.*
