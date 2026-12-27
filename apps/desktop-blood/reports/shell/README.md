# Shell lane report (02.02–02.05)

Worker: shell lane, contract revision 2 (`docs/blood/API.md`, dispatch contract in
`src/contracts/dispatch.blood`). Checkout: standalone `blood-anvil` on
`blood/implementation`. All writes are restricted to `src/shell/`, `tests/shell/`
and `reports/shell/`.

## Public interface (`anvil.shell`)

- `pub fn initial() -> State`
- `pub fn update(mut s: State, intent: Intent, frame: FrameContext) -> Vec<Effect>`
- `pub fn receive(mut s: State, msg: BackendMsg, frame: FrameContext) -> Vec<Effect>`
- `pub fn view(s: State, frame: FrameContext, mut v: ui.View<Intent>)`
- Deterministic scenes (zero network, fixed local date 2026-12-16, suppressed
  startup): `scene_empty()`, `scene_offline()`, `scene_sidebar()`,
  `scene_models()`, `scene_timeline()`, plus `scene_names()` and
  `scene_state(name: str) -> Option<State>`.
- Focus routing helper for the lead dispatcher: `focus_id(key: str) -> Option<ui.Id>`
  maps `model-picker-trigger`, `model-search`, `sidebar-toggle`, `theme-toggle`,
  `retry-connection` and `timeline-composer-input` to the stable shell ids.
- Pure projections used by view and tests: `connection_label`, `health_label`,
  `catalog_label`, `projects_label`, `threads_label`, `selected_model_label`,
  `model_trigger_label`, `model_fallback_text`, `selected_model_request_id`,
  `effective_dark`, `timeline_scope`, `draft_key`, `group_threads_by_recency`,
  `filter_threads_by_project`, `resolve_active_path`, `path_notice`,
  `scroll_key_for_scope`, `scroll_state`, `format_model_label`, `provider_label`,
  `format_context`, `model_option_key`, `model_matches_query`,
  `picker_option_keys`, `filtered_model_ids`, `thread_row_label`.

## Registration calls for the lead

1. Construct `let shell = anvil.shell.initial()` and render `anvil.shell.view`
   as the shell/workspace base. The first `update` call (any intent, e.g.
   `Intent.Navigate(.Shell)` or `Intent.Tick(now)` after the first frame) issues
   the four startup `Dispatch` commands: `Health`, `Models` (no quota),
   `Projects`, `Threads`, each with owner `.Shell`, operation string
   `"health" | "models" | "projects" | "threads"`, empty entity, and the frame
   scope's server/generation. `Models` maps to `Operation.Models`,
   `Health` to `Operation.Health`, etc.
2. Route intents whose recipient is `anvil.main.recipient(intent) == .Shell`
   (including `Intent.SelectThread`) through `anvil.shell.update`.
3. Route backend replies for shell-owned commands (`BackendMsg.owner == .Shell`)
   through `anvil.shell.receive`. The shell verifies the exact pending
   `RequestKey`, current server and generation and rejects retired/forged keys.
   Apply returned `Effect.Focus(key)` for shell keys via `focus_id(key)` and
   `Cmds.focus(id)`.
4. `Intent.SelectThread(id)` and row clicks select a thread and dispatch
   `Operation.Snapshot` with owner `.Shell`, operation `"snapshot"`, entity and
   scope thread id `id`.
5. Starter prompt activation returns
   `Effect.Route(Intent.Activate { owner: .Composer, control: "set-draft",
   value: prompt })` followed by `Effect.Focus("timeline-composer-input")`.
   The composer lane should handle owner `.Composer` control `set-draft` and
   focus its input key. The composer view mounts inside the anchored slot
   `timeline-composer` -> `shell-slot-composer`.
