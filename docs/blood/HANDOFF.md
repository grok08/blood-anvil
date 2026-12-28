# Blood Desktop release qualification

Release sign-off is withheld. The local Windows package builds, installs in an isolated profile, starts its bundled backend, and stops that backend when the app closes. The full acceptance ledger remains open. [Status ledger](STATUS.md)

## Follow-up checkpoint

The latest source passes all 557 Blood tests and builds the native executable. The integrated offline `--scene empty --settle --tree` command exited zero and saved 65 accessibility nodes. The Windows package recorded below was built before the offline scene runner and italic registration changes. Rebuild it from the current source before replaying the opt-in installed release suite. [Build log](../../target/blood-check/runs/qualification/verify.log) · [Empty scene](../../target/blood-check/runs/qualification/empty-rerun.tree.json)

The populated qualification fixture confirms MCP list and reload, enabled and trust changes, and quota refresh without idle requests. The Copilot flow reached success and displayed the disconnected state. The close-before-poll case still needs a stable replay. The saved memory citation opened in the native inspector and matched the episode under the project scope. The final feedback, deletion and reassignment sequence needs a passing replay. [Services log](../../target/blood-check/runs/qualification/services.log) · [Memory inspector log](../../target/blood-check/runs/qualification/memory-inspect.log)

## Build

- Branch `blood/implementation`. Tested source `fdd292a6a7d8c5675f521ca7d878ca8deaeb28f2`.
- Blood `0.0.25` (`02fef4fd`, store `e480e909`) and Bun `1.4.2`.
- [Native executable](../../target/blood-check/anvil-blood.exe) SHA-256 `63dd879ae106a9ff57355cc4fb1f828bd3f9e1dfdfd2ad3d4597379cf52ce564`.
- [Unsigned local installer](../../target/blood-check/release/windows-package/Blood-Anvil-Setup-0.1.0.exe), 56,007,784 bytes. SHA-256 `1a09b82d8737deb13d32e355011ef6e75a66e6357b8afe46f2ec13a15a69d2e2`.
- [Package inventory and checksums](../../target/blood-check/release/windows-package/SHA256SUMS.txt). The stage contains 402 files. The packaged executable SHA-256 is `01010d7f93e05cd553c39f2229c931d1a98ce413de5578807ed098c51002cb29`.

## Verification

| Command or check | Result |
|---|---|
| `./scripts/blood/preflight.ps1` | Standalone fork on `blood/implementation`. |
| `./scripts/blood/verify.ps1` | Check and build passed. 557 tests passed, including 256 executed and 301 cached. [Log](../../target/blood-check/runs/signoff/verify-final.log) |
| `bun run typecheck` | Passed across the workspace. |
| `bun apps/desktop/crates/anvil-client/tests/validate-fixtures.ts` | 104 fixture files validated. |
| `bun test --timeout 30000` | Hung in the LocalWasmSandbox integration test. An isolated rerun of `LocalWasmSandbox executes real Python` exceeded 85 seconds and was stopped. [Log](../../target/blood-check/runs/signoff/bun-wasm.stderr.log) |
| `bun test --timeout 30000 --test-name-pattern '^(?!.*LocalWasmSandbox executes real Python)'` | 165 passed, 1 Docker test skipped, 0 failed. The hanging test was excluded for this run. |
| `bun apps/desktop-blood/harness/native_e2e.ts` | A partial answer appeared while the fixture held completion. The final displayed text matched the persisted answer. The window exited with code zero. [Partial](../../target/blood-check/runs/e2e/3-streaming.png) · [Completed](../../target/blood-check/runs/e2e/4-completed.png) |
| `bun apps/desktop-blood/harness/live.ts target/blood-check/runs/signoff/live-controls.json signoff-controls` | Steering interrupted the original turn and completed the replacement. Escape interrupted a second turn. The native window exited zero with a third stream still active. [Log](../../target/blood-check/runs/signoff/live-controls.log) |
| `bun apps/desktop-blood/harness/live.ts target/blood-check/runs/signoff/live-citation.json signoff-citation` | Shift+Tab and Enter opened the drawer and highlighted source 2. Enter on Close returned to the transcript. The composed test verifies focus restoration to the original inline citation. [Drawer](../../target/blood-check/runs/live/signoff-citation/drawer.png) · [Transcript after close](../../target/blood-check/runs/live/signoff-citation/restored.png) |
| `./apps/desktop-blood/packaging/windows/build.ps1` | Native executable rebuilt and packaged. [Log](../../target/blood-check/runs/signoff/package-build-final.log) |
| Installed-app smoke on the development machine | Installed with shell integration disabled and fresh profile directories. The installed app opened from a separate working directory. Its own bundled Bun process served `/api/health` on port 3101. Closing the window exited zero and stopped the owned process. [Log](../../target/blood-check/runs/signoff/installed-smoke-final.log) · [Capture](../../target/blood-check/runs/signoff/installed-bbe940fa/installed.png) |
| Opt-in release tests | 21 passed, including package inventory, installer lifecycle and bundled-server checks. The installed deterministic GUI smoke failed with an I/O error. The executable does not handle its `--scene`, `--settle` and `--tree` arguments. [Log](../../target/blood-check/runs/signoff/release-tests.log) |
| `uia_audit.ps1` | Both `accessibility` and `long-chat` failed. The window opened in both cases. The expected fixture controls were absent, and the reported composer name was matched on a nonfocusable element. [Log](../../target/blood-check/runs/signoff/quality-uia.log) |
| `visual_regression.ps1` and `performance.ps1 -CaseId render_long_chat_light` | Both stopped on their first offscreen capture. The executable opened the normal window and did not produce the requested scene PNG and tree. The 3-second diagnostic timeout is not a performance measurement. [Visual log](../../target/blood-check/runs/signoff/quality-visual.log) · [Performance log](../../target/blood-check/runs/signoff/quality-performance.log) |
| Manual accessibility | Live screen-reader evidence is missing. [Evidence template](../../target/blood-check/runs/signoff/quality/manual/screen_reader_evidence_template.md) |

Run the opt-in release tests from the fork root.

```powershell
$env:BLOOD_RELEASE_OPT_IN = '1'
$env:BLOOD_RELEASE_GUI_OPT_IN = '1'
$env:BLOOD_RELEASE_PACKAGE_ROOT = (Resolve-Path 'target/blood-check/release/windows-package').Path
$env:BLOOD_RELEASE_REPO_ROOT = $PWD.Path
./scripts/blood/run.ps1 test --integrated tests/release
```

## Open gates

- The worker reply channel and runtime mailbox cap queued message counts. The window still polls at a fixed interval. Queued bytes and reserved capacity for control requests still need verification against the runtime contract.
- The integrated keyboard replay and composed test cover Tab, Enter, the correct source highlight, and focus restoration. The deterministic GUI scene checks and live screen-reader checklist remain open.
- Clean-machine installation and rollback evidence are missing. The installer lifecycle checks used disposable directories on the development machine. Windows Sandbox and Hyper-V were disabled there.
- The named-test audit across all 58 reference cards is still open. See the ledger for the remaining feature and release rows.

The installer supports `/Rollback /InstallDir=<path>` for a previously backed-up installation. The packaged `Uninstall.exe` removes verified installed files and preserves user data. Use the [package instructions](../../apps/desktop-blood/packaging/windows/README.txt) for the full commands and ownership rules.
