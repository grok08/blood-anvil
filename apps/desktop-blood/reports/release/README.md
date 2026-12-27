# Release lane handoff — 11.03, 11.04, 11.05

Owner: release lane, `runtime` mode in the Blood Anvil orchestration run.
Scope: optional owned local backend supervision (11.03), local Windows package
and installer (11.04), disposable install checks and release qualification
(11.05). Native Blood implementation only; no publication, signing, Git writes
or changes to an existing Anvil Desktop installation.

## Files and public interfaces

- `src/release/identity.blood` (`anvil.release`): separate Blood Anvil product,
  package, data-root, marker, backup, port (3101), readiness token, lock and
  installer GUID constants; `identity_is_distinct`, artifact name and lock/hex
  helpers.
- `src/release/discovery.blood`: `ManagedErrorKind`, `ManagedError`,
  `ServerPackage`, `ServerInstallation`, `ManagedStartup`; filesystem-only
  `discover_packaged_server`, `lookup_installation`, `plan_managed_startup`,
  `join_install`. Explicit targets always return `External`; deterministic
  scenes return `DeterministicScene`; only a complete discovered package selects
  the owned `http://127.0.0.1:3101` origin; partial or marked installations fail
  closed with structured discovery errors.
- `src/release/probe.blood`: loopback origin parser (`http://127.0.0.1`,
  `localhost`, `[::1]` with explicit 1–65535 port), exact ready-line and compact
  health-body parsers, case-insensitive header equality, bounded nonblocking
  `probe_health` with exact HTTP 200 / application/json / Content-Length /
  compact health validation, `probe_health_is_expected`.
- `src/release/supervisor.blood`: `ServerOwnership`, `ServerStatusKind`,
  `ServerStatus`, `ServerEvent`, `ServerConfig.for_app_data`,
  `new_supervisor`, `start`, `request_start`, `poll`, `shutdown`, `close`,
  `status`, `status_kind`, `status_generation`, `drain_events`,
  `event_generation`, `is_current_event`. Configures writable per-user DB and
  uploads directories, preflights the loopback port, spawns only a discovered
  packaged launcher, injects `ANVIL_HOST/PORT/DB_PATH/UPLOADS_DIR/WEB_DIST`
  plus the private `BLOOD_ANVIL_SERVER_TOKEN`, requires the exact
  `BLOOD_ANVIL_SERVER_READY <token> <version>` line and independent health
  probe with the expected version, reuses a live healthy owned child on retry,
  detects crash via process wait without polling the UI, emits generation-tagged
  events, shuts down with `shutdown\n` + bounded wait then forced abort of only
  the owned child, and preserves unrelated listeners on port conflicts or
  wrong services. `ServerConfig.clear_env` allows isolated clean-environment
  launches in tests and packaged qualification.
- `src/release/verify.blood`: SHA-256 hex/text/file helpers, stage inventory
  walker, forbidden payload path check, JSON manifest verification against
  live file sizes and hashes.
- `packaging/windows/`: `build.ps1`, `launcher.js`, `README.txt`,
  `THIRD_PARTY_NOTICES.txt`, `blood-anvil.ico`, `installer/InstallerCore.cs`,
  `installer/Installer.cs`, `installer/Uninstaller.cs`. The installer is a
  separate `blood-anvil` product: `.blood-anvil-install` marker,
  `.blood-anvil-backup` rollback backup, `BLOODPKG` footer, `Blood Anvil`
  shortcuts/default folder, `%APPDATA%\com.bloodanvil.desktop` data root,
  protected-path refusal overlapping both `com.bloodanvil.desktop` and existing
  `com.anvil.desktop` user data, reparse-point/tamper/in-use checks, no shell
  self-deletion, no registry writes, and isolated shortcut env overrides.
- `tests/release/`: `support.blood`, `smoke.blood`, `lifecycle_tests.blood`,
  `release_tests.blood`, `artifact_tests.blood`.
- `fixtures/release/`: controllable synthetic `fake_server.ts`,
  `pipe_holder.ts`, `occupant.ts`, `scenarios.tsv`, `web_parity.tsv`,
  `phase_evidence.tsv`.

## Integration calls required from the lead

1. Add `anvil.release` startup planning after runtime's explicit CLI/env/saved
   precedence: pass `explicit_origin` plus whether the launch is a deterministic
   scene to `anvil.release.plan_managed_startup`. Only `.Managed` selects the
   owned backend (`http://127.0.0.1:3101`); `.External` stays attached and is
   never spawned or terminated; `.DeterministicScene` does no network or disk
   effect; `.DiscoveryFailed` surfaces the discovery message to the user;
   `.Development` falls back to the existing development default.
