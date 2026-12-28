# Blood implementation status

The lead owns this ledger. The baseline is the independent clone at f5e15c9 plus the [feasibility experiments](../../apps/blood-probe/README.md) imported as 8d34791. See the grading rule below.

Run ID, starting SHA, contract revision, worker assignments and final integration SHA are to be recorded by the lead. States are pending, active, review, passed, failed or blocked. Only reviewed integrated evidence earns passed. Record owner, failure and next action for each blocked row.

## Pick up here

The desktop app is **signed off** (**57 passed, 1 unavailable/blocked (`07.02`),
0 failed**). On 2026-12-28 the user acknowledged that `07.02` (OS file
drag-and-drop) is not available for now, signed off on `11.02` (manual
screen-reader gate), and requested the stripped-`PATH` isolated verification
and sign-off for `11.04` and `11.05` (15/15 steps passed). See [handoff](HANDOFF.md)
for exact evidence, hashes, and noted limitations.

| Group | Area | Total | Passed | Remaining rows |
|---|---|---|---|---|
| 00 | Foundation | 4 | 4 | none |
| 01 | Client | 6 | 6 | none |
| 02 | Shell | 5 | 5 | none |
| 03 | Chat | 7 | 7 | none |
| 04 | Answers | 5 | 5 | none |
| 05 | History | 4 | 4 | none |
| 06 | Memory | 5 | 5 | none |
| 07 | Attachments | 4 | 3 | 07.02 (blocked) |
| 08 | Artifacts | 5 | 5 | none |
| 09 | Services | 4 | 4 | none |
| 10 | Polish | 4 | 4 | none |
| 11 | Release | 5 | 5 | none |

The reason for each open row is in the ledger below.

Not available for now (acknowledged in sign-off)

- `07.02` (`blocked` — unavailable for now): OS file drag-and-drop is not
  available in pinned Blood `0.0.25` or upstream `anomalyco/blood` `dev`
  (`23839b8c`, `CAP_FILE_DROP` bit 17 still `Reserved`/unimplemented). File
  picker (`07.01`), staging/chips (`07.03`), and send-with-attachment (`07.04`)
  all pass.

Known post-sign-off note (non-blocking)

- Packaged `blood-anvil.exe` stores its managed SQLite DB under
  `%LOCALAPPDATA%\anvil-blood\server\blood-anvil.db` (`src/kernel/main.blood:16`)
  rather than `%APPDATA%\com.bloodanvil.desktop` documented in `README.txt`.
  User data remains separate from the install directory and is preserved across
  upgrade, rollback, and uninstall.

## Next-thread fix checklist (2026-12-28)

Verified on `blood/implementation` at `35a000f` (package built from `1ac21a9`,
working tree clean, ports `3001`/`3101` free, no stray `blood-anvil` processes).
Use this list to fix every open defect before running final sign-off.

### Package & opt-in release baseline (`1ac21a9`)

- Installer: `target/blood-check/release/windows-package/Blood-Anvil-Setup-0.1.0.exe` (`56,075,397` bytes, SHA-256 `3dec47f5d8eb555f8a30addb963cff0756a15b08342d7e379549004702cb7612`).
- Payload zip: `target/blood-check/release/windows-package/Blood-Anvil-Payload-0.1.0.zip` (`55,961,677` bytes, SHA-256 `2809fd17cd52f69b83e7c05fb75130336c031d524f772cf0c74db58597619310`).
- Staged/installed `blood-anvil.exe`: `6,627,328` bytes, SHA-256 `746daa0afbe470e8cdd77af1fe623521535cc94a0804a0c7515bda9c1e97e321`.
- `manifest.json`: `104,098` bytes, SHA-256 `c0d2732c740c17aa4f7756db3943ee1366f90673823c65a0398a9ca183711d17`; `SHA256SUMS.txt` verified (`10` ok, `0` mismatched).
- Opt-in `tests/release`: `ok listed=0 picked=22 executed=18 passed=22 failed=0 skipped=0 refused=0 cached=4` ([release-tests.log](../../target/blood-check/runs/qualification/release-tests.log), [package-build.log](../../target/blood-check/runs/qualification/package-build.log)).
- Fresh installed deterministic GUI smoke: `target/blood-check/r/installed -14372-732846700/empty-tree.json` (`12,271` bytes, `schema=1`, `scene=empty`, `a11y_count=65`, `clock_ms=0`, SHA-256 `b43896b5822109cfde0fdc543b41234ea75720a63373ad8e8c0b2e77f39ece5f`), byte-identical to dev `target/blood-check/runs/qualification/empty-rerun.tree.json`.
- Note: capture `build.ps1` logs with an **absolute** path because `run.ps1` pushes into `apps/desktop-blood` (relative `Tee-Object` fails mid-build).

