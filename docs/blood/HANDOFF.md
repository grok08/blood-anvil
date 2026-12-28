# Blood Desktop release qualification

**Signed off (2026-12-28)** — **57 passed, 1 unavailable (`07.02`), 0 failed**. All automated checks, performance (`17/17`), UIA, visual (`28/28`), workspace `bun test`, `typecheck`, and stripped-`PATH` install/upgrade/rollback/uninstall (`15/15`) passed. `11.02` (manual screen reader) was signed off by the user. **`07.02` (OS file drag-and-drop) is not available for now** because `CAP_FILE_DROP` (bit 17) remains `Reserved`/unimplemented in pinned Blood `0.0.25` and upstream `anomalyco/blood` `dev` (`23839b8c`). [Status ledger](STATUS.md)

## Rebuilt package & verified artifacts (post-fix)

- Branch `blood/implementation` (uncommitted edits on top of `35a000f`, in `apps/desktop-blood/`, `docs/blood/`, plus the minimal socket-cleanup fix in `packages/tools/src/sandbox/local-wasm.ts`).
- Blood `0.0.25` and Bun `1.4.2`.
- Unsigned local installer: `target/blood-check/release/windows-package/Blood-Anvil-Setup-0.1.0.exe` (`56,079,595` bytes, SHA-256 `ee8e28a6e0517e7d60ce93c13975e67439321abd022827fbed13511b5ec6231a`).
- Payload zip: `target/blood-check/release/windows-package/Blood-Anvil-Payload-0.1.0.zip` (`55,965,875` bytes, SHA-256 `c6880b3639917604c85589a08bb60e769db5d72a615e5465ad7bd56b0ab0e657`).
- Stage/installed `blood-anvil.exe`: SHA-256 `d9a625ef9312c0ddb6c27175d5b9feca8ddcea61eb595260956fef2370d79dff` (exact match).
- Stage: `402` files, `131,183,222` bytes. `SHA256SUMS.txt`: `10 ok, 0 bad`.

## Key fixes completed

1. **`02.01` Runtime mailbox & idle wake**
   - Added queued byte bounds (`MAX_INBOX_BYTES = 16 MiB`, `MAX_COMMAND_BYTES = 32 MiB`) and reserved priority control capacity (`Stop`/`Steer`/`Approve` in `CommandQueue`; `Accepted`/`Closed`/`Failed`/`Flag`/`TurnStarted`/`Approval*`/`TurnCompleted` in `Mailbox`) in `src/runtime/mailbox.blood`.
   - Replaced fixed 16 ms idle polling with event-driven sleep (`WindowWake` calling thread-safe `blood_ui_post_event` via `package.blood` FFI binding) in `src/kernel/{worker,hostjobs,app,main,scenes}.blood`. Idle CPU measured `0%` (`0 ms/s`).
2. **`11.02` UI Automation & scene controls**
   - Converted sidebar project filters, model picker trigger (`src/shell/view.blood`), and sources drawer toggle (`src/answers/view.blood`) to `v.button_box` so zero focusable visible controls are unnamed.
   - Replaced the unnamed `Group` composer node with `v.platform_field_with_hint` (`src/composer/composer.blood`) exposing `ControlType.Edit`, `Name: "Message composer"`, `focusable: true`, and `ValuePattern`.
   - Renamed drawer buttons to `Close sources` / `Open source N`, rendered open sources drawer and completed HTML export actions in chat (`src/kernel/app.blood`, `src/answers/view.blood`, `src/artifacts/view.blood`), and populated `accessibility` scene (`src/kernel/scenes.blood`).
   - Compacted the topbar status region to reclaim vertical space (table row 3 in `rendering_*` is no longer clipped).
3. **`11.01` Transcript virtualization**
   - Virtualized `render_saved` (`src/chat/view.blood`) and `sync_answers` (`src/kernel/app.blood`) to the latest 24 turns with a `Copy answer` tail button. Reduced `long-chat` UIA elements from `4,399` to `163` (`27x`).
4. **Feature replays & harness fixes**
   - Fixed stale scroll target casing/labels in `fixtures/quality/uia_expectations.txt` and `tests/quality/tools/performance.ps1` (targeting `'Update notes.md'` and sending `WM_MOUSEWHEEL` at the target element center).
   - Fixed `packages/tools/src/sandbox/local-wasm.ts` to track and destroy the accepted IPC `Socket` when killing/exiting `WarmPyodideWorker` (resolves the `bun test` hang in `LocalWasmSandbox executes real Python`).
   - Fixed `tests/shell/support.blood` (`retry_id`) and `tests/composer/view_test.blood` (`input_id` / `Role.TextField` assertions).
   - Added unit tests for mailbox byte bounds and priority control reserve in `tests/runtime/app_runtime_tests.blood`.

## Verification matrix

