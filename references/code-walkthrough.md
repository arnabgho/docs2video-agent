# code-walkthrough

How to render `kind: "code-walkthrough"` scenes — typography-led, no IDE chrome, Prism.js for syntax highlighting, three render styles picked per content.

## Prism setup

[Prism.js](https://prismjs.com/) (MIT, ~2 KB core + per-language packs) is loaded once per composition at the bottom of `<body>`, before the GSAP timeline registration. Determinism is preserved because Prism is a pure transform — same input always yields the same DOM.

```html
<!-- Prism core + theme stub (we override colors via generated CSS) -->
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/prismjs@1.29.0/themes/prism.min.css" />
<script src="https://cdn.jsdelivr.net/npm/prismjs@1.29.0/components/prism-core.min.js"></script>

<!-- Language packs — load only the ones used by this video -->
<script src="https://cdn.jsdelivr.net/npm/prismjs@1.29.0/components/prism-typescript.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/prismjs@1.29.0/components/prism-python.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/prismjs@1.29.0/components/prism-bash.min.js"></script>
<!-- ...etc, per scene-plan languages -->

<!-- DESIGN.md-derived theme overrides (see Palette derivation below) -->
<style>
  pre[class*="language-"] {
    background: transparent !important;
    font-family: var(--design-mono);
    font-size: 28px;
    line-height: 1.55;
  }
  .token.keyword  { color: var(--design-accent); }
  .token.string   { color: var(--design-muted); }
  .token.comment  { color: var(--design-foreground); opacity: 0.6; }
  .token.function { color: var(--design-foreground); font-weight: 600; }
  .token.number   { color: var(--design-accent); }
</style>

<script>
  // Highlight all code blocks on load. Idempotent.
  document.addEventListener("DOMContentLoaded", () => Prism.highlightAll());
</script>
```

The languages listed in `scene-plan.json#scenes[].code.language` determine which packs to load. Supported set (v1.1):

```
ts, js, py, bash, json, html, css, go, rust, sql, md
```

If a code block uses an unsupported language, the composition step prompts the user to pick a supported language for that scene.

## Render style: `reveal`

Lines stagger in over the scene duration. Best for fresh, short code (5–15 lines).

```html
<pre class="cw-reveal language-ts" data-scene-id="scene-7"><code><!-- raw code, Prism-tokenized at load -->
const greet = (name: string) => {
  return `Hello, ${name}!`;
};
</code></pre>
```

After Prism runs, each line is wrapped to enable per-line animation:

```js
// Wrap each line in a .cw-line span after Prism highlights
function wrapLines(preEl) {
  const codeEl = preEl.querySelector("code");
  const html = codeEl.innerHTML;
  codeEl.innerHTML = html
    .split("\n")
    .map(l => `<span class="cw-line">${l || "​"}</span>`)
    .join("\n");
}
```

Timeline (12s scene):

```js
const N = scene.code.lines.length;
const stagger = Math.min(0.4, 8.0 / N);  // total reveal across ~8s
tl.from(`#scene-7 .cw-line`, {
  yPercent: 30,
  autoAlpha: 0,
  duration: 0.5,
  ease: "power3.out",
  stagger: stagger,
}, 0.3);
```

## Render style: `highlight`

Full code visible at t=0; a glowing highlight band sweeps through `focus_lines`. Best for longer, referenced code (15–40 lines).

Layout: code block + absolute-positioned highlight band:

```html
<div class="cw-stage">
  <pre class="language-ts"><code>...</code></pre>
  <div class="cw-highlight" data-scene-id="scene-12"></div>
</div>

<style>
  .cw-stage {
    position: relative;
  }
  .cw-highlight {
    position: absolute;
    left: 0; right: 0;
    height: calc(var(--cw-line-height) * 1.0);  /* one line tall */
    background: var(--design-accent);
    opacity: 0;
    mix-blend-mode: multiply;
    border-radius: 4px;
  }
</style>
```

Compute pixel offsets from line numbers (line height × line-index), then tween `top` across the `focus_lines` array:

```js
const lineHeight = 28 * 1.55;  // from CSS
const focusLines = scene.code.focus_lines;       // [4, 8, 13]
const dwell = Math.max(0.8, (scene.duration_s - 2) / focusLines.length);

// Fade in over first line
tl.to("#scene-12 .cw-highlight", {
  top: (focusLines[0] - 1) * lineHeight,
  autoAlpha: 0.35,
  duration: 0.4,
  ease: "power2.out",
}, 0.3);

// Sweep through subsequent lines
focusLines.slice(1).forEach((line, i) => {
  tl.to("#scene-12 .cw-highlight", {
    top: (line - 1) * lineHeight,
    duration: 0.5,
    ease: "power2.inOut",
  }, 0.3 + (i + 1) * dwell);
});

