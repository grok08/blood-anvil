# Lead baseline — Blood Anvil soak start (2026-12-27)

This is the PLAN.md section 1 lead baseline. No Wave A lane was dispatched in
this session; all 58 ledger rows in `docs/blood/STATUS.md` remain `pending`.

## Checkout and toolchain

- Fork root and branch verified by `./scripts/blood/preflight.ps1`:
  `Verified standalone blood-anvil on blood/implementation at 30a4d0d`.
- Starting SHA: `30a4d0df04405f0698093c582cf9c6ab5691c2bc`.
- Blood 0.0.25 (`#02fef4fd`, store vintage `#e480e909`) from
  `target/blood-check/bin/blood.exe`.
- Clang/LLD 21.1.8 from `target/blood-check/llvm/bin`.
- Developer environment: Visual Studio Build Tools 2022,
  `Launch-VsDevShell.ps1 -Arch amd64 -HostArch amd64 -SkipAutomaticLocation`.
  Native tests require it for SDK headers and the MSVC CRT.

## Probe reproduction (existing reference, read-only)

- `apps/blood-probe`: `blood check` ok; `blood build -o
  target/blood-check/anvil-probe.exe` rebuilt the existing probe (exit 0,
  1,311,232 bytes).
- `apps/blood-probe/rich`: `blood test` reported `picked=2 executed=1 passed=2
  failed=0 refused=0 cached=1`, exit 0.

## New package and build slot

- Created `apps/desktop-blood` (`anvil-blood`, entry `anvil.main.main`) with
  `package.blood` and `package.lock`; `blood pkg lock --offline` resolved 15
  pinned dependencies (`ui`, `md`, `mermaid` and transitive packages) at Blood
  `v0.0.25` / `427981f4d5a53da52eaa1f70b75170bd23c2de46`.
- Added `scripts/blood/run.ps1` (developer environment + pinned PATH +
  `BloodAnvilBuildSlot` mutex + argument passthrough) and
  `scripts/blood/verify.ps1` (preflight, check, full test, build).
- Lead-owned shared contracts compile under `anvil.contracts`:
  `src/contracts/wire.blood`, `src/contracts/api.blood`,
  `src/contracts/effect.blood`.
- `src/kernel/main.blood` compiles a minimal native window shell with the
  pinned `ui` dependency.
- `blood check`: `ok: check`, exit 0.
- `blood build -o target/blood-check/anvil-blood.exe`: exit 0, 1,273,344 bytes.

## Discovery, failing test and fixture-driven reducer proof

- `./scripts/blood/run.ps1 test tests/lead`: `listed=0 picked=5 executed=2
  passed=5 failed=0 skipped=0 refused=0 cached=3`, exit 0. The five lead tests
  cover contracts construction, partial flags/omitted parent, a deterministic
  headless `ui.Scene` + `FakeShell` + `OutlineText` presentation step, a
  fixture-driven reducer reading `fixtures/lead/steps.txt` through
  `provide { std.sys.Host }` + `std.sys.Fs.read_text`, and the fixed
  discovery proof.
- Deliberate failure proof: `tests/lead/deliberate_fail.blood` originally
  asserted `1 + 1 == 3`; the run produced
  `fail cases=1 ... 2 != 3` and exit 1 (captured at
  `target/blood-check/failing-test-proof.txt`). After changing the assertion
  to `== 2`, the full lead suite passed. Full output of the passing run is at
  `target/blood-check/lead-tests.txt`.
- Cross-directory import is real: tests reference `anvil.contracts`,
  `anvil.main`, `ui`, `std.json` types without a shared index file.

## Bun workspace baseline

- `bun install --frozen-lockfile --ignore-scripts`: 613 packages installed,
  exit 0 (no lockfile change).
- `bun run typecheck`: exit 0 across all workspace packages.
- `bun apps/desktop/crates/anvil-client/tests/validate-fixtures.ts`:
  `Validated 104 fixture files across 16 live event tags, 22 requests and 12
  schema collections.`, exit 0.
- Targeted Wave A reference tests (`apps/web/test/scheduler.test.ts`,
  `apps/web/test/client-stream.test.ts`, `packages/protocol/test/protocol.test.ts`,
  `apps/web/test/dag.test.ts`): `14 pass, 0 fail, 76 expect() calls`, exit 0.
- A full `bun test` run after install did not finish within the session window
  and was stopped (noted here rather than claimed as passing); the earlier run
  before dependencies were installed failed with missing modules. No baseline
  claim is made for the full Bun suite.

## Frozen contract revision

`docs/blood/API.md` records revision 1: ownership map, commands, test and
fixture rules, conventions/units, the shared `anvil.contracts` model, the
exact schema codec signatures, the transport client/stream/parser surface,
runtime requirements and the host CLI/scene contract. Lane work may start only
against this revision; changes go through the lead.