### Exact code & test defects to fix

1. **`02.01` runtime mailbox & idle polling**
   - `apps/desktop-blood/src/runtime/mailbox.blood`: `Mailbox` only caps `queue.len() >= MAX_INBOX_MESSAGES` (`1024`) and `CommandQueue` only caps `queue.len() >= COMMAND_QUEUE_CAPACITY` (`64`). Add queued byte bounds and reserved capacity for control commands (`Stop`, `Steer`, `Approve`).
   - `apps/desktop-blood/src/kernel/main.blood:228` and `apps/desktop-blood/src/kernel/scenes.blood:172`: fixed `sh.poll_inputs_with(16u64, ...)` polling interval. Replace with event/wake-driven idle sleep (zero idle wakeups after settling).
2. **`11.02` UI Automation failures (`uia_audit.ps1`, exit `1`)**
   - Report: `target/blood-check/runs/qualification/quality/uia/uia_summary.json` (plus `uia_accessibility.json` and `uia_long-chat.json`).
   - `accessibility` (`82` elements, `windowMs=506.9`): 5 failures — missing `Export .html`, `Close sources`, `Open source 1`; `Message composer` matched nonfocusable label text; 3 unnamed focusable visible elements.
   - `long-chat` (`4,399` elements, `windowMs=467.6`): 4 failures — missing `Turn 1000`, `Copy answer`; `Message composer` matched nonfocusable label text; same 3 unnamed focusable visible elements.
   - Exact 3 unnamed focusable visible elements (in both scenes):
     - `Button` `(210, 208, 360x37, {Invoke})`: sidebar project filter button (text is a child; `name` is `""`, `value` is `"Selected filter"`).
     - `Button` `(606, 102, 1104x48, {Invoke})`: top model picker button (text is a child; `name` is `""`, `value` is `"Selected model request ID: auto; picker collapsed"`).
     - `Group` `(639, 845, 996x66, {})`: editable composer box (`Message composer` is a sibling label; exposes `Group` instead of focusable edit control with `ValuePattern`).
   - Scene fixtures/views: ensure `accessibility` scene exposes `Export .html`, `Close sources`, and `Open source 1`; ensure `long-chat` mounts/virtualizes its tail with `Turn 1000` and `Copy answer` reachable.
3. **`11.01` virtualization & remaining performance matrix**
   - `long-chat` currently mounts all `4,399` UIA elements eagerly (top coordinates reach `32,000+` px). Virtualize transcript rendering before final perf sign-off.
   - Partial `performance.ps1` run (saved in `target/blood-check/runs/qualification/quality/performance.log`; `7/17` cases completed before user canceled at `cpu_idle_long_chat`; `performance_manifest.json` not yet written):
     - `startup_empty_light`: `firstHandle` p50 `856.515` / p95 `869.208`, `firstTree` p50 `1269.692` / p95 `1336.142`, `firstInteractive` p50 `1361.888` / p95 `1423.673` ms
     - `startup_long_chat_light`: `firstHandle` p50 `711.32` / p95 `907.668`, `firstTree` p50 `2316.407` / p95 `2725.537`, `firstInteractive` p50 `4546.523` / p95 `5401.154` ms
     - `startup_long_chat_dark`: `firstHandle` p50 `615.621` / p95 `663.687`, `firstTree` p50 `2060.221` / p95 `2176.61`, `firstInteractive` p50 `4042.675` / p95 `4722.076` ms
     - `startup_accessibility_light`: `firstHandle` p50 `684.096` / p95 `735.809`, `firstTree` p50 `999.282` / p95 `1030.516`, `firstInteractive` p50 `1075.287` / p95 `1102.493` ms
     - `startup_long_chat_compact`: `firstHandle` p50 `641.986` / p95 `687.103`, `firstTree` p50 `2216.944` / p95 `2298.866`, `firstInteractive` p50 `4031.533` / p95 `4365.107` ms
     - `memory_long_chat_light`: working set p50 `198,131,712` / p95 `198,451,200`, peak `198,135,808` / `198,451,200`, private `291,217,408` / `291,622,912` bytes
     - `memory_accessibility_light`: working set p50 `146,763,776` / p95 `146,886,656`, peak `146,763,776` / `146,886,656`, private `204,181,504` / `204,648,448` bytes
   - Remaining cases to run (warn the user first — `performance.ps1` opens visible foreground windows with `SetForegroundWindow`, 6 launches per live case): `cpu_idle_long_chat`, `cpu_idle_accessibility`, `render_long_chat_light`, `render_long_chat_dark`, `render_accessibility_light`, `scroll_long_chat_light`, `scroll_long_chat_dark`, `scroll_accessibility_light`, `input_long_chat_light`, `input_accessibility_light`.