6. Scroll observation: host/UI adapter reports native scroll changes through
   `Intent.Activate { owner: .Shell, control: "scroll-offset", value }` and
   `"scroll-at-bottom"` (`"true"`/`"false"`) for the active scope, or calls
   `record_scroll_offset`, `set_scroll_at_bottom`, `take_scroll_restore` and
   `request_follow` directly. `take_scroll_restore` returns the saved
   follow/anchor state after `mark_scope_entered` on re-entry; the host applies
   bottom or saved offset to the native scroll container. The view keys each
   scope's scroll container as `timeline-scroll-{sanitized scope}` so native
   scroll offsets remain independent per thread. `jump-latest` restores
   follow intent; the host applies the bottom scroll. This boundary exists
   because `ui` 0.0.25 exposes no public programmatic scroll or scroll observer.
7. Sidebar running/approval indicators: scene state seeds them; live callers use
   `set_thread_running`, `set_thread_awaiting_approval` or shell-owned
   `Intent.Activate` controls `thread-running`, `thread-idle`, `thread-awaiting`,
   `thread-approval-resolved` with the thread id value.
8. Register deterministic scenes `empty`, `offline`, `sidebar`, `models`,
   `timeline` using `anvil.shell.scene_state(name)` (or the `scene_*` builders).

## Slots exposed for later lanes

- `shell-slot-topbar-actions` (inside `topbar` -> `topbar-header` ->
  `topbar-primary`)
- `shell-slot-sidebar-top`, `shell-slot-sidebar-bottom` (inside `sidebar-rail`)
- `shell-slot-work-{turn}`, `shell-slot-answer-{turn}`,
  `shell-slot-answer-actions-{turn}`, `shell-slot-sources-{turn}` (inside each
  `timeline-turn-{turn}`)
- `shell-slot-composer` (inside `timeline-composer`, anchored below timeline)
- `shell-slot-model-picker-footer` (inside `model-picker-list`)

## 02.02 — Load the local catalog and threads

Observed behavior:
- Shell frame renders before any request; startup is dispatched once on the
  first update (zero network in deterministic/scene-suppressed states).
- Four independent resources (health, models without quota, projects, threads)
  track Idle/Loading/Ready/Failed and preserve cached data on failure; health
  failure sets connection Error, all success sets Connected. Retry cancels
  retired request keys, reissues startup (and selected snapshot), and ignores
  late replies. Server/generation changes retire pending and server-scoped
  state and reject previous-server replies. Catalog replies honor the captured
  selection sequence so a newer selection wins; removed selected models fall
  back to a valid server default or Auto with an explicit notice.
- Offline scene seeds cached catalog/threads, failed projects/health, Offline
  status and a working Retry action; it makes zero requests until Retry.

Tests: `tests/shell/startup_tests.blood`, `tests/shell/layout_tests.blood`
(see verification section below for commands and counts).

Failing inputs + regression coverage: failed projects list with other completed
resources; older catalog reply after user selection; retired pending replies
after retry; forged/previous-generation reply; previous-server endpoint change;
catalog dropping selected model with missing/invalid default; empty catalog;
offline Retry leaving suppressed mode.

Expected vs actual UI: expected connection indicator, Retry button, independent
status lines (full details at >= 640x520; compact connection + Retry below),
cached sidebar rows and empty chat/starters. Actual matches in headless Scene
renders; status/retry keys and rects verified, layout lint clean.

Evidence: `tests/shell/startup_tests.blood`, `scene_offline`,
`scene_empty`.

Unresolved integration: Lead must call `update` once after the first presented
frame to dispatch startup; `Effect.Focus` strings need mapping via
`anvil.shell.focus_id`. Retry uses the current frame generation; if the lead
owns reconnect generation bumps it should update `FrameContext.scope.generation`
before dispatching shell intents/replies.

## 02.03 — Group and select conversations

Observed behavior:
- Collapsible 264 px rail (suppressed non-destructively below 624 px width),
  stable thread ids and row keys, injected `LocalDate` (fixed UTC offset),
  web-compatible recency groups Drafts/Today/Yesterday/Previous 7 days/
  Previous 30 days/Older, newest-first inside each group, drafts (no active
  leaf) first, RFC 3339 timestamps with offsets/fractional seconds and invalid
  date/trailing-junk rejection, fallback updated_at -> created_at -> epoch 0.
