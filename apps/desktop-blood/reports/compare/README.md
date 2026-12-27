# Compare lane report (behavior IDs 10.01 and 10.02)

Lane: `compare` (exclusive paths `apps/desktop-blood/src/compare/`,
`tests/compare/`, `fixtures/compare/`, `reports/compare/`).
Foundation/preflight: verified standalone `blood-anvil` on
`blood/implementation` at `499ee8e`.

## Isolation and verification command

- Isolation line: **shared checkout; compare lane only wrote under its four
  owned paths.** No Git writes, no delegation, no sibling checkout, no shared
  contract/manifest/kernel edits.
- Assigned command (run through the serialized build slot):
  `./scripts/blood/run.ps1 test tests/compare`
- Runner isolation line: `Isolation compare [compare] test tests/compare`
  (isolated snapshot `target/blood-check/runs/lane-b78d3232624747c4a15cfe30d6d01f74/`).
- Result: `ok listed=0 picked=23 executed=23 passed=23 failed=0 skipped=0 refused=0`
  (exit 0, native engine, full log `target/blood-check/compare-test.log`).

### Test files and coverage

- `tests/compare/support.blood`: synthetic snapshot/catalog/turn/event builders,
  effect/command extractors and candidate-driving helpers.
- `tests/compare/model_tests.blood` (17 tests): root payload/explicit null root,
  nested parent payload, lazy open from Snapshot+Models, resolved model/usage/
  escalation and restore dispatch, approval decision/flag resolution, 409 retry
  with Verify flags and distinct client ids, attachment blocking, busy/empty
  catalog/invalid open rejection, close-during-stream targeted interrupt and
  late packets, close before turn id bound (no untargeted interrupt), thread
  switch dismissal/late packets, stream event reducer (replace, reasoning,
  tools, sources, follow-ups, approvals), keep/adopt/pending guards and branch
  preservation, failed restore/retry gating, interrupted-candidate non-adoptable
  plus keep original, pending-restore thread switch stale reply rejection,
  premature EOF missing candidate, premature EOF running candidate guard,
  snapshot retirement while streaming, and fixture-driven script.
- `tests/compare/view_tests.blood` (6 tests): compare scene rendering both
  themes, compact viewports (720x640 and 480x720) bounds for dialog/title/close/
  controls, approval card/action keys, adopt scene result branches/actions,
  attachment notice and failed restore retry UI, light/dark parity.
- `fixtures/compare/steps.txt`: synthetic deterministic script consumed
  read-only through `std.sys.Host`/`Fs.read_text`.

### Failures observed and fixed during development

- Duplicate helper name in an early smoke test: removed the redundant file.
- Missing `anvil.contracts.` qualification on shared types: qualified every
  referenced contract type (`TurnError` included).
- `str.to_owned()` misuse: replaced with `clone()` (kept `view str.to_owned()`
  in the open-value parser) and owned moved read parameters in helpers/seed.
- Mutable effect-parameter convention mismatches for revert/snapshot helpers:
  converted helpers to mutate the passed effect vector and updated call sites.
- Unguarded `Vec.remove` failure: added a caught `remove_approval_at` helper.
- Widened/owned copies in test fixtures and an incorrect 409 test setup that
  sent Accepted before Failed: fixed test to raise 409 during Starting; all 23
  tests now pass.

### Missing dependencies / integration follow-ups

- Lead composition: register scenes `compare` and `adopt` with
  `compare_scene()`/`adopt_scene()`; route `.Activate { owner: .Compare }`
  controls to `update`; route backend replies owned by `.Compare` to `receive`;
  draw `view`. Shell/history should install the returned Snapshot/Revert
  snapshots into selected state and use `branch_switch_blocked_reason`,
  `open_blocked_reason`, and `thread_busy` updates (`compare/set-busy`) for
  cross-lane guards.
- Wire JSON encoding is schema lane; typed request fields are asserted here.
- Rich/answers Markdown rendering is not duplicated in compare; plain wrapped
  answer text (including the original/candidate prompt/model/usage) is rendered
  natively and can be replaced by rich blocks in composition.
- Live Windows keyboard/UIA/screenshot acceptance remains with lead/quality on
  the integrated app; isolated headless geometry and semantic nodes pass.

## Public surface (`anvil.compare`)

Source files:

- `src/compare/model.blood`: state machine, intents/effects, backend reply
  handling, read-only projections and zero-network deterministic scene states.
- `src/compare/view.blood`: native headless-testable view over `State`.

Required revision-2 exports (exact signatures):

```
pub fn initial() -> State
pub fn update(mut s: State, intent: anvil.contracts.Intent, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>
pub fn receive(mut s: State, msg: anvil.contracts.BackendMsg, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>
pub fn view(s: State, frame: anvil.contracts.FrameContext, mut v: ui.View<anvil.contracts.Intent>)
```

