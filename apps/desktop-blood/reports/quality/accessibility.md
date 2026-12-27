# 11.02 Accessibility evidence status

**Status: audit primitives, fixtures and live harness prepared; integrated UI,
UIA run and manual screen-reader evidence are pending the integrated build.**

Isolated foundation: `499ee8e`. All headless checks use synthetic offline
fixtures only; no profile, credential or live data is touched.

Isolated verification: `Isolation quality [quality] test tests/quality` —
`ok listed=0 picked=19 executed=19 passed=19 failed=0 skipped=0 refused=0`.

## Headless coverage (executed by `tests/quality`)

- Exact Anvil light/dark tokens mirroring `apps/desktop/src/theme.rs`.
- WCAG 2.1 contrast audit: 24 required pairs per theme (20 text pairs at 4.5:1,
  3 focus pairs at 3:1, border at 1.2:1).
- Semantic node audit failures: missing accessible name, missing visible label,
  empty/missing role, duplicate/empty key, focusable disabled/hidden control,
  invisible/clipped/offscreen focus, low text contrast, invalid color.
- Visual focus order determinism and skipping inert/hidden/disabled controls.
- 12 keyboard-only scenarios, 10 UIA expectations, 12 manual screen-reader
  checklist items, all parsed and cross-validated; malformed/duplicate/missing
  cases rejected.
- RGBA visual regression math (tolerance, changed ratio, bounding box) and
  28-case visual/tree matrix validation across light/dark, 100%/120% scale,
  1024x720 / 720x640 / 480x720.

## Live harnesses ready to run

```powershell
# Windows UI Automation assertions and full tree dump per scene
powershell -NoProfile -ExecutionPolicy Bypass -File `
  apps/desktop-blood/tests/quality/tools/uia_audit.ps1 `
  -Exe target/blood-check/anvil-blood.exe `
  -OutputDir target/blood-check/runs/quality-uia/uia

# Ad-hoc probe: dump | screenshot | invoke | focus
powershell -NoProfile -ExecutionPolicy Bypass -File `
  apps/desktop-blood/tests/quality/tools/uia_probe.ps1 `
  -Exe target/blood-check/anvil-blood.exe -Scene accessibility -Action dump

# Manual live screen-reader template and evidence validation
powershell -NoProfile -ExecutionPolicy Bypass -File `
  apps/desktop-blood/tests/quality/tools/manual_evidence.ps1 `
  -OutputDir target/blood-check/runs/quality-manual/manual

# Orchestrates UIA + visual + performance + manual checks
powershell -NoProfile -ExecutionPolicy Bypass -File `
  apps/desktop-blood/tests/quality/tools/run_quality.ps1 `
  -Exe target/blood-check/anvil-blood.exe
```

## Manual gap (must remain blocked until an operator records evidence)

Live Narrator/NVDA review of the accessibility scene, keyboard-only send/steer/
approval/source drawer/export/modal flows, focus restoration, reduced motion,
long-chat feed positions and compact/enlarged-text layouts. The template is
generated under the run directory; a completed evidence row requires operator,
date and evidence reference. Automation never marks these passed.