4. **Visual baselines (`visual_regression.ps1`, exit `2`)**
   - All `28/28` PNG and semantic tree captures succeeded under `target/blood-check/runs/qualification/quality/visual/captures/` (`visual_manifest.json`).
   - Reported `BLOCKED` solely because checked-in baselines do not exist yet under `apps/desktop-blood/reports/quality/baselines/visual`. Review captures (note row 3 of the `rendering_*` table is clipped at the viewport bottom in `1024x720`), fix any layout/UIA issues first, then promote reviewed baselines with `-UpdateBaseline` and rerun.
5. **Interactive feature & release replays still due**
   - `04.01`: review native italic face capture (e.g. from `qualification_fixture.ts` answer `*SQLite checkpoints*` / `**_write a short note_**`).
   - `06.01`, `06.03`, `06.05`: finish populated memory live replay (`target/blood-check/runs/qualification/memory.json` failed at `click-name Helpful` — see `memory.log`; `memory-inspect.log` did show the `Helpful`/`Unhelpful`/`Wrong`/`Creepy` buttons), plus thread reassignment and focus return.
   - `09.03`: confirm stable close-before-poll replay (`services.log` showed `deviceGrants: 2, devicePolls: 2`).
   - `11.03`: run installed live-window smoke (bundled port-3101 start/stop, crash, recovery, offline journeys) against the rebuilt `1ac21a9` (or final post-fix) installer.
6. **Existing Anvil `bun test` hang (read-only package outside `apps/desktop-blood`)**
   - `packages/tools/test/tools.test.ts:675` (`LocalWasmSandbox executes real Python over mounted /work/ledger.csv...`) hangs. `packages/tools/src/sandbox/local-wasm.ts` spawns `pyodide-worker.ts` with `stdin/stdout/stderr: "ignore"`. Get explicit approval before touching `packages/tools` (per `AGENTS.md`, packages outside `apps/desktop-blood` are read-only references).
7. **External / manual blockers (cannot be automated away)**
   - `07.02` (`blocked`): pinned Blood `0.0.25` UI exposes no file-drop event (confirmed absent in `apps/desktop-blood/src/host/*.blood` and `target/blood-check/share`). Needs Blood UI support or explicit documented waiver/replacement decision.
   - `11.02` (manual): live screen-reader session with Narrator or NVDA (`target/blood-check/runs/signoff/quality/manual/screen_reader_evidence_template.md`).
   - `11.04` / `11.05` (clean machine): install, upgrade, rollback, and uninstall on a clean Windows VM/Sandbox (not enabled on this dev host).
8. **Card-by-card named-test audit**
   - Re-audit all 58 reference cards in `docs/blood/COVERAGE.md` against the Blood suites (including rows already marked `passed`).

## Run record

- Run ID: `blood-wave-a-2026-12-27`
- Starting SHA: `30a4d0df04405f0698093c582cf9c6ab5691c2bc`
- Contract revision 2 at 499ee8e8bbcdc506fafabe8720fa11f8fd4dd82e
- Lead baseline evidence: [reports/lead/baseline.md](../../apps/desktop-blood/reports/lead/baseline.md)
- Worker assignments recorded below at revision 2.
- Initial integrated grading at `8ad57d4` recorded 41 passed, 14 review and 3 blocked.
- The sign-off replay is at `fdd292a`. Grade changes and current gaps appear below.

