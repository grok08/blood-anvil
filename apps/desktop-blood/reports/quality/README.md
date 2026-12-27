# Quality lane handoff report — 11.01 and 11.02

Worker: quality (`apps/desktop-blood/{src,fixtures,tests,reports}/quality/`).
Starting foundation: `499ee8e` (contract revision 2). No shared files, manifests,
locks, status ledger, entry points or other lanes were changed. No Git writes.

## Isolation and verification

- Isolated test command: `./scripts/blood/run.ps1 test tests/quality`
- Isolated check command: `./scripts/blood/run.ps1 check src/quality`
- Isolation line (test): `Isolation quality [quality] test tests/quality`
- Isolation line (check): `Isolation quality [quality] check`
- Isolated test snapshot: `target/blood-check/runs/lane-d343d4ba940b4fa18fa6d897ea28049a/apps/desktop-blood` (checkout at `78653be`)
- Isolated check snapshot: `target/blood-check/runs/lane-53d867c26e0d4c71966b65e3f8219c2d/apps/desktop-blood` (checkout at `51b0c64`)
- Test counts/results: `ok listed=0 picked=19 executed=19 passed=19 failed=0 skipped=0 refused=0`
  (fixture 4, metrics 3, accessibility 4, scenarios 3, visual 2, performance 3)
- Check result: `ok: check`
- Harness smoke checks (PowerShell 5.1): all 7 scripts parse with zero syntax errors;
  `uia_audit.ps1`, `visual_regression.ps1`, `performance.ps1` and `run_quality.ps1`
  exit `2` (blocked) when the integrated executable is missing; `manual_evidence.ps1`
  exits `0` only with a complete operator/date/evidence file, `1` on missing file,
  and `2` for the unverified template; `visual_regression.ps1` C# PNG comparator
  verified on synthetic 2x2 PNGs (`changed=1/4`, bbox `1,1,1,1`, diff PNG written).

## 11.01 · Measure and tune long conversations

### Completed in this lane

- Mixed deterministic 1,000-turn fixture (`fixtures/quality/long_chat_1000.txt`,
  revision `quality-2026-12-27-r1`) with 12 content variants (prose, bullets,
  ordered steps, Rust code, table, validated citation/source, heading/quote,
  link/inline code, inline+fenced math, Mermaid, inert HTML artifact,
  multilingual/bidi/long token with memory citation), 120-chunk lossless
  streaming tail, and mixed counts (83 turns each with sources, memory citations
  and artifacts; 416 rich-answer turns). The canonical parser, turn generator,
  burst expansion, invariants, manifest and SSE seed live in
  `src/quality/fixture.blood`; `fixtures/quality/README.md` documents the format.
- Statistics, nearest-rank p95/median summaries, zero-tolerance budget checks
  (idle frames, draft transcript/row rebuilds, dropped stream chars, active
  requests, overflow/duplicate keys, hidden focus targets, focus restore,
  unhandled effects, crashes, idle children, frame/input p95), JSON/Markdown
  evidence serializers in `src/quality/metrics.blood`.
- Live startup/memory/CPU and render/scroll/input benchmark harness
  (`tests/quality/tools/performance.ps1`) driven by
  `fixtures/quality/benchmark_matrix.txt`: 17 cases covering startup (first
  handle, first UI Automation tree, first expected interactive element),
  settle render (`--at 0 --settle --snap --tree`), working/peak/private
  memory, idle CPU over a 3 s window, UIA-observed scroll latency and composer
  input latency, with warmup 1 and at least 5 repetitions, environment/DPI/CPU/
  GPU/compiler/executable hash metadata, raw samples, p50/p95/max, blocked/fail
  statuses and markdown/JSON reports.
- Visual and semantic-tree regression harness
  (`tests/quality/tools/visual_regression.ps1`) driven by
  `fixtures/quality/visual_matrix.txt`: 28 cases over `long-chat`,
  `accessibility` and `rendering`, light/dark themes, 100%/120% text scale,
  1024x720, 720x640 and 480x720 sizes; captures PNG + tree, SHA-256 hashes,
  pixel diff with tolerance/ratio and bounding box, diff PNG output, tree
  snapshot comparison, explicit blocked status when baselines are absent.
  Baselines are not fabricated in this isolated checkout
  (`reports/quality/baselines/README.md`).

