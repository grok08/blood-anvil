# Runtime lane handoff — 02.01, 03.02, 03.03

Contract revision: 2 (foundation `499ee8e`). Lane: `runtime`.
Source root: `apps/desktop-blood/src/runtime/` (namespace `anvil.runtime`).
Tests: `apps/desktop-blood/tests/runtime/`. Fixtures: `apps/desktop-blood/fixtures/runtime/`.

## Verification

- Isolated runner: `./scripts/blood/run.ps1 test tests/runtime`
- Isolation output: `Isolation runtime [runtime] test tests/runtime`
- Test snapshot: `target/blood-check/runs/lane-0afa4019974d47e5a9f0777ee4d40240/apps/desktop-blood`
- Result: `ok listed=0 picked=41 executed=41 passed=41 failed=0 skipped=0 refused=0` (exit 0, `verification.txt` and `compiler.log` beside the snapshot).
- Test split: app runtime 13, scheduler 11, startup 4, turn state 13 = 41 tests (plus `support.blood` with 0 tests).
- Current isolated check: `./scripts/blood/run.ps1 check src/runtime` -> `ok: check` (exit 0, snapshot `target/blood-check/runs/lane-9eb37a339a7a435c8332a8c8dbf7fa52/apps/desktop-blood`, `verification.txt` and `compiler.log`).
- Earlier isolated `check src/runtime` snapshots (lane-83a41d61…, predating the final repairs) reported 1 view escape in `validate_server_origin`, `has_turn` in a test, and a redundant `.to_u64()`; all three were repaired, and the green test and check runs above validate the current snapshot.

## 02.01 · Connect workers to the UI thread

Observed behavior:

- **Clock** (`clock.blood`): `FakeClock { now_secs: f64 }` with `new(start_secs)`, `now()`, `set(now_secs)`, `advance(delta_secs)`. All scheduler, reducer and app time is injected monotonic seconds; runtime never reads a system clock and exposes no idle timer.
- **Startup** (`startup.blood`): `resolve_startup(args, env_server, saved_preference)` applies `--server` > `ANVIL_SERVER_URL` > saved preference > `http://127.0.0.1:3001`; accepts `--server <url>` and `--server=<url>`; rejects duplicate/missing/empty server flags; preserves every other host argument unchanged and sets `deterministic` for `--scene` or `--scene=...`. `validate_server_origin` accepts only `http://` origins on `127.x.x.x`, `localhost`, or `[::1]` with an explicit port 1–65535 and no credentials, path (single trailing `/` normalized), query, fragment, whitespace or control bytes. Invalid input fails `Fault { kind: .InvalidRequest }` with a message that never echoes the URL, host or credentials.
- **Command boundary** (`runtime.blood`, `mailbox.blood`): uses `anvil.contracts.Command` and `BackendMsg` directly. `RuntimeState.issue` / `issue_scoped` allocate monotonic request IDs (failing `.Runtime` on exhaustion), fill `RequestKey.scope` with current server/generation/project/thread/private, operation name and entity, register the pending request, and register stream cancellation tokens for Start/Steer. Start computes `last + 1` (or 1); Steer computes a fresh high-bit sequence epoch `((last >> 32) + 1) << 32 | 1`. Pending metadata retains owner, kind, operation, entity, server, scope, prompt/model label, acceptance, sequence base and bound turn ID. `submit`/`submit_scoped` issue and enqueue; queue overflow retires the request and fails `.Runtime` with "worker command queue is full".
- **Guards** (`AppState.apply` / `apply_at`): rejects before mutation stale generations, unknown/retired request IDs, owner mismatch, request-key mismatches (request ID, operation, entity, server, generation, project/thread, private), packets or Closed before `Accepted`, stale sequence `<=` per-thread watermark, sequence 0, packets on the wrong thread/turn binding, and callbacks from retired readers. Accepted streams keep their request active until `Closed`. `Accepted(value)` uses a nonzero value as the sequence base, or the runtime-computed base when 0; it atomically retires other readers for that thread and installs a monotonic watermark (`base - 1` only when higher). `Packet` requires acceptance, validates sequence/turn binding, reduces through `TurnState`, records the watermark and last packet. `Closed` requires acceptance, retires the request and turns an error or missing `turn/completed` into `TurnState.fail_stream` (a completed turn is unchanged). `Failed(Fault)` retires the request and stores the fault. Health/Models projections and reply tag/owner/request ID are updated for visible-change reporting.
- **Bounded buffers and polling** (`mailbox.blood`, `runtime.blood`, `app.blood`): `Mailbox` capacity `MAX_INBOX_MESSAGES = 1024`; `try_push` fails when full/closed; `pop`/`drain`. `CommandQueue` capacity `COMMAND_QUEUE_CAPACITY = 64`. `WorkerPool` holds `WORKER_CONCURRENCY = 8` active slots; `take_next` only starts work while slots are available; `finish_one` releases a slot; `shutdown` closes/drops the queue, clears active slots and releases streams. `RuntimeState.shutdown` cancels stream tokens, clears active requests/registrations/scheduled work and shuts the pool. `AppState.poll(now_secs)` drains at most `MAX_MESSAGES_PER_POLL = 64` inbox messages, leaves the 65th for the next poll and sets an immediate continuation deadline; then runs due scheduled work in `(due_at, id)` order and steps all per-thread schedulers. An empty inbox with no due work/no turn deadline returns `false` and `next_deadline()` is `None`. Scheduled `Apply` re-enters the same guarded apply path; scheduled `Submit` only enqueues when its command generation still matches.
- **Connection lifecycle**: `connect` validates the endpoint, increments generation (saturating), retires active requests/stream registrations and live/pending turns, clears cached health/catalog/selection and keeps per-thread stream sequence watermarks monotonic across reconnect. Invalid endpoints leave generation/server/state unchanged. Stream cancellation registry supports `cancel_stream`, `is_stream_cancelled`, `cancel_all_streams`, `cancel_request`, `retire_request`; a stale `Closed` for an already retired request removes only the stale token and never mutates visible state.
- **Background/hidden work**: approval and turn state is per thread; a hidden/background thread does not change `selected_thread_id`, still tracks `running_thread_ids` and `awaiting_approval_thread_ids`, and clears them on completion.

