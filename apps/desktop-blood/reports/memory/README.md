# Memory lane report (06.01-06.05)

Worker: memory lane (`apps/desktop-blood/src/memory/`, `apps/desktop-blood/tests/memory/`).
Fork: `C:\Users\Umesh Chandra\pet-peeves\blood-anvil` on `blood/implementation`.
Revision 2 shared dispatch contract. No Git writes, no delegation, no live services.

## Public interface (`namespace anvil.memory`)

Required revision 2 surface:

```blood
pub struct State
pub fn initial() -> State
pub fn update(mut s: State, intent: anvil.contracts.Intent, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>
pub fn receive(mut s: State, msg: anvil.contracts.BackendMsg, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>
pub fn view(s: State, frame: anvil.contracts.FrameContext, mut v: ui.View<anvil.contracts.Intent>)
```

Registration for the lead's kernel:

- Feature enum: `anvil.contracts.Feature.Memory`.
- Initial state: `anvil.memory.initial()`.
- Lane intents arrive through shared `Intent.Activate { owner: .Memory, control, value }`. Owned controls use the stable keys exported as `anvil.memory.*_KEY` constants and the generic controls
  `project-select`, `project-edit-open`, `project-edit-save`, `project-edit-cancel`,
  `project-delete-open`, `project-delete-confirm`, `project-delete-cancel`,
  `thread-project-open`, `thread-project-option`, `thread-project-cancel`,
  `memory-mode-option`, `memory-inspector-open`, `memory-inspector-toggle`,
  `memory-inspector-refresh`, `memory-inspector-retry`, `memory-inspector-escape`,
  `memory-citation-open` (citation pill key control), `memory-episode-delete`,
  `memory-episode-delete-confirm`, `memory-episode-delete-cancel`,
  `memory-feedback-verdict` (control is the exact `feedback_verdict_key`),
  `memory-feedback-note`, `memory-feedback-submit`, `memory-bootstrap`, `projects-refresh`.
- `Intent.Navigate(.Memory)` bootstraps project and thread lists.
- Field edits arrive through `Intent.Activate` with the field's control key and the updated text as `value`.
- Replies must preserve `key`/`owner` and the `RequestKey.operation` strings exported by the lane.

Additional public projections/adapters for composition:

- `create_thread_request_for_new_chat(s, frame) -> CreateThreadRequest` (selected project + acknowledged memory mode).
- `new_chat_scope_key(s, frame)` / `new_chat_draft_scope(s, frame)` (project-qualified new-chat draft scope key).
- `active_memory_mode(s, frame)`, `is_draft_incognito(s, frame)`, `mode_label`, `mode_description`, `mode_wire`.
- `memory_snapshot_for_scope(s)`, `memory_status_for_scope(s)`, `active_memory_count(s)`, `inspector_missing_memory(s)`.
- `record_turn_citations(mut s, thread_id, turn_id, citations)` and `sync_thread_snapshot(mut s, snapshot)`:
  the lead/answers/chat reducer should call these when a live `MemoryApplied` event or selected-thread snapshot
  arrives so inspector/feedback/pills see the latest citations.
- `recorded_feedback_verdict_for`, `feedback_draft_targets`, validation helpers (`normalize_project_*`).

## Contract requests (shared `anvil.contracts` is lead-owned)

The revision 2 `Operation` and `Reply` enums lack three memory-specific operations. The lane keeps
the conventions below isolated in helpers so the lead can add exact variants without touching lane
state logic:

1. `Operation.DeleteEpisode` (`Reply.Flag(bool)`), or route `Operation.DeleteFact` with
   `RequestKey.operation == "memory.episode.delete"` and `entity == episode_id` to
   `DELETE /api/memory/episodes/:episodeId`.
2. Dedicated `Operation.UpdateThreadMemoryMode(UpdateThreadMemoryModeRequest)` or route
   `Operation.UpdateThread(UpdateThreadRequest { memory_mode: Some(mode), title: None, project_id: Omitted })`
   with `RequestKey.operation == "thread.memory_mode"` to `PATCH /api/threads/:id/memory-mode`.
