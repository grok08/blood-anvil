# Blood Desktop release qualification

Release sign-off is withheld. The rebuilt local Windows package passed all 22 opt-in release checks, including the installed deterministic GUI smoke. The full acceptance ledger remains open. [Status ledger](STATUS.md)

## Follow-up checkpoint

The latest source passes all 557 Blood tests and builds the native executable. The integrated offline `--scene empty --settle --tree` command exited zero and saved 65 accessibility nodes. The rebuilt package produced a byte-for-byte identical tree from a fresh local installation. [Build log](../../target/blood-check/runs/qualification/verify.log) · [Development tree](../../target/blood-check/runs/qualification/empty-rerun.tree.json) · [Installed tree](<../../target/blood-check/r/installed -14372-732846700/empty-tree.json>)

The populated qualification fixture confirms MCP list and reload, enabled and trust changes, and quota refresh without idle requests. The Copilot flow reached success and displayed the disconnected state. The close-before-poll case still needs a stable replay. The saved memory citation opened in the native inspector and matched the episode under the project scope. The final feedback, deletion and reassignment sequence needs a passing replay. [Services log](../../target/blood-check/runs/qualification/services.log) · [Memory inspector log](../../target/blood-check/runs/qualification/memory-inspect.log)

## Build

- Branch `blood/implementation`. Tested source `1ac21a95a991564a5f171283d72ff1114e1ade79`.
- Blood `0.0.25` (`02fef4fd`, store `e480e909`) and Bun `1.4.2`.
- [Native executable](../../target/blood-check/anvil-blood.exe) SHA-256 `afdc67f33cbdc92e682f77631f4be2742647c60a01c9e47522ee9bbde8b20e57`.
- [Unsigned local installer](../../target/blood-check/release/windows-package/Blood-Anvil-Setup-0.1.0.exe), 56,075,397 bytes. SHA-256 `3dec47f5d8eb555f8a30addb963cff0756a15b08342d7e379549004702cb7612`.
- [Package inventory and checksums](../../target/blood-check/release/windows-package/SHA256SUMS.txt). The stage contains 402 files. The staged and installed executables both have SHA-256 `746daa0afbe470e8cdd77af1fe623521535cc94a0804a0c7515bda9c1e97e321`.

## Verification

| Command or check | Result |
|---|---|
| `./scripts/blood/preflight.ps1` | Standalone fork on `blood/implementation`. |
| `./scripts/blood/verify.ps1` | Check and build passed. 557 tests passed, including 256 executed and 301 cached. [Log](../../target/blood-check/runs/qualification/verify.log) |
| `bun run typecheck` | Passed across the workspace. |
| `bun apps/desktop/crates/anvil-client/tests/validate-fixtures.ts` | 104 fixture files validated. |
| `bun test --timeout 30000` | Hung in the LocalWasmSandbox integration test. An isolated rerun of `LocalWasmSandbox executes real Python` exceeded 85 seconds and was stopped. [Log](../../target/blood-check/runs/signoff/bun-wasm.stderr.log) |
| `bun test --timeout 30000 --test-name-pattern '^(?!.*LocalWasmSandbox executes real Python)'` | 165 passed, 1 Docker test skipped, 0 failed. The hanging test was excluded for this run. |
| `bun apps/desktop-blood/harness/native_e2e.ts` | A partial answer appeared while the fixture held completion. The final displayed text matched the persisted answer. The window exited with code zero. [Partial](../../target/blood-check/runs/e2e/3-streaming.png) · [Completed](../../target/blood-check/runs/e2e/4-completed.png) |
| `bun apps/desktop-blood/harness/live.ts target/blood-check/runs/signoff/live-controls.json signoff-controls` | Steering interrupted the original turn and completed the replacement. Escape interrupted a second turn. The native window exited zero with a third stream still active. [Log](../../target/blood-check/runs/signoff/live-controls.log) |
| `bun apps/desktop-blood/harness/live.ts target/blood-check/runs/signoff/live-citation.json signoff-citation` | Shift+Tab and Enter opened the drawer and highlighted source 2. Enter on Close returned to the transcript. The composed test verifies focus restoration to the original inline citation. [Drawer](../../target/blood-check/runs/live/signoff-citation/drawer.png) · [Transcript after close](../../target/blood-check/runs/live/signoff-citation/restored.png) |
| `./apps/desktop-blood/packaging/windows/build.ps1` | Rebuilt and packaged the native executable from `1ac21a9` with the full build. [Log](../../target/blood-check/runs/qualification/package-build.log) |
| Installed live-window smoke at `fdd292a` | Installed with shell integration disabled and fresh profile directories. The installed app opened from a separate working directory. Its own bundled Bun process served `/api/health` on port 3101. Closing the window exited zero and stopped the owned process. The live-window smoke has yet to be repeated on the rebuilt package. [Log](../../target/blood-check/runs/signoff/installed-smoke-final.log) · [Capture](../../target/blood-check/runs/signoff/installed-bbe940fa/installed.png) |
| Opt-in release tests at `1ac21a9` | 22 passed, 0 failed, 18 executed and 4 cached. The installed deterministic GUI smoke ran under a fresh disposable profile and wrote the 65-node empty-scene tree. [Test log](../../target/blood-check/runs/qualification/release-tests.log) · [Install log](<../../target/blood-check/r/installed -14372-732846700/gui-install.log>) |
| `uia_audit.ps1` at `1ac21a9` | Both scenes opened and closed cleanly. The audit still failed on missing expected controls, a nonfocusable composer label match, and three unnamed focusable elements in each scene. The long-chat scene exposed 4,399 elements. [Audit summary](../../target/blood-check/runs/qualification/quality/uia/uia_summary.json) |
| `visual_regression.ps1` at `1ac21a9` | Captured all 28 PNGs and semantic trees. Comparisons remain blocked because checked-in baselines are missing. [Visual manifest](../../target/blood-check/runs/qualification/quality/visual/visual_manifest.json) |
| `performance.ps1` at `1ac21a9` | Seven of 17 cases passed before cancellation during `cpu_idle_long_chat`. Median time to first interaction was 1.36 s for the empty light scene and 4.55 s for the long-chat light scene. The long-chat median working set was 198 MB. The matrix did not produce a final manifest. [Performance log](../../target/blood-check/runs/qualification/quality/performance.log) |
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
- The installed deterministic empty scene passed. The broader visual, UI Automation, long-chat performance and live screen-reader checks remain open.
- Clean-machine installation and rollback evidence are missing. The installer lifecycle checks used disposable directories on the development machine. Windows Sandbox and Hyper-V were disabled there.
- The named-test audit across all 58 reference cards is still open. See the ledger for the remaining feature and release rows.

The installer supports `/Rollback /InstallDir=<path>` for a previously backed-up installation. The packaged `Uninstall.exe` removes verified installed files and preserves user data. Use the [package instructions](../../apps/desktop-blood/packaging/windows/README.txt) for the full commands and ownership rules.
