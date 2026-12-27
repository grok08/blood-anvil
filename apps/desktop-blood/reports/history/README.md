# History lane handoff (05.01-05.04)

Status: implemented in the isolated history lane; pending lead integration and
final replay. Verification command (isolated snapshot + serialized build slot):

```powershell
./scripts/blood/preflight.ps1
./scripts/blood/run.ps1 test tests/history
./scripts/blood/run.ps1 check src/history
```

## Public surface (`namespace anvil.history`)

Required revision-2 surface:

```blood
pub fn initial() -> State
pub fn update(mut s: State, intent: anvil.contracts.Intent, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>
pub fn receive(mut s: State, msg: anvil.contracts.BackendMsg, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>
pub fn view(s: State, frame: anvil.contracts.FrameContext, mut v: ui.View<anvil.contracts.Intent>)
```

Files: `src/history/dag.blood` (05.01 pure DAG and comparison projections),
`src/history/keys.blood` (stable lane-owned controls and node keys),
`src/history/state.blood` (05.02-05.04 state, effects, replies and conflict
recovery), `src/history/view.blood` (native `ui` view).

### 05.01 (DAG)

- Observed behavior: `active_turns` resolves `active_path_turn_ids` in server
  order, skipping missing IDs and resolving duplicate IDs with the last match.
  `branch_info` counts siblings sharing `parent_turn_id` (including multiple
  null roots) in snapshot order, returns zero-based index and count, and
  reports a single-sibling fallback when there is no snapshot. A turn absent
  from a present snapshot yields index 0 with the snapshot sibling count
  (at least 1). `latest_leaf_in_subtree` follows the last child in snapshot
  order, skips empty parent IDs, returns missing roots unchanged and stops
  deterministically on self-loops and parent cycles. Helpers never mutate the
  snapshot. `branch_info_in`, `sibling_leaf_ids`, `previous_sibling_leaf`,
  `next_sibling_leaf`, `turn_on_active_path` and `find_turn` are exported for
  branch controls and the comparison lane (10.01-10.02).
- Tests: `tests/history/dag_tests.blood` (web fixture, null selection, missing
  path IDs, multiple roots, three siblings, nested descendants, cycles,
  labels/sibling leaf targets).
- Failing input + regression: missing path IDs and cycles are regression
  cases that previously risked unbounded traversal; both are covered.
- Expected vs actual UI: branch controls show `Branch X of Y` and `X / Y` on
  the active path only; validated in `tests/history/view_tests.blood`.
- Evidence: test output saved by the lead's run; this report.
- Unresolved: none for pure DAG.

### 05.02 (Branch switch)

- Observed behavior: Previous/Next controls compute the sibling's latest leaf
  without wrap-around and dispatch `RevertThreadRequest { to_turn_id:
  Some(leaf) }` as `Operation.Revert` on key operation `revert_thread`.
  Replies adopt the returned snapshot for the target thread; a late reply for
  thread A while thread B is selected updates only A's cached snapshot and
  summary, leaving B selected. Failed reverts preserve the current snapshot
  and show `Could not switch branches: <message>`; retry dispatches a new
  request. Active turns, pending revert/delete and reconcile blocks refuse
  switching with explicit reasons. `Branch from here` stores a scoped
  `ParentTurnId` (explicit `Turn(id)` or `Root`), exposes
  `parent_for_next_send` (does not clear on refusal),
  `clear_branch_parent_on_acceptance` (acceptance only), `cancel_branch_parent`
  and `set_branch_parent`; selecting another thread or starting a new chat
  clears it. Reconnect/generation change retires pending writes with
  `Effect.Cancel`, marks reconcile blocks, and dispatches Threads/Snapshot
  reconciliation before retry.
- Tests: `tests/history/branch_tests.blood` (nested switch to D1/C, parent
  lifecycle including refusal/acceptance/cancel and explicit root, scoped
  parent, active stream guard, failed revert + retry, unexpected reply,
  in-flight selection change + reopen, reconnect retirement + reconcile,
  uncertain Transport failure reconcile).
- Failing input + regression: active-stream switch is refused with no
  dispatch; 409-definite vs Transport-uncertain faults are distinguished.
- Expected vs actual UI: view renders banner, branch errors, disabled
  directions with reasons; Next click dispatches exactly one revert; verified
  in `tests/history/view_tests.blood`.
