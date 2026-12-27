# Takeover verification

Foundation 499ee8e8bbcdc506fafabe8720fa11f8fd4dd82e extends a518749.
All commands ran from the standalone fork. The production entry still renders
a label. None of these results establishes feature parity.

| Command | Evidence |
|---|---|
| ./scripts/blood/verify.ps1 | Check and native link succeeded, 6 passed including 3 executed and 3 cached |
| ./scripts/blood/run.ps1 test tests/lead/navigation.blood | 2 executed, 2 passed for panel routing and generation isolation |
| bun apps/desktop/crates/anvil-client/tests/validate-fixtures.ts | 104 files, 16 event tags, 22 requests, 12 schema collections |
| bun run typecheck | Exit 0 |
| bun test | 161 passed, 1 Docker integration skipped, 0 failed, 1123 assertions in 20 files |
| Reference rich package blood test | 2 passed, 1 executed, 1 cached |
| bun apps/server/blood-probe.ts | Rebuilt wire.exe, HTTP 200 event stream, first delta arrived before second was released, turn completed |
| ./apps/blood-probe/smoke.ps1 | First run failed at line 72 with no scrolling. Unchanged retry found message 1000, retained draft and scrolled 432 px. Investigate timing in integrated host. |

Bun logs are local under target/blood-check/runs/takeover/lead/.
Reference checks use the unchanged Windows probe and ephemeral in-memory
server. The wire test observes raw bytes only.
