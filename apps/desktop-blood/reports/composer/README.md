# Composer lane report (03.01)

Status: implementation complete; isolated verification passed (28/28 tests, `check` ok).

## 03.01 — Edit and persist scoped drafts

### Observed behavior

- Native multiline composer editor in `anvil.composer.view`: a focusable Blood UI input
  region (`timeline-composer-input`) that handles raw `ui.InputEvent` values through
  `ui.View.on_input` and renders committed text / IME preedit as native wrapped text rows.
  Plain Enter submits (outside preedit), Shift+Enter inserts a newline, empty and
  whitespace-only drafts never submit, and starter prompts replace the draft and emit a
  `Focus` effect on `COMPOSER_INPUT_KEY`.
- IME: `Preedit`/`Commit` native events map to `preedit` / `commit_ime`; composition is
  display-only, blocks submission and Enter/Shift+Enter, cancels on blur, and commits as a
  separate undo step. An empty preedit clears composition without touching committed text.
- Selection, navigation and clipboard: directional UTF-8 byte selection snapped to
  grapheme clusters, Home/End line movement, Up/Down grapheme-column movement with
  shift-extend, Ctrl/primary chord table via `ui.edit_key_on`, Ctrl+A select all,
  copy/cut as `Effect.Copy(selected)` (cut removes the selection), paste request flag
  (`take_paste_request`) with host-fed `paste_text`, and empty clipboard paste preserving
  the selection. Multiline paste is one undo step.
- Pointer editing and visible chrome: the editor computes a deterministic visual-line
  layout from `ui.View.measure_text` (soft wrapping at the fixed inner width, explicit
  newline rows) and maps native `on_input` pointer coordinates to byte offsets for
  click-to-position and captured pointer drag selection (shift extends from the anchor).
  A canvas layer under the text rows paints selection highlight rectangles and a focused
  caret using `ui.canvas.Ctx.tri_solid`; the multi-line layout is rendered with fixed
  line-height `text_box` rows inside a `View.stack`.
- Undo/redo: bounded history (64 entries / 1 MiB), typing coalescing within 750 ms,
  separate steps for newline, paste, IME commits, selection replacement, word/line
  deletes, redo invalidation, and history reset on scope changes.
- Scoped drafts: keys are `{normalized_server}|thread:{id}` or
  `{normalized_server}|new:{project|all}`; drafts are isolated by server, project and
  thread. Empty/whitespace-only entries are compacted out and clearing removes the key.
  `encode_drafts`/`decode_drafts` use the versioned `ANVIL-DRAFTS-V1` escaped line format;
  corrupt/oversized/non-UTF8 inputs load empty and the next save replaces the file.
- Off-thread persistence state machine: `take_draft_write` yields serialized
  `DraftWrite { revision, content }` snapshots (one in flight, coalesced latest pending),
  `acknowledge_draft_save` ignores stale/duplicate/out-of-range revisions, preserves
  newer edits during in-flight saves, surfaces newest failures and permits retry via
  `retry_draft_save`; `flush_draft_write` returns the latest snapshot for shutdown.
  `attach_loaded_drafts` hydrates a relaunch before first frame.
- Incognito: `set_draft_incognito`, `set_thread_incognito` and `scope.private` keep text in
  memory only, remove persisted copies (schedule a filtered write), never emit further
  save revisions for incognito-only edits, and leave other scopes' persistent drafts intact.
- Submission: plain Enter or Send emits exactly one `Effect.Route(Intent.Submit(...))`
  (or `Intent.Steer(...)` while a steerable turn is active) with trimmed input, parent
  turn, selected model, Verify flag (`PartialExperimentFlags.selective_verify`), and the
  submission-time ready attachment snapshot. Duplicate submits are blocked while a
  submission is pending. `acknowledge_submission` clears the draft only when its trimmed
  text still matches the sent prompt, consumes only accepted ready attachments, preserves
  newer edits/failed chips, and ignores stale/duplicate acknowledgements. Rejections keep
  draft and attachments and surface an error note.
- Slots: attachments (`stage_attachment`, `mark_attachment_ready`,
  `mark_attachment_error`, `mark_attachment_removing`, `remove_attachment`,
  `current_attachments`, `receive` for Composer-owned `Attachment`/`Failed` replies);
  steering (`set_turn_state`, Stop effect `Intent.Stop(turn_id)`, steer gating and pending
  guard); model (`set_model`, `model_label`, clickable model slot routing to Shell).
- Accessibility: labelled `Message composer` region/label, selectable editor value
  (`describe(ui.SELECTABLE, draft_text)`), visible state text plus descriptions on
  Verify/Send/Stop/attachments/branch banner, polite live region on the note, keyboard
  focusability of the input node, and keyboard-operable buttons.

