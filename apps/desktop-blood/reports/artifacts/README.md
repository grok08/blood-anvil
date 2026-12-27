# Artifacts lane (08.01–08.05) worker report

Isolation line: `Isolation artifacts [artifacts]`; all verification uses
`./scripts/blood/run.ps1 check src/artifacts` and
`./scripts/blood/run.ps1 test tests/artifacts` (or one test file).
No Git writes, delegation, network, sibling checkout or live service use.
Starting foundation: `499ee8e`. Latest isolated snapshots taken after the
current working-tree edits are recorded in `target/blood-check/runs/lane-*`.

## Implemented files

- `src/artifacts/charts.blood` — 08.01 normalized chart parsing from raw JSON
  (`std.json.Doc`), columns/series/xKey/default flags, numeric/currency/percent
  display, typed stable sorting, CSV serialization with exact quoting.
- `src/artifacts/cards.blood` — 08.02 live/saved artifact card models,
  first-seen/source-order grouping, completion gate (`CompletedArtifact` private
  fields), MIME dispatch, metadata/missing-field labels, deterministic keys.
- `src/artifacts/export.blood` — 08.04 export formats, filename stem sanitizing,
  Windows filename/path validation, dialog/write/overwrite request types,
  file writer seam (`write_export_file`), CSV flag helper, web CSP builder and
  inert HTML tokenizer for 08.05.
- `src/artifacts/svg.blood` — 08.04 fail-closed static SVG preflight (bounded
  bytes/elements/depth, active/external/entity/CSS rejection), bounded geometry
  extraction (shapes, absolute/relative M/L/H/V/Z paths, rect/circle/ellipse,
  line/polyline/polygon, linear gradients), bounded preview store/cache/diagnostics.
- `src/artifacts/state.blood` — API r2 `State`, `initial`, `update`, `receive`,
  live event reduction, cache/preview assembly, export dialog/write/overwrite
  transitions, card/chart UI state and public projections.
- `src/artifacts/view.blood` — native `ui.View<Intent>` rendering: cards,
  source/copy/expand controls, inert placeholders/fallbacks, native bar and line
  canvases with accessible data bands, sortable tables, labeled Area/Pie table
  fallbacks, bounded SVG canvas preview with source fallback, inert colored HTML
  source with explicit Open in Browser unavailable note and export.
- `src/artifacts/scenes.blood` — deterministic `scene_artifacts`,
  `scene_charts`, `scene_svg`, `scene_html`, and `scene_state(name)` helpers for
  lead registration.
- `tests/artifacts/chart_data.blood`, `artifact_cards.blood`, `chart_views.blood`,
  `artifact_export.blood`, `html_handoff.blood` — acceptance tests per ID.
- `fixtures/artifacts/` — local synthetic chart success/invalid fixtures and
  static SVG/HTML fixtures (reference chart fixtures copied under lane fixtures;
  original reference fixtures remain untouched).

## 08.01 — Normalize chart data and CSV

- Observations: parses raw chart JSON, rejects malformed/schema-invalid/empty
  data with readable errors and formatted source, preserves raw row values and
  missing cells, derives stable lexicographic columns, defaults xKey/series/colors
  (6-color palette cycling), flags default true, typed stable sorting treats
  `$`/`,`/`%` numeric strings as finite numbers and falls back to scalar order,
  CSV serializes exact headers/labels with `"` doubling and `\n` rows without
  trailing newline.
- Regression tests: `tests/artifacts/chart_data.blood` (fixture normalization,
  data/rows equivalence and precedence, defaults, mixed cells/quoting, typed
  sorting, disabled sorting, malformed/empty/invalid fixtures, all success CSV
  bytes).
- Public entry points: `parse_chart_artifact`, `normalize_chart_node`,
  `chart_parse_spec`, `chart_parse_error`, `chart_value_as_number`,
  `sort_chart_rows`, `sorted_chart_rows`, `chart_spec_to_csv`,
  `format_chart_cell`, `format_chart_tick`, `chart_number_text`,
  `chart_accessible_label`, `display_category_label`, `CHART_PALETTE`.