3. `Operation.Memory` carries no `wait` flag. The lane uses `RequestKey.operation == "memory.read"`
   (scope project filter, no wait) and `"memory.refresh"` (wait=1) with `entity == "project:<id>"|"global"`.
   Route `GET /api/memory?projectId=<id|global>` plus `&wait=1` for refresh. Never wait for extraction on open.

Other operation names: `projects.list`, `projects.create`, `projects.update`, `projects.delete`,
`projects.refresh_threads`, `projects.refresh_snapshot`, `threads.list`, `thread.project`,
`memory.profile`, `memory.fact.create`, `memory.fact.update`, `memory.fact.delete`, `memory.feedback`.
Project/fact/episode entity IDs travel in `RequestKey.entity`; profile has entity `"profile"`.

Cross-lane routing effects emitted by the memory lane (for the lead's router; tests assert them):

- `.Shell` `project-filter` value project ID or `""` (project selection/filter changes).
- `.Shell` `start-new-chat` value `""` after project creation (clears selected thread for new chat).
- `.Composer` `draft-incognito-on` / `draft-incognito-off` (drop saved copy / stop persistence, or re-enable).
- `.Composer` `draft-retire-project` value project ID (delete abandoned new-chat project draft scope).

## 06.01 Projects and thread membership

Observed behavior:
- Bootstrap via `Intent.Navigate(.Memory)` or `memory-bootstrap` dispatches scoped `Projects` and `Threads` loads once while loading.
- Create/edit forms trim and validate name (1-120), description (<=1000), custom instructions (<=4000); invalid edits never dispatch and keep the form open with the exact message. Valid creates send `CreateProject` (empty optional fields omitted), update sends `UpdateProject` with all three fields (empty description/instructions clear). Server-returned `Project` records replace/mutate the list; create selects the new project and emits shell filter/new-chat routing.
- Confirmed delete requires opening the confirmation panel; `project-delete-confirm` without confirmation is rejected. Delete failure keeps the project, selection, editor, confirmation, cached threads and draft-scope entries untouched and shows `Could not delete project: ...`. Success removes the project, clears selection when it was selected, retires new-chat mode/incognito entries for that project, emits composer `draft-retire-project`, refreshes threads and refreshes the selected thread snapshot.
- Authoritative `Projects` replies reconcile a removed selected project/editor, emit filter clear and composer retirement, clear new-chat mode entries, unassign threads locally, refresh threads and request the selected snapshot when needed.
- Thread membership picker offers explicit No project and project options. Assign uses `UpdateThreadRequest { project_id: Id|Null }` on `/api/threads/:id` via the shared `UpdateThread` operation with `RequestKey.operation = "thread.project"`; failures preserve prior membership and record `Could not assign project: ...`; same-project selection closes without a request.
- `create_thread_request_for_new_chat` carries the selected project (`NullableId.Id`/`Null`) and active memory mode; `new_chat_scope_key`/`new_chat_draft_scope` is project-qualified so drafts stay apart. Draft storage itself remains composer-owned.
- Stale generations (server or generation changed) reset server-bound state, finalize pending work and ignore old replies.

Tests: `tests/memory/projects_tests.blood` (7 tests) cover bootstrap, create validation/payload/server adoption, edit/failure/retry, confirmed delete/failure/success reconciliation, authoritative refresh, membership assign/clear/failure, new-chat project context and stale generation/missing resource cases.

Known scope boundary: draft persistence keys and actual draft file removal on incognito/project retirement are owned by the composer lane; this lane emits the typed composer routing effects and exposes `new_chat_draft_scope` and `is_draft_incognito`.

## 06.02 Thread memory mode

Observed behavior:
- New chats select Full/Read-only/Incognito locally without network I/O, update `active_memory_mode` and `is_draft_incognito`, route composer `draft-incognito-on/off`, and carry `memory_mode` on `create_thread_request_for_new_chat`; Full is the default and removes the local incognito protection.
- Existing threads send one `UpdateThreadRequest { memory_mode }` on the memory-mode route (`RequestKey.operation = "thread.memory_mode"`, entity/thread scope = thread ID) per in-flight switch. The label stays acknowledged until the reply; pending UI shows `Updating memory mode to <label>...`; focus returns to the mode trigger on selection and Escape.
- Acknowledgement applies the returned `ThreadSummary` to that thread's scope even when another thread is selected (other threads/snapshots untouched), records the acknowledged override, clears errors, routes composer incognito on/off, and dispatches the latest queued switch. Selecting a second mode during an in-flight request queues only the latest; switching back to the pending mode cancels the queue; failures are suppressed when a newer queued switch exists, otherwise the error is `Could not change memory mode: ...` and label/summary/draft protection stay unchanged. Retry clears the error.
- Invalid wire values and unknown threads are ignored without dispatch.

Tests: `tests/memory/mode_tests.blood` (6 tests) cover new-chat modes and create carry, existing-thread route and all modes, rejection/retry, inactive thread response isolation, queued/in-flight ordering, failure with queued mode and generation retirement.

Known scope boundary: composer drafts/persistence are owned by the composer lane; the lane exposes `is_draft_incognito` and routes `draft-incognito-on/off` values (thread ID for existing threads, new-chat scope key for new chats) so composer can drop saved copies and stop persistence.

## 06.03 Memory inspector and citations

Observed behavior:
- Opening the inspector requests `Operation.Memory` with the effective project scope and `RequestKey.operation = "memory.read"`; explicit refresh dispatches `"memory.refresh"` (wait for extraction). Open/retry/reload never wait. Loading shows `Loading memory...` or `Refreshing memory...`; refresh keeps the previous snapshot visible; failures show `Could not load memory: ...` with Retry and no fabricated data.
- The snapshot is stored only under its scope key; saved count counts active (non-archived/non-superseded) facts. Project switches clear snapshot/status/forms/pending scoped work, increment the request generation and reload the new scope when the inspector stays open.
- Replies are accepted only when the pending request matches the current scope key and generation; stale project reports and older refresh generations are discarded, so a delayed global reply cannot replace a project snapshot and newer refreshes win.
- Citation pills render per turn for the selected thread; clicking a pill opens the inspector with `highlighted_memory_id`, `inspected_turn_id` and the pill as focus trigger. Present cited records are marked highlighted; missing cited records are reported by `inspector_missing_memory`/missing notice while keeping the citation readable. Four buckets have labels/wire names: Saved (=SAVED_MEMORY), Memory (=GENERAL_MEMORY), Past chat (=PAST_CONVERSATION), Profile (=CUSTOM_INSTRUCTIONS).
- Live and archived/reconciled turn citations are tracked through `record_turn_citations`/`sync_thread_snapshot` and `Snapshot` replies. The turn section defaults to the latest rendered turn or the inspected turn; closing (button or Escape) clears highlight/turn and focuses the originating pill or trigger.
- `scene_state("memory", frame)` provides a deterministic no-network scene fixture.

Tests: `tests/memory/inspector_tests.blood` (4 tests) cover scoped read/refresh/retry and counts, stale project/delayed global/older refresh rejection, citation pills/missing record/focus restoration, live/archived turn selection and snapshot reconciliation.

Known scope boundary: the timeline/answers lane owns rendering pills inside timeline turns; this lane owns pill keys, controls, highlight state and the inspector. Lead should pass live `MemoryApplied` events and selected-thread snapshots to `record_turn_citations`/`sync_thread_snapshot` (or emit `Snapshot`/`Memory` replies with owner `.Memory`).

## 06.04 Profile and temporal facts

Observed behavior:
- Profile edit open/cancel/save; profile PUT carries only mutable changed fields (`customInstructions`, `expertiseMap`, and a partial `stylePreferences` containing only changed style fields) and never user/system read-only fields. Saving unchanged fields is a no-op. Instructions over 4000 characters are rejected without dispatch, preserving input. Save failures keep input/editor and show `Could not save profile: ...`; success applies the server profile, updates snapshot/draft/baseline, clears errors and refetches the matching scope only. Replies after a project switch are discarded without mutation or refetch.
- Refreshed snapshots three-way merge a dirty draft against its baseline: user-edited fields survive; untouched fields adopt refreshed server values; baseline updates. Cancel restores saved baseline values. Clean drafts adopt server values.
- New fact form validates entity (1-120, trimmed) and statement (1-1000, trimmed), supports Saved/General buckets and pin toggle (default pinned). Creation sends project context (`NullableId.Id` in a project, explicit `NullableId.Null` globally), confidence 0.95; failures preserve open form and exact inputs and show `Could not save fact: ...`; success inserts the server fact, resets/closes the form and refetches. Stale project-switch replies are discarded.
- Fact controls: edit statement sends only `statement`; pin sends only `pinned: Some(!pinned)`; archive sends only `archived: Some(true)` for active facts (already archived/superseded rejected); delete requires the open confirmation panel and sends `DeleteFact` (entity fact ID, operation `memory.fact.delete`). Update/delete replies apply only for matching scope/fact IDs, close the relevant form/confirmation, replace/remove the fact and refetch. Failures keep editor/confirmation and input with `Could not update/delete fact: ...`; `Flag(false)` is reported without removing the fact. Reloaded snapshots preserve pinned state.

Tests: `tests/memory/facts_tests.blood` (7 tests) cover dirty profile merge and partial save, profile validation/failure/cancel, profile stale project switch, fact create validation/project context/failure/retry, global null project/bucket/pin, edit/pin/archive/confirmed delete payloads and reload, stale fact update after scope switch.

## 06.05 Episodes and memory feedback

Observed behavior:
- Episode deletion requires opening the confirmation panel; cancel returns focus to the Delete trigger. Confirm sends the episode delete route (`Operation.DeleteFact` with operation `memory.episode.delete`, entity episode ID; see contract request) after requiring the matching open confirmation. Failure or `Flag(false)` keeps confirmation and reports `Could not delete episode: ...`; success removes the episode from the snapshot, closes confirmation, clears errors and refetches the current scope only. Stale project-switch replies are ignored without reloading the new scope.
- Feedback supports Helpful/Unhelpful/Wrong/Creepy for cited memories (including historic citations whose target record disappeared), preserves a note for the same target, resets the note for a different target, and can target an inspector record with no turn context (turnId null). Submission validates memory ID, selected verdict and note (<=500 characters, trimmed), trims turn ID, sends omitted -> explicit null semantics (`NullableId.Null`, `NullableText.Null` for empty note), blocks duplicate in-flight submission and blocks changing drafts while pending.
- Failure preserves target/verdict/note and shows `Could not save feedback: ...` with no refetch; success records the returned feedback in the snapshot, clears the draft target/verdict/note only for the matching target, clears errors and refetches. Stale project-switch replies are discarded without reloading the new scope. Live and archived turn citations submit the original turn ID and original memory ID.
- `scene_state("feedback", frame)` provides a deterministic no-network fixture.

Tests: `tests/memory/feedback_tests.blood` (5 tests) cover verdicts/note preservation/oversize/missing turn/null fields/failure/double submit, stale feedback reply, confirmed episode delete/cancel/failure/success/historic citation, stale episode delete, and live/archived turn IDs with original memory ID.

## Verification commands and counts

Mandatory isolated verification (lead-provided snapshot + mutex) was used; no bare
`blood`, integrated, direct compiler or linking command was run by this worker.

- `./scripts/blood/run.ps1 test tests/memory`
  - preflight: `Verified standalone blood-anvil on blood/implementation at 931d8be`
  - isolation line: `Isolation memory [memory] test tests/memory`
  - result: `ok listed=0 picked=35 executed=35 passed=35 failed=0 skipped=0 refused=0`
  - snapshot: `target/blood-check/runs/lane-446ea8cce01f4ab4a256f9d9b64869c5/apps/desktop-blood`
  - test counts: projects_tests 8, mode_tests 6, inspector_tests 4, facts_tests 7, feedback_tests 5,
    view_tests 5 (35 total).
- `./scripts/blood/run.ps1 check src/memory`
  - preflight: `Verified standalone blood-anvil on blood/implementation at 35a599f`
  - isolation line: `Isolation memory [memory] check`
  - result: `ok: check`
  - snapshot: `target/blood-check/runs/lane-51fd6a493f094b7db030a284856229c2/apps/desktop-blood`

Evidence paths:
- `apps/desktop-blood/reports/memory/README.md` (this report)
- `apps/desktop-blood/src/memory/{model,state,projects,modes,facts,manage,reply,ui,scene}.blood`
- `apps/desktop-blood/tests/memory/{support,projects_tests,mode_tests,inspector_tests,facts_tests,feedback_tests,view_tests}.blood`
- generated isolated snapshots listed above under `target/blood-check/runs/lane-*/` (ignored build
  output; not committed by this worker).

Changed files (all inside the memory lane ownership roots; no Git writes):
- `apps/desktop-blood/src/memory/model.blood`
- `apps/desktop-blood/src/memory/state.blood`
- `apps/desktop-blood/src/memory/projects.blood`
- `apps/desktop-blood/src/memory/modes.blood`
- `apps/desktop-blood/src/memory/facts.blood`
- `apps/desktop-blood/src/memory/manage.blood`
- `apps/desktop-blood/src/memory/reply.blood`
- `apps/desktop-blood/src/memory/ui.blood`
- `apps/desktop-blood/src/memory/scene.blood`
- `apps/desktop-blood/tests/memory/support.blood`
- `apps/desktop-blood/tests/memory/projects_tests.blood`
- `apps/desktop-blood/tests/memory/mode_tests.blood`
- `apps/desktop-blood/tests/memory/inspector_tests.blood`
- `apps/desktop-blood/tests/memory/facts_tests.blood`
- `apps/desktop-blood/tests/memory/feedback_tests.blood`
- `apps/desktop-blood/tests/memory/view_tests.blood`
- `apps/desktop-blood/reports/memory/README.md`

## Deterministic scene recipes for lead composition

`anvil.memory.scene_state(name, frame)` returns deterministic, no-network states for:
- `"projects"`: 2 projects (Anvil/Recall), selected project-1/thread-project-selected, open edit +
  confirmed-delete panel for Anvil, thread project picker open.
- `"memory-mode"`: selected thread `thread-memory-selected` in project-1 with acknowledged
  incognito, menu open; pass a frame whose thread scope is `thread-memory-selected` (project-1).
- `"memory"`: inspector open ready for project-1, 4-bucket citation turn `turn-memory-cited`,
  highlighted `fact-editor`, inspected `turn-memory-cited`, 2 active saved facts (1 superseded).
- `"facts"`: inspector open ready project-1, profile editor open, new-fact form open, editing
  `fact-editor`, confirmed delete pending for `fact-archived`.
- `"feedback"`: inspector open ready project-1, episodes `epi_keep`/`epi_delete` (confirmed delete
  pending for `epi_delete`), turn citations `fact-editor`/`epi_removed`/`fact-units`, missing
  highlight `epi_removed`, feedback target `epi_removed` turn `turn-feedback-cited` verdict Wrong.
Lead registers these in the scene registry; this worker did not edit the lead-owned registry.
Headless tests render each fixture and assert expected control paths/rects.

## Unresolved integration calls and limitations

1. Lead contract (`anvil.contracts.Operation`/`Reply`): add exact `DeleteEpisode` and
   `UpdateThreadMemoryMode` variants (and a wait flag on `Memory`), or route the documented
   `RequestKey.operation` conventions above in the transport adapter. Until then episode delete
   uses `Operation.DeleteFact` with `memory.episode.delete`; memory mode uses
   `Operation.UpdateThread` with `thread.memory_mode`; memory wait uses `memory.read` vs
   `memory.refresh`.
2. Lead router: route the composer/shell controls documented above (`project-filter`,
   `start-new-chat`, `draft-incognito-on/off`, `draft-retire-project`) so shell selection/draft
   scopes stay in sync. Memory state only stores the typed routing effects; draft file ownership
   and incognito draft-file deletion remain composer-owned.
3. Lead/answers/chat integration: call `record_turn_citations` (or `sync_thread_snapshot`) or
   deliver selected-thread `Snapshot` replies with owner `.Memory` when live `MemoryApplied`
   events or snapshots arrive, so inspector/feedback/pills see current citations. The lane
   provides the projections and tests with synthetic turn citations.
4. Integrated verification (full package connect, real host scene captures/screenshots, live
   Windows screen-reader check, cross-lane end-to-end journeys) is lead-owned and not performed or
   claimed here. This worker ran only the isolated memory snapshot checks above.
5. No private/demo data or live endpoints are used; fixtures are synthetic in-memory records.
   `scene_state` is intended only for deterministic scenes, never normal app startup.
