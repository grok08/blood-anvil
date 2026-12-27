# Preferences lane report (10.03–10.04)

Lane: preferences. Contract revision 2 (499ee8e foundation). Standing alone at
`apps/desktop-blood`; no shared entry points, manifests, or other lanes edited.

## Isolation

- `./scripts/blood/run.ps1 check src/preferences`
- `./scripts/blood/run.ps1 test tests/preferences`

Isolated snapshot output records the module set and filter line per run. Test
command is filtered to the preferences lane; results and counts are recorded in
the verification section below.

## Public interface (`anvil.preferences`)

Required feature entry points (API revision 2):

- `pub fn initial() -> State`
- `pub fn update(mut s: State, intent: anvil.contracts.Intent, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>`
- `pub fn receive(mut s: State, msg: anvil.contracts.BackendMsg, frame: anvil.contracts.FrameContext) -> Vec<anvil.contracts.Effect>`
- `pub fn view(s: State, frame: anvil.contracts.FrameContext, mut v: ui.View<anvil.contracts.Intent>)`

Additional deterministic examples and projections for lead composition:

- `pub fn scene_settings(dark: bool) -> State`, `pub fn scene_switcher() -> State` (register scene names `settings` and `switcher` in the lead scene registry).
- `pub fn focus_target_id(target: str) -> Option<ui.Id>` maps lane focus names (`switcher-search`, `settings-theme-light`, `settings-close`, `settings-scale-option-80|100|120`, `settings-appearance-reset`, `settings-server-input`, `settings-server-switch`, `settings-server-reset`, `settings-preferences-retry`) to node ids inside the lane view. Returns `None` for other-lane targets (`composer`, `theme-toggle`, `model-search`, `memory-inspector-*`, ...).
- `pub fn view_preferences_controls(s, frame, v)` renders only the appearance/server controls for a host dialog shell without declaring `settings-dialog`.

Persistence integration (file work stays off the UI thread):

- `pub fn load_preferences_file(path: str) -> PreferencesLoad needs { std.sys.Fs }`
- `pub fn save_preferences_file(path: str, p: Preferences) -> Result<(), str> needs { std.sys.Fs }` (atomic via `std.sys.Fs.write_atomic`)
- After every `update`/`receive`, the lead calls `take_pending_save(mut s)` and runs the blocking save on a worker thread.
- To acknowledge a save, send `BackendMsg { key: RequestKey { scope, request_id: revision, operation: "preferences.save", entity: "preferences" }, owner: .Preferences, reply: .Flag(true) | .Failed(Fault) }` into `receive` (or call `apply_preferences_ack(mut s, PreferencesAck { revision, result })` directly). Stale/duplicate/out-of-range revisions are ignored; failed writes keep active settings and set a safe retryable error.
- Server switches: call `take_server_switch(mut s) -> Option<ServerSwitch>` after update and reconnect the runtime to `sw.server` at `sw.generation`; send subsequent backend replies with that generation so stale replies are rejected by `receive`.

Shortcut/focus integration:

- `default_shortcuts()`, `ShortcutRegistry.register`, `resolve_shortcut`, `shortcut_event_from_ui`, `handle_key_event(mut s, ev, platform) -> KeyOutcome` (consumed flag plus effects). `ShortcutEvent` carries `key`, `mods` (`cmd`, `ctrl`, `logo`, `alt`, `shift`), `repeat`, `composing`, and `text_focus`.
- The lead should route window-level key capture through `handle_key_event` (or equivalent `ShortcutRegistry` use) before focused-field editing so Ctrl/Cmd+N/B/K and Escape follow platform chord semantics and IME preedit guards. The lane view also binds Escape/Up/Down/Enter on its own search field and buttons.
- Focus/overlay stack: `FocusState`, `push_overlay`, `pop_top_overlay`, `close_overlay`, `note_focus(mut s, key)`, `take_closed_overlay(mut s)`. Other lanes/lead push overlays (`model-picker`, `memory-inspector`, `settings`, ...) with their focus targets, and report focus changes via `Intent.Activate { owner: .Preferences, control: "focus", value: "<key>" }` so Escape restores focus in order.
- IME preedit guard: report composition state via `Intent.Activate { owner: .Preferences, control: "composing", value: "true"|"false" }` or `set_composing(mut s, bool)`; while composing, shortcuts, Escape and switcher navigation are ignored, and text fields keep composition.

