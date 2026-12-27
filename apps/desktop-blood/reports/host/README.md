# Host lane handoff — 00.01–00.04

Lane: `host` · fork `C:\Users\Umesh Chandra\pet-peeves\blood-anvil` on
`blood/implementation` · Blood 0.0.25 / LLVM 21.1.8 via
`./scripts/blood/run.ps1` isolated verification.

## Isolation and verification status

- Preflight before writes: `Verified standalone blood-anvil on blood/implementation at 499ee8e`.
- Mandatory isolated verification commands (only these were used after the lead's isolation notice):
  - `./scripts/blood/run.ps1 check src/host` — exit 0, `ok: check` (snapshot `lane-463a5f4086a5448bb593fc8d8b77c5d6`, commit `e09f022`).
  - `./scripts/blood/run.ps1 test tests/host` — exit 0, `ok listed=0 picked=26 executed=26 passed=26 failed=0 skipped=0 refused=0` (snapshot `lane-f395d68b47e04b4c874434f1ee3eca7a`, commit `e09f022`).
- Earlier in-flight check diagnostics were collected and repaired in-lane: `split_cells`
  view escape, unreachable `std.Overflow` catch arm, `add_key` moved read parameter,
  missing `ProbeBlock.MathFenced` arms in tree/view, `std.text.Char` conversion in
  `json_push_string`, `initial` moving the read `fonts` parameter, test namespace
  qualification (`namespace anvil.host`), CLI test failure handling, and the closure
  in the theme test. Earlier test runs at `d70c176`/`f7da8ad` were 24/26 and 25/26;
  the two failures were `"$$"` string interpolation in the Markdown math fence
  comparisons (fixed with raw `r"$$"`) and the link key mapping name in `tree_keys`
  (fixed to `link-cite`/`link-external`). The final isolated test run is 26/26 at
  commit `e09f022` after the final test-description rename.
- Direct compiler, scratch-package checks, Git writes, worktrees and sibling checkouts
  were not used for verification after the isolation notice. No files outside
  `apps/desktop-blood/{src/host,tests/host,fixtures/host,reports/host}` were modified.

## Files

- `src/host/theme.blood` — product/window constants, single Anvil tokens map for light
  and dark (`UI_SPEC` exact values), native chrome theme adapter, compact `ui.Theme`
  adapter, typography presets.
- `src/host/fonts.blood` — OpenMono face descriptors, OFL-preserving SFNT fixture
  paths, `Window.font` registration into `ui.FACE_USER` slots 16/17/18, explicit
  fallback status to `ui.FACE_MONO`.
- `src/host/cli.blood` — typed `CliOptions`, strict parser and actionable error text.
- `src/host/state.blood` — `SceneKind`, `HostMsg`, `HostState`, deterministic status
  helpers and pure `host_on` update (one-shot 250 ms delayed frame on Boot for
  `rendering`; no periodic idle timer).
- `src/host/rendering.blood` — embedded probe answer/chart fixtures, Markdown block
  parser (headings, paragraphs with inline link extraction, table, code fences,
  display/fenced math), chart spec parser, number formatting.
- `src/host/view.blood` — pure `host_draw`: labeled shell (`empty`, `theme-dark`),
  rendering probe (table, Rust/TypeScript code, Mermaid source fallback, display and
  fenced equation fallback, both link forms, composer field, bar and line charts),
  paragraph/link extraction, canvas line chart painter.
- `src/host/tree.blood` — deterministic JSON semantic tree from the committed
  `ui.engine.Access` tree (`pack_full`), absolute bounds, role/flag/focus data, key
  mapping, font/parity metadata; JSON escaping; output directory/file helper.
- `src/host/runner.blood` — `anvil.host.run`, outline headless tree/settle path,
  real D3D12 headless PNG capture path, live Windows event loop (poll, route, step,
  present, theme sync, clean close).
- `tests/host/{foundation,theme_fonts,shell,rendering,cli,live_smoke}_tests.blood`.
- `fixtures/host/fonts/{OpenMono-Regular,OpenMono-Bold,OpenMono-Italic}.ttf`,
  `OFL.txt`, `README.md`.
- `fixtures/host/rendering/{answer.md,charts.spec,README.md}`.

## 00.01 — Blood package isolation, lock, clean check and reproducibility

- Observed: package root is `apps/desktop-blood` (`anvil-blood`, entry
  `anvil.main.main`) with three direct Blood dependencies (`ui`, `md`, `mermaid`) and
  a lock pinning 15 dependencies to Blood `v0.0.25` commit
  `427981f4d5a53da52eaa1f70b75170bd23c2de46`; no `Cargo.toml`, `Cargo.lock` or
  `rust-toolchain.toml` exist in the package. Host window constants are stable
  (`1024x720`, max content `736`, min `640x480`, capacity `2048`).
- Tests: `tests/host/foundation_tests.blood` (2 tests) — passed in final 26/26 run.
- Negative cases: missing/renamed package fields, wrong dependency count and Cargo
  files are asserted absent; CLI/rendering parse failures are covered in their sections.
- Evidence: check/test logs beside the isolated snapshot `verification.txt` and
  `compiler.log`; report regenerated after every isolated invocation.
- Limitations: executable build/linking, clean-target build timing and binary
  reproducibility are lead/integration gates under the isolation rule; the host lane
  did not run a bare/direct compiler or link step.

## 00.02 — Deterministic native window and shell

- Observed: `empty` scene renders a centered `Anvil Desktop` shell (role `main`) with
  bounded `Anvil Workspace` content region (role `region`, width <= 736, inside
  `1024x720`), heading, status, `Verify focus action` button (`shell-action`, label
  constant, value `Activate control`/`Activated (N)`), reversible
  `Toggle dark theme (Theme: Light|Dark)` switch (`theme-toggle`), non-ASCII sample,
  labeled `Code sample` card with regular/bold/italic lines and OFL notice.
- Lifecycle: `run_live` opens the real `ui.Window` Standard surface, registers fonts,
  primes frame 0, dispatches Boot, loops `step_host_with` + `Window.present` +
  `poll_inputs_with`, syncs native chrome on theme toggle, closes on `EV_QUIT`,
  `w.quit` or close request, and calls `sh.close()`/`w.close()`. Refused startup
  flags return `64`; open failure returns `2`.
- Tests: `tests/host/shell_tests.blood` (7 tests), `live_smoke_tests.blood` (2 tests) — passed in final 26/26 run. Covered: labeled shell bounds;
  deterministic tree across two runs and idle step; keyboard Enter and Space
  activation exactly once and a second distinct activation; pointer activation and
  outside miss; reversible theme toggle with visible focus and checked state;
  `Quit` message closes the scene cleanly. `live_smoke_tests.blood` opens/closes a
  hidden real Standard window.
- Negative cases: click outside control does not activate; unknown/invalid CLI flags
  are refused before opening a window (see CLI section); semantic toggle off is
  distinct from on; focus order is asserted (Tab 1 action, Tab 2 toggle).
- Tree format: JSON schema 1 with `title`, `scene`, `theme`, `viewport`, `clock_ms`,
  `fonts`, rendering `parity`/`delayed_ready`, `a11y_count`, `focus_visible`,
  `focused`, and `nodes[]` with `key`, `role` (host landmark override), `a11y_role`
  (committed ui role), `name`, `value`, absolute `bounds`, `focusable`, `focused`,
  `checked` and font metadata on code samples.

## 00.03 — Anvil palette, OpenMono and fallback

- Observed: `tokens(false/true)` returns the exact `UI_SPEC` palette in one adapter
  (background/foreground `#ffffff/#171717` vs `#000000/#ededed`, card/sidebar
  `#fafafa/#fafafa` vs `#0f0f0f/#0a0a0a`, muted/border `#f0f0f0/#e5e5e5` vs
  `#191919/#262626`, secondary `#525252` vs `#b3b3b3`, brand/fill `#245cb4/#2c67c5`
  vs `#52a1ff/#2c67c5`, warning/destructive `#876016/#b91c1c` vs
  `#f1ca80/#f87171`). `kit_theme` and `window_theme` map dark/light for `ui`.
- Fonts: bundled OpenMono 1.001 WOFF2 faces were converted offline with fontTools
  4.66.0 to OFL-preserving SFNT files under `fixtures/host/fonts` (same family names,
  5,378/5,378/5,383 glyphs, `OFL.txt` verbatim); `register_fonts` binds them through
  `Window.font` into distinct `ui.FACE_USER` slots for DirectWrite. Missing or
  rejected faces fall back to system mono (`ui.FACE_MONO`) and report
  `Cascadia Mono (fallback)` or `OpenMono (partial fallback)`; no fallback is silent.
- Tests: `tests/host/theme_fonts_tests.blood` (6 tests) — passed in final 26/26 run. Covered: SFNT signatures and
  sizes for all three faces, OFL text and fixture README; face descriptors/distinct
  slots/weights/italic; exact token map light and dark and distinct foreground/
  background/surface/border; missing/partial fallback status and usable fallback
  layout; code/non-ASCII/focus at display scales 1.0 and 2.0; deterministic
  `theme-dark` scene tree with checked switch and code landmark.
- Negative cases: absent and partial font sets stay explicitly fallback; toggling
  switch on then off restores `Theme: Light` and unchecked semantic flags.
- Evidence: `target/blood-check/runs/lane-3955bda0a3e942b6b7e2a4c8354a4a07/target/blood-check/runs/host-tests/rendering-live.png`
  (91,228 bytes, PNG magic `89 50 4E 47`) from the live headless GPU test; tests assert
  PNG magic and 1024x720 pixel size. Isolated snapshot logs/compiler logs live beside
  each `verification.txt`.

## 00.04 — Rendering feasibility probe, capture, accessibility, lifecycle

- Observed: `rendering` scene parses the embedded answer/chart fixtures into:
  heading, paragraphs (inline links extracted to buttons `link-cite` -> `anvil-cite:1`
  and `link-external` -> `https://anvil.example.com/docs`), 3x3 table, Rust and
  TypeScript code cards, Mermaid source fallback, display and fenced equation source
  fallback, explicit parity labels, bar chart (3 bars) and line chart (2 series,
  5 points) with canvas polylines and accessible value rows, and a `Message composer`
  text field. No math typesetter or Mermaid rasterizer exists in this lane; both remain
  readable source fallback at frame 0 and after the delayed frame.
- Interaction: pointer and semantic `Activate` both update `Last link:` to the exact
  target; typing into the focused composer updates `Draft chars:` and survives a
  theme-toggle rebuild; toggling back keeps the draft. First frame reports
  `Delayed frame: pending`; one-shot 250 ms timer reports
  `Delayed frame: ready at 250 ms`; 249 ms is still pending; after firing
  `next_deadline_ns()` is `None` and `wants_frame()` is false.
- Capture: `--snap` opens `SurfaceMode.Headless { scale: .Scale1x }` (real D3D12 /
  DirectWrite host), renders with live text measurement and writes a real PNG via
  `Window.screenshot`; renderer open failure returns `2` and readback failure returns
  `3` without writing a fake image. `--tree` uses deterministic `ui.Scene` +
  `FakeShell` + `OutlineText` (no GPU) and writes JSON; `--settle` exits after
  settling; `--at <ms>` advances the deterministic clock before capture/tree;
  unknown/malformed flags return `64`.
- Tests: `tests/host/rendering_tests.blood` (6 tests), `tests/host/cli_tests.blood`
  (3 tests), `tests/host/live_smoke_tests.blood` (2 tests) — passed in final 26/26 run. Covered: reference fixture sync and
  block parse counts/links/table/code/math; chart spec parse; scene tree labels/roles/
  bounds/absence of `role: img`; both link forms; composer entry/retention/theme
  rebuild; delayed-frame timing and parity; CLI positive/negative matrix; real
  headless D3D12 PNG readback with OpenMono registration; real hidden Standard window
  open/render/close.
- Evidence/limitations: live visible-window executable smoke (WM_CLOSE), visible
  startup latency, idle working set, text-only rebuild timing, binary size and
  packaging font asset inclusion are lead/release integration measurements because
  isolated host verification does not link an executable (`check`/`test` only).
  Deterministic first/delayed frames (pending at 249 ms, ready at 250 ms, no
  remaining deadline), text-only rebuilds and clean hidden-window close are asserted
  in the executed 26 tests. Math and Mermaid parity is explicit source fallback, not
  typeset/diagram parity; charts are host-lane bar/line visuals, not the Phase 08
  artifact view. A future rich-lane rebuild of this scene must keep the same parity
  disclosure until native math/diagram support exists.

## Integration calls for the lead

- Wire `anvil.main.main` to the host entry:
  `provide { ui.WindowHost, std.sys.Host } { anvil.host.run() }` (or declare matching
  `needs { std.sys.Env, std.sys.Fs, std.sys.Stdio, ui.WindowHost }`). The host entry
  has that exact needs row; the current kernel shell does not call it yet.
- Include `apps/desktop-blood/fixtures/host/fonts/` (`*.ttf` + `OFL.txt`) in the
  packaged working directory (or update `resolve_font_path` in `fonts.blood` if a
  different resource root is chosen). Current resolution checks
  `fixtures/host/fonts/<file>` then `apps/desktop-blood/fixtures/host/fonts/<file>`.
- Available CLI for the built executable: no flags = live normal shell (default
  `empty` light); `--scene <empty|theme-dark|rendering>` alone = live scene;
  any of `--snap`, `--tree`, `--settle` = headless deterministic mode and exit;
  `--at <ms>` requires headless output/settle. Unknown flags (including future
  runtime-owned flags) are refused until the lead defines argument handoff.
- No contract revision was made in lane; `src/contracts`, kernel, package root/lock,
  scripts and status ledger were not edited.