## 08.02 — Present completed artifacts consistently

- Observations: live deltas group by artifact ID in first-seen order and stay
  streaming/incomplete placeholders until their item completes; aborted turns
  remain inert; saved completed turns reconstruct items ordered by `(seq,index)`;
  only completed, non-empty, recognized MIME content constructs
  `CompletedArtifact`; source/copy/expand actions use exact raw content;
  metadata labels missing MIME/artifact ID/title explicitly; unknown/empty
  content uses explicit fallback notes; preview dispatch log is bounded and
  deduplicated per scoped card.
- Regression tests: `tests/artifacts/artifact_cards.blood` (interleaved live
  artifacts, completion gate counts, source/copy/expand, abort, out-of-order
  reload, unknown/missing/empty fallbacks, failed saved turn, deterministic
  `artifacts` scene).
- Public entry points: `ArtifactCardModel.completed`, `preview_kind_for_mime`,
  `live_artifact_models`, `saved_artifact_models`, `card_metadata`,
  `card_prefix`/key builders, `load_saved_turn`, `load_cards`, `apply_turn_event`,
  `select_live_turn`, `take_preview_invocations`, `preview_invocation_count`.

## 08.03 — Display native charts and sortable tables

- Observations: native canvas bar (one chart per visible series, negative/missing
  bars) and line (grid, zero line, multi-series polylines/points) charts with
  accessible image labels and per-band data labels; type switcher preserves
  requested type; Area/Pie map to a clearly labeled table fallback; series
  visibility toggles refuse hiding the last visible series; sortable tables
  cycle ascending/descending/original with formatted currency/percent/missing
  cells, disabled sorting renders no sort controls and keeps fixture order;
  invalid chart JSON shows a readable error and formatted source with no
  controls; state survives theme and resize changes.
- Regression tests: `tests/artifacts/chart_views.blood` (all five types, bands,
  formatted cells, fallbacks, invalid JSON, series visibility, sorting cycles,
  disabled sorting, dark/compact renders, selection persistence).
- Public entry points: `chart_ui_get`, `chart_spec_for`, `chart_error_for`,
  `effective_hidden_series`, `html_tokens_for`, `html_token_color_for_test`.

## 08.04 — Export artifacts and preview safe SVG

- Observations: export button opens a lane-owned save dialog request with
  sanitized suggested name/filter/title; cancelled dialogs write nothing;
  invalid path/filename rejected before writes; exact raw chart JSON, normalized
  CSV (only when `exportCsv`), SVG and HTML source bytes are queued to
  `pending_writes`; write completion reports exact filename/byte count; existing
  files require explicit Overwrite/Cancel; write failures surface readable
  messages while copy stays available; static SVG preflight accepts local
  shapes/gradients and rejects malformed, script, event handler, foreignObject,
  image/use/style, external URL/data:, CSS escape, declarations, unknown/text
  elements, oversized bytes and deep nesting; rasterizer/extractor renders local
  static vector SVG bounded to 512 px, draws it natively on `ui.canvas`, and
  rejects/falls back to exact inert source; preview cache/diagnostics bounded
  (24/64).
- Regression tests: `tests/artifacts/artifact_export.blood`.
- Integration seam for lead host: call `take_export_dialogs(state)` to open a
  save dialog, then `resolve_export_dialog(state, id, path)`; drain
  `take_export_writes(state)` and execute writes on the worker using
  `write_export_file` (or host worker), then `complete_export_write(state, job,
  result)`. No automatic opening/execution occurs.
- Public entry points: `ExportFormat.*`, `sanitize_export_stem`,
  `validate_export_filename`, `validate_export_path`, `export_file_name`,
  `chart_csv_export_bytes`, `take_export_writes`, `resolve_export_dialog`,
  `complete_export_write`, `validate_static_svg`, `parse_static_svg`,
  `rasterize_static_svg`, `SvgPreviewStore.resolve`.

## 08.05 — Safe HTML handoff

