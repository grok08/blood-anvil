# 11.01 Performance evidence status

**Status: harness prepared; final measurements pending integrated build.**

Foundation commit: `499ee8e` (isolated quality lane checkouts do not include the
integrated `long-chat` scene, host window or benchmark flags yet).

Isolated verification: `Isolation quality [quality] test tests/quality` —
`ok listed=0 picked=19 executed=19 passed=19 failed=0 skipped=0 refused=0`
(including all fixture/metrics/visual/scenarios/performance tests).

## Fixture

`apps/desktop-blood/fixtures/quality/long_chat_1000.txt` (revision
`quality-2026-12-27-r1`) is a deterministic mixed 1,000-turn conversation:

- 1,000 sequential turns on one parent chain, 12 variants (84 turns for four
  variants, 83 for eight).
- 83 turns with validated citation/source, 83 turns with memory citation,
  83 turns with inert HTML artifact, 416 rich-answer turns (code, table, link,
  math, Mermaid).
- 120 ordered streaming chunks appended to the live tail without loss.
- Digest/manifest via `anvil.quality.fixture_manifest` and canonical parser in
  `src/quality/fixture.blood`.

## Harness ready to run on integrated executable

```powershell
# startup (first handle/tree/interactive), memory, idle CPU, render/settle,
# scroll and input latency; warmup 1, at least 5 repetitions per matrix case
powershell -NoProfile -ExecutionPolicy Bypass -File `
  apps/desktop-blood/tests/quality/tools/performance.ps1 `
  -Exe target/blood-check/anvil-blood.exe `
  -OutputDir target/blood-check/runs/quality-perf/performance

# visual + semantic tree regression (28 cases)
powershell -NoProfile -ExecutionPolicy Bypass -File `
  apps/desktop-blood/tests/quality/tools/visual_regression.ps1 `
  -Exe target/blood-check/anvil-blood.exe `
  -OutputDir target/blood-check/runs/quality-visual/visual
```

Each run writes `performance_manifest.json` and `performance_report.md` with
OS, CPU, GPU, DPI, compiler, executable bytes/SHA-256, fixture revision, raw
samples, p50/p95/max, warmup/repetition counts and `pass`/`fail`/`blocked`
status per case. The script exits `2` when an executable or integration flag is
missing; no numbers are fabricated.

## Counters still requiring runtime/host telemetry

- Presented-frame samples and missed frames p50/p95 (scripts currently record
  first handle, first UI Automation tree, first expected interactive element,
  full scene capture/settle time, and UIA-observed scroll/input latency with
  polling overhead explicitly documented).
- App-driven idle frame count and dropped stream character counter (budget
  checks are implemented in `anvil.quality.evaluate_budget` and need the
  integrated scene to emit measurements).

See [INTEGRATION.md](INTEGRATION.md) §4 for the typed telemetry request.