Control key strings accepted by `Intent.Activate { owner: .Preferences, control, value }`:
`focus`, `composing`, `platform` (`windows|linux|mac`), `shortcut-new-chat`, `shortcut-toggle-sidebar`, `shortcut-quick-switcher`, `key-escape`, `settings-open`, `settings-close`, `switcher-query`, `switcher-up`, `switcher-down`, `switcher-select`, `switcher-dismiss`, `switcher-pick` (value = thread id), `theme-toggle`, `theme-light`, `theme-dark`, `text-scale` (value = percent), `appearance-reset`, `server-input`, `server-switch`, `server-reset`, `preferences-retry`, `live-work` (comma list of `pending-turn`, `running-turn`, `stream`, `request`, `comparison`, `write`, `interrupt`, `upload`), `noop`.

## 10.03 · Navigate entirely by keyboard

### Observed behavior

- Central registry binds primary+N/B/K to new chat, sidebar toggle and quick switcher; duplicate accelerators are rejected without mutating the registry; default registry validates with no conflicts.
- Platform chord semantics accept both primary mappings: Windows/Linux canonical `cmd+ctrl` and macOS canonical `cmd+logo` (bare `cmd` accepted for scripted events); extra Alt/Shift/opposite-platform modifiers and wrong-platform combinations never match; letters are ASCII case-insensitive.
- One action per key press: key-repeat shortcut resolution returns consumed-no-action; N/B/K are consumed even while a text field holds focus (not composing); Ctrl+A/Z and plain typed letters are left to the focused editor/field.
- Quick switcher: K opens once and focuses search, further K keeps the same session; case-insensitive title filter preserves order and stable duplicate IDs; selection resets to the first match on query change; Up/Down clamp; Enter selects by exact stable ID, closes, clears query and routes `Intent.SelectThread`, restoring focus; no-results and empty-thread states keep the switcher open and ignore Up/Down/Enter; Escape/Close dismiss without selecting and restore focus; close button Enter dismisses rather than selecting.
- Escape routing closes the topmost overlay first (switcher -> model picker -> memory inspector -> ...), restores the captured focus target with availability checks and composer fallback, then requests exactly one targeted stop for the selected running turn; pending/unbound turns and background turns never receive the stop; repeated Escape never duplicates it.
- IME preedit guard suppresses all global shortcuts, Escape and switcher navigation while `composing`; the view's search/close bindings and the pure key handler both honor the guard.
- View renders switcher overlay at 1024x720, 720x640 and 480x720 in light and dark themes with all keys inside the viewport.

### Tests and evidence

- `tests/preferences/shortcuts_test.blood`: platform mappings, duplicate registry rejection, repeat/composing/editor shortcuts, shortcut actions/new chat background turn, switcher search/arrows/stable ID/focus/draft isolation, no-results/empty list, nested escape priority and single targeted stop, focus fallback/restore, ui modifier adapter.
- `tests/preferences/view_test.blood`: switcher view keys/bounds/compact/dark/empty/no-results, keyboard navigation via focused search field, IME preedit guard through view, click selection, Escape dismissal, close-button Enter, nested settings-over-switcher focus restore.
- Reference adaptation: Rune-only `rune::KeyEvent`/`Ime` harness replaced by Blood's `ShortcutEvent` + `ui.Scene`/`FakeShell`; Blood a11y roles lack `option`/`listbox`/`status`; tested via present keys/bounds, selected text keys, `describe_dialog`/live-polite markers. All 10.03 reference behaviors covered by Blood tests above.

## 10.04 · Persist appearance and server selection

### Observed behavior

