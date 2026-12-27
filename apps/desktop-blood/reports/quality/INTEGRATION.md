# Quality lane integration requests (11.01 / 11.02)

The quality lane owns only `apps/desktop-blood/{src,fixtures,tests,reports}/quality/`.
The following typed integration points are needed from the lead/host before final
measurements can replace the isolated fixture/harness evidence. All harness scripts
fail closed with exit `2` (blocked) when an integration point is absent; they never
fabricate a pass.

## 1. Deterministic scenes

The lead/host scene registry must expose:

- `long-chat` — consumes the mixed 1,000-turn fixture semantics from
  `fixtures/quality/long_chat_1000.txt` (thread id `thread-quality-long`, 12 variants,
  1,000 sequential saved turns plus the live streaming tail `turn-quality-live` /
  `item-quality-live` and the 120-chunk burst). No network, no persistence, fixed
  clock, synthetic catalog, zero active requests/workers when settled.
- `accessibility` — deterministic saved answer with validated `[1]` citation and
  source drawer controls (`Close sources`, `Open source 1`), inert HTML artifact
  with `Export .html`, live turn awaiting approval (`Approve`, `Deny`,
  `Always allow in thread`), enabled composer draft (`Message composer`), running
  state exposing `Stop generating`, and visible state text (`Approval required`,
  `Selected`, `Running`). No network or disk writes.
- `rendering` and `empty` — already required by host; used by the visual matrix.

`anvil.quality.parse_fixture` / `turn_at` / `burst_deltas` in `src/quality/fixture.blood`
are available to map fixture content into `anvil.contracts` snapshot/turn records.

## 2. CLI flags for capture and benchmark harnesses

The existing host contract (`--scene`, `--snap`, `--tree`, `--settle`, `--at`) needs
three deterministic overrides for the visual matrix and benchmark matrix:

```
--theme light|dark
--size <width>x<height>      # logical window size, e.g. 1024x720, 720x640, 480x720
--scale <percent>            # 100 or 120 text scale, default 100
```

`visual_regression.ps1` invokes each case as:

```
anvil-blood.exe --scene <scene> --theme <theme> --size <width>x<height> --scale <n> --at 0 --snap <png> --tree <json> [--settle]
```

`performance.ps1` uses the same scene/theme/size/scale flags for live launch and
`--settle --snap --tree` for each repeated render/settle sample. If the host chooses
different flag spellings, report them so the scripts can be adjusted in this lane.
`--tree` should remain a deterministic semantic tree (roles, labels, accessible
names, bounds) so tree snapshots can be diffed alongside pixels.

## 3. Live UI Automation names and roles

`uia_audit.ps1` asserts the live Windows UIA tree against
`fixtures/quality/uia_expectations.txt`. Elements need non-empty accessible names
matching these fragments (case-sensitive `Contains`), be enabled/onscreen, expose
`InvokePattern` when marked invokable, and expose `IsKeyboardFocusable` where marked
focusable:

- `accessibility`: `Approve`, `Deny`, `Export .html`, `Close sources`, `Open source 1`,
  `Message composer`, `Stop generating`.
- `long-chat`: `Turn 1000`, `Copy answer`, `Message composer`.

The audit also fails when any visible focusable element has an empty accessible name.
A screen-reader manual run still requires an operator; `manual_evidence.ps1` leaves
all 12 checklist items unverified until an operator records evidence with operator,
date and evidence reference.

## 4. Frame/idle telemetry (optional enhancement)

`performance.ps1` measures first handle, first UI Automation tree, first expected
interactive element, working set, idle CPU and UIA-observed scroll/input latency.
True presented-frame and per-frame p50/p95/missed-frame counters require either:

- host `--metrics <json>` support emitting `presented_frames`, `frame_ms` samples,
  `app_driven_idle_frames`, and `dropped_stream_chars` for a settled scene; or
- an integrated headless test entry that runs the long-chat scene frame loop and
  records those counters via the runtime clock.

Until that lands, the performance report labels the UIA-observed metrics with their
polling overhead and marks presented-frame/idle-frame counters as unmeasured.

## 5. No shared-file edits by quality

Quality has not changed `package.blood`, `package.lock`, kernel composition, scene
registry, host, STATUS or any other lane. Registration of scenes and CLI flags is a
lead/host change.