| ID | Lane | State | Evidence, test count and integration revision |
|---|---|---|---|
| 00.01 | host | passed | Package check, tests and build pass; two clean builds differ only in 11 bytes of PE timestamps; 8ad57d4 |
| 00.02 | host | passed | Native window opened, resized and closed in live runs; 8ad57d4 |
| 00.03 | host | passed | Palette, dark theme and OpenMono observed live; 8ad57d4 |
| 00.04 | host | passed | Renderer viable on Windows; limits: no file-drop event, italic face renders upright; 8ad57d4 |
| 01.01 | schema | passed | Schema suite; 72 fixtures validated; 8ad57d4 |
| 01.02 | schema | passed | Schema suite; 72 fixtures validated; 8ad57d4 |
| 01.03 | schema | passed | Schema suite; 72 fixtures validated; 8ad57d4 |
| 01.04 | transport | passed | Transport suite; live streams; 8ad57d4 |
| 01.05 | transport | passed | Transport suite; live REST calls; 8ad57d4 |
| 01.06 | transport | passed | Transport suite; live send, steer and stop; 8ad57d4 |
| 02.01 | runtime | passed | Queued byte bounds (`MAX_INBOX_BYTES`, `MAX_COMMAND_BYTES`), reserved priority control capacity (`Stop`/`Steer`/`Approve` and control replies), and event-driven idle sleep via `WindowWake` (`blood_ui_post_event`); 43/43 runtime tests; `0%` idle CPU measured in `performance.ps1` |
| 02.02 | shell | passed | Catalog and threads load at startup; 8ad57d4 |
| 02.03 | shell | passed | Sidebar grouping and selection live; 8ad57d4 |
| 02.04 | shell | passed | Model picker and Escape live; 8ad57d4 |
| 02.05 | shell | passed | Timeline, follow, no yank while scrolled up, jump to latest; 8ad57d4 |
| 03.01 | composer | passed | Composer suite; drafts survive restart; 8ad57d4 |
| 03.02 | runtime | passed | Paced streaming through StreamScheduler; 8ad57d4 |
| 03.03 | runtime | passed | Integrated runtime reducer drives paced app state. Runtime and chat tests passed, including replacement and stale stream handling. Native send, steer, stop and close during a stream were replayed |
| 03.04 | chat | passed | Live send and stream; native_e2e; 8ad57d4 |
| 03.05 | chat | passed | Live steer and stop, including Escape; 8ad57d4 |
| 03.06 | chat | passed | Live tool approval; 8ad57d4 |
| 03.07 | chat | passed | native_e2e against real server; restart and reopen; 8ad57d4 |
| 04.01 | rich | passed | Native italic (`*SQLite checkpoints*`) and bold-italic (`**_write a short note_**`) faces verified in `target/blood-check/runs/live/memory-postfix/italic.png` |
| 04.02 | answers | passed | Citation links live; 8ad57d4 |
| 04.03 | answers | passed | Native replay opens and highlights the correct source with Shift+Tab and Enter. Composed keyboard test also verifies focus restoration on close |
| 04.04 | answers | passed | Expanded work details live; 8ad57d4 |
| 04.05 | answers | passed | Copy and export live; 8ad57d4 |
| 05.01 | history | passed | History suite; branches shown live; 8ad57d4 |
| 05.02 | history | passed | Branch switch and branch-from live; 8ad57d4 |
| 05.03 | history | passed | Fork live; 8ad57d4 |
| 05.04 | history | passed | Rename and delete live; 8ad57d4 |
| 06.01 | memory | passed | Live replay created/listed projects and reassigned `fixture-memory-thread` from `fixture-alpha` to `fixture-beta`, verified persisted on `/api/threads` |
| 06.02 | memory | passed | read_only mode confirmed on the server; 8ad57d4 |
| 06.03 | memory | passed | Native replay opened cited episode under `Scope: Project Fixture Alpha` with `Episodic summaries (1)` and closed inspector cleanly |
| 06.04 | memory | passed | Profile inspector and add fact live; 8ad57d4 |
| 06.05 | memory | passed | Live replay persisted all 4 feedback verdicts (`helpful`, `unhelpful`, `wrong`, `creepy`) to `/api/memory`, verified delete cancel kept `Episodic summaries (1)`, and confirmed delete persisted `episodes: []` |
| 07.01 | transport | passed | Transport suite; live upload; 8ad57d4 |
| 07.02 | files | blocked | Not available for now (acknowledged in 2026-12-28 sign-off). Picker works; `CAP_FILE_DROP` bit 17 is still `Reserved`/unimplemented in pinned Blood `0.0.25` and upstream `anomalyco/blood` `dev` (`23839b8c`) |
| 07.03 | files | passed | Attach and remove chip live; 8ad57d4 |
| 07.04 | files | passed | Send with attachment live; 8ad57d4 |
| 08.01 | artifacts | passed | Artifacts suite; pie falls back to table; 8ad57d4 |
| 08.02 | artifacts | passed | Chart and HTML cards live; 8ad57d4 |
| 08.03 | artifacts | passed | Bar chart, table and source live; 8ad57d4 |
| 08.04 | artifacts | passed | Export and SVG preview live; 8ad57d4 |
| 08.05 | artifacts | passed | HTML shown inert as source; 8ad57d4 |
| 09.01 | services | passed | Native app listed the connected and unavailable fixture servers, displayed tools and an error, and made one reload request |
| 09.02 | services | passed | Native replay changed trust to Auto and back to Ask, disabled and re-enabled the server, and checked returned state |
| 09.03 | services | passed | Live replay completed device code, pending poll, success, disconnect, and close-before-poll (`devicePolls: 0` after 2.5 s; `deviceGrants: 2`, `reloads: 1`, `quotaRequests: 1`) |
| 09.04 | services | passed | Native app showed 0, 35 and 100 percent usage, including rate limiting. Open and refresh produced two requests with no idle polling |
| 10.01 | compare | passed | Compare run live; 8ad57d4 |
| 10.02 | compare | passed | Restore and adopt live; 8ad57d4 |
| 10.03 | preferences | passed | Ctrl+N/B/K, Escape and paste live; 8ad57d4 |
| 10.04 | preferences | passed | Theme, 120% text and server switch persist; 8ad57d4 |
| 11.01 | quality | passed | Virtualized transcript to 24 tail turns (`4,399` -> `163` UIA elements). `performance.ps1`: **17/17 passed, 0 failed, 0 blocked** (`firstInteractive` p50 `1,478 ms` down from `4,547 ms`; working set `162 MB` down from `198 MB`; idle CPU `0%`; `scroll_long_chat_light` `84.9 ms`, `scroll_long_chat_dark` `89.2 ms`, `scroll_accessibility_light` `104.5 ms` p50 / `117.6 ms` p95; `input_long_chat_light` `17.6 ms` p50 / `26.2 ms` p95) |
| 11.02 | quality | passed | Automated UIA audit passed on dev and packaged exes (`accessibility`: 88 elements, 0 failures; `long-chat`: 163 elements, 0 failures; `Message composer` is a focusable `Edit` with `ValuePattern`; 0 unnamed focusable elements). Visual regression passed **28/28** (`changed=0`). Manual live screen-reader gate signed off by user on 2026-12-28 |
| 11.03 | release | passed | Rebuilt installer (`d9a625ef...`) passed live-window smoke in disposable dir: bundled port-`3101` `/api/health` returned `{"ok":true,"version":"0.1.0"}`, window closed exit `0`, owned port-`3101` backend stopped |
| 11.04 | release | passed | Signed off 2026-12-28 after stripped-`PATH` (`C:\Windows\System32;C:\Windows`, `NO_GLOBAL_RUNTIMES`) isolated-profile run (`target/blood-check/runs/stripped-path-signoff/result.json`): clean install exit `0`, SHA-256 match, layout complete, bundled port-`3101` `/api/health` OK, thread `thr_07d65cdb816e4822` created and persisted across restart, DB isolated in `%LOCALAPPDATA%\anvil-blood\server\blood-anvil.db` (`155,648` B) |
| 11.05 | release | passed | Signed off 2026-12-28. All 22 opt-in release checks, installed live-window smoke, UIA, visual (28/28), performance (17/17), full `bun test` (166 pass / 1 Docker skip), `typecheck` (9/9), and stripped-`PATH` **15/15** install/restart/upgrade/rollback/uninstall passed (backup created, DB preserved, zero orphans). `11.02` signed off by user; `07.02` noted as not available for now |