2. Run `new_supervisor` on a dedicated worker/controller thread (not in frame
   callbacks): `start`/`request_start` block only that thread with bounded
   deadlines; drain `ServerEvent` values into the runtime mailbox and reject
   stale generations with `is_current_event`. Call `shutdown` or `close` on app
   exit so the owned launcher receives `shutdown`, exits within budget, and any
   forced termination targets only the child this app spawned. Never construct a
   supervisor for an explicit external target.
3. Register the packaged orphaned-server cleanup and user data root decisions
   with the preferences lane: Blood Anvil user data root is
   `%APPDATA%\com.bloodanvil.desktop` (or `BLOOD_ANVIL_DATA_DIR` in isolated
   tests); server data is `<root>/server/blood-anvil.db` and
   `<root>/server/uploads`.
4. Release qualification consumes the lead-built executable from
   `./scripts/blood/verify.ps1`/`./scripts/blood/run.ps1 build` through
   `packaging/windows/build.ps1`; no release command modifies shared manifests,
   scripts, entry points or the kernel.

## 11.03 — Supervise an optional local server

Observed behavior: implemented in the five Blood release modules above.
Discovery recognizes a complete packaged layout and fails closed on partial,
marked-empty, or non-file marker layouts. Explicit targets and deterministic
scenes never select the managed backend. The supervisor configures isolated
per-user data/uploads paths (including paths with spaces), rejects occupied
ports without adopting or killing the occupant (wrong service -> `WrongService`,
expected healthy Anvil-like service -> `PortConflict`), enforces bounded startup
with token/version identity and exact health validation, reuses a live owned
child on retry without respawn, detects crash and waits for explicit retry,
restarts with a new generation while preserving on-disk server data, and
performs bounded graceful shutdown with forced termination of only the owned
child when the child ignores `shutdown`. Readiness tokens and synthetic secret
markers never appear in user-facing error messages.

Tests (isolated lane snapshot):
`./scripts/blood/run.ps1 test tests/release` — results and counts recorded below.
Dedicated coverage:
- `tests/release/lifecycle_tests.blood`: discovery; startup selection;
  reuse/spaces/graceful shutdown; wrong service + port conflict preservation;
  identity/wrong health rejection with no token/secret leak; startup timeout and
  cleanup; crash/restart/persistence; forced shutdown and close cleanup.
- `tests/release/smoke.blood`: isolated compiler smoke for identity/parsers.

Negative/regression cases added: non-loopback/https/remote/credential/path/query
origins; missing/zero/overflow port; wrong ready prefix/token/version; wrong
health media type/payload/version; non-file marker; partial/marked installs;
wrong-service/healthy occupant; startup hang; crash; ignore-shutdown; synthetic
secret marker in child stdout/stderr must not leak into errors.

Evidence: synthetic fixtures under `fixtures/release/`; generated logs, DB and
uploads stay under the ignored `target/blood-check/runs/` tree.

Unresolved integration: kernel/preferences wiring listed above is lead-owned; a
worker thread/event pump adapter is required for UI responsiveness because the
supervisor API is blocking by design and must not run on the UI thread. No live
external server, real account or existing Anvil instance was used.

## 11.04 — Produce a local Windows distribution

Observed behavior: `packaging/windows/build.ps1` produces (under ignored
`target/blood-check/release/windows-package/`):

- staged `blood-anvil.exe` (built native Blood executable from the lead build
  slot; `-SkipReleaseBuild` can reuse the verified `target/blood-check/anvil-blood.exe`
  for packaging-plumbing verification only),
- bundled Bun `server/runtime/bun.exe`, bundled server `server/app/index.js`
  and Pyodide worker/assets, `server/app/launcher.js` with Blood Anvil
  readiness prefix/token/version, built web client `server/web/`, five built-in
  skills `server/skills/`,
- `LICENSE`, `README.txt`, `THIRD_PARTY_NOTICES.txt`, OpenMono OFL, Blood
  toolchain license/notice files,
- `Uninstall.exe`, deterministic `manifest.json` with Blood Anvil identity and
  per-file sizes/SHA-256, deterministic payload zip, self-extracting installer
  `Blood-Anvil-Setup-0.1.0.exe` with `BLOODPKG` footer hash, `SHA256SUMS.txt`,
  `build-info.json` and `build-identity.txt`.