### Expected vs actual UI / limitations

- Expected: integrated `long-chat` scene renders 1,000 saved turns with a live
  streaming tail, zero app-driven idle frames, no transcript rebuild on
  draft-only edits, intact stream text, stable scroll anchor, and the
  benchmark/regression numbers above 0 ms and bounded working set.
- Actual now: this isolated worker snapshot contains only the lead foundation
  (`anvil.main` placeholder shell); no integrated `long-chat`/`accessibility`
  scenes, `--theme`/`--size`/`--scale` flags or host frame telemetry are present
  yet. Final measurements are therefore intentionally marked pending/blocked,
  not fabricated. The harness exits `2` (blocked) when the executable is absent
  or integration flags/elements are missing.

## 11.02 · Verify keyboard and assistive access

### Completed in this lane

- Accessibility primitives in `src/quality/accessibility.blood`: exact light and
  dark Anvil token tables mirroring `apps/desktop/src/theme.rs`, sRGB WCAG
  luminance/contrast, 24 required contrast-pair audits per theme (20 text pairs
  at 4.5:1 plus 3 focus pairs at 3:1 and border at 1.2:1), semantic-node audit
  for missing accessible names, missing visible labels, duplicate/empty keys,
  missing roles, focusable disabled/hidden controls, invisible/clipped/offscreen
  focus, text contrast and invalid colors, and visual focus ordering.
- Scenario fixtures and parsers in `src/quality/scenarios.blood`:
  12 keyboard-only scenarios (`fixtures/quality/keyboard_scenarios.txt`),
  10 live UIA expectations (`fixtures/quality/uia_expectations.txt`),
  12 manual screen-reader checklist items
  (`fixtures/quality/screen_reader_checklist.txt`) and cross-validation
  (missing/duplicate/unknown/malformed cases fail).
- Live Windows UIA audit (`tests/quality/tools/uia_audit.ps1`): launches each
  isolated scene, waits for window/UIA tree, dumps complete UIA tree JSON,
  verifies names/roles/enabled/focusable/invokable/onscreen expectations,
  fails on unnamed visible focusable elements, asserts clean close and exit 0.
  Helper probe (`uia_probe.ps1`) dumps/invokes/focuses/captures live windows.
- Manual evidence tracker (`manual_evidence.ps1`): emits a template and validates
  an operator-completed evidence file (operator/date/evidence required per
  checklist id). Without operator evidence it exits `2` (blocked); it never
  auto-passes live screen-reader checks.
- Orchestrator (`run_quality.ps1`) chains UIA, visual, performance and manual
  checks with explicit exit propagation.

### Expected vs actual UI / manual gap

- Expected: keyboard-only send, steer, approval, source drawer, export, quick
  switcher, memory menu, modal trap/restore, reduced motion, virtualized long
  chat feed positions, visible labels, no hidden control focus, UIA names and
  live Narrator narration.
- Actual now: headless semantic node audits, contrast, scenario parsing and
  fixture tests run in isolation; integrated scene controls and a real Windows
  screen reader require the lead/host build and an operator. Manual screen
  reader evidence remains blocked/unverified and is tracked separately.

## Changed files

- `src/quality/util.blood`, `fixture.blood`, `metrics.blood`,
  `accessibility.blood`, `scenarios.blood`, `visual.blood`
- `fixtures/quality/long_chat_1000.txt`, `keyboard_scenarios.txt`,
  `uia_expectations.txt`, `screen_reader_checklist.txt`, `visual_matrix.txt`,
  `benchmark_matrix.txt`, `README.md`
- `tests/quality/fixture_tests.blood`, `metrics_tests.blood`,
  `accessibility_tests.blood`, `scenarios_tests.blood`, `visual_tests.blood`,
  `performance_tests.blood`