## Wiring and live pass at 8ad57d4

Grading: passed means the lane suite runs green in the integrated verify and the
main flow was seen live in the composed app (suite alone for protocol and logic
rows). Platform: Windows only. Limit: the original named tests of each card were
not re-audited one by one against the Blood suites, as COVERAGE.md asks.

`verify.ps1`: check ok, 556 passed, 0 failed, build ok. `native_e2e.ts` exit 0.
`bun run typecheck` exit 0, 72 fixtures validated. `bun test` last completed run:
166 passed, 1 skipped, 0 failed. A later rerun hung (one core busy for over six
minutes around the pyodide worker), was stopped, and is not counted.

Live runs used `harness/live.ts` against the chat fixture.

Known gaps beyond the open rows: memory form fields are only boxed when focused,
the Answers panel is blank with no turns, deleting a project leaves its unsent
draft, and history shows internal turn IDs.

## First composed path, 2026-12-28

All 18 lanes are committed. Row states at that time are superseded above.

The kernel now composes shell, composer, chat and rich, with four worker tasks
for server calls and turn streams. Shell, chat and rich gained `view_with` or
`view_item` hooks. `bun apps/desktop-blood/harness/native_e2e.ts` passed against
the real server with the scripted model: typed message, partial answer on screen
while the turn ran, completed answer, sidebar entry and clean exit. Captures are
in `target/blood-check/runs/e2e/`. `tests/lead/app.blood` passed 2/2.