- Observations: completed recognized HTML (including `text/html; charset=utf-8`)
  dispatches only after completion and renders an inert highlighted source
  column (tag/attribute/string/comment/doctype tokens; light/dark syntax colors;
  token stream preserves exact raw source), explicit explanation note that Open
  in Browser is unavailable and Desktop never renders/executes/launches model
  HTML, exact copy, source/expand toggles, and explicit Export .html. No browser/
  webview/iframe/active control exists. Unknown MIME, missing MIME, empty content,
  incomplete/failed saved turns and live streaming/aborted HTML stay inert with
  existing fallbacks/placeholders. Web CSP srcdoc builder mirrors the web
  isolation policy for any lead-approved sandboxed preview; desktop view never
  embeds it.
- Regression tests: `tests/artifacts/html_handoff.blood`.
- Public entry points: `highlight_html`, `build_artifact_srcdoc`,
  `ARTIFACT_CSP`, `HTML_HANDOFF_NOTE`.

## Registration and integration calls (lead)

- Feature API r2 in `anvil.artifacts`: `initial()`, `update(s, intent, frame)`,
  `receive(s, msg, frame)`, `view(s, frame, v)`.
- Feed selected saved turns with `anvil.artifacts.load_saved_turn(state,
  thread_id, turn_record)` or live events with `apply_turn_event(state, event)`
  / `select_live_turn`. `view` renders `state.cards` inside its own
  `"artifacts"`/`"artifacts-list"` scroll containers.
- Scene states: `scene_state("artifacts"|"charts"|"svg"|"html")` or individual
  `scene_artifacts()/scene_charts()/scene_svg()/scene_html()`.
- Export host adapter: `take_export_dialogs`, `resolve_export_dialog`,
  `take_export_writes`, `complete_export_write`; `write_export_file` is the
  real filesystem worker helper (`needs { std.sys.Fs }`).
- All UI controls are `Intent.Activate { owner: .Artifacts, control: key,
  value: "" }` with stable lane-owned keys; copy returns `Effect.Copy(content)`.

## Verification commands and evidence

```powershell
./scripts/blood/preflight.ps1
./scripts/blood/run.ps1 check src/artifacts
./scripts/blood/run.ps1 test tests/artifacts
```

Final isolated results:
- `./scripts/blood/run.ps1 check src/artifacts` — `ok: check` (lane snapshot
  `target/blood-check/runs/lane-24419c742c6b475083c2e4c5ccf762be`); the two
  refusals seen in earlier snapshot `lane-a7132e2e` (`cards.blood:282:51`
  u8→u32 conversion and `svg.blood:986` `id` move) were fixed, plus earlier
  isolated findings (`str` failure type, missing `?` on failing helpers, view
  escapes, non-exhaustive match, Vec.remove/pop unhandled failures, moved read
  parameters, raw/escaped string literal syntax).
- `./scripts/blood/run.ps1 test tests/artifacts` — `listed=0 picked=31
  executed=31 passed=31 failed=0 skipped=0 refused=0` (lane snapshot
  `target/blood-check/runs/lane-a2914e8eaeb24363ba28bff5873e7aa7`). This run
  includes the final SVG attribute-colon guard and export dialog take/resolve
  fixes and all five acceptance test files.
- Generated logs are under `target/blood-check/runs/artifacts-tests2-log.txt`
  and `target/blood-check/runs/artifacts-check14-log.txt` (ignored build dir).

Manual evidence still owned by lead: integrated scene registration/captures
(`artifacts`, `charts`, `svg`, `html`), full gate replay and live host smoke.

## Limitations / unresolved integration

- Lead owns package root, scene registry, full gates and integration replay;
  this lane does not register itself into the kernel scene list.
- Export save dialogs and file writes require the lead's host adapter calls
  above; the lane provides typed requests, validation, status transitions and a
  real filesystem write helper.
- SVG rasterization is an explicit bounded native vector approximation (shapes,
  lines, simple paths, linear gradients); unsupported/uncertain SVG falls back
  to exact inert source with a reason rather than executing or fetching anything.
