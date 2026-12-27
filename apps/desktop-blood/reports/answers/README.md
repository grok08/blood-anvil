# Answers lane (04.02–04.05) handoff

## Isolation and result

- Isolation line: `Verified standalone blood-anvil on blood/implementation at 78653be`
- Snapshot: `target/blood-check/runs/lane-bbaecc18339e449eb2fb23a10df3a8a2/apps/desktop-blood`
- Command: `./scripts/blood/run.ps1 test tests/answers`
- Result: `listed=0 picked=18 executed=18 passed=18 failed=0 skipped=0 refused=0` (exit 0).
- Preflight at handoff: `Verified standalone blood-anvil on blood/implementation at 78653be`.
- No Git writes, no delegation, no touching sibling checkouts, live services, profiles, credentials or real data. All tests use synthetic in-memory contract values and headless `ui.Window.headless` / `ui.FakeShell` scene runs.
- Missing integration dependencies: rich lane 04.01 is absent from this isolated snapshot (answers renders its own prose segments and exposes citation `ProsePart`s for the rich owner); host/runtime adapter for `open-external-url`, `save-export`, focus string resolution and approval replies is supplied by the lead composition.

## Files

- `apps/desktop-blood/src/answers/citations.blood`
- `apps/desktop-blood/src/answers/state.blood`
- `apps/desktop-blood/src/answers/update.blood`
- `apps/desktop-blood/src/answers/view.blood`
- `apps/desktop-blood/tests/answers/citation_tests.blood`
- `apps/desktop-blood/tests/answers/logic_tests.blood`
- `apps/desktop-blood/tests/answers/view_tests.blood`
- `apps/desktop-blood/tests/answers/smoke.blood`
- `apps/desktop-blood/reports/answers/README.md`

## Public surface and registration calls

Namespace: `anvil.answers`.

Required revision-2 entry points:

- `initial() -> State` (state is lane-local with public data fields).
- `update(mut s: State, intent: anvil.contracts.Intent, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>`
- `receive(mut s: State, msg: anvil.contracts.BackendMsg, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>`
- `view(s: State, frame: anvil.contracts.FrameContext, mut v: ui.View<anvil.contracts.Intent>)`

Lead registration needed:

1. Route `Intent.Activate { owner: .Answers, control, value }` to `update`. Controls are constants `CTRL_CITE`, `CTRL_ANSWER_LINK`, `CTRL_SOURCES_TOGGLE`, `CTRL_SOURCES_CLOSE`, `CTRL_SOURCES_ESCAPE`, `CTRL_SOURCE_OPEN`, `CTRL_WORK_TOGGLE`, `CTRL_ANSWER_COPY`, `CTRL_ANSWER_EXPORT`, `CTRL_ANSWER_RETRY`, `CTRL_FOLLOWUP`, `CTRL_APPROVAL`. Values are LF-separated fields built with `encode_value` / `decode_value`.
2. Route `Intent.SelectThread` to `update` (also callable directly) so drawer/highlight/pending state clears on thread change.
3. Feed selected snapshots with `receive` `.Snapshot` (owner `.Answers`) or `load_snapshot(mut s, snapshot)`; feed live events with `receive` `.Packet` (owner `.Answers`) or `apply_event(mut s, event)`.
4. Before/alongside events call `accept_turn(mut s, thread_id, prompt, requested_model)` for accepted prompt context, `set_active_turn(mut s, thread_id, turn_id)` for the active-turn guard used by follow-ups/retry, and `clear_pending_submission(mut s)` after a routed submit/steer is otherwise cleared (lane also clears on `TurnStarted`, `TurnCompleted`, snapshot reload and `Intent.SelectThread`).
5. Handle returned effects:
   - `.Copy(raw)` — write exact raw Markdown to clipboard.
   - `.Route(Intent.Submit(StartTurnRequest { input }))` — follow-up/retry through normal chat/composer submission path.
   - `.Route(Intent.Steer(SteerTurnRequest { expected_turn_id, input }))` — follow-up while another turn is active in the same thread.
   - `.Route(Intent.Activate { owner: .Host, control: EXTERNAL_URL_CONTROL ("open-external-url"), value })` — explicit validated HTTP(S) external navigation only.
   - `.Route(Intent.Activate { owner: .Host, control: EXPORT_CONTROL ("save-export"), value })` — explicit raw Markdown export; value is the untouched raw answer.
   - `.Focus(node_key)` — restore focus to the citation/source-toggle node key stored at open; map our stable key string to the rendered `ui.Id` path in the kernel.
   - `.Dispatch(Command { owner: .Answers, key.operation = "resolve-approval", key.entity = approval_id, op: Approve(ResolveToolApprovalRequest) })` — approval action; reply `.Flag(bool)` or `.Failed(Fault)` back to `receive` with owner `.Answers`.