Additional projections/helpers used by tests and offered to history/chat/answers:

- `seed(mut s: State, snapshot: ThreadSnapshot, catalog: ModelCatalog)`
- `open(mut s: State, thread_id: str, turn_id: str, trigger_key: Option<str>) -> bool`
- `open_with_snapshot(mut s: State, snapshot: ThreadSnapshot, catalog: ModelCatalog, thread_id: str, turn_id: str, trigger_key: Option<str>) -> bool`
- `select_model(mut s: State, model_id: str) -> bool`, `toggle_verify(mut s: State) -> bool`
- `run_active(s) -> bool`, `operation_pending(s) -> bool`
- `run_blocked_reason(s) -> Option<str>`, `adopt_blocked_reason(s) -> Option<str>`,
  `keep_blocked_reason(s) -> Option<str>`, `close_blocked_reason(s) -> Option<str>`,
  `branch_switch_blocked_reason(s, thread_id) -> Option<str>`,
  `open_blocked_reason(s, thread_id, turn_id) -> Option<str>`
- `status_text(s) -> str`, `candidate_status_text(s) -> str`,
  `candidate_model(s) -> Option<str>`, `candidate_escalation(s) -> Option<str>`,
  `candidate_usage(s) -> Option<TokenUsage>`, `saved_candidate(s) -> Option<TurnRecord>`
- `open_value(thread_id, turn_id) -> str`, `compare_model_key`, `compare_approval_card_key`,
  `compare_approval_action_key`, `usage_label`, `format_count`, `status_label`, `sanitize_key`
- Deterministic scenes: `compare_scene() -> State`, `adopt_scene() -> State`
  (zero network/persistence; caller passes `FrameContext` to `view`).

Stable lane control values carried on `Intent.Activate { owner: .Compare, control, value }`:

- `compare/open` (value from `open_value(thread, turn)`), `compare/close`,
  `compare/run`, `compare/verify`, `compare/select-model` (value = model id),
  `compare/keep-original`, `compare/adopt-candidate`, `compare/retry-restore`,
  `compare/approval-approve|always|deny` (value = approval id),
  `compare/set-busy` (value `"1"`/`"0"`; chat/shell reports another live turn on
  the compared thread; `State.thread_busy` may also be set directly).

Stable node keys match the reference card keys (`compare-dialog`, `compare-title`,
`compare-status`, `compare-error`, `compare-attachments-notice`, `compare-models`,
`compare-models-empty`, `compare-verify`, `compare-run`, `compare-close`,
`compare-original*`, `compare-candidate*`, `compare-note`, `compare-result`,
`compare-branch-state`, `compare-original-branch`, `compare-candidate-branch`,
`compare-keep-original`, `compare-adopt-candidate`, `compare-retry-restore`,
`compare-adopt-unavailable`, dynamic `compare-model-<id>`,
`compare-approval-<id>`, `compare-approval-<action>-<id>`). Blood keys are
hierarchical under the dialog root:
`compare-dialog > compare-header > compare-title-row > compare-title|compare-close`
and `compare-dialog > compare-scroll > compare-content > ...`.

## 10.01 Run a candidate against a saved answer

Completed requirements and negative cases:

- Opens only for a completed saved answer with an idle thread, empty turn id
  rejected, busy thread rejected, original captured and kept visible.
- Default candidate model is the first catalog model other than the original;
  selecting the original, an absent model, empty id, while active or while
  reconciling is rejected. Empty catalog shows `compare-models-empty` and
  blocks Run with "Select a candidate model first".
- Run dispatches exactly one `Operation.Start` with `input = original.user_text`,
  explicit `ParentTurnId.Root` for a root turn or `ParentTurnId.Turn(parent)` for
  a nested turn, `ModelSelection.Provider(model)` (or `.Auto` when "auto"),
  `read_only_memory = Some(true)`, `client_message_id = desktop-compare-<id>`,
  optional `selective_verify` flags only when Verify is on, and
  `attachment_ids = None` (attachments are never reused).
- Duplicate Run while Starting/Streaming and after Completed/Failed is rejected;
  Finish states require Close/reopen before another candidate.
- Stream events reduce into the lane's isolated candidate state: TurnStarted
  binds turn id/resolved model/escalation/route, ItemStarted, AgentMessage
  delta/replace (replace discards old text), reasoning summaries stay separate
  from answer text, tool/artifact deltas, item completed, sources, memory
  citations, attempts, follow-ups, approvals, completion usage/error. Events for
  another thread are ignored.
- Approvals render server/tool/reason/args with Approve / Always allow in thread
  / Deny controls; one decision in flight; resolution removes the card, a false
  flag or failure keeps the card with an actionable error.