- `tests/quality/tools/quality_common.ps1`, `performance.ps1`,
  `visual_regression.ps1`, `uia_audit.ps1`, `uia_probe.ps1`,
  `manual_evidence.ps1`, `run_quality.ps1`
- `reports/quality/README.md`, `INTEGRATION.md`, `baselines/README.md`

## Public interfaces (namespace `anvil.quality`)

- Fixture: `parse_fixture`, `validate_fixture`, `turn_at`, `variant_coverage`,
  `fixture_mix`, `burst_deltas`, `expected_tail_after_burst`, `fixture_digest`,
  `content_digest`, `tail_events_sse`, `fixture_manifest`, types
  `LongChatFixture`, `Variant`, `QualityTurn`, `FixtureMix`, `FixtureError`.
- Metrics: `sorted_samples`, `percentile_sorted`, `summarize`, `parse_samples`,
  `zero_tolerance_budget`, `evaluate_budget`, `measurement_json`,
  `render_report_json`, `render_report_markdown`, types `Stats`, `Budget`,
  `Measurements`, `BudgetEvaluation`, `ReportHeader`, `MeasurementRecord`.
- Accessibility: `parse_hex_color`, `relative_luminance`, `contrast_ratio`,
  `light_tokens`, `dark_tokens`, `theme_tokens`, `contrast_pairs`,
  `audit_theme_contrast`, `theme_contrast_passes`, `audit_nodes`, `issue_count`,
  `visual_focus_order`, types `ThemeTokens`, `RgbColor`, `ColorError`,
  `ContrastPair`, `ContrastFinding`, `AuditNode`, `Rect`, `AuditIssue`,
  `AuditReport`, `IssueKind`.
- Scenarios: `parse_keyboard_scenarios`, `required_keyboard_ids`,
  `validate_keyboard_scenarios`, `parse_uia_expectations`, `required_uia_ids`,
  `validate_uia_expectations`, `parse_manual_checklist`, `required_manual_ids`,
  `validate_manual_checklist`, `parse_visual_matrix`, `validate_visual_matrix`,
  `parse_benchmark_matrix`, `required_benchmark_kinds`,
  `validate_benchmark_matrix`, types `KeyboardScenario`, `UiaExpectation`,
  `ManualCheck`, `VisualCase`, `VisualMatrix`, `BenchmarkCase`,
  `BenchmarkMatrix`.
- Visual: `compare_rgba`, `rgba_digest`, `visual_diff_summary`, types
  `DiffPolicy`, `VisualDiff`, `ImageError`.
- Util: `fnv1a64`, `hex_u64`, `json_quote`, `group_digits`.

## Registration calls

None. Quality exports pure lane modules; the lead registers `long-chat` and
`accessibility` scenes and CLI flags through `anvil.main`/host. Exact typed
requests are in [INTEGRATION.md](INTEGRATION.md).

## Failing inputs and regression coverage

- Fixture: missing/wrong version/count/field, zero turn/burst counts, malformed
  numbers, artifact mime without body, duplicate tail ids, out-of-range turn
  ordinals, independent invariant defects.
- Metrics: empty/odd/even/100-sample stats, all 13 counter budget violations,
  frame/input p95 over budget, relaxed budget pass, JSON escaping/null fields,
  markdown unmeasured status.
- Accessibility: invalid hex, WCAG boundaries (black/white 21, #777/#fff <4.5),
  both theme token sets, every `AuditIssue` kind, focus-order sorting/skipping.
- Scenarios: malformed field counts, duplicate/missing required ids, unknown
  themes/kinds, invalid scale, missing settle flag, low repetitions (<5),
  missing capture/benchmark kinds and coverage.
- Visual: identical/tolerant/changed pixel diff, bounding boxes, threshold pass,
  0x0 and length mismatch failures, digest deterministic.
- Harness scripts: missing executable exits `2` blocked; manual evidence pass
  file validates only with operator/date/evidence, missing file exits `1`,
  unverified template exits `2`; all PS files parse with zero syntax errors.
- Templates/exports: math, Mermaid, artifacts, multilingual text, and 120
  streaming chunks are preserved losslessly.