6. Stable UI key builders are exported as `pub fn` helpers: `root_key`, `turn_section_key`, `user_text_key`, `work_*`, `answer_item_key`, `citation_node_key`, `external_link_key`, `answer_error_key`, `answer_status_line_key`, `interrupted_text_key`, `sources_*`, `source_*`, `action_row_key`, `copy_key`, `export_key`, `model_key`, `escalation_key`, `usage_key`, `action_status_key`, `retry_key`, `followups_group_key`, `followup_key`, `approval_*`.
7. Additional pure helpers for other lanes: `parse_canonical_source_id`, `parse_citation_destination`, `resolve_citation_destination`, `source_for_id`, `sorted_unique_sources`, `validate_external_url`, `is_valid_external_url`, `linkify_valid_citations`, `prose_parts`, `answer_text`, `answer_text_for`, `export_answer_markdown`, `initial`, `load_snapshot`, `apply_event`, `select_thread`, `set_active_turn`, `accept_turn`, `clear_pending_submission`, `clear_sources`, `summary_entries`, `ordered_items`, `work_visible`, `effective_work_open`, `retry_allowed`, `copy_feedback_active`.

## 04.02 · Validated citation parser

Observed behavior:
- `parse_canonical_source_id` accepts only nonempty ASCII decimal digits, no leading zero, no sign/space/suffix, bounded by `u32` max; rejects `0`, `01`, `+1`, `-1`, whitespace, decimal/scientific text, non-ASCII digits, `1a`, overflow `4294967296`.
- `parse_citation_destination` accepts only exact `anvil-cite:<canonical-id>`; `resolve_citation_destination` and `source_for_id` check the current turn's source map at click/render time; last duplicate source ID wins; duplicate URLs remain distinct by numeric ID.
- `linkify_valid_citations` rewrites only complete validated inline `[n]` markers to `[n](anvil-cite:n)`, independently for adjacent markers, leaves raw input untouched, protects fenced code (```` ``` ```` and `~~~`, nested fence lengths), inline code spans, identifier/array indexing, backslash escapes, existing Markdown links/images (including labels, destinations, titles and nested/angle targets), unknown and non-canonical markers. Partial markers stay literal until the accumulated raw text completes them. `prose_parts` returns citation/external link segments for native rendering with the same protections and hides unsafe/unknown-scheme link targets as inert label text.
- Failing inputs covered by regression tests: `[99]`, `[4294967296]`, `[0]`, `[01]`, `[+1]`, `[ 1 ]`, `[١]`, `[1e0]`, escaped markers, code-fence markers, `items[1]`, `[1](https://example.com)`, nested-title links, forged `anvil-cite:99`/`:01`/`:1?source=2`, and split chunks `"See ["`, `"1"`, `"] and [2"`, `"] now."`.
- Tests: 7 cases in `tests/answers/citation_tests.blood`; all passed in the 18/18 run (7 citation tests + 7 logic tests + 3 view tests + 1 smoke test).

Expected vs actual UI:
- Expected native local citation links without real URLs; actual rendered citations are native focusable pill buttons with keys from `citation_node_key`, display label `[n]`, control value carrying exact local destination plus trigger key; raw answer text is not mutated. Prose is rendered as selectable native text runs/lines in this lane until rich lane 04.01 replaces the prose block; citation pills remain the answers-owned interaction.

## 04.03 · Sources drawer and external navigation

Observed behavior:
- Citation press resolves the destination against the selected turn's current source map (thread/turn/item must exist, item must belong to turn, destination canonical and present), opens `sources` state with `open=true`, thread/turn, highlighted source ID and trigger key. Clicking identical URLs from distinct IDs highlights the ID row; same ID on another turn resolves that turn's map.
- Numbered drawer lists unique sources sorted by numeric ID, shows title, `Domain:`, snippet, optional published date, visible `Cited` marker on the highlighted row, selected/not-highlighted accessibility value, explicit `Open source` button for valid URLs and disabled `Link unavailable` affordance for invalid URLs.
- External open navigation only emits `Host` `open-external-url` after `validate_external_url` accepts lowercase `http://`/`https://` with valid authority, host/IPv6, port 1..65535, safe ASCII characters, no userinfo/whitespace/control/backslash. Citation presses never call external open; forged IDs and unsafe/unknown schemes (`javascript:`, `file:`, `unknown:`, malformed `http://`, spaces) leave state and opener untouched.
- Close button, toggle-close and Escape dismiss the drawer, clear highlight and return `.Focus(trigger_key)`; same-turn toggle opens/closes; turn/thread change or reload with stale highlighted source clears stale state without external calls.
- Tests: `tests/answers/logic_tests.blood` (`answer link routes citations...`, `sources drawer clears...`), `citation_tests.blood` URL validation, and `view_tests.blood` (`sources scene renders...`) exercised real headless `Scene` activation, focus/Escape/Enter, panel/rows/close key presence and drawer dismissal. All 18/18 run tests passed.
- Failing inputs: forged `anvil-cite:99`, malformed `anvil-cite:0`, wrong-turn/stale source ID, invalid URL source `http://`, unsafe direct links for both handler and render validation; all regression-tested.
- Expected vs actual UI: native text/group/button controls inside a bounded scroll root, explicit external-open button separate from citation pill; dark/light palette from UI spec tokens; no browser launch or fetch for previews. Verified interaction state via headless scenes; pixel capture not committed (headless deterministic scene, lead owns integrated host capture).

## 04.04 · Work summary and timeline

Observed behavior:
- Live events populate stage/detail, route effort and candidate skills, reasoning summaries merged by summary index and ordered by index/ordinal, tool output appended per item, attempt ledger with Succeeded/Skipped/Failed outcome text and reasons, error item text, and turn error. Work items are rendered in a separate section, never copying AgentMessage or UserMessage answer text into work details.
- Compact expandable header shows arrow, label (`Routing query…`, etc., `Thinking…`, `Working…`, `Thought process`, `Work details`), status (Running/Completed/Failed/Interrupted) with brand/ok/destructive/warning color plus text, effort, skills and active/last stage detail. Active work starts expanded; user toggle stores an override that survives stage/tool/text updates; first terminal completion auto-collapses once (`auto_collapsed=true`, `work_open=Some(false)`); duplicate terminal completion is rejected; user re-expansion sticks across later updates and duplicate completion.
- Expanded body shows ordered summaries, tool/work blocks, attempts with distinct outcome labels/colors/reasons/duration. Collapsed work preserves failed attempt lines and Error item text visibly. Saved turns render only persisted fields (no fabricated attempts/stage/escalation/followups), default expanded, and can be collapsed with stable override.
- Tests: `tests/answers/logic_tests.blood` (`work timeline stages...`, `saved work shows persisted fields only...`), `tests/answers/view_tests.blood` (`work scene toggles once...`, `approval and live work cards...`) and shared 18/18 run. Failing regression cases: stage updates without prose, out-of-order summaries, 24 rapid tool chunks without loss/duplication, completion then duplicate completion, saved error text while collapsed, user re-expansion surviving unrelated stage update.
- Expected vs actual UI: summary/tool/attempt blocks render as native selectable text within a bounded sunken surface; actual `work` scene toggles body node presence in the headless scene. Header/status/effort/skill/detail keys are stable and scoped.

## 04.05 · Answer action row, approvals, copy/export, follow-ups

Observed behavior:
- Action row shows recorded model (live resolved model or requested fallback; empty hidden), escalation only when live `TurnStarted` recorded it, token usage with comma formatting and reasoning only when present and > 0, status (`Responding`/`Completed`/`Interrupted`/`Failed`), error (`Error (code): message`), interrupted banner (`Response stopped before it finished.`), copy, export, retry, follow-up group and memory-hidden optional data.
- Copy is hidden while a turn streams; after completion/reload/correction it returns one `.Copy` effect with exact corrected raw Markdown once per activation and shows timed `Copied` feedback (`1.8s` from injected frame clock). Export returns one Host `save-export` route with exact raw Markdown. Both skip empty answers.
- Retry appears only for terminal Interrupted/Failed turns with nonempty prompt, no pending submission, no active turn and matching selected thread; activation sets pending guard and routes one `Submit` with original prompt; second activation is ignored; composer draft is untouched. Active turn or pending guard hides/blocks retry.
- Follow-ups render nonempty suggestions (empty entries filtered) with stable index keys; activation routes one `Submit` when no active turn or one `Steer` with the active turn ID when another turn is active in the same thread; pending guard blocks repeat activation; active turn in a different thread is rejected. Suggestions remain visible but inert while pending.
- Approvals surface shows pending `ApprovalRequired` cards (server, tool, reason, args preview), approve/always_allow_session/deny controls, resolving disable + status, failure/expired messages; activation marks resolving and dispatches one `Approve` command with monotonic lane request ID; duplicate activation is ignored; `.Flag(true)` removes approval, `.Flag(false)` records failed decision and keeps it actionable, `.Failed` stores fault (404 marks expired and removes pending card so the error remains visible). Terminal completion/approval-resolved removes pending approvals.
- Tests: `tests/answers/logic_tests.blood` (`answer actions...`, `follow-ups...`, `approvals dispatch...`), `view_tests.blood` (copy feedback, approval cards, live model/escalation, follow-ups hidden when absent) in the 18/18 passed run. Regression inputs: absent usage/model, saved escalation hidden, provisional answer before correction, second retry/followup/approval activation, active turn steering, 404 approval expiry.
- Expected vs actual UI: action row is native controls with visible text status and accessible value descriptions; no fabricated optional rows. Branch/fork/compare controls intentionally absent in this lane as assigned to history/compare/host tasks.

## Integration limitations / unresolved calls

- Host/runtime dispatcher must implement the two Host `Activate` controls (`open-external-url`, `save-export`) and map `.Focus(node_key)` strings to the scene node path. The answers lane performs strict URL validation and raw export preservation before emitting them.
- No rich-lane 04.01 renderer was present in the isolated snapshot; answers currently draws its own native prose lines and citation/external buttons. The rich owner can consume `ProsePart`s and `linkify_valid_citations` for full Markdown block rendering while keeping the answers interaction controls.
- Approval replies must be delivered to `receive` with owner `.Answers` and the matching `resolve-approval` key entity; otherwise pending/resolving UI cannot clear.
- No `fixtures/answers` files were required; all fixtures are synthetic contract values in the lane tests.