Negative and regression inputs covered: all invalid endpoint classes without echoing input; missing/duplicate/empty server flags; queue overflow on the 65th command; 1024/1025 mailbox bound; 64/70 poll cap and continuation; stale generation/request/owner/key cases; packet/Closed before Accepted; stale and duplicate sequence values; stale stream close after steer replacement; rejected steer 409 retaining the original reader; reconnect watermark retention; closed/dropped inbox; delayed scheduled replies at 5s/10s; idle poll; cancellation and shutdown; hidden-thread approvals; transport close error, EOF without completion, and natural close.

Unresolved integration calls: the lead composes the production `anvil.transport` adapter and OS worker threads around `RuntimeState.take_next_command` / `finish_command` / `inject_backend` (runtime contains no transport, host or UI imports and never performs network I/O). The worker pool validates slot/queue accounting deterministically rather than spawning OS threads itself.

## 03.02 · Pace streamed output with one clock

Observed behavior (`scheduler.blood`):

- `SchedulerOptions` defaults: `max_prose_buffer_chars = 20_000`, `chars_per_frame = 22`, `frame_duration_secs = 0.01667`, `tool_batch_secs = 0.050`, `max_drain_frames = 8`; injectable overrides via `SchedulerOptions { ... }`.
- `StreamScheduler` queues prose per item, counts UTF-16 code units, releases excess over 20,000 immediately without splitting a Unicode scalar (`utf16_prefix` returns a whole scalar when it exceeds the remaining budget), and paces around 22 units per 16.67 ms frame with elapsed-frame scaling clamped to `[0.5, 6]` frames and a minimum of 1 unit.
- Reasoning summaries emit immediately with no deadline. Tool output batches per item and flushes on the 50 ms deadline independently of pending prose; empty deltas are ignored. Hidden mode flushes pending output immediately and future pushes release immediately. `discard_prose(item_id)` removes only that item's pending entries and cancels the pending frame when the queue empties.
- `drain_before(now_secs)` flushes tool output immediately and requires prose to drain within `max_drain_frames` frames (or flushes immediately when hidden/empty). The completion barrier is reported once through `take_completion_ready()`. `dispose()` clears all state. `next_deadline()` returns the earliest finite tool/frame deadline and `None` when hidden or empty; no idle deadline is armed.
- Blood adaptation: methods take `now_secs` as an injected argument and return ordered `Vec<SchedulerUpdate>` (`Prose`, `Reasoning`, `Tool`) instead of storing callbacks; completion is observed through `take_completion_ready()`. Behavior is otherwise the web/Rust port.

Tests: 11 scheduler tests pass (immediate reasoning/22-per-frame, elapsed scaling/cap, 20,000 bound, tool-only 50 ms batch, independent tool flush, emoji/UTF-16 boundaries, replacement discard, hidden flush/barrier, eight-frame completion barrier, empty/drained no-deadline).

