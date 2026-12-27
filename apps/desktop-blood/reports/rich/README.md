# Rich lane handoff — behavioral ID 04.01

Worker lane: `rich`. Repository: `C:\Users\Umesh Chandra\pet-peeves\blood-anvil`
on `blood/implementation` (foundation `499ee8e`). No Git writes, no delegation.

## Files

- `src/rich/model.blood` — public types, state, item helpers, deterministic
  `markdown` scene builder, parity records, copy/hit projections.
- `src/rich/parse.blood` — incremental top-level block splitter, `md` event
  translation for lists/quotes/tables/headings/rules/raw HTML fallback, a
  source-offset inline parser (emphasis, strike, code spans, links, autolinks,
  images, inline math), TeX source classification, syntax highlighting.
- `src/rich/layout.blood` — deterministic wrapping/layout against
  `ui.View.measure_text`, native `paint_rect`/`paint_text` specs, selection
  highlight rects, table cells, Mermaid scene conversion, hit testing.
- `src/rich/view.blood` — native `ui.View` rendering, real copy buttons,
  external-link confirmation banner, pointer selection/keys, canvas diagram
  painter, copy feedback.
- `src/rich/update.blood` — revision 2 `update`/`receive`, selection/copy/link
  actions and fault reporting.
- `tests/rich/markdown_tests.blood`, `fixtures/rich/*`.

## 04.01 — Render streaming and saved Markdown

### Observed behavior

- One shared source-mapped parser/layout path serves saved and live items.
  Text updates reuse unchanged raw block groups; only changed trailing blocks
  are reparsed. Stable block keys are `{item_key}-b{source_offset}`.
- Native rich blocks: headings, paragraphs with bold/italic/strike/inline code,
  links, autolinks, image alt fallback, hard/soft breaks, rules, blockquotes,
  ordered/bullet/task lists, GFM pipe tables with alignment, fenced code with
  deterministic theme syntax colours, inline/fenced/display math source and
  Mermaid diagrams (native canvas strokes/tris + positioned labels + figure
  caption). Raw HTML is inert text; no HTML conversion path is used for
  display.
- Partial streaming states stay readable: partial links render literal text
  and become clickable only when the destination closes; growing tables keep
  their block key and render while rows arrive; unclosed fences stream as
  highlighted code with `· streaming` header and exact-body copy; verification
  replacement atomically replaces prose/table/code and preserves raw source.
- Copy fidelity: code copy copies the exact fence body without mutating stored
  source; selection copy returns the raw Markdown source slice; full copy
  (select-all / explicit source copy) returns the complete source verbatim
  including trailing spaces and Unicode. Copy confirmation shows `Copied`
  before reverting after 2 s via `Effect.WakeAt`/`Tick`.
- Links are typed (`Citation`, `External`, inert/rejected): `anvil-cite:N`
  requires the turn's validated citation set; unsafe schemes
  (`javascript:`, `data:`, `vbscript:`, `file:`) and unvalidated citations are
  rejected and rendered as plain label text; external HTTP(S) never routes on
  first click — a separate confirmation control emits the explicit
  `open_external_url` route. Images never fetch; only alt text is painted.
- Native math: `src/rich/math.blood` parses and lays out a bounded TeX subset
  into positioned glyph runs and rule geometry (fraction bars, radicals,
  overlines, binomial stacking, superscripts/subscripts, Greek, operators,
  big operators, groups, `\left`/`\right`, `\text`/`\mathrm`, spacing).
  Supported display/inline expressions render natively (parity `.Rendered`,
  no `$`/`\frac` source shown). Known commands outside the native subset
  (e.g. `\begin{matrix}`) stay visible as labelled readable source with
  parity `.SourceFallback`; invalid syntax/unknown macros (e.g.
  `\badmacro{x}`) stay visible with parity `.Invalid`; unfinished `$$` blocks
  stay readable with `.SourceFallback`.
- Mermaid diagrams render natively from the retained `mermaid.layout` Scene
  IR for both light and dark themes (`MdBlock.diagram_light` /
  `diagram_dark`, bounded by `pkg/mermaid` limits): `Scene.fills` Rects ->
  native `paint_rect`, `fills` Tris -> canvas triangles, `strokes` ->
  canvas lines/quadratic/arc strokes, `labels` -> positioned native glyph
  runs, with a labelled `Flowchart`/diagram-kind caption. Unsupported diagram
  kinds (e.g. `erDiagram`), streaming-open fences, diagrams exceeding
  canvas stroke/triangle caps, or diagrams needing less than 0.4 scale fall
  back to labelled readable source with `.SourceFallback`.
- Selection/hit testing uses recorded native glyph-run geometry; pointer drag
  selects raw source offsets across wrapped lines, tables and code; selection
  highlights paint behind glyphs; long tokens wrap by scalar boundaries; bidi
  and Unicode sources keep exact text without injected isolate characters.

### Tests run

- `./scripts/blood/run.ps1 check src/rich` — isolation line
  `Isolation rich [rich] check`, snapshot `lane-29f431cc1df14ade931f36d7aea10651`,
  result `ok: check` (exit 0).
- `./scripts/blood/run.ps1 test tests/rich` — isolation line
  `Isolation rich [rich] test tests/rich`, snapshot
  `lane-950f298410324f178206e62c66a8075d`, result
  `ok listed=0 picked=10 executed=10 passed=10 failed=0 skipped=0 refused=0`
  (exit 0). Ten direct native tests cover:
  saved scene rendering/syntax colours/parity/copy buttons, fixture-driven
  lists/quotes/tasks/tables, live streaming partial link/growing table/
  unclosed fence/replacement/copy expiry, malformed markup/bidi/Unicode/long
  tokens, selection pointer drag/hit testing/raw copy/select-all/code button,
  link validation/citation revocation/external confirmation banner, native
  math geometry/classification, native math+Mermaid headless `FrameBuffers`
  rendering (runs, quads including fraction bar, strokes), math/Mermaid
  source fallback parity, and dispatch/receive fault + tick + plain prose.