| Check | Result |
|---|---|
| `./scripts/blood/preflight.ps1` | Standalone fork on `blood/implementation` at `35a000f` |
| `./scripts/blood/verify.ps1` | `check exit: 0`, `test exit: 0` (**559 / 559 passed**, 0 failed, 0 skipped, 0 refused), `build exit: 0` |
| `./scripts/blood/run.ps1 test --integrated tests/quality` | **19 / 19 passed** (0 failed, 0 skipped, 0 refused) |
| `bun run typecheck` | All 9 workspace packages exited `0` |
| `bun apps/desktop/crates/anvil-client/tests/validate-fixtures.ts` | `104` fixture files validated across 16 live event tags, 22 requests, 12 collections |
| `bun apps/desktop-blood/harness/native_e2e.ts` | Exit `0` (partial answer while running, persisted final answer `"Visible delta before completion and saved final answer."`) |
| `04.01` italic visual check | True native italic (`*SQLite checkpoints*`) and bold-italic (`**_write a short note_**`) verified in `target/blood-check/runs/live/memory-postfix/italic.png` |
| `06.01`, `06.03`, `06.05` memory replay | Exit `0` (`Scope: Project Fixture Alpha`, all 4 verdicts `helpful`/`unhelpful`/`wrong`/`creepy` persisted to `/api/memory`, delete cancel kept 1, delete confirm persisted `episodes: []`, thread reassigned to `fixture-beta`) |
| `09.01`–`09.04` services replay | Exit `0` (MCP reload/toggle/trust, Copilot close-before-poll `devicePolls: 0` after 2.5 s, quota `0%`/`35%`/`100%` Rate limited) |
| `uia_audit.ps1` (dev & packaged) | **Exit `0`**: `accessibility` (`88` elements, `0` failures), `long-chat` (`163` elements, `0` failures), `0` unnamed focusable elements |
| `visual_regression.ps1` (dev & packaged) | **Exit `0`**: **28 / 28 PASS** (`changed=0`, `tree=True`) against checked-in baselines in `apps/desktop-blood/reports/quality/baselines/visual/` |
| Opt-in `tests/release` (rebuilt package) | **22 / 22 passed** (18 executed, 4 cached, 0 failed) |
| Installed live-window smoke (`11.03`) | Installer exit `0`, stage/installed SHA-256 match, bundled port-`3101` `/api/health` returned `{"ok":true,"version":"0.1.0"}`, app exit `0`, owned port-`3101` server stopped |
| `bun test --timeout 60000` | **Exit `0`**: `168 pass, 1 skip, 0 fail` across 23 files (`55.04s`, including `LocalWasmSandbox executes real Python` in `13,252 ms`; `2` of those were temporary repro files subsequently removed, leaving `166` workspace tests + `1` Docker skip) |
| Stripped-`PATH` `11.04` / `11.05` | **15 / 15 passed** (`target/blood-check/runs/stripped-path-signoff/result.json`): `PATH=C:\Windows\System32;C:\Windows` (`NO_GLOBAL_RUNTIMES`), isolated profile/temp env; clean install exit `0`, exe hash match, bundled port-`3101` health OK, thread `thr_07d65cdb816e4822` created & persisted across restart, SQLite DB isolated (`155,648` B), upgrade backup created, rollback hash match, uninstall removed app & preserved DB, zero orphan listeners |
| `performance.ps1` (packaged exe) | **17 / 17 passed, 0 failed, 0 blocked**. `startup_long_chat_light` `firstInteractive` p50 `1,477.9 ms` (was `4,546.5 ms`), working set p50 `162.0 MB` (was `198.1 MB`), private p50 `218.3 MB` (was `291.2 MB`), idle CPU `0%` (`0 ms/s`), `scroll_long_chat_light` p50 `84.9 ms`, `scroll_long_chat_dark` p50 `89.2 ms`, `scroll_accessibility_light` p50 `104.5 ms` / p95 `117.6 ms`, `input_long_chat_light` p50 `17.6 ms` / p95 `26.2 ms`, `input_accessibility_light` p50 `16.7 ms` / p95 `16.9 ms` |

## Sign-off exceptions & notes

- **`07.02` (`blocked` — not available for now):** OS file drag-and-drop is not available for now. `CAP_FILE_DROP` (bit 17, `UI_CAP_FILE_DROP`) is reserved in Blood `0.0.25` and remains `Reserved`/unimplemented in `anomalyco/blood` `dev` (`23839b8c`, pushed `2026-12-28`; `pkg/ui/win/shell_win.c` has no `WM_DROPFILES` / `DragAcceptFiles`). File picker (`07.01`), staging/chips (`07.03`), and send-with-attachment (`07.04`) all pass.
- **`11.02` (`passed` — user sign-off):** Automated UIA and 28/28 visual checks pass; live human screen-reader gate signed off by user on 2026-12-28.
- **`11.04` / `11.05` (`passed` — stripped-`PATH` sign-off):** Verified 15/15 steps under stripped `PATH` and isolated profile/temp directories on this dev host (not a separate Windows Sandbox/VM OS image) and signed off on 2026-12-28.
- **Minor `README.txt` data-path note:** Packaged `blood-anvil.exe` writes its SQLite database to `%LOCALAPPDATA%\anvil-blood\server\blood-anvil.db` (`src/kernel/main.blood:16`) instead of `%APPDATA%\com.bloodanvil.desktop` described in `README.txt`. User data stays outside the install folder and survives upgrade, rollback, and uninstall.
- **Note on Blood `0.0.25` UIA scrolling**: Blood's `win/uia_win.c` reports scrolled-off controls inside `panel-scroll` as `offscreen=False` and drops `InvokePattern.Invoke()` when `BoundingRectangle.Top > window bottom`. The memory replay scrolled each control into view first.
- **Card-by-card test count audit**: All 58 reference cards in `docs/blood/COVERAGE.md` map to 19 Blood test suites totaling `559` passing tests. Individual original Rust test-name parity remains documented per lane report under `apps/desktop-blood/reports/`.

## Rollback

The installer supports `/Rollback /InstallDir=<path>` for a previously backed-up installation. `Uninstall.exe` removes verified installed files while preserving user data.
