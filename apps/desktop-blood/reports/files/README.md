# Files lane report (07.02–07.04)

Lane: `files` (namespace `anvil.files`). Contract revision 2.
Final isolated verification at checkout `51b0c64` (preflight verified
`blood-anvil` on `blood/implementation`).

Evidence location:
- Snapshot: `target/blood-check/runs/lane-a1197580a75b4d78b48808f939fb5238`
- `verification.txt`: queued, started 2026-12-27T23:10:18Z+05:30, exit=0
- `compiler.log`: final compiler/test output
- Isolation line: `Isolation files [files] test tests/files`

Final command and actual counts:

```powershell
./scripts/blood/run.ps1 test tests/files
```

```text
ok listed=0 picked=29 executed=29 passed=29 failed=0 skipped=0 refused=0
```

Source check command (`ok: check`, snapshot
`target/blood-check/runs/lane-97273e40573148a291870b286243a902`):

```powershell
./scripts/blood/run.ps1 check src/files
```

Earlier diagnostics (historical, repaired): the first stale `file_input` retry
failed compile checks in `tests/files/support.blood` (ownership/clone errors),
and the first complete 29-test run after fixing those failed only two
view-test assertions in `file_input.blood`/`attachment_send.blood` because
`ui.Access.speak` ASCII-folds non-ASCII bytes (`café-data.csv` -> `caf??-data.csv`)
and containers have no derived accessible label. Tests now inspect text-node
children and exact state; no production behavior was weakened.

## Files and public interfaces

Changed files (all within files-lane ownership; no Git writes):
- `apps/desktop-blood/src/files/model.blood`
- `apps/desktop-blood/src/files/update.blood`
- `apps/desktop-blood/src/files/view.blood`
- `apps/desktop-blood/tests/files/{file_input,staging,attachment_send,support}.blood`
- `apps/desktop-blood/fixtures/files/{picked.txt,dropped.csv,notes.txt}`
- `apps/desktop-blood/reports/files/README.md`

Public feature surface in `anvil.files`:
- Revision-2 entry points: `initial() -> State`,
  `update(State, Intent, FrameContext) -> Vec<Effect>`,
  `receive(State, BackendMsg, FrameContext) -> Vec<Effect>`,
  `view(State, FrameContext, ui.View<Intent>)`.
- State/projections: `State`, `StagedAttachment`,
  `AttachmentStageStatus { Uploading, Ready, Error }`,
  `AttachmentSubmissionSnapshot`, `IncomingFile`, `draft_key`, `frame_key`,
  `entries_for_key`, `entries_for_scope`, `current_entries`,
  `staged_attachments_for_current_scope`, `has_uploading`, `has_unresolved`,
  `can_submit`, `is_reconcile_blocked`, `send_error`, `snapshot_ready`,
  `current_snapshot`, `format_bytes`, `mime_for_filename`,
  `filename_for_path`, `status_label`, `is_linked`, `download_pending`.
- Input/upload/removal/download: `accept_candidates`, `accept_paths`
  (`needs { std.sys.Fs }`), `on_files_picked`, `on_files_dropped`,
  `set_drop_hover`, `request_remove`, `cancel_staged_attachment`,
  `request_retry`, `request_download`.
- Submission integration: `prepare_submission`, `prepare_steer`,
  `on_submission_accepted`, `on_submission_rejected`, `observe_snapshot`,
  `take_accepted_notice`, `put_send_error`, `clear_send_error`.
- View/scenes: `saved_attachment_list`, determinstic scenes
  `scene_upload()`, `scene_staging()`, `scene_attachments()`,
  `scene_scope()`, `scene_frame()`.

Stable element keys:
- `composer-attach` (attach control), `timeline-send` (scene send control),
  `composer-attachments`, `composer-attachment-<local_id>`,
  `composer-attachment-<local_id>-info`, `composer-attachment-<local_id>-filename`,
  `composer-attachment-<local_id>status`,
  `composer-attachment-remove-<local_id>`,
  `composer-attachment-retry-<local_id>`.
- Saved rows: `timeline-attachment-<scope>-<id>`,
  `timeline-attachment-<scope>-<id>-info`/`-filename`/`-meta`,
  `timeline-attachment-download-<scope>-<id>`,
  `timeline-attachment-status-<scope>-<id>`.

## 07.02 — Accept files from the picker and drop target

Observed behavior:
- Picker and drop share `accept_candidates`/`accept_paths`. Each candidate
  gets a distinct monotonic `local-att-<n>` ID bound to the draft scope
  (`server|thread|project`) before any upload effect is returned. Picker
  cancellation (empty input list or `Activate { control: "attach" }`) is a
  no-op.
- Validation rejects missing paths (`<name> is unavailable`), directories
  (`<name> is a folder`), non-files, read failures, and files over the
  20 MiB limit (`<name> exceeds the 20 MiB limit`) as error chips without
  dispatching upload. Duplicate filenames get distinct IDs and independent
  upload commands.