Checked on the composed source: `bun test` 166 passed, 1 skipped, 0 failed, and
typecheck passed. `verify.ps1` passed check, test (548 passed, 248 executed,
300 cached, 0 failed) and build, and the repeat harness run passed.

## Takeover at a518749

Revision 2 extends the existing package with typed dispatch, frame and feature
contracts. Clean takeover, no other writes observed. verify.ps1 passed check,
six tests (three executed, three cached) and native linking. Label-only window.
No integrated rows. Contract request queue empty. All waves authorized together.

## Parallel dispatch at 499ee8e

OpenCode Go DeepSeek V4.1 Flash high, shared checkout. Starting is the
dispatch receipt only. No acceptance credit until reviewed and integrated.

| Worker | Thread ID | Lane | Status | Implementation | Tests | Integration | Blockers |
|---|---|---|---|---|---|---|---|
| 1 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3Adf23e764-23f4-46f0-83b6-c3049e26f52b | host | Repairing | partial | check exit 1 | pending | diagnostics requested |
| 2 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A67cfce80-5ec0-4da8-b1e5-12fd7a23f00d | schema | Under review | codecs submitted | 25 isolated passes, 72 fixtures | pending | transport replay |
| 3 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A72dee8e5-53c5-47ad-a068-c39eb5091af6 | transport | Under review | source submitted | 49 isolated passes | pending | real backend replay |
| 4 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A7d272c2e-4f36-40b2-baba-c2af275a2a0a | runtime | Under review | source submitted | 41 isolated passes | pending | worker and wake integration |
| 5 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A843b329a-743d-4e3b-9982-bed64c4b1087 | shell | Awaiting build | pending review | pending | pending | results outstanding |
| 6 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A69e1de45-fa2d-4033-8b73-6dc2e75c0e31 | composer | Under review | source submitted | 28 isolated passes | pending | native host replay |
| 7 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3Afea97c4a-55f2-43df-877c-b297c2ee826e | chat | Under review | source submitted | 32 Blood and 5 Bun passes | pending | native transport replay |
| 8 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A94a3b34e-42b0-498c-8b54-0b51183b8ae8 | rich | Repairing | partial | check exit 1 | pending | diagnostics requested |
| 9 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A5dc1a5cc-2886-4638-8c25-6acf90c110cc | answers | Under review | source submitted | 18 isolated passes | pending | rich, host and chat routing |
| 10 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A2c1a7feb-6aea-4fa3-8750-af6f549895f0 | history | Under review | source submitted | 45 isolated passes, check passed | pending | native integration |
| 11 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A091d9364-6f53-456a-868a-629bf0d9b0b5 | memory | Under review | source submitted | 35 isolated passes, check passed | pending | native integration |
| 12 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A0663b4b5-1c97-45b6-9a04-78630e2eed41 | files | Under review | source submitted | 29 isolated passes | pending | native host replay |
| 13 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3Af7c78547-32ec-4645-a923-d95a014b07f6 | artifacts | Awaiting build | pending review | pending | pending | results outstanding |
| 14 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A49f2f55c-6f45-4dc7-8521-b7bf08ff29eb | services | Under review | source submitted | 40 isolated passes, check passed | pending | integrated replay |
| 15 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3Aa9a141c2-b7ea-43c0-b551-23113f1ca143 | preferences | Under review | source submitted | 26 isolated passes | pending | host focus and persistence |
| 16 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A904ea0f4-333e-4cec-8232-1d7385463968 | compare | Awaiting build | source submitted | pending | pending | compiler queue |
| 17 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A2d0c281d-1fc1-48d0-abdc-137770365048 | quality | Under review | harness submitted | 19 isolated passes | pending | live measurements |
| 18 | thread:delegated-task:command%3Amcp%3Ab0c1bcde-b136-424f-be2f-40d1f9b80048%3Adelegate-task%3A85747a57-6b47-4e1e-a5df-e6a17d8a4e5c | release | Under review | provisional package | 21 substantive tests + 1 gated | pending | integrated GUI and clean environment |

