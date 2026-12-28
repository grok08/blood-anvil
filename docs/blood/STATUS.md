# Blood implementation status

The lead owns this ledger. The baseline is the independent clone at f5e15c9 plus the [feasibility experiments](../../apps/blood-probe/README.md) imported as 8d34791. No production port rows have passed yet.

Run ID, starting SHA, contract revision, worker assignments and final integration SHA are to be recorded by the lead. States are pending, active, review, passed, failed or blocked. Only reviewed integrated evidence earns passed. Record owner, failure and next action for each blocked row.

## Run record

- Run ID: `blood-wave-a-2026-12-27`
- Starting SHA: `30a4d0df04405f0698093c582cf9c6ab5691c2bc`
- Contract revision 2 at 499ee8e8bbcdc506fafabe8720fa11f8fd4dd82e
- Lead baseline evidence: [reports/lead/baseline.md](../../apps/desktop-blood/reports/lead/baseline.md)
- Worker assignments recorded below at revision 2.
- Final integration SHA: not yet.
- Gate status: package check ok; 5 lead tests pass (including fixed failing-test proof); executable builds; `bun run typecheck` and the original fixture validator pass. All 58 rows below remain pending.

| ID | Lane | State | Evidence, test count and integration revision |
|---|---|---|---|
| 00.01 | host | pending | — |
| 00.02 | host | pending | — |
| 00.03 | host | pending | — |
| 00.04 | host | pending | — |
| 01.01 | schema | review | 25 isolated passes across lane, integrated replay pending |
| 01.02 | schema | review | 25 isolated passes across lane, integrated replay pending |
| 01.03 | schema | review | 25 isolated passes across lane, integrated replay pending |
| 01.04 | transport | review | 49 passes with schema, integrated replay pending |
| 01.05 | transport | review | 49 passes with schema, integrated replay pending |
| 01.06 | transport | review | 49 passes with schema, integrated replay pending |
| 02.01 | runtime | review | 41 passes, real worker replay pending |
| 02.02 | shell | pending | — |
| 02.03 | shell | pending | — |
| 02.04 | shell | pending | — |
| 02.05 | shell | pending | — |
| 03.01 | composer | review | 28 isolated passes across lane, integrated replay pending |
| 03.02 | runtime | review | 41 passes, real worker replay pending |
| 03.03 | runtime | review | 41 passes, real worker replay pending |
| 03.04 | chat | review | 32 isolated Blood passes and 5 Bun passes across lane, integrated replay pending |
| 03.05 | chat | review | 32 isolated Blood passes and 5 Bun passes across lane, integrated replay pending |
| 03.06 | chat | review | 32 isolated Blood passes and 5 Bun passes across lane, integrated replay pending |
| 03.07 | chat | review | 32 isolated Blood passes and 5 Bun passes across lane, integrated replay pending |
| 04.01 | rich | pending | — |
| 04.02 | answers | review | 18 isolated passes across lane, integrated replay pending |
| 04.03 | answers | review | 18 isolated passes across lane, integrated replay pending |
| 04.04 | answers | review | 18 isolated passes across lane, integrated replay pending |
| 04.05 | answers | review | 18 isolated passes across lane, integrated replay pending |
| 05.01 | history | review | 45 isolated passes across lane, integrated replay pending |
| 05.02 | history | review | 45 isolated passes across lane, integrated replay pending |
| 05.03 | history | review | 45 isolated passes across lane, integrated replay pending |
| 05.04 | history | review | 45 isolated passes across lane, integrated replay pending |
| 06.01 | memory | review | 35 isolated passes across lane, integrated replay pending |
| 06.02 | memory | review | 35 isolated passes across lane, integrated replay pending |
| 06.03 | memory | review | 35 isolated passes across lane, integrated replay pending |
| 06.04 | memory | review | 35 isolated passes across lane, integrated replay pending |
| 06.05 | memory | review | 35 isolated passes across lane, integrated replay pending |
| 07.01 | transport | review | 49 passes with schema, integrated replay pending |
| 07.02 | files | review | 29 isolated passes across lane, integrated replay pending |
| 07.03 | files | review | 29 isolated passes across lane, integrated replay pending |
| 07.04 | files | review | 29 isolated passes across lane, integrated replay pending |
| 08.01 | artifacts | pending | — |
| 08.02 | artifacts | pending | — |
| 08.03 | artifacts | pending | — |
| 08.04 | artifacts | pending | — |
| 08.05 | artifacts | pending | — |
| 09.01 | services | review | 40 isolated passes across lane, integrated replay pending |
| 09.02 | services | review | 40 isolated passes across lane, integrated replay pending |
| 09.03 | services | review | 40 isolated passes across lane, integrated replay pending |
| 09.04 | services | review | 40 isolated passes across lane, integrated replay pending |
| 10.01 | compare | pending | — |
| 10.02 | compare | pending | — |
| 10.03 | preferences | review | 26 isolated passes across lane, integrated replay pending |
| 10.04 | preferences | review | 26 isolated passes across lane, integrated replay pending |
| 11.01 | quality | review | 19 harness tests across lane, live evidence pending |
| 11.02 | quality | review | 19 harness tests across lane, live evidence pending |
| 11.03 | release | review | provisional packaging tests, integrated qualification pending |
| 11.04 | release | review | provisional packaging tests, integrated qualification pending |
| 11.05 | release | review | provisional packaging tests, integrated qualification pending |

## Lane wiring, 2026-12-29

The kernel now composes answers, history, memory, files, artifacts, services,
preferences and compare alongside the first path, with their REST operations in
transport and the workers. `kernel/hostjobs.blood` runs file dialogs, URL open,
file writes and preference saves on a separate task. No contract revision.

`verify.ps1` passed check, test (551 passed, 251 executed, 300 cached, 0 failed)
and build. `native_e2e.ts` passed. A live window against the chat fixture showed
stop, a follow-up turn, steer, tool approval, restart and reopen of a saved
thread, wheel scroll, and every panel opening.

Not exercised live: file and save dialogs, attachment upload, URL open, theme
persistence, server switch, compare run, service sub-views, memory inspector,
and the Answers panel buttons.

No row is passed. Host, shell, rich, compare and artifacts still lack row review.

### Next steps

1. Review and record the host, shell, rich, compare and artifacts rows.
2. Exercise the items not yet run live.
3. Close shell 02.05 scroll follow and jump-to-latest. New turns land below the
   fold.
4. Known gaps: keyboard shortcuts are unwired, text scale is not applied, no
   drag and drop, no paste, composer focus requests are ignored, fonts and drafts
   are not loaded or persisted, the window is
   assumed to be 1024 by 720, the Artifacts panel is blank with no artifacts,
   the status panel takes much of the height. The sidebar was once seen
   collapsed on the Answers panel and did not reproduce.

## First composed path, 2026-12-28

All 18 lanes are committed. Host, shell, rich, compare and artifacts rows still
read pending above and need review entries. No row is passed yet.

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