## 03.03 · Reduce events into live per-thread state

Observed behavior (`turn.blood`):

- `TurnState` keeps one `LiveTurn` per thread keyed by server turn ID and monotonic stream sequence; `last_sequences` watermarks are retained by `remove_turn` and `retire_all_live` so late/obsolete packets and reconnect-stale sequences stay retired. Every `TurnEvent` variant is mapped; `Unknown` is ignored without creating/mutating a live item. Foreign thread/turn packets, duplicate sequences, events after completion and late events are ignored.
- `LiveTurn` retains route, resolved/escalated model IDs, client message ID, stage/detail, status, usage, error, follow-ups, attempts, memory citations, and ordered items indexed by wire ID with item role/kind/started/completed/text, reasoning summaries by `summaryIndex`, tool output, artifacts indexed by artifact ID (`preview()` only when complete), sources indexed by source number (duplicate source IDs ignored, first retained), and pending approvals indexed by approval ID (duplicate approval IDs keep first; resolution removes; pending approvals survive hidden/background threads and clear on terminal application).
- Prose, reasoning summaries and tool output flow only through the thread's `StreamScheduler` emissions; `AgentMessageReplace` discards that item's pending prose before atomically replacing text. Completion is stored as a pending terminal and applied exactly once only after the scheduler's completion barrier; duplicate completions and late deltas are ignored. `fail_stream` flushes buffered prose/tool output before applying `Failed` with `stream_error`; `fail_stream` before the first event clears only the pending turn, and a late failure after a valid completion is ignored. `accept_turn`/`accept_steer` bind pending prompts/model labels; steer installs a new monotonic sequence boundary and disposes the superseded turn/scheduler. Artifacts become previewable only on their own `ItemCompleted`, never merely from turn completion, and truncated/failed partial artifacts stay non-previewable while retaining content.

Tests: 13 turn-state tests pass (all known events, interleaved threads, scheduled-only visibility/hidden flush, correction discard, duplicate source, unknown event, completion barrier/duplicate, failure/interruption, hidden approvals, obsolete/foreign/late packets, fail_stream, partial artifacts, accept turn/steer).

## Public interfaces (`anvil.runtime`)

Files: `src/runtime/clock.blood`, `startup.blood`, `scheduler.blood`, `turn.blood`, `mailbox.blood`, `runtime.blood`, `app.blood`.

- Clock: `FakeClock`, `FakeClock.new/now/set/advance`.
- Startup: `ParsedArgs`, `StartupConfig`, `validate_server_origin`, `parse_server_args`, `select_server_url`, `resolve_startup`.
- Scheduler: constants `DEFAULT_*`, `SchedulerOptions` + `default()`, `SchedulerUpdate`, `StreamScheduler` + `new/with_options/buffered_prose_chars/is_hidden/is_draining/is_completion_ready/take_completion_ready/push_reasoning/push_tool_output/push_prose/set_hidden/drain_before/flush_all/discard_prose/dispose/next_deadline/step`.
- Reducer: `LiveItem`, `LiveArtifact`, `PendingApproval`, `PendingCompletion`, `PendingTurn`, `LiveTurn`, `TurnState`, `turn_event_thread_id`, `turn_event_turn_id`; `TurnState.new/is_hidden/turn/pending_turn/pending_turn_count/turn_count/last_sequence/has_pending_approvals/begin_approval_resolution/complete_approval_resolution/cancel_approval_resolutions/accept_turn/accept_steer/cancel_pending/remove_turn/retire_all_live/apply_event/step/set_hidden/next_deadline/fail_stream`.
- Mailbox/bridge: constants `COMMAND_QUEUE_CAPACITY`, `MAX_INBOX_MESSAGES`, `WORKER_CONCURRENCY`, `MAX_MESSAGES_PER_POLL`; `Mailbox`, `CommandQueue`, `WorkerPool`.
- Runtime/app: `RequestKind`, `PendingRequest`, `ScheduledEntry`, `ScheduledWork`, `RuntimeState`, `StreamRecord`, `AppState`; `RuntimeState.new/generation/applied_messages/active_request_count/stream_registration_count/scheduled_count/inbox_len/inbox_capacity/is_worker_open/worker_shutdown/server_url/is_request_active/stream_sequence/is_stream_cancelled/pending_request/allocate_request_id/inject_backend/pop_inbox/close_inbox_sender/record_applied/record_stream_sequence/remove_stream_sequence/cancel_stream/cancel_all_streams/cancel_request/retire_request/connect/shutdown/issue/issue_scoped/try_submit/submit/submit_scoped/take_next_command/finish_command/reserve_request/reserve_request_for/message_matches/schedule/schedule_at/next_deadline/take_due`; `AppState.new/with_runtime/set_now/connect/select_thread/issue/issue_scoped/submit/submit_scoped/inject_backend/schedule_at/has_pending_approvals/apply/apply_at/poll/next_deadline`.