- Earlier intermediate isolated runs were preserved rather than duplicated; one
  older snapshot reported 5/8 passing and three failures. Two were test/math
  integration defects fixed in this lane: `push_laid` merged adjacent code
  tokens across different syntax colours (fixed by comparing font/colour in
  the merge guard), and a normal string literal with `$$` was interpolated by
  Blood (fixed with a raw test string). The malformed-token test's chunk
  detector now checks scalar ranges instead of the first chunk prefix. Latest
  counts above supersede those intermediate results.

### Failing input and regression coverage

- Observed failure fixed: adjacent code tokens merged in `push_laid`, erasing
  syntax-colour boundaries; regression now asserted by the saved-scene syntax
  colour test and headless `FrameBuffers` runs.
- Observed failure fixed: Blood `$` interpolation in a normal test string;
  raw strings now carry TeX fixtures.

- Fixture `fixtures/rich/markdown_sample.md` and
  `fixtures/rich/unsafe_links.md` exercise saved/live blocks, tasks, quotes,
  malformed markup, bidi/Unicode, long tokens, partial links, growing tables,
  unclosed/closed fences, replacement, code copy, selection drag, select-all,
  citation/external/unsafe links, math/Mermaid fallbacks, `receive` fault and
  tick expiry.

### Expected versus actual UI

- Expected: 736 logical-pixel reading column approximation (max 736 within
  frame width - 32), light/dark Anvil palette tokens, distinct syntax colours
  per theme, bounded layout in normal (752) and compact (300/520) widths, no
  injected bidi markers, copy button accessible labels `Copy code`/`Copied`.
- Actual: all ten native tests pass in the isolated snapshot; assertions
  verify the expected content, native math/Mermaid headless geometry and
  bounds, selection/copy behaviour, and both light/dark colours. This lane
  does not own the lead's `markdown` scene registration/capture; the lead
  should capture the scene tree/pixels after registering `markdown_scene()`.
  No unresolved UI failures are known in the lane.

### Registration calls for lead

- Import state from `anvil.rich.initial()`; call
  `anvil.rich.update(state, intent, frame)` for `Intent` messages and
  `anvil.rich.receive(state, msg, frame)` for `BackendMsg`; render with
  `anvil.rich.view(state, frame, v)` into a `ui.View<anvil.contracts.Intent>`.
- Register the deterministic scene name `markdown` using
  `anvil.rich.markdown_scene()` (saved answer + live answer; no network or disk
  effects). Frame dark/light and compact widths are read from `FrameContext`.
- Feed saved/live answers via `upsert_item` / `append_delta` / `replace_text` /
  `complete_item` and register turn sources with `set_turn_citations`.
- Route emitted intents: `anvil.contracts.Effect.Copy` writes the clipboard;
  `Effect.WakeAt` and `Intent.Tick` expire copy feedback; `Effect.Route` with
  owner `.Answers` carries `open_citation` (`anvil-cite:N`) or
  `open_external_url` (`https://...`). `Effect.Report` carries missing-target
  faults.

### Pinned API limitations and minimal reproductions

- Pinned `pkg/ui` 0.0.25 exposes `View.paint_rect`/`View.paint_text` and
  `View.canvas` but no rich-text inline style spans or math layout API; this
  lane therefore composes native runs/rects/canvas geometry itself. The
  pinned `pkg/mermaid` README states a `pkg/ui` adapter is planned, not
  shipped; `src/rich/layout.blood::layout_mermaid` is that adapter for the
  Scene IR.
- Math native subset limitation: `$$ \begin{matrix} a & b \end{matrix} $$`
  parses as syntactically recognized TeX but is outside the bounded native
  parser, so parity is `.SourceFallback` with the raw source painted in the
  `math · source fallback` card. `$ \badmacro{x} $` is rejected by the
  command allowlist and recorded `.Invalid`. An unclosed `$$` block is
  `.SourceFallback: unfinished expression`. See
  `tests/rich/markdown_tests.blood::native math layout renders fractions
  scripts parentheses and classification`.
- Mermaid Scene bounds: pinned `pkg/mermaid` rejects `erDiagram` with
  `Error.UnsupportedDiagram`; default limits cap input at 256 KiB and 400
  nodes. Our Scene adapter caps at `ui.canvas.CTX_STROKES` (256) and
  `CTX_TRIS` (128), and falls back to source below 0.4 scale; a minimal
  reproduction is the `erDiagram` fence in the math/Mermaid test, recorded as
  `.SourceFallback` while the following valid `flowchart LR` fence renders
  natively with stored light/dark scenes.
- Headless render evidence is in `native math and mermaid render into
  headless frame buffers`: it encodes `FrameBuffers` for a math fraction and
  Mermaid flowchart and asserts painted runs (`a`, `b`, `Flowchart`, `One`,
  `Two`), quads including a fraction-bar rule, and native Mermaid strokes.

### Unresolved integration work

- Lead owns scene registration in `src/kernel/` and host scene wiring; this
  lane exports the scene builder and verified view.
- Answers/chat lanes should call the item/citation helpers and handle the
  `.Answers` route controls documented above.
- Unsupported TeX constructs outside the bounded native subset and
  unsupported Mermaid diagram kinds remain explicit labelled source
  fallbacks; parity records distinguish native rendered, source fallback and
  invalid cases.
