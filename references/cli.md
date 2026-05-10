# cli

The five `npx hyperframes` commands docs2video uses. Distilled from upstream `hyperframes-cli` skill, scoped to the docs2video pipeline.

Requires Node ≥ 22 and FFmpeg. Handled by `scripts/setup.sh`.

## init

Scaffolds a Hyperframes project with the right file structure, template, and example assets.

```bash
npx hyperframes init <slug> --example <template> --non-interactive
```

| Flag                | Purpose                                                          |
|---------------------|------------------------------------------------------------------|
| `--example <name>`  | Template to seed: `swiss-grid`, `vignelli`, `nyt-graph`, `kinetic-type` (also `blank`, `warm-grain`, `play-mode`, `decision-tree`, `product-promo` — not used by docs2video v1) |
| `--non-interactive` | Skip prompts; required for agent use                             |
| `--tailwind`        | Tailwind v4 browser runtime (docs2video v1 does NOT use this)    |

After `init`, copy `DESIGN.md`, `OUTLINE.json`, `SCRIPT.md`, `STORYBOARD.md`, `scene-plan.json` into the scaffolded project so they sit alongside the generated `index.html`.

## lint

Gate before render. Catches structural errors before they corrupt a render.

```bash
npx hyperframes lint                 # current directory
npx hyperframes lint --verbose       # include info-level findings
npx hyperframes lint --json          # machine-readable for parsing
```

Reports errors, warnings, and info on `index.html` + every `compositions/*.html`. Errors block render. Common errors:

- missing `data-composition-id`
- overlapping clips on the same `data-track-index`
- unregistered timeline (no `window.__timelines[...]` entry for a composition)
- invalid `data-start` / `data-duration` (NaN, negative, etc.)

Fix all errors before moving on.

## inspect

Visual layout audit. Opens the render in headless Chrome, seeks through key timestamps, and flags layout issues.

```bash
npx hyperframes inspect              # default sweep
npx hyperframes inspect --json       # agent-readable findings
npx hyperframes inspect --samples 15 # denser sweep
npx hyperframes inspect --at 1.5,4,7.25  # explicit hero-frame timestamps
```

Reports:

- Text extending outside its nearest container or bubble
- Text clipped by fixed-width/fixed-height box
- Text extending outside the composition canvas
- Children escaping clipping containers

For docs2video, run with explicit hero-frame timestamps from `scene-plan.json` once you have one — denser, faster than the default sweep.

If overflow is intentional for an entrance/exit motion, mark the element or ancestor `data-layout-allow-overflow`. If a decorative should never be audited, mark it `data-layout-ignore`. Use these sparingly — they suppress signal, not just noise.

## preview

Dev-loop only. Hot-reloads on file changes. Useful when manually iterating.

```bash
npx hyperframes preview              # default port 3002
npx hyperframes preview --port 4567  # custom port
```

When sharing a preview URL with the user, use the Studio project URL format:

```
http://localhost:<port>/#project/<project-name>
```

Not the raw `index.html` path — Studio adds the timeline scrubber and frame inspector.

## render

Produces the final MP4.

```bash
npx hyperframes render --quality standard --output out/<slug>.mp4
```

| Flag             | Options                  | Default        | docs2video usage                                |
|------------------|--------------------------|----------------|--------------------------------------------------|
| `--output`       | path                     | renders/...    | Always pass `out/<slug>.mp4`                     |
| `--fps`          | 24, 30, 60               | 30             | 30 for most explainers; 60 only for final delivery (doubles render time) |
| `--quality`      | draft, standard, high    | standard       | `draft` while iterating, `standard` for review, `high` for delivery |
| `--format`       | mp4, webm                | mp4            | MP4 for v1                                       |
| `--workers`      | 1–8 or auto              | auto           | Leave on auto unless explicit reason             |
| `--docker`       | flag                     | off            | For reproducible CI renders                      |
| `--strict`       | flag                     | off            | Optional after lint passes — fails on any lint error |
| `--strict-all`   | flag                     | off            | Fails on errors AND warnings — turn on for prod  |

For v1, the canonical command is:

```bash
npx hyperframes render --quality standard --output out/<slug>.mp4
```

After render, verify the MP4 exists, plays, and duration ≥180s per the checklist in `pipeline.md#verification`.

## doctor

Run when anything fails unexpectedly. Catches environment issues that look like skill bugs.

```bash
npx hyperframes doctor
```

Checks Node, FFmpeg, Chrome, memory. Common findings and fixes in `troubleshooting.md`.

## browser

Manages the bundled chrome-headless-shell that Hyperframes uses for deterministic frame capture.

```bash
npx hyperframes browser ensure       # find system Chrome or download chrome-shell
npx hyperframes browser path         # print resolved Chrome path
npx hyperframes browser clear        # remove cached download (force re-fetch)
```

Run during `scripts/setup.sh`.

---

*Distilled from heygen-com/hyperframes upstream `hyperframes-cli` skill — Apache-2.0.*