- Project filter (All + project rows with counts from the full thread list),
  empty project/list states with next-step guidance, selected filter/row
  indication with visible check mark and accessible click labels, independent
  Selected/Running/Awaiting approval/Empty/Project labels.
- Selection dispatches a snapshot request, clears visible snapshot when
  switching to a different thread, preserves current project and derives
  server-scoped draft identity (`server|thread:id` or `server|new:project`).
  Delayed A snapshot after selecting B is rejected; B row and B snapshot stay
  consistent. Cancel is emitted for the retired snapshot request.

Tests: `tests/shell/sidebar_tests.blood`.

Failing inputs + regression coverage: drafts with oldest timestamp; exact day
boundaries with +/- offsets; invalid timestamps/calendar dates/trailing junk;
empty filter and empty list; collapse/expand; narrow suppression; delayed A
after B; stale snapshot id/order; project/draft identity across thread and new
chat switches; running + approval independence.

Expected vs actual UI: expected grouped rail with selected check mark, counts,
status/meta text and empty guidance; actual Scene renders all groups/rows and
clean layout at 1024, 720, 480 sizes in both themes.

Evidence: `tests/shell/sidebar_tests.blood`, `scene_sidebar`.

Unresolved integration: `Intent.SelectThread` from navigation/chat should also
be routed to `anvil.shell.update` (lead's `recipient` already maps it to
`.Shell`).

## 02.04 — Select a model from the catalog

Observed behavior:
- Searchable picker grouped by provider with Auto first, provider labels,
  reasoning capability badge/text and context size hints; exact wire request id
  preserved (`auto` or provider model id); server default badge/badge text.
- Top bar trigger shows formatted title/provider/default state, theme toggle
  shows Theme: Light/Dark and switches effective dark override without touching
  selected model or selection_seq. Trigger opens picker and focuses search;
  select/escape close and restore trigger focus; reopening clears filter.
- Refreshed catalog removing selected model falls back explicitly to valid
  server default or Auto and records notice; explicit selection clears notice.
  Empty catalog keeps Auto selectable and renders explicit empty text; filtered
  query with no matches shows no-match text.

Tests: `tests/shell/model_picker_tests.blood`, `tests/shell/startup_tests.blood`.

Failing inputs + regression coverage: filtered result keyboard selection
(Tab/Enter), Escape dismiss from search and from option without changing
selection/seq, reopen clean filter, refresh removing selected model, missing
valid default, empty catalog, theme toggle preserving selection/seq, empty
query/whitespace, group ordering.

Expected vs actual UI: expected picker panel states and trigger labels agree
with exact request ids; actual Scene renders picker/search/options/groups and
trigger; layout clean in both themes at full and compact sizes.

Evidence: `tests/shell/model_picker_tests.blood`, `scene_models`.

Unresolved integration: `Effect.Focus` strings `model-picker-trigger` and
`model-search` must be applied by the lead via `focus_id`.

## 02.05 — Show the selected conversation

Observed behavior:
- Ordered active path strictly follows `active_path_turn_ids`, skips off-path
  turns and missing path ids with an explicit warning notice, renders user text
  and basic answer/work/error items with stable per-turn keys.
- Empty local chat and loaded empty snapshot show starters; starter activation
  emits composer set-draft route intent and composer input focus effect without
  creating a server thread. Loading, failed (actionable error message), and
  not-loaded states keep the anchored composer slot.
- Stable per-scope scroll container keys (`timeline-scroll-{sanitized}`) keep
  native scroll offsets independent across threads; scroll reducer tracks
  at_bottom/follow_bottom/offset_y/restore_pending per scope, detaches follow on
  manual scroll away, preserves offset through appended turns, guards
  observations while restore is pending, supports jump-to-latest restoring
  follow and hides the jump button; compact 480x400 viewport bounds timeline,
  jump control and composer without overflow.
- Slots for work/answer/actions/sources/composer/topbar/sidebar/model picker
  footer are present with stable keys.

Tests: `tests/shell/timeline_tests.blood`, `tests/shell/layout_tests.blood`.

