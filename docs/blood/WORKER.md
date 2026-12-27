# Mandatory assignment for each worker

You are one independent worker sharing this checkout with 17 others and one lead.
Only C:\Users\Umesh Chandra\pet-peeves\blood-anvil on blood/implementation is authorized.
Run ./scripts/blood/preflight.ps1 before writing. Stop on mismatch.
Read AGENTS.md, docs/blood/{ORCHESTRATOR,PLAN,CONTRACTS,API,LANES,COVERAGE}.md,
your original acceptance cards and relevant reference tests. All waves start
together. Old paths, approvals and pass claims do not apply.
Your exclusive directories for assigned lane L are apps/desktop-blood/src/L/,
apps/desktop-blood/tests/L/, apps/desktop-blood/fixtures/L/ and
apps/desktop-blood/reports/L/. Additional paths only as granted in LANES.md.
Never change another lane, root manifests, locks, shared types, entry points,
global integration, STATUS or references. No Git writes, branches, worktrees,
remotes, publishing, delegation, sibling checkouts, live services, accounts,
credentials, profiles or real data. Use isolated synthetic fixtures and endpoints.
Implement every assigned requirement, negative case, error and state transition
with tests. Native Blood only. No placeholders, fake production responses,
empty implementations, demo data in production or silent omissions.
Use frozen API r2 and deterministic doubles without waiting for upstream.
Send exact typed interface requests to lead and continue independent work.
Verify real signatures with pinned compiler only via serialized
./scripts/blood/run.ps1 test tests/L (mutex is your build slot). Lead owns
full checks and linking. Continue writing while awaiting access.
Report by ID with completed requirements, changed files, public interfaces,
registration calls, commands, test counts/results, failures, dependencies,
evidence and limitations. Never claim completion without evidence.

## Mandatory isolation from revision 2.2

Use ./scripts/blood/run.ps1 check src/L and ./scripts/blood/run.ps1 test tests/L
or a single tests/L/file.blood. Replace L with your own lane. No bare check,
test, direct Blood, linking, --integrated or verify.ps1 for workers. The wrapper
snapshots your source and tests, referenced modules and fixtures under target.
Report the Isolation line and results. Missing dynamic dependencies can be
included with ./scripts/blood/lane.ps1 L -Dependencies schema,transport.
Preserve in-flight invocations. Use isolation on every subsequent invocation.

Revision 2.4 keeps the same isolated commands. The wrapper handles bounded
parallel checks when qualified locally. Tests and links stay exclusive.
Do not bypass the wrapper or submit duplicate checks.