## Bridge registration details for lead composition

No shared manifest, lockfile, contracts, entry, dispatcher, scene registry or ledger is edited by this lane; namespace `anvil.runtime` is discovered from `src/runtime/` and tests from `tests/runtime/`. Required lead wiring:

1. Startup: `let config = anvil.runtime.resolve_startup(host_args, env_server, saved_preference)?;` pass `config.host_args` to the host scene/UI parser and connect `config.server_url`.
2. State: `let state = anvil.runtime.AppState.new(); state.connect(config.server_url)?;`. For drafts/features the lead can keep feature state beside this runtime state and route intents/effects.
3. Dispatch: for `Effect::Dispatch(command)` from feature code, either call `state.submit(owner, op, thread_id, entity)?` (runtime allocates the request ID and enqueues) or `state.issue(...)`, then hand the `Command` to the lead's transport worker. The worker adapter pops bounded work with `state.runtime.take_next_command()` (or `runtime.workers.take_next()`), maps `command.op` to `anvil.transport.Client`, and builds `BackendMsg { key: command.key.clone(), owner: command.owner, reply }` preserving the exact key and owner on every success/failure. Call `state.runtime.finish_command()` when the worker slot is done.
4. Replies/streams: enqueue `BackendMsg` through `state.inject_backend(msg)` (and wake the host waker) or apply synchronously with `state.apply(msg)`. For `Operation::Start`/`Steer`, send `Reply::Accepted(base)` before any `Packet { seq, event }` / `Closed { seq, error }` for that reader; passing `0` makes the runtime use the precomputed pending `start_seq` (recommended), or pass an explicit nonzero base. Every stream packet/close must use the same `RequestKey`/owner and monotonic per-thread `seq`. Use `Reply::Failed(fault)` for refusals before acceptance (409 keeps the old reader).
5. Cancellation/shutdown: call `state.runtime.cancel_stream(request_id)` on Stop/interrupt/reader replacement, `cancel_request(request_id)` when retiring a request, and `state.runtime.shutdown()` on app close; worker/reader loops should observe `is_stream_cancelled`/their token and emit (or stop) accordingly.
6. Frame loop: call `let changed = state.poll(frame.now_seconds);` once per UI frame. If `state.next_deadline()` is `Some(due)`, arm one host wake at `due` (`cmds.after` in host units); if `None`, arm no timer. Use `state.set_now(now)` before direct `apply` outside `poll`.
7. Projections for feature lanes: `state.health`, `state.catalog`, `state.last_fault`, `state.last_reply_owner/request_id/tag`, `state.last_stream`, `state.running_thread_ids`, `state.awaiting_approval_thread_ids`, `state.turn_state.turn(thread_id)`, `state.turn_state.pending_turn(thread_id)`, `state.turn_state.has_pending_approvals(thread_id)`, and `state.turn_state.next_deadline()`.

## Changed files

- `src/runtime/clock.blood`
- `src/runtime/startup.blood`
- `src/runtime/scheduler.blood`
- `src/runtime/turn.blood`
- `src/runtime/mailbox.blood`
- `src/runtime/runtime.blood`
- `src/runtime/app.blood`
- `tests/runtime/support.blood`
- `tests/runtime/startup_tests.blood`
- `tests/runtime/scheduler_tests.blood`
- `tests/runtime/turn_tests.blood`
- `tests/runtime/app_runtime_tests.blood`
- `fixtures/runtime/turn_script.txt`
- `reports/runtime/README.md`

## Failures, limits and unresolved items

- No failing runtime tests remain in the isolated run (`passed=41 failed=0 refused=0`); `check src/runtime` also passes (`ok: check`).
- Runtime intentionally has no UI, so expected versus actual UI is not applicable; the fixture-driven replay test (`fixtures/runtime/turn_script.txt`) and state assertions are the deterministic evidence.
- `WorkerPool` is a deterministic bridge/accounting surface (bounded queue, 8 slots, shutdown release) rather than an OS-thread implementation; the lead must bind actual transport threads/waker as described above.
- Approval resolution failure/expiry notices are minimal (`resolving_approvals` begin/complete/cancel); feature lanes own approval error presentation.
- No shared-contract changes or contract revision requests are needed. Transport adapter composition is the only lead integration dependency.