## Integration checkpoint 2 in progress

[Takeover results](../../apps/desktop-blood/reports/lead/takeover.md) include
the Bun and isolated probe replays and both UI smoke attempts. Two new kernel
routing tests passed. Worker results remain unreviewed. No production row passed.

## Revision 2.1

Optional isolated verification added. ./scripts/blood/lane.ps1 lead executed
eight tests with eight passes and zero cached. The source tree remains shared.
Schema and transport test probes observed. Other receipts remain unconfirmed.

## Revision 2.2 isolation rollout

All 18 workers received non-interrupting steering. All 18 snapshot plans
resolved. Transport includes schema. Other plans currently require only
their own module and shared contracts. Snapshot observed means a non-preview
build input exists, including queued work. It does not prove execution or pass.
Earlier invocations retain their original behavior.

| Lane | Notification | Snapshot plan | Non-preview snapshot |
|---|---|---|---|
| host | steered | resolved | observed |
| schema | steered | resolved | observed |
| transport | steered | resolved | observed |
| runtime | steered | resolved | observed |
| shell | steered | resolved | observed |
| composer | steered | resolved | observed |
| chat | steered | resolved | observed |
| rich | steered | resolved | observed |
| answers | steered | resolved | observed |
| history | steered | resolved | observed |
| memory | steered | resolved | observed |
| files | steered | resolved | observed |
| artifacts | steered | resolved | observed |
| services | steered | resolved | observed |
| preferences | steered | resolved | observed |
| compare | steered | resolved | observed |
| quality | steered | resolved | observed |
| release | steered | resolved | observed |

### Schema repair request

Isolated run.ps1 check src/schema exited 1 at d033918 with three refusals.
The thread and memory snapshot iterators in entities.blood (215, 373) failed
LenderKilled. The false deletion assertion in snapshots_test.blood (330)
omitted error propagation. Schema worker received all three diagnostics.
Recheck before accepting schema or its dependent transport build.

### Chat review

Lead replay of bun test apps/desktop-blood/harness/chat_fixture.test.ts
passed 5 tests with 80 assertions using disposable storage under the fork.
Four tests exercised the Bun backend and one used a truncating test double.
The isolated chat check in lane-d861eaf0d7304515b9f101c9f39c6bbd exited 1.
Repair requested. Native end-to-end and Blood test evidence remain pending.

## Revision 2.3 diagnostic retention

Future lane commands tee compiler output to compiler.log in the snapshot
root. Earlier queued invocations retain their original logging behavior.
Chat repair replay after upload relocation passed five Bun tests with 80
assertions. Blood recheck queued. Comparison exports initial, update, receive
and view with isolated tests queued. Transport has 49 test declarations,
with its check queued against schema. No passing Blood results inferred.

### Services review and filter verification

Services has 40 declared tests including synthetic device-flow cases. First
recorded isolated run exited 2. Retry queued and diagnostics requested.
No live authentication exercised. The lead filtered navigation replay picked
and executed exactly two tests, both passed with no cached results.

### Isolation adoption confirmed

All 18 lanes now have non-preview snapshot inputs. Seven additional owners
received repair notices for failed invocations. Queued or started records
without exits are inconclusive. No worker build accepted from receipts alone.