- Valid files produce `Operation.Upload { filename, mime, bytes }` commands
  on owner `.Files` with the captured scope; per-file state is
  `Uploading -> Ready/Error`. `probe_path` reads bounded fixture bytes through
  `std.sys.Fs.read_regular_bounded`; MIME is derived from extension.
- Late upload replies route by request target to the original draft scope even
  after switching threads. Generation/server changes mark in-flight uploads as
  error `Upload interrupted by reconnect` and drop pending targets; stale
  old-generation replies are ignored.
- Deterministic `upload` scene renders the Attach control and four chips:
  two duplicate `notes.txt` ready chips, one `café-data.csv` uploading chip and
  one `big.bin` rejected with the 20 MiB message. Both light 1024x720 and dark
  compact 720x640 layouts keep chips in viewport.

Tests and counts (included in the 29/29 final run):
- `tests/files/file_input.blood`: 9 tests covering shared staging path,
  cancellation, duplicates, rejected folder/missing/oversize candidates,
  real fixture byte intake, late reply after switching, reconnect/stale reply,
  scene rendering/compact bounds and stable keys.
- Actual run: `file_input.blood` tests all passed in final 29/29 run.
- Expected vs actual UI: matches deterministic scene/tree; native Windows
  picker/drag-drop interaction was not live-verified in this isolated lane
  (see gaps).

Failing input/regression coverage: directory, unavailable path, oversize,
duplicate names, picker cancel, late reply after thread switch, reconnect and
stale reply are explicit tests above.

Evidence paths: `target/blood-check/runs/lane-a1197580a75b4d78b48808f939fb5238/compiler.log`,
`verification.txt`; fixtures `apps/desktop-blood/fixtures/files/`.

Unresolved integration calls:
- Host intercepts `Activate { owner: .Files, control: "attach", value: "" }`
  (key `composer-attach`) to open the native multi-file picker; on
  selection/cancel call `anvil.files.on_files_picked(mut state, frame, paths)`
  (or empty paths on cancel) under `std.sys.Host`/Fs.
- Host drop target calls `on_files_dropped(mut state, frame, paths)` and
  updates hover through `Activate { control: "drop-hover", value: "true|false" }`
  or `set_drop_hover`.
- Lead/worker dispatcher sends `Upload` replies (owner `.Files`) to
  `anvil.files.receive`.

## 07.03 — Manage attachment chips and removal

Observed behavior:
- Chips expose accessible-name/value Retry (`Retry upload <filename>`) only
  for failed uploads and Remove (`Remove <filename>`) for every chip. Remove is
  disabled/dimmed for removing or already linked records. Retry keeps the same
  `local_id`, re-dispatches the stored bytes and clears prior errors.
- `can_submit`/`has_unresolved` block submission while a chip is uploading or
  removing, scoped to the current draft; failed chips are resolved/retryable
  and do not block; another thread's queue does not block the current thread.
- Removing during upload drops the chip locally at once with no DELETE yet;
  delayed upload success issues one cleanup DELETE for the returned record
  without resurrecting the chip. Switching away/back does not revive or
  re-issue cleanup.
- Ready unlinked removal sets `removing`, issues DELETE once, and retires the
  chip on `Flag(true)`. Linked local records are never deleted and report
  `Already linked to a turn; it cannot be removed`; a 409 DELETE reply keeps
  the chip and reports the same linked message; other deletion failures keep
  the chip with `Could not remove attachment: ...`. `cleanup_issued` ensures
  at most one cleanup per server attachment ID.
- `staging` scene shows ready/linked/uploading/failed chips, Retry/Remove
  actions, linked removal disabled, cleanup error text and disabled Send while
  an upload is unresolved.

Tests and counts:
- `tests/files/staging.blood`: 8 tests covering failed upload/retry, remove
  during upload with delayed cleanup, linked record never deleted, 409 linked
  conflict, 500 deletion failure, ready unlinked removal, thread-scoped queue
  and submit gate, and staging scene tree/action state.
- Final run: all staging tests passed in the 29/29 executed count.

Failing input/regression coverage: HTTP 409 linked, HTTP 500 cleanup failure,
removal during in-flight upload, double remove and thread switching are
covered above.

Evidence paths: same final snapshot `verification.txt`/`compiler.log`; view
keys in `src/files/view.blood`.

Unresolved integration calls:
- Composer renders files view or the `composer-attachments` slot in its
  composer region and disables its send control with
  `anvil.files.can_submit(files_state, frame)`.
- Dispatcher routes `DeleteAttachment` replies (owner `.Files`) to
  `anvil.files.receive`.

## 07.04 — Send files with a prompt or steer

Observed behavior:
- `prepare_submission`/`prepare_steer` freeze ready, unlinked, owned records in
  chip order at submission time, capped at 10 IDs (extra ready chips remain
  staged), skip duplicate server IDs and thread-mismatched records, assign a
  `client_message_id`, and store a pending snapshot. Definite rejections
  (e.g. steer 409, deleted attachment 400) preserve chips and report a
  non-blocking send error; no extra snapshot is fetched.
