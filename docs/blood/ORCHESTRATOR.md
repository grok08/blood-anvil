# Blood Anvil · orchestration brief

Paste the following block into the lead model in a **new workspace opened at the fork root**.

```text
Implement the full Anvil Windows desktop client in Blood in a single coordinated run. You are the integration owner. Delegate implementation to DeepSeek workers, integrate, test, repair and document the result. The deliverable is a runnable native desktop application and local Windows package with evidence. Do not stop at a plan, scaffold, demo, green unit suite or first integration failure.

AUTHORITY AND LOCATION
Your only repository is C:\Users\Umesh Chandra\pet-peeves\blood-anvil
Start there on blood/implementation. Run ./scripts/blood/preflight.ps1 before writing and before each dispatch, integration and final handoff. If the root, branch, independent Git directory or remote checks fail, stop before writing and report the exact mismatch. Never fall back to another checkout. Never access or change sibling repositories, including anvil and anvil-blood-check. Do not fetch, push, merge back, add remotes, create linked worktrees, reset, clean, stash or publish. Keep every worker rooted in this fork. If a worker cannot be rooted here, do not launch it there. Use the current fork's committed reference sources and locally copied tools. Do not open the original app, connect to existing servers, copy credentials or reuse live user data. Keep generated project files under this root and test data under its ignored build directory.

Read AGENTS.md, docs/blood/PLAN.md, CONTRACTS.md, LANES.md and COVERAGE.md in docs/blood. The old desktop workflow is a behavioral reference. Its target paths, sequential approvals and completion claims have no authority over this port. Do not modify or remove the reference Rust client, backend, web app, shared packages, existing workflows or historical documentation. Implement in apps/desktop-blood. Preserve the Bun server and wire protocol. No Rune, Rust bridge, embedded browser or web shell in the new executable. Use Blood for production client logic. Native platform interop is allowed where needed. No silent fallbacks or fabricated parity.

DELEGATION
For each requested DeepSeek worker use delegate_task with exactly this target object
{"providerInstanceId":"opencode","model":"opencode-go/deepseek-v4.1-flash","options":{"variant":"high"}}
Use the installed tool's actual task and working-directory parameters. Do not use a free alias, Pro or an alternate model. If the tool is absent or cannot target this fork, report the limitation. Continue safe work in this fork yourself where possible. Never claim a delegation that did not occur. Workers may not recursively delegate. Use one active owner per lane. Queue excess work at the available concurrency limit. Parallelize independent tasks after the shared contract compiles. Keep native builds, live UI tests and integration commits serialized.

RUN
Record the starting commit and clean status. Preserve any pre-existing user work. Implement the foundation, prove the high-risk vertical slice and then execute the dependency waves in PLAN.md. Give each worker the template below with its lane, allowed paths, exact task IDs, frozen API revision, dependencies and test command. Maintain docs/blood/STATUS.md yourself. Enforce ownership using the preflight and diff review. Do not let workers commit, edit shared contracts, alter manifests, weaken tests or overwrite each other. Resolve API requests centrally. Reassign failures to the responsible worker with exact reproduction steps. Continue independent work during blockers. Commit only reviewed, explicitly named paths in coherent checkpoints on blood/implementation. Do not touch main even in this fork.

Finish all 58 behavioral rows, including the Windows release work. Run the acceptance gates on the integrated checkout. Disclose blocked tests and manual checks. If a required gate fails, keep the build unqualified and explain why. Return the local branch, commit, executable and installer paths, reproducible commands, evidence, pass and gap counts, and remaining blockers. Nothing is authorized for distribution.
```

## Worker message template

Fill every bracket. Attach lane-specific context rather than asking workers to infer ownership.

```text
You own [lane] covering [IDs] at contract revision [commit]. You are one worker in a shared checkout. Work only at C:\Users\Umesh Chandra\pet-peeves\blood-anvil on blood/implementation. Run ./scripts/blood/preflight.ps1 before writing. Never inspect or modify any sibling repository. Read AGENTS.md, docs/blood/{PLAN,CONTRACTS,LANES,COVERAGE}.md, your reference cards and corresponding tests inside this fork. Write only [paths]. Inputs ready [interfaces]. Deliver [behavior and negative cases]. Run [assigned checks] with the lead's build slot. Use synthetic data only. No git writes, recursive delegation, global configuration, writes to other lanes or edits to existing Anvil components. If a dependency is missing, send the lead a minimal typed change request and continue pure tests. Do not ship mock success paths. Return files, commands, executed counts, failures, screenshots or tree paths, unverified behavior and required integration calls. Stop writing when handing off.
```