// Fade out before scene ends
tl.to("#scene-12 .cw-highlight", { autoAlpha: 0, duration: 0.4, ease: "power2.in" }, scene.duration_s - 0.5);
```

## Render style: `diff`

Two code blocks at the same position; first crossfades to second mid-scene. Per-line `.diff-add` / `.diff-remove` classes color changed lines.

```html
<div class="cw-stage">
  <pre class="cw-diff-from language-ts" data-scene-id="scene-18"><code>...</code></pre>
  <pre class="cw-diff-to language-ts" data-scene-id="scene-18"><code>...</code></pre>
</div>

<style>
  .cw-stage pre { position: absolute; top: 0; left: 0; }
  .cw-diff-to { opacity: 0; }
  .diff-add    { background: rgba(0, 200, 100, 0.16); }
  .diff-remove { background: rgba(220, 60, 60, 0.16); text-decoration: line-through; }
</style>
```

Use `focus_lines` for "from" lines that change, `focus_lines_to` for "to" lines. Lines outside these sets are unchanged.

Timeline (16s scene):

```js
// Hold "from" for 6s, transition 1.5s, hold "to" until close
tl.to("#scene-18 .cw-diff-from", { autoAlpha: 0, duration: 1.5, ease: "power2.inOut" }, 6);
tl.to("#scene-18 .cw-diff-to",   { autoAlpha: 1, duration: 1.5, ease: "power2.inOut" }, 6);
```

## Language detection

For source markdown / HTML / PDF code blocks:

1. **Markdown fence** — ```\`\`\`ts``` → `"ts"`. Trust the fence.
2. **HTML `<pre class="language-X">`** — extract from class.
3. **No fence** — content-sniff:
   - Starts with `#!/` → `"bash"`
   - Starts with `import ` or `from ... import` → `"py"`
   - Starts with `package main` → `"go"`
   - Starts with `fn main()` → `"rust"`
   - Has `interface ` or `type ... =` with TS syntax → `"ts"`
   - Has `function ` or `const ... = (...)` → `"js"`
   - Else: ask the user to specify when generating the scene-plan

## Palette derivation

The Prism CSS in `Prism setup` above uses CSS custom properties that resolve from `DESIGN.md`:

| CSS var               | Source from DESIGN.md          |
|-----------------------|--------------------------------|
| `--design-mono`       | `type.mono` (added per tone)   |
| `--design-accent`     | `palette.accent`               |
| `--design-foreground` | `palette.foreground`           |
| `--design-muted`      | `palette.muted`                |
| `--design-background` | `palette.background`           |

The composition step writes these as `:root { --design-accent: #...; ... }` at the top of `index.html` so all subsequent CSS / Prism rules pick them up.

## Pacing

Code-walkthrough scenes get longer than narrative scenes:

| render_style | duration_s | rationale                                |
|--------------|-----------|------------------------------------------|
| `reveal`     | 12–15      | one line per ~0.5s; min 5 lines → 12s    |
| `highlight`  | 14–18      | sweep needs dwell time at each line      |
| `diff`       | 14–18      | 6s hold + 1.5s transition + 6s hold      |

These bumps mean `scene-plan.json#total_seconds` may push beyond a tight 180s target — the agent adjusts narrative-scene count downward to compensate (or accepts a longer video up to the 600s ceiling).

## Layout

Typography-led — no IDE chrome:

- Code block centered horizontally
- Vertically anchored slightly above center (`top: 35%`) to leave room for:
  - Scene **headline** above (h2, normal scene-headline style)
  - One-line **body** below (smaller body style)
- Optional **file path / label** appears as a small all-caps eyebrow above the headline (e.g. `src/auth.ts`)
- No line numbers, no window chrome, no file tree, no minimap, no breadcrumb
- Font size for code: 28–32px (readable at 1920×1080 from a few feet away)
- Max code width: 1200px (leaves margins)
- Max code lines visible: ~18 (above this, fonts shrink to 24px; above 25 lines, use `highlight` style not `reveal`)

## Anti-patterns

- **No syntax-error code** — Prism still tokenizes but readers spot the error
- **No truncated blocks** with `// ...` placeholders unless the scene body explains the omission
- **No code that requires reading line numbers** to follow (since we don't show numbers) — use `focus_lines` semantically, not as visual anchors
- **No code blocks ≥40 lines** — split into multiple `kind: "code-walkthrough"` scenes
- **No code with embedded long strings** — they wrap awkwardly; break or replace with `"..."` and explain in body

## When the agent decides to use code-walkthrough

Trigger requires **all**:

- Source contains a code block ≥5 lines (markdown ```` ``` ```` fence, HTML `<pre>`, or detected in PDF text extraction)
- Tone is `tutorial`, OR the user explicitly asked for code walks
- `scene-plan.json` budget allows (≤4 code-walkthrough scenes per video, soft cap)

The `render_style` is chosen by the agent per block:

- 5–15 lines, fresh code → `reveal`
- 15–40 lines, code referenced earlier → `highlight`
- Before/after pair (refactor) → `diff`
- Uncertain → `reveal`
