# Chat lane handoff (03.04–03.07)

Scope: `anvil.chat` feature reducer/view under `src/chat/`, chat tests under
`tests/chat/`, isolated Bun harness under `harness/`, synthetic evidence and
this report. Uses only frozen API revision 2 (`anvil.contracts`); no shared
types, entry points, manifests or other lanes were modified.

## Public surface

- `anvil.chat.initial() -> State`
- `anvil.chat.update(mut State, anvil.contracts.Intent, FrameContext) -> Vec<Effect>`
- `anvil.chat.receive(mut State, anvil.contracts.BackendMsg, FrameContext) -> Vec<Effect>`
- `anvil.chat.view(State, FrameContext, mut ui.View<Intent>)`
- `anvil.chat.draw_scene(State, mut ui.View<Intent>)` for host/lead scene registration
- Deterministic scene states: `scene_streaming()`, `scene_steer()`,
  `scene_approval()`, `scene_chat_recovery()`
- Stable keys/constants: `approval_card_key`, `approval_action_key`,
  `COMMIT_DRAFT_CONTROL` (`chat-commit-draft`), `RETRY_SEND_CONTROL`,
  `RECONCILE_RETRY_KEY`, `COMPOSER_VERIFY_KEY`, `COMPOSER_STOP_KEY`

### Integration calls

- Intent `Submit(StartTurnRequest)` / `Steer(SteerTurnRequest)` / `Stop(str)` /
  `SelectThread(str)` and `Activate { owner: .Chat, control, value }` for
  `composer-verify`, `composer-stop`, `timeline-approval-*`,
  `timeline-reconcile-retry`, `chat-retry-send`.
- Dispatch effects use `Command { owner: .Chat, key, op }` with operations
  `CreateThread`, `Threads`, `Start`, `Steer`, `Interrupt`, `Approve`,
  `Snapshot` and normal revision-2 replies (`Thread`, `Threads`, `Snapshot`,
  `Accepted`, `Packet`, `Closed`, `Flag`, `Failed`).
- On accepted open/steer, emits
  `Route(Activate { owner: .Composer, control: "chat-commit-draft", value: client_message_id })`
  so composer clears only the accepted revision. Rejections emit no commit
  route.
- Host/lead scene registration: map `streaming` -> `scene_streaming`,
  `steer` -> `scene_steer`, `approval` -> `scene_approval`,
  `chat-recovery` -> `scene_chat_recovery`, each drawn by `anvil.chat.draw_scene`.

## 03.04 Stream the first answer into the timeline

Observed behavior: first nonempty send creates a thread
(`memoryMode: full`, `projectId: null`), then opens a turn with omitted parent,
selected model, generated `desktop-*` client message id, selected model, and
`selectiveVerify` flags only when Verify is enabled. The draft commit route is
emitted only after `Accepted`; failed create/open, duplicate submit during
gated open and loss of response preserve the draft/no-commit path. Accepted
readers are tracked by monotonic sequence; packets update per-thread live state
even when another thread is selected. Replace discards provisional text,
completion keeps the terminal live turn visible until its snapshot arrives,
and the snapshot replaces it once after reconciliation. Stale snapshot replies
are rejected by applied order.

Tests/commands/evidence:
- `./scripts/blood/run.ps1 test tests/chat` -> `ok listed=0 picked=32
  executed=32 passed=32 failed=0 skipped=0 refused=0` (shared lane suite).
- `send_turn_tests.blood`: 9 tests covering first send/create/verify/draft
  commit, failed create, refused open, duplicate gated open, streaming before
  final chunk + delayed snapshot once, replacement, background delivery,
  delayed refresh, stale snapshot order.
- `recovery_tests.blood`: lost open/lost create/truncated/reload/search and
  generation retirement.
- Regression added/fixed: after truncated EOF and automatic refresh missing
  the turn, the failed live turn stays visible; re-selecting the thread with
  authoritative saved state replaces that terminal failed live turn once
  (`recovery_tests.blood:128`).

Unresolved integration work: lead routes commit-draft control to composer and
packet replies with owner `.Chat`; host/lead registers scenes.

## 03.05 Steer and interrupt a running turn