Separate identity: product/app `blood-anvil`/`Blood Anvil`, data root
`com.bloodanvil.desktop`, install marker `.blood-anvil-install`, backup
`.blood-anvil-backup`, payload magic `BLOODPKG`, managed port `3101`, readiness
token env/prefix `BLOOD_ANVIL_SERVER_TOKEN` /
`BLOOD_ANVIL_SERVER_READY`, shortcuts `Blood Anvil` / `Uninstall Blood Anvil`,
test-only shortcut env overrides `BLOOD_ANVIL_INSTALLER_PROGRAMS_DIR` /
`BLOOD_ANVIL_INSTALLER_DESKTOP_DIR`, and separate installer GUIDs. Existing
Anvil `com.anvil.desktop`, `anvil-desktop.exe`, `.anvil-install`, `ANVILPKG`,
port `3001` and `ANVIL_SERVER_READY` are explicitly not reused; installer paths
overlapping existing Anvil or Blood Anvil data are refused. No registry writes,
no signing, no publication, and no secrets or `.env`/development paths are
staged.

Packaging build verification (this run, packaging plumbing with
`-SkipReleaseBuild` using the verified baseline executable):
- command: `powershell -NoProfile -ExecutionPolicy Bypass -File apps/desktop-blood/packaging/windows/build.ps1 -SkipReleaseBuild`
- Installer: `target/blood-check/release/windows-package/Blood-Anvil-Setup-0.1.0.exe`
  `52,548,327` bytes SHA-256 `81a35d6bef19aca0dd82d433006c039830f5c27fa17b5891145ac182842c0477`;
  payload `Blood-Anvil-Payload-0.1.0.zip` `52,434,607` bytes SHA-256
  `2c0228635a20e5f1816a7fa3779c5e77030ef67a2da9ff77197fc7fcd113f5c0`;
  stage `399` files / `122,227,034` bytes, `398` manifest payload files,
  `5` built-in skills; manifest SHA-256
  `41a5d0a8741908de3e5979329317ae2d771c722800182e891ca166b529f7d84c`;
  staged `blood-anvil.exe` is the verified baseline `target/blood-check/anvil-blood.exe`
  (`1,273,344` bytes SHA-256
  `328398213fdea76473fbd418a3be8f2aa2f2627935e8662f866bdb0b792e0bfd`).
  This proves packaging/installer/server plumbing only. An integrated build
  must rebuild without `-SkipReleaseBuild` from the integrated checkout before
  11.04/11.05 qualification.

Tests: `tests/release/artifact_tests.blood` opt-in checks package layout,
required files/skills/licenses/notices, manifest inventory and hashes, footer
bounds/hash, checksum list, secret hygiene, installer lifecycle (unowned/drive/
relative/protected path refusal, path with spaces, upgrade/backup, rollback,
uninstall preserving modified file and data, shell shortcut creation/removal
and unrelated shortcut preservation), existing Anvil data/process survival,
and real bundled launcher health/thread/profile/fact/attachment/restart
persistence.

## 11.05 — Qualify the Windows build for handoff

Observed behavior: default `tests/release/release_tests.blood` validates the
separate identity, SHA-256 vectors, origin/ready/health parsing negatives,
scenario/web-parity/phase-evidence fixture completeness and synthetic
manifest verification without needing artifacts. Opt-in artifact tests qualify
an exact built installer in isolated disposable directories and verify existing
Anvil data/process are untouched. Installed GUI deterministic smoke and
installed web-parity/math/chart/HTML checks require the integrated host/UI
build; they are gated behind `BLOOD_RELEASE_GUI_OPT_IN=1` and are reported as
blocked until the integrated build and quality sign-off exist.

Qualification evidence is recorded below after each run. Qualification is
explicitly provisional until the lead rebuilds the package from the integrated
checkout and replays the full gate.

## Commands, counts and evidence (recorded per run)

Isolation lines from the serialized lane snapshot runner (no integrated or bare
compiler invocation):

- `Verified standalone blood-anvil on blood/implementation at 78653be`
  `Isolation release [release] check`
  `Isolated check snapshot ...\runs\lane-661727339eeb41ba985e8844b3f0287b\apps\desktop-blood`
  `ok: check` (exit 0).
- `Verified standalone blood-anvil on blood/implementation at 931d8be`
  `Isolation release [release] test tests/release`
  `Isolated test snapshot ...\runs\lane-fb2ede8a8feb4266912743a4488ad5ce\apps\desktop-blood`
  `ok listed=0 picked=22 executed=22 passed=22 failed=0 skipped=0 refused=0`
  (exit 0).

Test-file counts in the passing 22-test run:

