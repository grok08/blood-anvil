# Blood Anvil implementation plan

**Outcome:** a native Windows x64 Blood client with Anvil desktop feature parity, an unchanged Bun backend and a reproducible local distribution. Use the [lead prompt](ORCHESTRATOR.md), [ownership map](LANES.md), [contracts](CONTRACTS.md), [58-task reference index](COVERAGE.md) and [live ledger](STATUS.md) together. This is a single orchestration run with staged integration. No automatic release.

## 0. Fence the workspace

Open only `C:\Users\Umesh Chandra\pet-peeves\blood-anvil`. The local clone starts from f5e15c9, has separate Git storage and no remotes. Work only on `blood/implementation`. All paths below are relative to this root. No external source checkout is needed. Do not create another fork or re-import the probes. Do not use the original application's live data, credentials, ports, browser sessions, installer identity or running services.

Use a workspace permission boundary restricted to this fork for all project writes. Restrict every worker's working directory to the fork and its allowed paths. The script detects common checkout mistakes. It cannot confine a process. Inspect output paths for junctions, symlinks and traversal before writing. Keep secrets out of prompts and logs. Use process-scoped environment settings. Use the compiler's normal package caches without changing global toolchain defaults. Use disposable data under `target/blood-check/runs/<run>/`. Launch any installed-package tests only inside a disposable Windows environment.

Run the following from PowerShell 7. Verify command exit codes individually. Stop on unexpected checkout state. Record the starting SHA outside the worker write areas.

```powershell
./scripts/blood/preflight.ps1
git status --short --branch
git rev-parse HEAD
git remote -v
git worktree list
```

Only the lead writes Git history. Review changed and untracked paths against the ownership map before each checkpoint. Stage explicit files only. Compare cumulative changes against the starting SHA, including staged, unstaged and untracked files. If a worker edits outside its lane, stop that writer, preserve the diff and resolve ownership. Never use automatic broad rollback or erase user changes. Keep the source clone and both its branches out of every command.

## 1. Establish the baseline and freeze interfaces

1. Read [architecture](../ARCHITECTURE.md), [protocol](../desktop/PROTOCOL.md), [UI spec](../desktop/UI_SPEC.md), [lessons](../desktop/LESSONS.md), the [probe report](../../apps/blood-probe/README.md) and prior review corrections. Read the original desktop sources, tests, fixtures and phase cards inside this fork. The historical README understates progress. The local Rune package had qualified for evaluation with a live screen-reader check outstanding. No prior result counts as a Blood pass.
2. Use Blood 0.0.25 and Clang/LLD 21.1.8 in x64 Visual Studio Developer PowerShell with Windows SDK. Verified tools are copied locally under ignored `target/blood-check/{bin,share,llvm}`. For a fresh checkout obtain matching official releases and verify their hashes. Blood Windows archive SHA-256 is `5a1b0c39c73243f5371d05e60f9f9880255f1d8e3b5069a86c4c77f4bf81b914`. LLVM win64 21.1.8 SHA-256 is `7a5386c26497db1691f320121e5b113364dd0274b98e55f15f4dbc00c0450113`. Do not install system-wide. Pin Blood package locks to the verified release. Record any necessary divergence.
3. Follow the probe report's reproduction steps in this fork. Repeat the UI and gated streaming checks, rich conversion tests, existing fixture validator and baseline Bun checks. Distinguish existing failures from regressions. The probes demonstrated transport bytes, basic Windows interaction and two conversion paths separately. They never demonstrated full typed streaming, integrated rendering or a packaged application.
4. Lead creates `apps/desktop-blood/` and `scripts/blood/` build, test, scene and verification commands. Keep Blood outside Bun package discovery unless the root actually requires a package manifest. No Cargo dependencies. Use existing Windows SDK facilities and pinned Blood libraries first. Review license, maintenance, binary size, loading and packaging before adding native dependencies. Avoid changing dependency locks for the Bun workspace.
5. Compile one real cross-directory import, an executable, a headless presentation test, a deliberately failing test followed by its fix, and a fixture-driven reducer. Verify discovery and nonzero counts. Freeze [contracts](CONTRACTS.md), public files and command names. Establish the deterministic clock, synthetic catalog, no-network scene mode, native test host and report format. Validate the complete dependency graph before workers submit changes.

**Exit** when another worker can use the published interfaces without editing the shared package, and the lead can reproduce a green build and detect a broken test.

## 2. Dispatch and integrate

Use the lane prompts in [the runbook](ORCHESTRATOR.md). Set concurrency to available workers, CPU and memory. Prioritize work on the integration path. The lead owns one shared checkout. No worker invokes a full build while another is changing discovered files. Batch native linking, live window interactions and commits. Use fixture contracts for early independent development. No placeholder may be reachable in production.