- Preferences model: explicit Light/Dark theme; text scale with presets 80/100/120, default 100, min 80, max 120; optional validated saved server; reset appearance resets Light/100 while preserving saved server; reset server restores default and clears saved preference.
- Versioned format `ANVIL-PREFERENCES-V1` with `version\t1`, theme, text_scale, optional escaped server_url; unknown future fields ignored when well-formed; corrupt structure/unsupported version falls back to defaults with safe warning; invalid fields reset individually with safe warnings that never echo raw URLs, credentials or tokens.
- Server URL validation accepts only `http://` loopback hosts `127.0.0.1`, `localhost`, `[::1]` with an explicit 1..65535 port; normalizes trailing slash and localhost case; rejects schemes, remote hosts, credentials, paths/queries/fragments, missing/invalid ports with safe messages (`Invalid server URL` / `Enter a server URL`).
- Startup precedence implemented as CLI `--server` > `ANVIL_SERVER_URL` > saved preference > `http://127.0.0.1:3001`; CLI/env overrides apply without overwriting saved preference (theme changes under override persist only appearance and keep saved server); CLI extraction handles `--server URL` and `--server=URL`.
- Store revisions coalesce pending writes; acks ignore zero/out-of-range/stale/duplicate revisions; failed write keeps active theme/scale/server and exposes safe retryable error; explicit reset forces a save even at baseline (rewrites corrupt file); successful latest ack clears load warning and error.
- Server switch validates before switching, blocks while live work flags are set (pending/running turn, stream, request, comparison, pending write/interrupt, upload), clears server-scoped caches and selection, increments generation, persists saved server off-thread, exposes reconnect request; reset server same with no saved preference. Stale/retired-generation replies (health/models/projects/threads) are rejected without mutation.
- Server-scoped drafts keyed by `server|thread:<id>`/`server|new` preserve A and B drafts independently and never leak across server or thread switches.
- File helpers tested with isolated temp directories: missing file defaults no warning; save/load round trip; atomic write creates parent directories; corrupt/non-UTF-8/oversized (>64 KiB) files fall back safely with warnings.
- View renders appearance/server controls with exact reference key names and visible copy (theme/text scale current, selected option markers, reset controls, server current/saved/input/switch/reset, live-work blocked explanation, safe validation alert, precedence copy) at wide and compact sizes in light and dark themes; controls update state and rebuild view; blocked switch disables mutation; focus opens/restores through dialog + switcher.

### Tests and evidence

- `tests/preferences/preferences_test.blood`: codec/corruption/worker-state, validation, startup precedence/CLI override, store coalescing/acks, failed write/retry, reset/bounds/warning clearing, temp-dir file safety, invalid server rejection, live-work blocking, valid switch/cache clearing/stale replies/draft isolation, reset server.
- `tests/preferences/view_test.blood`: settings view keys/bounds/compact/dark/determinism, control activation/theme/scale/reset/invalid+valid server switch, blocked control presentation/state preservation, focus open/restore.
- Reference adaptation: Rune's dedicated `anvil-preferences` thread maps to lead-dispatched worker save via `take_pending_save`/`BackendMsg` (`preferences.save`), keeping file I/O out of `update`/`view`; `PreferencesStore` implements the reference revision/coalescing/ack semantics tested directly. Blood `ui` has no roles `alert`/`status`/`region`; live-polite markers and keyed text provide equivalent accessible notice paths (disclosed limitation).

## Changed files (all inside the owned lane)

- `apps/desktop-blood/src/preferences/preferences.blood` — model, validation, codec, atomic file helpers, save store, startup precedence.
- `apps/desktop-blood/src/preferences/shortcuts.blood` — central shortcut registry, platform chords, ui adapter, focus/overlay stack, quick-switcher operations.
- `apps/desktop-blood/src/preferences/state.blood` — `State`, `initial`, `update`, `receive`, controls, server scoping, drafts, scenes.
- `apps/desktop-blood/src/preferences/view.blood` — settings/switcher view, controls, `focus_target_id`, `view_preferences_controls`.
- `apps/desktop-blood/tests/preferences/preferences_test.blood` — codec/file/validation/store/state/server tests (11 tests).
- `apps/desktop-blood/tests/preferences/shortcuts_test.blood` — registry/chord/focus/switcher/escape tests (9 tests).
- `apps/desktop-blood/tests/preferences/view_test.blood` — headless Scene view/layout/control/focus/IME tests (6 tests).
- `apps/desktop-blood/reports/preferences/README.md` — this report.

No shared manifests, contracts, entry points, scene registry, scripts, or other lanes were changed.