Failing inputs + regression coverage: loading/error/not-loaded, missing path
id, failed turn error item, off-path hidden, long conversation scroll/wheel,
appended turn while detached, jump restore, independent A/B native offsets and
restore state, stale snapshot order/thread mismatch, compact bounds, starter
prompt effects, deterministic scene both themes.

Expected vs actual UI: expected active path ordered text/items, starters, jump
button only when detached and not at bottom, anchored composer slot. Actual
state/reducer and Scene keys/rects verified; native follow-to-bottom placement
is an integration call below.

Evidence: `tests/shell/timeline_tests.blood`, `tests/shell/layout_tests.blood`,
`scene_timeline`.

Unresolved integration: `ui` 0.0.25 does not expose a public scroll offset
observer or programmatic scroll-to-bottom/y. The lane implements the full
scroll-state reducer and independent per-scope keys; the lead/host adapter
must report `scroll-offset`/`scroll-at-bottom` intents and apply
`take_scroll_restore` / `jump-latest` (`request_follow`) to the native scroll
box. Until that adapter is wired, initial long transcripts open at native
offset 0 rather than the tail and jump-to-latest updates state/button without
moving native pixels.

## Verification

Commands (isolated lane snapshot via lead run script):

- `./scripts/blood/run.ps1 check src/shell`
- `./scripts/blood/run.ps1 test tests/shell`

Isolation line (observed):
`Isolation shell [shell] test tests/shell` /
`Isolated test snapshot ...\target\blood-check\runs\lane-f9c56b10ac104e5a9ce39d3ecf281f3b\apps\desktop-blood`
and `Isolation shell [shell] check` /
`Isolated check snapshot ...\target\blood-check\runs\lane-9ee36d629a9842b889722afbccf63151\apps\desktop-blood`.
The lane snapshot contains only `src/contracts`, `src/shell`, `tests/shell`,
`fixtures/shell` (absent, none needed) and a generated stub entry; no other lane
sources or Git writes.

Results:

- `check src/shell`: `ok: check` (exit 0, commit `e09f022`).
- `test tests/shell`: `ok listed=0 picked=40 executed=40 passed=40 failed=0
  skipped=0 refused=0` (exit 0, 40 executed tests across
  `smoke.blood`, `startup_tests.blood`, `sidebar_tests.blood`,
  `model_picker_tests.blood`, `timeline_tests.blood`, `layout_tests.blood`).

Coverage notes: the first executed full run after compilation fixes had 31
passed / 9 failed. The failures identified test path assumptions for nested
loading/empty containers, missing `Scene.invalidate()` after direct state
mutation in harness tests, the unstyled/unrendered top-bar fallback notice, the
UI_SPEC secondary-text token values, and a stale-snapshot fixture that reused a
consumed request key. All were fixed in lane files; an earlier fixture failure
for an invalid draft timestamp fallback was also corrected. The final run above
is 40/40 green.

Missing dependencies / unresolved integration items:

1. Native scroll adapter: `ui` 0.0.25 has no public scroll observer or
   programmatic scroll API. The lead/host must report `scroll-offset` and
   `scroll-at-bottom` intents and apply `take_scroll_restore` / `request_follow`
   (`jump-latest`) to the native scroll box. Per-scope native offsets and the
   full scroll-state reducer are implemented and tested.
2. Composer: the shell reserves and renders `timeline-composer` ->
   `shell-slot-composer`; composer lane must mount its input there, handle
   `Intent.Activate { owner: .Composer, control: "set-draft", value }`, and use
   `timeline-composer-input` as focus target.
3. Focus effects: `Effect.Focus` strings must be mapped through
   `anvil.shell.focus_id(key)` and `Cmds.focus(id)` by the lead dispatcher.
4. Visual/A11y pixels: evidence here is native Blood headless Scene state,
   semantic marks (describe/describe_click_label/describe_heading) and strict
   layout lint; full-window PNG capture and live Windows screen-reader checks
   remain lead/host/quality responsibilities.
5. Startup timing: live startup dispatch happens on the first `update` call;
   the lead should call it after presenting the first shell frame (e.g. first
   tick / navigation to shell) to match the shell-before-network requirement.
