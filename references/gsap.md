# gsap

Distilled GSAP timing patterns for docs2video explainer pacing. Scoped to what v1 needs — entrances, exits, transitions, the three reusable patterns. Full upstream coverage of audio-reactive, MotionPath, etc. is intentionally omitted.

GSAP version: **3.14.2** (matches Hyperframes' bundled adapter). Load via CDN at the bottom of `<body>`:

```html
<script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
```

## Hyperframes contract

```js
window.__timelines = window.__timelines || {};
const tl = gsap.timeline({ paused: true });

// tweens here
tl.from(".title", { y: 48, autoAlpha: 0, duration: 0.6, ease: "power3.out" }, 0);

window.__timelines["main"] = tl;  // key must equal data-composition-id
```

Rules:

- Timeline must be `paused: true` — Hyperframes drives playback by seeking.
- Registry key must exactly match the composition root's `data-composition-id`.
- Build the timeline synchronously at script load. No async/setTimeout/event-handler timeline construction.
- Do not call `tl.play()`. Hyperframes handles that.
- No infinite repeats (`repeat: -1`). Use finite counts computed from visible duration.

## Tween methods

- `tl.from(targets, vars, position?)` — animate FROM `vars` TO current state (entrances). Use for elements that need to appear into their CSS position.
- `tl.to(targets, vars, position?)` — animate from current state TO `vars` (exits, mid-scene moves).
- `tl.fromTo(targets, fromVars, toVars, position?)` — explicit start and end. Prefer this inside sub-compositions to avoid `from()` immediateRender quirks.
- `tl.set(targets, vars, position?)` — apply instantly (duration 0). Used for v2 caption exit guarantees.

Always **camelCase** property names — `backgroundColor`, not `background-color`.

## Position parameter (the third arg)

Controls when a tween starts on the timeline. Three forms:

| form           | meaning                                                  |
|----------------|----------------------------------------------------------|
| `1.5`          | absolute — at 1.5s                                       |
| `"+=0.5"`      | relative — 0.5s after the previous tween ends            |
| `"<"`          | same start as previous                                   |
| `"<0.2"`       | 0.2s after previous tween *starts*                       |
| `">"`          | after previous tween ends (same as default)              |
| `"intro"`      | label position                                           |
| `"intro+=0.3"` | 0.3s after a label                                       |

Prefer absolute positions for top-level scene timing. Use `"<"` for stacking entrances tightly.

## Common vars

| var               | default       | notes                                                        |
|-------------------|---------------|--------------------------------------------------------------|
| `duration`        | 0.5           | seconds                                                      |
| `delay`           | 0             | seconds before tween starts                                  |
| `ease`            | `"power1.out"`| see ease table below                                          |
| `stagger`         | —             | number (each-delay) or `{ amount, from, each }` object       |
| `autoAlpha`       | —             | prefer over `opacity` — at 0 also sets `visibility: hidden`  |
| `overwrite`       | `false`       | `true` or `"auto"` for conflict-resolution                   |
| `immediateRender` | `true` for `from`/`fromTo` | set `false` on later tweens targeting same property to avoid races |

## Eases

`power1` through `power4`, `back`, `bounce`, `circ`, `elastic`, `expo`, `sine`. Each has `.in`, `.out`, `.inOut`.

For explainer pacing, prefer:

- **Entrances**: `power3.out`, `power2.out`, `back.out(1.4)`
- **Exits**: `power2.in`
- **Punctuation / accents**: `elastic.out(1, 0.5)` (use sparingly, ≤1 per scene)
- **Steady moves**: `power2.inOut`

## Transform aliases

Use GSAP's aliases over raw `transform` strings:

| alias                       | maps to               |
|-----------------------------|-----------------------|
| `x`, `y`, `z`               | translateX/Y/Z (px)   |
| `xPercent`, `yPercent`      | translateX/Y in %     |
| `scale`, `scaleX`, `scaleY` | scale                 |
| `rotation`                  | rotate (deg)          |
| `rotationX`, `rotationY`    | 3D rotate             |
| `transformOrigin`           | transform-origin      |

GSAP transforms stay on the compositor thread — animate them instead of `width`/`height`/`top`/`left`.

## docs2video explainer patterns

The three entrance patterns used in v1 — pick one per element. Vary across a scene for visual variety.

### 1. fade-up

Element slides up from below while fading in.

```js
tl.from(".headline", { y: 60, autoAlpha: 0, duration: 0.6, ease: "power3.out" }, 0);
```

Use for: section titles, primary body text.

### 2. scale-from

Element scales in from a smaller size with a back-ease bounce.

```js
tl.from(".stat", { scale: 0.8, autoAlpha: 0, duration: 0.5, ease: "back.out(1.4)" }, 0.2);
```

Use for: stat callouts, logos, hero numbers.

### 3. mask-reveal

Element revealed by a clip-path or container mask sliding away. Use a parent with `overflow: hidden` and tween the child's `y`.

```js
tl.from(".label", { yPercent: 100, duration: 0.5, ease: "power3.out" }, 0.4);
```

Container CSS: `.label-container { overflow: hidden; }`.

Use for: kinetic-type style; labels arriving under or behind a stat.

## Animation guardrails (non-negotiable)

These are Hermes-pattern rules. Bake them into every scene:

1. **Offset the first tween by 0.1–0.3s** — never start an entrance at exactly t=0. Gives the cut a beat to breathe.
2. **Vary eases within a scene** — use at least 3 different eases across the entrances in any scene. Repeating the same ease for every element flattens the rhythm.
3. **No repeat entrance patterns within a scene** — if `.headline` uses fade-up, `.subtitle` should NOT also use fade-up. Pick a different pattern for the second element.
4. **Stagger over many individual tweens** when animating a group:
   ```js
   tl.from(".chart-bar", { scaleY: 0, transformOrigin: "bottom", duration: 0.5,
                            ease: "power2.out", stagger: 0.08 }, 1.0);
   ```
5. **Cap any in/out duration at 0.7s** for explainer pacing. Longer entrances drag.
6. **No more than 4 simultaneous entrances** at the same start time. Use stagger or sequential offsets.

## Defaults

Set timeline-level defaults to keep tween declarations concise:

```js
const tl = gsap.timeline({
  paused: true,
  defaults: { duration: 0.5, ease: "power2.out" }
});
```

Per-tween overrides still work.

## Performance

For docs2video v1 the seek-driven rendering means perf isn't usually a concern — Hyperframes renders frame-by-frame, not live. The relevant rules:

- Use transforms (`x`, `y`, `scale`, `rotation`) and `autoAlpha` over layout properties (`top`, `left`, `width`, `height`).
- Apply `will-change: transform` only on elements that actually animate, not blanket.

## Do not

- Animate `visibility` or `display` — Hyperframes' adapter doesn't support them. Use `autoAlpha`.
- Call `video.play()` or `audio.play()` — Hyperframes drives media.
- Use `repeat: -1` (infinite) — finite counts only.
- Chain animations with `delay:` when a timeline can sequence them — use the position parameter instead.
- Mix `svgOrigin` and `transformOrigin` on the same SVG element.

---

*Distilled from heygen-com/hyperframes upstream `gsap` skill and GSAP v3 docs — Apache-2.0.*