## Registration / integration calls requested from lead

1. In `anvil.main` dispatch, call `anvil.preferences.update`, `receive`, `view` using the lane state; compose the view where the settings panel/switcher overlay should appear (or use `view_preferences_controls` inside a host `settings-dialog`).
2. Register scenes `settings` (call `scene_settings(false/true)`) and `switcher` (`scene_switcher()`) in the lead scene registry; both are zero-network/zero-persistence deterministic states.
3. Route window key capture through `anvil.preferences.handle_key_event` (or `default_shortcuts` + `resolve_shortcut`) with platform mapping and the aggregated IME composing flag; report focus changes via `Intent.Activate { owner: .Preferences, control: "focus", value }` and composition via `control: "composing"`; push/close other overlay ids (`model-picker`, `memory-inspector`, ...) through `push_overlay`/`close_overlay`/`pop_top_overlay` for Escape order and focus restoration.
4. After `update`/`receive`, poll `take_pending_save(mut s)`; run `save_preferences_file` on a worker thread; send `BackendMsg` with `operation: "preferences.save"`, `owner: .Preferences`, `request_id: revision`, `reply: .Flag(true)` or `.Failed(Fault)` into `receive`. On startup use `load_preferences_file` + `resolve_startup_server` + `from_load` (attach store when file persistence is enabled).
5. After update, poll `take_server_switch(mut s)` and reconnect the runtime at `sw.next`/`sw.generation`; supply `live-work` flags from runtime/chat/services/composer state; report current-server replies with matching `scope.server/generation` (stale replies are rejected in `receive`).
6. No new contract variants or dependencies are required. `ui` and `anvil.contracts` only.

## Verification

- Isolated test run (`./scripts/blood/run.ps1 test tests/preferences`):
  - preflight: `Verified standalone blood-anvil on blood/implementation at 78653be`
  - `Isolation preferences [preferences] test tests/preferences`
  - `ok listed=0 picked=26 executed=26 passed=26 failed=0 skipped=0 refused=0` (exit 0)
  - Snapshot/evidence: `target/blood-check/runs/lane-324ccc232a434575a78e66bfa182e658/` (compiler.log, verification.txt).
- Isolated source check (`./scripts/blood/run.ps1 check src/preferences`):
  - preflight: `Verified standalone blood-anvil on blood/implementation at 51b0c64`
  - `Isolation preferences [preferences] check`
  - `ok: check` (exit 0)
  - Snapshot: `target/blood-check/runs/lane-76daecdf9a184023a3569a08ea7ea40a/`.
- Failures fixed during the lane run:
  1. `load_preferences_file` oversized-file warning: `read_regular_bounded` errored instead of returning bounded bytes; added `lstat` size check before reading so oversized files surface `too large` safely (test `preferences_test.blood:418`).
  2. View focus test after dispatch did not commit pending `Effect.Focus`; test now settles the view after dispatch (`settle_view`) so pending focus is applied (test `view_test.blood:268`).
  3. Switcher query `BUN RELEASE` matches 3 titles including "Bun release retrospective"; test expectation corrected to 3 results and full arrow clamp sequence (test `shortcuts_test.blood:315`).
- Limitations / unverified integration:
  - The lane view tests verify keys, bounds, focus, keyboard wiring, control activation and state changes via headless `ui.Scene`; Blood exposes no external semantic-tree access (private `Scene.a11y`), so screen-reader spoken text/roles were not asserted from this user package. Accessibility markers (`describe_dialog`, `describe_heading`, `describe_radio`, `describe_live_polite`, `describe_pane_title`, disabled marks) are emitted for quality/host replay.
  - Blood's a11y role palette lacks reference roles `region`, `status`, `alert`, `listbox`, `option`; adapted with dialog/heading/radio/live-polite and selected text/flag semantics (disclosed above).
  - Off-thread file writes are performed by the lead-dispatched worker per API revision 2 (`take_pending_save` + `receive` ack); the lane owns revision/coalescing/ack semantics and atomic file helpers, not a spawned OS thread.
  - Full live window pixels, screen-reader session, and integration with services/shell/lead scenes are lead/quality/release responsibilities.