### Tests and verification

Commands run (mandatory isolated wrapper):

- `./scripts/blood/run.ps1 test tests/composer`
  - Isolation line: `Isolation composer [composer] test tests/composer`
  - Preflight: `Verified standalone blood-anvil on blood/implementation at 51b0c64`
  - Snapshot: `target/blood-check/runs/lane-184368185c6049c68c38f9df89ba6f70`
  - Result: `ok listed=0 picked=28 executed=28 passed=28 failed=0 skipped=0 refused=0`
  - Breakdown: 22 model/state-machine tests (`model_test.blood`) + 6 native view/pointer/a11y
    tests (`view_test.blood`).
- `./scripts/blood/run.ps1 check src/composer`
  - Isolation line: `Isolation composer [composer] check`
  - Snapshot: `target/blood-check/runs/lane-f94eaca807384694ab370fbf6d461d35`
  - Result: `ok: check` (run before the final UTF-8 escape helper fix; the final
    `test tests/composer` run re-checked and executed the current source).
- Earlier 28-test diagnostic run (snapshot `lane-34951b8758fe4c50b3053de666c95b6f`):
  `executed=28 passed=19 failed=9 refused=0`; all 9 failures were diagnosed and repaired
  (multi-byte UTF-8 draft encoding, pointer geometry, test-side save-revision/incognito
  slot sequencing, vertical preferred-column expectation, non-control row/container
  lookup assertions, and view invalidation before a11y re-check).
- Missing dependencies: none. No blocker remains for this lane.

### Failing inputs and regression tests

- Corrupt drafts header/escape/missing tab/extra tab -> `decode_drafts` returns empty
  (`draft helpers round-trip compact and reject corruption`).
- Multi-byte UTF-8 IME commit (Japanese text) is escaped/unescaped on character
  boundaries instead of byte-by-byte (`ime preedit guards enter and commit submits after
  composition`); previously trapped `utf8_boundary` in `escape_field`.
- Pointer click at an exact grapheme boundary positions the caret at that boundary; drag
  extends selection across explicit lines and soft-wrapped lines (`pointer click and drag
  select across lines and wrap with visible caret and highlight`). Coordinates use the
  15pt headless advance 7.8 * 15/13 = 9pt, wrap at 73 scalars in the 664pt inner width,
  and the painted canvas emits selection highlight + caret triangles.
- Empty/whitespace submit, Enter during preedit, held Enter repeat -> no intent.
- Stale draft ack failure/success and stale submit ack -> ignored, no state mutation.
- Newer draft edit during in-flight save/submission and incognito leak -> preserved and
  not serialized. Save revisions coalesce to the newest pending snapshot; test now
  acknowledges the actual latest revision and each in-flight server-incognito write.
- Rejected steer/submission preserves draft and staged attachments.
- Vertical navigation keeps the preferred grapheme column across a shorter middle line
  (col 4 -> clamped offset 9 on the 2-char line -> offset 14 on the next line).

### Expected vs actual UI

- Expected: labeled composer card with native multiline editor rows, selection highlight
  and focused caret, Verify toggle, model slot, note/status, Stop while streaming,
  Send/Steer, attachment chips.
- Actual: same controls render in light/dark headless scenes at 1024x720 and 480x400;
  editor focus/typing/IME/Enter, pointer click, drag selection, canvas highlight/caret,
  Verify/Send/Stop/Attach/Remove activation paths drive the real view through `ui.Scene`
  in `view_test.blood`; the latest isolated run passed 28/28.

### Evidence paths

- Source: `apps/desktop-blood/src/composer/composer.blood`
- Tests: `apps/desktop-blood/tests/composer/model_test.blood`,
  `apps/desktop-blood/tests/composer/view_test.blood`
- Report: `apps/desktop-blood/reports/composer/README.md`

### Registration and lead integration contract

- Scene `composer`: use `anvil.composer.scene_state()` (deterministic multiline draft,
  Verify on, selected model, `persistence_enabled = false`, no network/disk) and
  `anvil.composer.view(state, frame, mut v)` for the scene's composer slot. The scene's
  frame scope should use `http://127.0.0.1:3001`, generation 1, thread
  `thread-composer` to match the scene draft key.
- Call `anvil.composer.initial()` / `attach_loaded_drafts(s, raw_drafts_file_text)` once at
  startup, then `anvil.composer.sync_frame(s, frame)` (or any `update` with the current
  frame) whenever the active scope changes before calling `view`.