- Accepted submissions consume only the frozen local IDs in the origin scope;
  chips uploaded later during send stay staged and are never swept in.
  Acceptance while another thread is selected still consumes the origin scope
  only. `take_accepted_notice` exposes the accepted draft/client message ID for
  composer draft clearing; accepted IDs are never reused by the next message.
- Ambiguous failures (`.Protocol`/transport etc.) with attachments register a
  reconcile watch with the client message ID, block reuse for that scope and
  dispatch one snapshot request. A fresh snapshot proving a saved turn with
  that client message ID consumes the frozen chips exactly once and clears the
  block/error; an external/reselection snapshot resolves the same watch via
  `observe_snapshot`; a snapshot without the turn unblocks with chips and draft
  preserved. Duplicate snapshot replies do nothing.
- `view`/`saved_attachment_list` render stored metadata once per turn, with
  explicit Download actions; rendering never fetches bytes. Download is
  dispatched only on action, `Downloaded · <n>` status follows success, and a
  404 maps to `Attachment content is missing`. `attachments` scene renders two
  saved rows (`notes.txt`, `budget.csv`) with download actions while keeping
  next-message staged chips.
- Update also accepts `Intent.Submit`/`Intent.Steer` directly (self-contained
  dispatch path owner `.Files`); in the integrated chat-owned path, use the
  prepare/on_submission helpers below.

Tests and counts:
- `tests/files/attachment_send.blood`: 12 tests covering new-chat snapshot and
  consumption, steer 409 preservation, upload-during-send isolation, switched
  thread acceptance, lost-response snapshot reconciliation, reselection proof,
  deleted attachment 400, non-reuse, ten-ID cap with extra chip, thread/link/
  duplicate ownership, explicit download and missing content, and attachments
  scene metadata/actions.
- Final run: total picked=29 executed=29 passed=29 failed=0 skipped=0
  refused=0.

Failing input/regression coverage: 409/400 definite rejections, ambiguous
protocol loss, delayed upload during pending send, deleted file 404, 11-chip
cap, thread ownership and linked records are covered.

Evidence paths: same final snapshot.

Unresolved integration calls:
- Before routing `Intent.Submit`/`Intent.Steer` to the chat lane, the lead
  dispatcher/composer calls `anvil.files.prepare_submission(mut files_state,
  frame, req)` or `prepare_steer`; if it returns `.Some(enriched)`, route that
  enriched request to chat (it carries `attachment_ids` and
  `client_message_id`). If `.None`, keep draft/chips and do not dispatch.
- When chat receives `.Accepted` or `.Failed`/failed `.Closed` for the start or
  steer request, call `anvil.files.on_submission_accepted` or
  `on_submission_rejected` with the same `client_message_id` (and the `Fault`
  for failures). Forward any fresh thread snapshot obtained during
  reconciliation to `anvil.files.observe_snapshot`.
- Timeline/chat renders each saved turn's attachments with
  `anvil.files.saved_attachment_list(files_state, frame, turn_scope,
  turn.attachments, mut v)` so download status comes from files state.
- Snapshot/Download/Start/Steer/Upload/Delete replies owned by `.Files` must be
  routed to `anvil.files.receive`.

## Scene registration instructions for the lead

Register the deterministic scenes with the lead's scene registry:
- `upload` -> `anvil.files.scene_upload()`
- `staging` -> `anvil.files.scene_staging()`
- `attachments` -> `anvil.files.scene_attachments()`

Render each with `anvil.files.view(state, frame, mut v)`. The scene frame must
match `anvil.files.scene_scope()`: default server `http://127.0.0.1:3001`,
generation 1, project `project-1`, thread `thread-upload` (see
`scene_frame(dark, width, height)`). Scenes have `scene_send_control: true` to
render the disabled/enabled `timeline-send` control for chip-state checks;
production composition can leave it false and use the composer lane's send
button gated by `anvil.files.can_submit`.

## Verification gaps and limitations

- Native Windows file picker and OS drag/drop were not live-exercised in this
  isolated headless lane; both paths are exercised through deterministic
  `IncomingFile` events and real fixture path reads (`accept_paths`) on the
  Blood host filesystem. A live Windows host smoke remains for host/lead
  integration.
- `Operation.Upload` carries bytes, so host path reading/validation happens
  synchronously in the host-driven `accept_paths`/`on_files_*` adapter before
  the upload command reaches a transport worker; actual upload I/O runs on the
  worker. Bounded 20 MiB read is enforced before dispatch. No byte-percentage
  progress exists in contract revision 2; per-file status is
  Uploading/Ready/Error.
- Saved-turn attachment rows in production require the timeline/chat caller to
  invoke `saved_attachment_list`; the lane's root `view` renders saved rows
  only for the deterministic `attachments` scene.
- No missing contract/dependency requests; implementation uses frozen
  `anvil.contracts` revision 2 and existing `ui`/`std.sys.Fs` only.
