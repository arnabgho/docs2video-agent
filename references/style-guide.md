# style-guide

The docs2video-specific style logic — what makes the output feel intentional rather than "generic AI motion graphics". Borrowed from the Nous Hermes hyperframes skill and adapted for the doc-to-video case.

## Tone detection

Pick exactly one tone label from the source doc before generating `DESIGN.md`. Signals:

| tone           | signals                                                                            | examples                                 |
|----------------|------------------------------------------------------------------------------------|------------------------------------------|
| `corporate`    | formal voice, structured headings, citations, stats, B2B vocabulary                | enterprise blog posts, white papers      |
| `tutorial`     | numbered steps, code blocks, "you'll learn", imperative voice, technical depth      | docs, walk-throughs, README tutorials    |
| `storytelling` | first-person, narrative arc, scenarios, sensory detail, dialogue                    | retros, postmortems, founder essays      |
| `hype`         | exclamation marks, short sentences, growth claims, "introducing", "the future of"  | launch posts, marketing announcements    |

If signals split evenly across two, ask the user to choose between the top two before continuing. Do not auto-pick.

## Tone → DESIGN.md mapping

The mapping is a default; `DESIGN.md` is generated from it and is then editable by the user before composition.

| field         | corporate                              | tutorial                                | storytelling                            | hype                                    |
|---------------|----------------------------------------|-----------------------------------------|-----------------------------------------|-----------------------------------------|
| **mood**      | calm, confident, considered             | clear, focused, methodical               | warm, intimate, reflective              | high-energy, decisive, ambitious        |
| **palette family** | deep navy + warm neutral + single accent | charcoal + off-white + one functional accent | warm grain (cream, terracotta, ink) | high-contrast, saturated, asymmetric    |
| **display type** | a serif with confident weight (e.g. Tiempos, Söhne) | a geometric sans (e.g. Inter, IBM Plex) | a humanist serif or display (e.g. GT Sectra) | a kinetic sans (e.g. Söhne Breit, kinetic display) |
| **body type** | sans humanist                           | sans geometric                          | serif body                              | sans tight                              |
| **mono type** (v1.1, for code) | IBM Plex Mono                | JetBrains Mono                          | Berkeley Mono                           | Söhne Mono                              |
| **ease set**  | `power3.out`, `power2.inOut`, `expo.out` | `power2.out`, `power2.inOut`, `sine.inOut` | `power2.out`, `back.out(1.2)`, `sine.inOut` | `power4.out`, `back.out(1.6)`, `elastic.out(1, 0.5)` |
| **transitions** | `crossfade` heavy, `reveal-up` sparingly | `crossfade` only                       | `crossfade` + `reveal-up`               | `shader-wipe` + `reveal-up`             |
| **pacing**    | 12–14s/scene                            | 13–15s/scene                            | 10–12s/scene                            | 10–11s/scene                            |
| **default template** | `swiss-grid`                      | `vignelli`                              | `swiss-grid`                            | `kinetic-type`                          |

If the doc contains data-heavy sections (3+ stats, charts, comparison tables), override **default template** to `nyt-graph` regardless of tone.

## Per-word emphasis

Parse the inline tags in `SCRIPT.md` and apply the styles during composition.

| tag       | rule                                                                                  |
|-----------|---------------------------------------------------------------------------------------|
| `<brand>` | accent color from DESIGN.md, +10% font size, no other treatment                       |
| `<num>`   | bold weight, accent color, slight letter-spacing tightening (`-0.01em`)               |
| `<cap>`   | scale to 1.15× the surrounding text, accent color, +30 letter-spacing                  |
| `<cta>`   | inline padded box with accent background, foreground text from DESIGN.md `background` |

These styles compound with the scene's base type style. They do NOT trigger separate animations — they're visual emphasis only.

## Animation guardrails (cross-link to gsap.md)

Surface here as non-negotiable; full detail in `references/gsap.md#animation-guardrails`:

1. **First tween offset 0.1–0.3s** — never start an entrance at t=0
2. **≥3 different eases per scene**
3. **No repeated entrance pattern within a scene** — vary fade-up / scale-from / mask-reveal
4. **Cap any in/out duration at 0.7s**
5. **No more than 4 simultaneous entrances**
6. **Use stagger over individual delays** for groups

## Banned defaults

If you reach for any of these, the DESIGN.md gate was skipped — regenerate it before continuing.

| banned                         | why                                                  | what to use instead                          |
|--------------------------------|------------------------------------------------------|----------------------------------------------|
| `#333` / `#333333`             | the "I have not decided" gray                        | `DESIGN.md#palette.foreground`               |
| `#3b82f6` (Tailwind blue-500)  | every demo-grade ML product                          | `DESIGN.md#palette.accent`                   |
| `#ffffff` as page background   | (only if not from DESIGN)                            | `DESIGN.md#palette.background`               |
| `Roboto`                       | Material Design tell                                 | `DESIGN.md#type.display` / `body`            |
| `Arial`, `Helvetica`           | unbranded                                             | `DESIGN.md#type.*`                           |
| `Inter` (unless DESIGN names it) | overused default for "tasteful sans"               | `DESIGN.md#type.*`                           |

## Scene composition rhythm

Within a 3–5 min video, vary the energy:

- Open with a "hold" — slower entrance, longer hero-frame dwell, no transition in
- 3–5 punchy stat / fact scenes in the middle
- A "slow" mid-point that lets viewers breathe (12–15s, single idea, generous whitespace)
- 1–2 "tight" sequences before the close (rapid 10s scenes with shader transitions)
- Close on a hold matching the opener's pace, with a fade-to-black exit

Encode the rhythm in `STORYBOARD.md` so it's visible during review.