- Route all `Intent.Activate` for `owner == .Composer` to `anvil.composer.update(s, intent, frame)`
  and execute returned effects:
  - `.Route(Intent.Submit(req))` -> chat lane send path; on acceptance/rejection call
    `acknowledge_submission(s, id, accepted, fault)` (id from `pending_submission_id` or
    `last_submission_id`). `.Route(Intent.Steer(req))` similarly uses
    `acknowledge_submission`.
  - `.Route(Intent.Stop(turn))` -> chat stop path.
  - `.Route(Intent.Activate { owner: .Files, control: "composer-attach", value: draft_key })`
    -> files lane native picker; `control: "composer-attachment-remove", value: local_id`
    -> files lane remove/delete path.
  - `.Route(Intent.Activate { owner: .Shell, control: "open-model-picker", value: "composer" })`
    -> shell model picker; update composer model through `anvil.composer.set_model`.
  - `.Copy(text)` -> host clipboard write; `.Focus(COMPOSER_INPUT_KEY)` -> focus editor
    node (lead maps the string to its enclosing view-scoped node ID).
- Persistence: poll `anvil.composer.take_draft_write(s)`; serialize each returned
  `DraftWrite` off the UI thread and atomically replace
  `<Blood Anvil app data>/drafts.v1` (rename temp sibling); then call
  `anvil.composer.acknowledge_draft_save(s, w.revision, error_or_none)`. On shutdown call
  `anvil.composer.flush_draft_write(s)` and write the returned snapshot. No frozen
  `Operation` variant exists for draft persistence in revision 2; this typed port is the
  requested interface.
- Clipboard paste: when `anvil.composer.take_paste_request(s)` returns true, read the host
  clipboard and call `anvil.composer.paste_text(s, text)` (empty text leaves selection
  intact). Copy/cut never read the operator's clipboard.
- Chat/runtime projections: call `set_turn_state(s, streaming, steer_ready, turn_id, stopping)`,
  `set_reconcile_blocked`, `set_branch_parent`, `set_model`, `set_verify`,
  `set_thread_incognito`/`set_draft_incognito`, `fill_starter`, `focus_editor`.
- Stable view keys relative to the enclosing view scope: region `timeline-composer` ->
  `composer-card` -> `timeline-composer-input`, `composer-actions` (`composer-attach`,
  `composer-verify`, `composer-stop`, `timeline-send`), `composer-model-row` ->
  `composer-model-slot`, `timeline-composer-note`, `composer-attachments`.

### SharedDocument and native paint/hit-testing API verification

Checked the pinned `ui` package sources (`editor.blood`, `view.blood`, `step.blood`,
`slab/field.blood`, `canvas.blood`, `measure_cache.blood`):

- `ui.SharedDocument`, `ui.View.editor` / `editor_in` and `Scene.edit_document` /
  `Scene.mark_document` exist, but they are app-driven: `step.blood` and `slab/field.blood`
  do not route keyboard, pointer or IME edit events into a `SharedDocument` automatically
  (the tests call `Scene.edit_document` / `mark_document` explicitly). Using it would
  require the lead's dispatcher to own a `SharedDocument` and translate input events into
  `ui.doc.Edit` calls outside the frozen lane `State` API, so the lane keeps its pure
  editor state and uses native input/paint hooks instead.
- Implemented with supported native APIs: `ui.View.on_input` (`ui.InputEvent` local
  pointer coordinates, `Down`/`Move`/`Up`/`Cancel`), `ui.View.measure_text`,
  `ui.View.stack`, `ui.View.text_box`, `ui.View.canvas_static` and
  `ui.canvas.Ctx.tri_solid`, plus `Scene.rect_of` in the headless tests. No host adapter
  was needed for pointer click/drag or painting; clipboard paste still uses the typed
  host port (`take_paste_request` / `paste_text`).

### Limitations and dependencies

- The visual layout wraps and hit-tests using cumulative grapheme-cluster advances from
  `measure_text` (one cache entry per cluster). Glyph shaping with kerning/ligatures in a
  proportional live font can differ from the summed advance by sub-glyph amounts; caret,
  selection highlight and click offsets share the same layout, so they stay mutually
  consistent, and tests use deterministic headless metrics.
- Pointer selection is single-click/drag (shift-click extension is supported through the
  event modifier bits when a host supplies them); double-click word selection is not
  implemented.
- Caret is a steady focused caret (no periodic blink timer, preserving the zero-idle-work
  rule).
- Draft disk writes are performed by the lead/host integration through the typed
  `DraftWrite` port above; the lane itself performs no file or network I/O.
- No frozen contract changes were made.