| Wave | Workers | Lead integration and exit proof |
|---|---|---|
| A | host, schema, transport, runtime | Build the real Windows host, decode a saved snapshot and replay a fragmented stream through a bounded mailbox into the live reducer. Verify malformed data, no idle work, cancellation and clean shutdown. Integrate schema before transport consumers. |
| B | shell, composer, chat, rich | Load an ephemeral server, choose a model and submit from the multiline editor. See the first native answer before permitting final output, scroll up during a burst, use an approval, steer, stop, then recover the saved answer. Inspect mixed rich content in both themes. |
| C | answers, history, memory, files, artifacts, services, preferences | Connect every feature surface to actual commands. Exercise the combined journeys below. Confirm reload, stale reply rejection, keyboard use, error presentation and no accidental interactions between scopes. |
| D | compare, quality, release | Close comparison and restoration races. Run regression, performance, screen-reader and installation checks against the same committed build. Inspect production dependencies and package contents. No signing or publishing. |

**Critical decision after B.** Require incremental native text, selectable Markdown, a working multiline editor, working cancel/steer while a reader is open and a measured long transcript. Use a synchronization barrier so the server sends the final delta only after the first is visibly observed. Compare rendered answer text against persisted content. If a requirement fails, reproduce with the smallest test, repair in the owning lane and rerun it. Continue unrelated work. If a Blood limitation survives investigation, capture exact version, minimized source, error and impact. Keep the relevant row blocked. Do not quietly switch runtimes or declare full parity.

## 3. Integrated journeys

Use an isolated instance of the existing Hono factory, real TurnEngine, in-memory SQLite, isolated uploads, scripted model/device/MCP responses and an ephemeral loopback port. Test persistence separately with a disposable on-disk database. Never call a paid provider or change a real account. Close every reader and owned child even on failure.

| Journey | Required outcome |
|---|---|
| Cold start offline, retry, rapid A→B selection, reconnect | First frame before network. Preserve cached lists on failure. Late A cannot replace B. No stale data crosses endpoint changes. |
| New project chat, model, staged upload, edit while sending | Correct scoped draft, associated files, model and parent. Rejected write preserves input. Success clears only accepted revisions. |
| Stream, scroll back, switch thread, approve, steer 409, steer 200, stop | Original reader survives rejection. Only accepted reader replaces it. No duplicate approvals, lost final text, jump to bottom or unrelated stream cancellation. |
| Render saved and live answers | Same citations, work timeline, follow-ups, Markdown, code, math, diagrams, charts, copy and export. Exercise malformed and partial blocks and untrusted links. |
| Branch, fork, compare, restore, adopt and delete | Preserve all siblings and correct active path. Candidate cannot change original memory. Confirmation and recovery on destructive failures. |
| Project and global memory, private chat, settings, simulated auth and trust | No private draft persistence, cross-project leaks or implicit approvals. Correct quota resets, canceled device polling and restart behavior. |
| Long chat, keyboard-only navigation, resize and high DPI | Stable anchors, no lost edits, reachable composer, focus restoration, accessible labels and correct error announcements. |
| Local package, upgrade and rollback | Separate identity, no live data access, offline start, external server survives, owned process exits, persisted data survives uninstall. |

## 4. Evidence and release decision

- Lead supplies one repeatable verification entry point with exit status propagation. Include preflight, compiler version, frozen dependency checks, all Blood tests with counts, application build, original fixture validator, isolated server integration, deterministic scene checks, Windows smoke, `bun test` and `bun run typecheck`. Use `bun apps/desktop/crates/anvil-client/tests/validate-fixtures.ts` for the existing reference. Run it with the locked workspace installed. Document any baseline failures. No dependency on Cargo at runtime.
- For every UI task capture both semantic state and pixels at normal and compact sizes in light and dark themes. Verify actual actions, tab order, errors, empty states and clipping. Use the original scene names and a manifest linking tests, input fixtures and output files. Review representative live windows including the finished equation, chart fallback and HTML outcome. Never use screenshot existence alone as proof.
- Record OS, CPU, GPU, DPI, compiler, flags, warmup, repetitions and fixture revision. Use at least five repeated starts per mode and report samples plus median. Distinguish first handle, first presented frame and first interactive frame. Record working set after settling, idle CPU, build time, EXE and distribution bytes, scroll and typing p50/p95/max frame times, missed frames and input latency. Use 1,000 mixed turns with a streaming tail. Repeat on the fork's Rune reference in an isolated profile if feasible. Mark absent comparisons unmeasured. Never extrapolate from the five-row probe.
- Require zero app-driven idle frames after settling, no draft-only transcript rebuilds, no dropped stream content, no idle background child and no unresolved crashes. Record regressions against comparable baselines. UI Automation does not replace listening to a live screen reader. Missing operator or clean-machine evidence remains blocked.
- Build an unsigned local package only. Inventory dependencies and licenses. Inspect for secrets, personal data, caches, development tools and duplicate product identity. Record package SHA-256 and exact source commit. Requalify after any binary change. No upload, deployment or external distribution.
- Update [the ledger](STATUS.md), reconcile all 58 rows and produce `docs/blood/HANDOFF.md` with exact commands, screenshots, local artifacts, counts, failed and blocked items, manual steps, rollback instructions and recommendation. Require a clean fork status and preflight. The implementation is complete only when every row has reviewed evidence. Otherwise report the working subset and remaining gaps precisely.