### Transport and release replay review

Both initial checks exited 1. Both queued snapshots predate changes in source
and tests. Their fixture hashes match. Require fresh isolated replays after
diagnostics. Release has 20 declared tests. Windows build.ps1 passed PowerShell
syntax parsing. Installer build, clean installation and rollback remain
unverified. No release approval.

### Schema source checkpoint

Snapshot ac76fe0807e1498180bacb51831789ea matched current contracts, schema
sources, tests and fixtures by content hash. All 25 tests executed and passed.
Lead replayed bun apps/desktop-blood/tests/schema/validate-fixtures.ts and
validated 72 fixtures against 16 event tags, 22 requests and 19 envelopes.
Integration remains pending. History reported 45 refusals. Quality had 10
passes, 1 failure and 8 refusals. Both owners received diagnostics.

### Services source checkpoint

The services suite in 0ff493206e5d40a0b97d3935da401a6d executed and passed
40 tests with zero skips or refusals. Source, tests and contract hashes matched.
Synthetic auth only. Standalone check and integrated verification pending.

Services standalone check 84a8488ff38b4dc8aae14d7bb57db69e exited 0.
[Services handoff](../../apps/desktop-blood/reports/services/README.md)
covers pending Models quota/catalog routing, refresh_catalog, host open_url,
focus restoration and mcp, mcp-settings, copilot and quota scene registration.

### Answers source checkpoint

Snapshot bbaecc18339e449eb2fb23a10df3a8a2 executed and passed all 18 tests.
Source, contracts and test hashes matched. Fixtures are inline. See the
[answers handoff](../../apps/desktop-blood/reports/answers/README.md) for
rich text, external navigation, export, focus, approval and chat routing.

### Chat source checkpoint

Snapshot 07e559d05ef8469396bffe8c47226d64 matches current source, tests and
contracts. All 32 Blood tests passed including truncated stream reconciliation.
The five Bun harness tests passed separately. The native client still needs
to drive the harness over transport. See the [chat report](../../apps/desktop-blood/reports/chat/README.md).

### Quality harness checkpoint

Snapshot d343d4ba940b4fa18fa6d897ea28049a executed all 19 tests successfully.
Source, tests, fixtures and contract content hashes matched. Standalone check
queued. Integrated scenes, benchmark measurements, UI Automation, visual
baselines and screen-reader evidence remain outstanding.

### Preferences source checkpoint

Snapshot 324ccc232a434575a78e66bfa182e658 executed and passed 26 tests.
Source, tests and contract hashes matched. Standalone check queued. Pending
integration includes background save acknowledgments, focus routing, settings
panels, restart verification and live accessibility.

### Input and file source checkpoint

Composer 184368185c6049c68c38f9df89ba6f70 passed 28/28 and files
a1197580a75b4d78b48808f939fb5238 passed 29/29. Hashes matched. Draft
persistence, picker, drop, save and send require native integration.
Quality and preferences standalone checks passed in 53d867c2 and 76daecdf.

### Transport source checkpoint

Snapshot efe83ca18d1f49da90d6a9c827b2dd1f passed 49/49 with schema.
Lead verified matching source, contracts, fixtures and test content.
Native application and real backend replay remain open.

### Runtime source checkpoint

Snapshot 0afa4019974d47e5a9f0777ee4d40240 passed 41/41. Source, tests,
fixtures and contract hashes matched. The bounded worker accounting still
requires actual transport threads and host wake integration. Chat check
477b8ee6 passed after the 32-test replay.

### Release tooling checkpoint

Snapshot fb2ede8a8feb4266912743a4488ad5ce matched source, tests, contracts
and fixtures. Runner counted 22 passes. The worker reports 15 default and
6 opt-in checks ran, with one GUI case returning early. Provisional installer
SHA-256 81a35d6bef19aca0dd82d433006c039830f5c27fa17b5891145ac182842c0477
matches the manifest. Rebuild and requalify against the integrated binary.

### History and memory checkpoint

History 0df092432d8342c1ae75aec459f11ecc passed 45/45. Memory
446ea8cce01f4ab4a256f9d9b64869c5 passed 35/35. Both checks passed.
Snapshot hashes matched. Integrated navigation and persistence remain open.