## Code-walkthrough palette derivation (v1.1)

For `kind: "code-walkthrough"` scenes, Prism.js syntax tokens are colored from the `DESIGN.md` palette via CSS custom properties.

Required generated `:root` block at the top of `<head>`:

```css
:root {
  --design-background: #...;  /* DESIGN.md palette.background */
  --design-foreground: #...;  /* DESIGN.md palette.foreground */
  --design-accent:     #...;  /* DESIGN.md palette.accent */
  --design-muted:      #...;  /* DESIGN.md palette.muted */
  --design-mono:       "JetBrains Mono", monospace;  /* DESIGN.md type.mono */
}
```

Prism token → DESIGN.md mapping:

| Prism token class    | maps to                                                |
|----------------------|--------------------------------------------------------|
| `.token.keyword`     | `var(--design-accent)`                                  |
| `.token.string`      | `var(--design-muted)`                                   |
| `.token.comment`     | `var(--design-foreground)` at `opacity: 0.6`            |
| `.token.function`    | `var(--design-foreground)` `font-weight: 600`           |
| `.token.number`      | `var(--design-accent)`                                  |
| `.token.operator`    | `var(--design-foreground)` at `opacity: 0.7`            |
| (everything else)    | `var(--design-foreground)`                              |

Full integration in `references/code-walkthrough.md#palette-derivation`.

## Narrator seed prompts (v1.2 — bubble character generation)

For the narrator bubble overlay (step 6.6 character-kit), the seed character's full prompt is assembled from three pieces:

```
{subject_prefix}, {tone_style_suffix}, {universal_suffix}
```

### `subject_prefix` — picked per `(tone, gender)`

Default `gender: "female"`. Override at invocation with "with male narrator" / "with female narrator". For full control, use the `seed_descriptor_override` escape hatch (below).

| tone           | female (default)                                | male                                            |
|----------------|------------------------------------------------|------------------------------------------------|
| `corporate`    | "professional woman in her 30s"                | "professional man in his 30s"                  |
| `tutorial`     | "approachable woman engineer in her 30s"       | "approachable man engineer in his 30s"         |
| `storytelling` | "warm, thoughtful woman presenter in her 30s"  | "warm, thoughtful man presenter in his 30s"    |
| `hype`         | "high-energy woman presenter in her late 20s"  | "high-energy man presenter in his late 20s"    |

### `tone_style_suffix` — per tone

| tone           | style suffix                                                                                |
|----------------|---------------------------------------------------------------------------------------------|
| `corporate`    | "neutral solid backdrop, soft studio lighting, head-and-shoulders framing, business-casual attire" |
| `tutorial`     | "clean studio, head-and-shoulders framing, casual attire"                                   |
| `storytelling` | "soft golden lighting, head-and-shoulders framing, comfortable attire"                      |
| `hype`         | "bold solid backdrop, dynamic studio lighting, head-and-shoulders framing, sharp attire"    |

### `universal_suffix` — appended to every seed prompt

```
photorealistic, sharp focus, looking directly at camera, natural smile,
no text or logos visible, no other people, no props
```

### `seed_descriptor_override` (escape hatch)

When the user supplies a free-form descriptor (e.g. "a Black woman in her 50s with short silver hair"), it replaces the `(tone × gender)` `subject_prefix` entirely. The seed prompt becomes:

```
{seed_descriptor_override}, {tone_style_suffix}, {universal_suffix}
```

The `gender` field is ignored when `seed_descriptor_override` is set — the override always wins.

### Output requirements

- 1024 × 1024 PNG
- Single person
- Solid background (allows framing edits to extend the background cleanly at the `wide` framing)
- Direct gaze (the medium shot anchors all framing variants — wide / close / tight)

Full character-kit flow in `references/narrator.md#character-kit-generation`. Image-editing prompts for the 3 framing variants in `references/grok-imagine.md#image-editing-character-kit--v12`.

## B-roll prompt prefixes (v1.1)

When a scene has `accent_visual.kind === "broll"`, generate the prompt by prepending a tone-specific prefix to the scene's subject (derived from headline, ≤8 words).

| tone           | prompt prefix                                                                        |
|----------------|--------------------------------------------------------------------------------------|
| `corporate`    | "cinematic establishing shot, [subject], slow dolly, soft natural lighting, neutral color grade" |
| `tutorial`     | "macro detail shot, [subject], shallow depth of field, focused, clean lighting"      |
| `storytelling` | "documentary-style moment, [subject], handheld feel, warm color"                     |
| `hype`         | "high-energy [subject], dynamic motion, saturated colors, bold lighting"             |

### Anti-patterns (NEVER in prompts)

- **No people speaking** — Grok has no lip-sync; speaking shots look broken
- **No readable text on objects** — text drifts and warps; looks AI-generated
- **No branded logos** — copyright drift; can produce garbled brand marks
- **No specific public figures** — identity drift, may violate policy

Keep prompts under 200 characters. See `references/grok-imagine.md` for full strategy and the ≤2 cap.

## Per-template style notes

### swiss-grid

Strong horizontal/vertical grid lines, generous whitespace, type as primary content. Body text reads left, stats anchor right. Subtle accent color use — apply accent to numbers and CTAs only.

### vignelli

Bold display type at scene-dominant scale, minimal supporting elements. Three colors max per scene. Type does the heavy lifting; motion is restrained — fade-up only.

### nyt-graph

Data-led. Each scene supports a single chart or stat. Labels above, sources below, foreground value centered. Use mask-reveal for chart bars, scale-from for stats.

### kinetic-type

Type as motion. Words break into lines, lines stagger in, accent words break the baseline. High contrast, high energy. Pair with `shader-wipe` transitions.