Observed behavior: Steer is only dispatched while a live running turn has a
concrete turn id; it carries `expectedTurnId` equal to the active turn id. The
old reader, sequence and live text remain active until `Accepted`. A definitive
409 preserves the old reader/text/draft and surfaces the message; acceptance
retires the old sequence, installs the new sequence and discards late old
packets/completions. Stop targets the active turn id, ignores repeat stops
while in flight, ignores a false interrupt as termination and refreshes the
snapshot; a true result marks stopping until the terminal/interrupted event.
Stop and background completion are scoped to the origin thread across switches.
Lost steer responses reconcile through a snapshot without auto-resubmitting and
keep the draft.

Tests/commands/evidence:
- `./scripts/blood/run.ps1 test tests/chat` -> 32 executed / 32 passed.
- `steer_stop_tests.blood`: 7 tests covering 409 refusal preserving old
  reader/sequence/output/draft + later old output, accepted steer new
  sequence/discard late old completion, stop twice/false reconcile, terminal
  false interrupt, stop during switch, turn ending during steer rejection,
  lost steer reconcile without resubmit.

Unresolved integration work: lead/runtime maps `Command` streams to transport
reader sequences; composer supplies `Submit`/draft revision and consumes the
commit-draft route.

## 03.06 Resolve tool approvals inside chat

Observed behavior: `ApprovalRequired` records server, tool name, reason and
literal escaped argument preview, keeps first duplicate ID, and marks the
thread awaiting approval. Approve / Always allow in thread / Deny dispatch the
three exact decision bodies; one in-flight request per approval blocks repeat
clicks. The SSE reader stays open during decisions. Success clears the card and
notice; transient failures keep the card actionable with a retryable error;
404 expiry removes only the expired approval and shows an expired notice.
Thread switches preserve in-flight decisions, and terminal/interrupted turns
clear pending approvals and ignore late replies without resurrection.

Tests/commands/evidence:
- `./scripts/blood/run.ps1 test tests/chat` -> 32 executed / 32 passed.
- `approval_tests.blood`: 7 tests covering details/literal args/duplicate ID,
  all three bodies + reader open, double click single decision + saved finish,
  transient failure retry, 404 expired-only notice, thread-switch preservation,
  cancelled turn late-reply suppression.
- `view_tests.blood`: deterministic streaming/steer/approval/chat-recovery
  `ui.Scene` + `FakeShell` + `OutlineText` frames with nonzero semantic nodes
  and identical repeat frame node counts.

Unresolved integration work: shell rail reads `awaiting_approval_threads`;
answers lane renders approval card visuals using the same stable keys.

## 03.07 Prove recovery against the Anvil server

Observed behavior: isolated Bun harness (`harness/chat_fixture.ts`) starts the
existing Hono app factory with in-memory SQLite, temporary uploads, scripted
model/MCP executor and ephemeral loopback port; prints
`ANVIL_CHAT_FIXTURE <url>`; accepts `continue`/`shutdown` on stdin and exits 0
cleanly. Bun integration tests (`harness/chat_fixture.test.ts`) exercise real
successful streamed turns, 409/success steer branch, interrupt, live approval
resolution/404 duplicate, and a loopback truncation test double. Blood state
tests cover truncated EOF unlocking the composer with an actionable error,
preserving partial failed content until saved reload, failed refresh retry and
generation retirement.

Tests/commands/evidence:
- `./scripts/blood/run.ps1 test tests/chat` -> 32 executed / 32 passed.
- `./scripts/blood/run.ps1 check src/chat` -> `ok: check` (isolated snapshot
  lane-82beb89196694ea1b4b43612d4e12d60 at commit d8fbbba).
- `bun test apps/desktop-blood/harness/chat_fixture.test.ts` -> 5 pass, 0 fail,
  80 expect() calls (real fixture process success/steer/stop/approval plus
  loopback truncation test double). Harness uploads use explicit temp root
  `target/blood-check/runs/chat/uploads-*`, removed on clean shutdown.
- `recovery_tests.blood`: truncated EOF actionable error unlocks composer and
  preserves partial failed turn; saved reload replaces it; failed refresh
  retry; generation retirement rejects late packets.

Evidence paths: isolated lane snapshots under
`target/blood-check/runs/lane-*/`; report at
`apps/desktop-blood/reports/chat/README.md`. No committed pixel captures were
generated by this lane; host/lead owns window capture/tree output.

Unresolved integration work and limitations: transport lane supplies the
loopback HTTP adapter for the real harness endpoint; the Blood lane integration
tests drive deterministic scripted backend replies while the Bun harness tests
exercise the real Hono/engine server over loopback directly. Lead composes
production transport with chat commands, registers scenes and runs full
integrated verification. No live providers, accounts, credentials, real data
or sibling checkouts were used.
