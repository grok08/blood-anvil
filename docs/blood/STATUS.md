# Blood implementation status

The lead owns this ledger. The baseline is the independent clone at f5e15c9 plus the [feasibility experiments](../../apps/blood-probe/README.md) imported as 8d34791. See the grading rule below.

Run ID, starting SHA, contract revision, worker assignments and final integration SHA are to be recorded by the lead. States are pending, active, review, passed, failed or blocked. Only reviewed integrated evidence earns passed. Record owner, failure and next action for each blocked row.

## Pick up here

The latest verification brings the graded ledger to **46 passed, 12 remaining**
(9 review, 3 blocked). Release sign-off is withheld. The [handoff](HANDOFF.md)
records the integrated and installed results, the local package, and the open gates.

| Group | Area | Total | Passed | Remaining rows |
|---|---|---|---|---|
| 00 | Foundation | 4 | 4 | none |
| 01 | Client | 6 | 6 | none |
| 02 | Shell | 5 | 4 | 02.01 |
| 03 | Chat | 7 | 7 | none |
| 04 | Answers | 5 | 4 | 04.01 |
| 05 | History | 4 | 4 | none |
| 06 | Memory | 5 | 2 | 06.01, 06.03, 06.05 |
| 07 | Attachments | 4 | 3 | 07.02 (blocked) |
| 08 | Artifacts | 5 | 5 | none |
| 09 | Services | 4 | 3 | 09.03 |
| 10 | Polish | 4 | 4 | none |
| 11 | Release | 5 | 0 | 11.01, 11.02, 11.03, 11.04 (blocked), 11.05 (blocked) |

The reason for each open row is in the ledger below.

Remaining sign-off work

1. Resolve the workspace `bun test` hang in the LocalWasmSandbox integration
   case. The other tests report 165 passed and one Docker skip.
2. Verify mailbox byte bounds and reserved command capacity, and remove fixed
   idle polling from the worker-to-window path (02.01).
3. Finish Copilot cancellation, project membership and memory feedback checks
   with the populated fixture (06, 09). Verify italic rendering (04.01) and
   address the pinned UI's missing file-drop event (07.02).
4. Complete the quality scene harness, screen-reader checks, installed backend
   lifecycle checks, and clean-machine Windows qualification (11).
5. Audit each card's named tests against the Blood suites, including the rows
   already passed.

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
| 02.01 | runtime | review | App drains the tested bounded mailbox and closes workers on exit. Byte limits, reserved controls and fixed idle polling still need work |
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
| 04.01 | rich | review | Windows italic faces are registered separately. Native capture review is still due |
| 04.02 | answers | passed | Citation links live; 8ad57d4 |
| 04.03 | answers | passed | Native replay opens and highlights the correct source with Shift+Tab and Enter. Composed keyboard test also verifies focus restoration on close |
| 04.04 | answers | passed | Expanded work details live; 8ad57d4 |
| 04.05 | answers | passed | Copy and export live; 8ad57d4 |
| 05.01 | history | passed | History suite; branches shown live; 8ad57d4 |
| 05.02 | history | passed | Branch switch and branch-from live; 8ad57d4 |
| 05.03 | history | passed | Fork live; 8ad57d4 |
| 05.04 | history | passed | Rename and delete live; 8ad57d4 |
| 06.01 | memory | review | Project creation seen; moving a thread between projects not exercised live |
| 06.02 | memory | passed | read_only mode confirmed on the server; 8ad57d4 |
| 06.03 | memory | review | Native replay opened a saved citation, showed it missing globally, and found the cited episode in its project. Focus return still needs evidence |
| 06.04 | memory | passed | Profile inspector and add fact live; 8ad57d4 |
| 06.05 | memory | review | Seeded episode and verdict controls are present. Native feedback save and deletion still need evidence |
| 07.01 | transport | passed | Transport suite; live upload; 8ad57d4 |
| 07.02 | files | blocked | Picker works; pinned blood v0.0.25 UI has no file-drop event |
| 07.03 | files | passed | Attach and remove chip live; 8ad57d4 |
| 07.04 | files | passed | Send with attachment live; 8ad57d4 |
| 08.01 | artifacts | passed | Artifacts suite; pie falls back to table; 8ad57d4 |
| 08.02 | artifacts | passed | Chart and HTML cards live; 8ad57d4 |
| 08.03 | artifacts | passed | Bar chart, table and source live; 8ad57d4 |
| 08.04 | artifacts | passed | Export and SVG preview live; 8ad57d4 |
| 08.05 | artifacts | passed | HTML shown inert as source; 8ad57d4 |
| 09.01 | services | passed | Native app listed the connected and unavailable fixture servers, displayed tools and an error, and made one reload request |
| 09.02 | services | passed | Native replay changed trust to Auto and back to Ask, disabled and re-enabled the server, and checked returned state |
| 09.03 | services | review | Synthetic device code, pending poll, success and disconnect UI exercised. Close before a subsequent poll still needs a passing replay |
| 09.04 | services | passed | Native app showed 0, 35 and 100 percent usage, including rate limiting. Open and refresh produced two requests with no idle polling |
| 10.01 | compare | passed | Compare run live; 8ad57d4 |
| 10.02 | compare | passed | Restore and adopt live; 8ad57d4 |
| 10.03 | preferences | passed | Ctrl+N/B/K, Escape and paste live; 8ad57d4 |
| 10.04 | preferences | passed | Theme, 120% text and server switch persist; 8ad57d4 |
| 11.01 | quality | review | Packaged 1,000-turn fixture produced startup and memory samples. The performance matrix was still running at the checkpoint. Streaming-tail checks and budgets remain unverified |
| 11.02 | quality | review | Packaged UI Automation scenes failed on missing controls and focus or name expectations. All 28 visual captures were produced, but comparisons need baselines. Live screen-reader evidence remains missing |
| 11.03 | release | review | Prior package at fdd292a started and stopped its own backend in the installed live-window smoke. The rebuilt package still needs live startup, crash, recovery and offline evidence |
| 11.04 | release | blocked | Installer built and exercised in disposable directories on the development machine. Clean-machine evidence is missing |
| 11.05 | release | blocked | Rebuilt package at 1ac21a9 passed all 22 opt-in release checks. A fresh install produced the same 65-node empty-scene tree as the development executable. Broader installed parity, quality and clean-machine gates remain open |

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