- Evidence: `tests/history/branch_tests.blood`, `view_tests.blood`.
- Unresolved integration: composer/chat must use `parent_for_next_send` when
  building `StartTurnRequest`, call `clear_branch_parent_on_acceptance` only
  after server acceptance, and refuse steering while a branch parent is
  selected (preserving the draft). Call `set_thread_active(thread, true/false)`
  or equivalent read-only projection when a thread streams so controls stay
  guarded. Composer may render its own banner or use this lane's view/control
  keys.

### 05.03 (Fork)

- Observed behavior: `fork_from_turn` / `fork_from_root` /
  `fork_thread` validate non-empty rendered source turn and trimmed
  1-160-character title, dispatch `ForkThreadRequest { from_turn_id, title }`
  (`None` encodes null root) as `Operation.Fork` on key operation `fork_thread`
  and block duplicate requests per source thread. Success uses the returned
  snapshot/new thread ID, refreshes the summary and emits a `Threads` refresh
  plus `Route(Intent.SelectThread(fork_id))` only when navigation is still in
  scope; a newer thread selection or new-chat draft started while in flight
  keeps its selection/snapshot/branch parent and only adds the fork summary.
  Rejection preserves the original snapshot/selection/threads and shows
  `Could not fork conversation: <message>` scoped to source+turn (or root).
  Uncertain failures mark a reconcile block and request Threads refresh.
- Tests: `tests/history/fork_tests.blood` (middle fork/select/rail refresh,
  append refresh and original preservation, null root + invalid title,
  rejected fork, newer selection/new chat, duplicate click, pending fork
  delete guard, uncertain reconcile).
- Failing input + regression: rapid double click dispatches once; late/newer
  navigation is not hijacked; blank/overlong titles never dispatch.
- Expected vs actual UI: Fork button dispatches once, becomes disabled with
  `Waiting for the current fork to finish`, shows `Forking conversation...`
  and a root fork action; verified in `tests/history/view_tests.blood`.
- Evidence: `tests/history/fork_tests.blood`, `view_tests.blood`.
- Unresolved integration: on `Route(Intent.SelectThread(fork_id))` composer/
  chat/shell must scope drafts, sources and stream sequence to the new thread
  (separate from original) and load/refresh the fork snapshot; `Reply.Threads`
  from the emitted refresh must be routed to history (or shell must propagate
  the refreshed list). No client-side cloning of rows/attachments.

### 05.04 (Rename and delete)

- Observed behavior: `begin_rename_thread`/`rename_thread`/
  `save_rename_thread`/`cancel_rename_thread` trim titles and enforce
  `Title must not be empty.` and `Title must be 160 characters or fewer.`
  (character count). Validation fails without dispatch; rename applies the
  returned `ThreadSummary` before changing selection, updates snapshot
  metadata only (turns preserved), reorders threads newest `updated_at` first,
  closes the editor on success, preserves everything and keeps the editor
  open on failure (`Could not rename conversation: <message>`), and clears a
  previous editor's validation error when switching editors. `begin_delete_thread`
  / `confirm_delete_thread` / `cancel_delete_thread` guard active turns
  (`Wait for the active turn to finish before deleting`), pending rename
  (`Wait for the rename to finish before deleting`), pending revert/fork and
  reconcile blocks; duplicate delete is blocked. Only on successful
  `Reply.Flag(true)` is the thread removed: it cancels pending requests for
  that ID, removes only its cached snapshot/summary/errors/tombstone, rejects
  late snapshot/rename/delete/thread-list replies, refuses reselection, and
  selects the newest remaining thread (`Route(Intent.SelectThread(fallback))`)
  or emits a new-chat route (`Activate` owner Shell control `new-chat`) when
  none remain. Deleting an unselected thread preserves selection/snapshot.
  Failure keeps panel open and state untouched. Uncertain failures reconcile
  from the server thread list (absent thread completes deletion).
- Tests: `tests/history/thread_tests.blood` (validation/cancel, editor switch,
  failure, success reorder, serialize/conflict recovery, active guard, delete
  failure, selected cleanup/fallback/late replies, last thread new draft,
  unselected delete, uncertain delete reconcile, relaunch persistence).
- Failing input + regression: empty/161-character titles, active turn delete,
  late replies after delete and duplicate clicks are covered.
- Expected vs actual UI: rename panel exposes field/save/cancel and status
  error; delete panel shows disabled confirmation with reason and stays open
  on failure; verified in `tests/history/view_tests.blood`.