- 409 conflict maps to an actionable error naming HTTP 409/conflict, returns to
  Idle, clears input/request/live state and permits retry with a new client
  message id.
- Attachment-bearing original prompts show the non-reusable notice with
  filenames and block Run without dispatching.
- Closing/Escape during a stream cancels only the candidate reader, emits one
  targeted `InterruptTurnRequest { turn_id: Some(bound_candidate) }` only after a
  turn id is bound (never untargeted, never the original turn), emits `Focus`
  to the trigger (or composer fallback) and ignores late packets/close. Thread
  switch force-dismisses and ignores stale replies.
- Malformed open value, wrong owner, stale generation/server replies are
  ignored. Stale/foreign packets and late closed replies are ignored.

Acceptance gaps / platform notes:

- Wire JSON serialization is owned by schema lane; this lane asserts the typed
  `StartTurnRequest` fields (including explicit `.Root` vs `.Turn(parent)`).
- Rich Markdown/citation rendering of answer text is native plain wrapped text
  here; the lead can route answer text through the rich/answers renderers at
  composition. Compare never mutates another lane.

## 10.02 Restore or adopt a comparison result

Completed requirements and negative cases:

- On stream close the lane settles from the live terminal status (Completed vs
  Interrupted/Failed) or a truncated stream (Failed), sets `AwaitingSnapshot`
  when a candidate turn id is bound, and dispatches one Snapshot refresh.
- Completion snapshot reconciliation:
  - missing candidate after premature EOF settles `Failed` + `Restored` with no
    revert and keeps Close usable;
  - still-running candidate never auto-reverts; sets `RestoreFailed`, explains
    "still running", keeps snapshot visible, blocks Adopt and exposes Retry;
  - completed candidate that became the active leaf dispatches one Revert to
    the preserved prior active leaf; completed candidate on the existing leaf
    settles Restored without deleting any branch;
  - non-completed saved candidate flips phase Failed, explains the ended status,
    never allows Adopt, and preserves both branches.
- Keep original: explicit restore targets `prior_active_leaf`; is a no-op with
  "Original branch is already active" when already restored; enabled after
  adopting or a failed restore; missing prior leaf reports the preserved-branch
  error without fabricating a snapshot.
- Adopt candidate: only a completed saved candidate that is not already active;
  dispatches one Revert targeting the candidate id; restores branch snapshots
  are installed; both original and candidate turns remain in saved turns.
- Failed restore/adopt surface actionable messages containing the fault message,
  preserve both branches, gate Adopt until restore succeeds and expose Retry
  restore; duplicate/conflicting actions and Close/Escape/thread-branch switch
  are blocked while `operation_pending` (AwaitingSnapshot/Restoring/Adopting or
  pending revert). Branch switch reason is exposed for history.
- Thread switch during a pending restore cancels the in-flight revert with
  `Effect.Cancel`, advances the dialog session, clears pending target state and
  ignores the stale revert snapshot reply; it never mutates the new thread.
- `branch_switch_blocked_reason` reports the active-candidate and reconciliation
  guards for history integration.

Acceptance gaps / platform notes:

- The final saved snapshot in the lane is the one returned to compare's own
  Snapshot/Revert requests; the lead shell should also install the same
  authoritative snapshot into shell/history state (compare exposes
  `saved_candidate`, active-branch-aware blocked reasons and success replies).
- Keyboard-only live navigation and screenshot/UIA capture are executed by the
  lead/quality on the composed app; compare tests exercise headless Scene key
  geometry/presence and all transition/effect paths.

## Deterministic scenes and registration instructions for lead

The lead owns the scene registry, so compare did not edit it. Register:

- `"compare"`: `let mut state = anvil.compare.compare_scene()`
- `"adopt"`: `let mut state = anvil.compare.adopt_scene()`

Both states are zero-network, deterministic, synthetic, contain thread/original/
candidate/approval fixtures, and render through `anvil.compare.view(state,
frame, v)` given the lead's `FrameContext` (scope, width/height, dark). Scene
cookie: `scope = { server: "fixture", generation: 1 }`, clock 0.0; no effects
are emitted on open/render.

## Test commands, counts and failures

Executed from the fork root through the serialized isolated runner:

```powershell
./scripts/blood/run.ps1 test tests/compare
```

Observed result: `ok listed=0 picked=23 executed=23 passed=23 failed=0
skipped=0 refused=0`, exit code 0. Full log:
`target/blood-check/compare-test.log`. No skipped/blocked lane tests.

The initial preflight check passed at fork commit `499ee8e`; the final isolated
run snapshot verified standalone `blood-anvil` on `blood/implementation` at
`e09f022` with only compare-owned uncommitted files carried into the snapshot.