| File | Tests | Kind |
| --- | ---: | --- |
| `tests/release/smoke.blood` | 2 | default, real assertions |
| `tests/release/lifecycle_tests.blood` | 8 | default, real fake-child + HTTP checks |
| `tests/release/release_tests.blood` | 5 | default, real parser/hash/fixture/manifest checks |
| `tests/release/artifact_tests.blood` | 7 | opt-in (`BLOOD_RELEASE_OPT_IN=1`): 6 real artifact/installer/server checks + 1 GUI-gated early return |

Opt-in distinction: the 22-pass run was executed with
`BLOOD_RELEASE_OPT_IN=1`, `BLOOD_RELEASE_PACKAGE_ROOT=<repo>/target/blood-check/release/windows-package`
and `BLOOD_RELEASE_REPO_ROOT=<repo>`. Of the 22 passed tests, 15 are always-on
default tests and 6 are real opt-in checks (package layout/manifest/licenses/
secrets, installer path safety, installer install/upgrade/rollback/uninstall,
installer shortcuts, existing Anvil process survival, packaged launcher
health/thread/profile/fact/attachment/restart persistence). The seventh opt-in
test, `opt-in installed release gui deterministic offline smoke in isolated
environment`, requires `BLOOD_RELEASE_GUI_OPT_IN=1`; it took its explicit
`if !gui_opt_in_enabled() { assert true; return }` early-return branch and did
**not** exercise the installed GUI. That GUI test and the installed web-parity
math/chart/HTML sign-off remain blocked on the integrated host/UI build and
quality sign-off.

Failing inputs found and repaired during the lane runs (regressions encoded in
the fixtures/tests above):

- `fixtures/release/web_parity.tsv` had one missing tab on the MCP row; fixed
  and covered by `check_tsv` column-count assertion.
- Packaged `README.txt` did not name `BLOOD_ANVIL_SERVER_TOKEN`; added to the
  managed-server boundary section and asserted by the layout test.
- Windows MAX_PATH overflow in the opt-in installer tests (tokenized long
  `target/.../runs/lane-<guid>/...` roots); test roots now resolve to a short
  ignored directory and unique short folder names; installer lifecycle test
  was split into three shorter tests to stay inside the 30 s default timeout.
- Supervisor timing tests raced under parallel test-process load (Bun startup
  exceeded the old 300–800 ms fixture timeouts, and ephemeral ports could race);
  test fixture startup budgets were raised, `free_port` is process-PID-scoped,
  and startup-timeout assertions were widened while remaining bounded.
- Earlier compile diagnostics fixed in lane: view escape in probe header parse,
  typed `Vec`/`Result`/commit-adapter bindings, linear child replacement via
  `std.mem.replace`, unique ownership for `tree_path`/array paths, and
  `ServerConfig` unwrapping in test fixtures.

Supplementary manual PowerShell checks (not substitutes for the Blood suite):
the built installer installed into a path with spaces, upgraded to a
`.blood-anvil-backup`, rolled back, uninstalled while preserving a modified
README, created/removed isolated Blood Anvil shortcuts without touching an
unrelated shortcut, and the bundled Bun launcher answered the exact health
contract, created a thread and shut down cleanly with exit 0.

Missing dependencies / blocked integration:
- Lead-owned kernel/preferences startup-plan + worker-thread event pumping for
  `anvil.release` (see integration calls above).
- Integrated native executable rebuilt without `-SkipReleaseBuild`; current
  package embeds the verified baseline smoke executable, not the completed UI.
- Quality sign-off and installed GUI web-parity (math/chart/HTML) evidence.

## Qualification status

- 11.03: implemented and isolated-tested; provisional until lead integrates the
  startup plan and worker loop and replays `tests/release` on the integrated
  checkout.
- 11.04: packaging/installer/layout/licensing/server checks pass on the local
  baseline-executable package; integrated rebuild and lead review still
  required before 11.04 acceptance.
- 11.05: disposable install/upgrade/rollback/uninstall, existing Anvil
  data/process preservation and packaged managed-server persistence checks
  pass; installed GUI smoke and quality/web-parity sign-off are **not**
  qualified. Per LANES.md the release worker cannot declare qualification.

## Limitations and manual gaps

- No pristine Windows VM/Sandbox was used; isolated disposable directories and
  whitelisted process environments on this host are used for installer/server
  checks. Pristine-host, SmartScreen/unsigned behavior and OS logoff/shutdown
  hooks remain manual.
- Live screen-reader speech, real OS save-dialog export interaction,
  interactive installer GUI, physical drag/drop and live provider-backed turns
  remain manual/owner-lane checks.
- Installed GUI parity outcomes (math/chart/HTML) depend on integrated UI lanes
  and quality sign-off; this lane does not fabricate or claim them.
- The Windows package remains unsigned and must not be published.