- Evidence: `tests/history/thread_tests.blood`, `view_tests.blood`.
- Unresolved integration: composer/chat/runtime must drop the deleted
  thread's draft, cached snapshot and stream sequence when history removes it
  (history cleans its own cache/tombstone and emits cancellation effects and
  the fallback selection). Lead/shell must handle `Activate` owner Shell
  control `new-chat`. Rename/delete server integration against the real Hono
  server remains for lead's integrated journey (isolated lane uses typed
  double replies).

## Registration calls

No shared files modified. Lead should register `anvil.history`:
`initial`, `update`, `receive`, `view`; route `Intent.Activate { owner:
.History, control, value }` and `Intent.SelectThread`; map operations/replies
as listed above and pass BackendMsgs with owner `.History` preserving
`RequestKey.scope.generation`/`server`. For comparison, use the pure helpers from `anvil.history`. For active stream guards, call
`anvil.history.set_thread_active`.

## Commands and results

- Preflight: `Verified standalone blood-anvil on blood/implementation at 35a599f` (preflight run before writing/when rechecked; no Git writes).
- `./scripts/blood/run.ps1 check src/history` -> exit 0.
  - Isolation: `Isolation history [history] check`
  - Result: `ok: check`
- `./scripts/blood/run.ps1 test tests/history` -> exit 0.
  - Isolation: `Isolation history [history] test tests/history`
  - Result: `ok listed=0 picked=45 executed=45 passed=45 failed=0 skipped=0 refused=0`
  - Test files: `smoke.blood` (1), `dag_tests.blood` (7), `branch_tests.blood` (11),
    `fork_tests.blood` (7), `thread_tests.blood` (11), `view_tests.blood` (8).
- Failure during development: `reset_for_retired` rejected `for key in move keys`
  on a read parameter; fixed by cloning keys when moving them into `Effect.Cancel`.
  Also fixed the DAG sibling-leaf expectation to follow the last child (`A2`
  before `B`, matching snapshot order). Regression tests cover both.

### Changed files (all within history lane ownership)

- `apps/desktop-blood/src/history/dag.blood`
- `apps/desktop-blood/src/history/keys.blood`
- `apps/desktop-blood/src/history/state.blood`
- `apps/desktop-blood/src/history/view.blood`
- `apps/desktop-blood/tests/history/support.blood`
- `apps/desktop-blood/tests/history/smoke.blood`
- `apps/desktop-blood/tests/history/dag_tests.blood`
- `apps/desktop-blood/tests/history/branch_tests.blood`
- `apps/desktop-blood/tests/history/fork_tests.blood`
- `apps/desktop-blood/tests/history/thread_tests.blood`
- `apps/desktop-blood/tests/history/view_tests.blood`
- `apps/desktop-blood/fixtures/history/README.md`
- `apps/desktop-blood/reports/history/README.md`

### Registration calls for lead

- Register lane feature `.History` with `anvil.history.initial/update/receive/view`.
- Dispatch `Operation` variants: `Revert` (key operation `"revert_thread"`),
  `Fork` (`"fork_thread"`), `UpdateThread` (`"update_thread"`), `DeleteThread`
  (`"delete_thread"`), `Snapshot` (`"snapshot"`), `Threads` (`"threads"`), all
  owner `.History`; route matching replies (`Snapshot`, `Thread`,
  `Threads`, `Flag`, `Failed`) preserving scope generation/server and
  `request_id`.
- Forward `Intent.Activate { owner: .History, ... }` and `Intent.SelectThread`
  to history; handle history `Effect.Route(Intent.SelectThread(id))` for
  fork/delete fallback and `Effect.Route(Intent.Activate { owner: .Shell,
  control: "new-chat" })` when the last thread is deleted.
- Call `anvil.history.set_thread_active(thread, true/false)` (or feed active
  turn projection) when thread streams start/stop.
- Chat/composer: use `parent_for_next_send` for `StartTurnRequest.parent_turn_id`,
  call `clear_branch_parent_on_acceptance` only after server acceptance,
  preserve parent/draft on refusal, and refuse steering while a branch parent
  is selected. On fork/delete route, scope drafts, sources and stream sequence
  (deleted thread draft/sequence cleanup belongs to composer/chat/runtime).

### Dependencies / limitations

- No shared files changed; no contract-formal change needed. No new packages.
- Server/transport integration is represented by typed `BackendMsg` doubles in
  this lane; full Hono/TurnEngine journey and live UI captures are lead-owned
  integrated gates. No external network, accounts, credentials or real data
  touched.
- View is verified headlessly (semantic tree via `ui.Scene`/`ui.access.speak`,
  disabled states, click-to-intent dispatch, light/dark and compact layout);
  pixel captures and screen-reader operator checks belong to host/quality gates.

