# Services lane handoff (09.01–09.04)

Lane: `services` on `blood/implementation`, standalone fork
`C:\Users\Umesh Chandra\pet-peeves\blood-anvil`, foundation `499ee8e`
(contract revision 2, plus shared dispatch/navigation revision).

All writes stayed inside `apps/desktop-blood/src/services/`,
`apps/desktop-blood/tests/services/`, `apps/desktop-blood/reports/services/`
and generated scratch under `target/blood-check/runs/services/`. No Git writes,
no shared file edits, no live accounts, credentials, network endpoints, or
persistence. All fixtures and backend responses are synthetic.

Isolation preflight: `Verifies standalone blood-anvil on blood/implementation`
passed before writing. Isolated verification command used from the fork root:

```powershell
./scripts/blood/run.ps1 test tests/services
./scripts/blood/run.ps1 check src/services
```

Final isolated results:

- `./scripts/blood/run.ps1 test tests/services` — snapshot
  `target/blood-check/runs/lane-0ff493206e5d40a0b97d3935da401a6d`:
  `ok listed=0 picked=40 executed=40 passed=40 failed=0 skipped=0 refused=0`.
  (40 tests across `probe.blood`, `mcp_tests.blood`, `copilot_tests.blood`,
  `quota_tests.blood`, `view_tests.blood`; helpers in `support.blood`.)
- `./scripts/blood/run.ps1 check src/services` — snapshot
  `target/blood-check/runs/lane-84a8488ff38b4dc8aae14d7bb57db69e`:
  `ok: check`.
- Stale queued snapshot `lane-331d8b48af11409386e844e67d8839f9` was collected
  before the final repair and failed with `exit=2`, `picked=40`, `executed=5`,
  `passed=5`, `refused=35` from real compiler diagnostics (`append_effects`
  returned a borrowed view, `cancel_effect`/`focus_effect` moved read
  parameters, `take_mcp_pending_load` Option mismatch, scene `fixture_server`
  moved read `tools`). Those were repaired; the 40/40 test run and
  `ok: check` are the current isolated results. Earlier `lane-b67aca...`
  exited 2 with zero tests because an unbound test field
  (`anvil.services.copilot_auth`) refused load; fixed to `s.copilot_auth`.
  The first current run (`lane-1ecfde9b...`) executed 40, passed 38, failed 2
  on stale test expectations (confirmed server object passed to effective
  value check; reconnect now dispatches fresh pending quota in the same
  effect batch), both repaired before the final 40/40 replay.

### Files changed (lane-only)

- `apps/desktop-blood/src/services/types.blood`
- `apps/desktop-blood/src/services/api.blood`
- `apps/desktop-blood/src/services/mcp.blood`
- `apps/desktop-blood/src/services/copilot.blood`
- `apps/desktop-blood/src/services/quota.blood`
- `apps/desktop-blood/src/services/view.blood`
- `apps/desktop-blood/src/services/scenes.blood`
- `apps/desktop-blood/tests/services/{support,probe,mcp_tests,copilot_tests,quota_tests,view_tests}.blood`
- `apps/desktop-blood/reports/services/README.md`
- Generated scratch only under `target/blood-check/runs/services/` (ignored).

### Unresolved integration requests / limitations

- `Operation.Models` include-quota distinction: this lane relies on
  `RequestKey.entity == "quota"` (`operation == "models"`) for 09.04 and
  `"catalog"` for the shell startup catalog; transport adapter must honor it or
  the lead must add a dedicated operation variant by contract revision.
- Shell must bind `refresh_catalog` activation (owner `.Shell`) from
  authorized/confirmed-disconnect events and preserve selected model/selection
  sequence.
- Host must handle `open_url` activation (owner `.Host`) only from the
  explicit, validated GitHub verification button; never auto-open.
- Shell topbar trigger keys must match exported `mcp-settings-trigger`,
  `copilot-trigger`, and `settings-trigger` for `Effect.Focus` restoration.
- Lead must register `mcp`, `mcp-settings`, `copilot`, and `quota` scenes via
  `anvil.services.apply_scene(name)` (or `scene_mcp`, `scene_mcp_settings`,
  `scene_copilot`, `scene_quota`) and ensure host tree exposes the lane keys.
- Blood `pkg/ui` 0.0.25 view model has no separate node description string;
  controls expose visible text, selection marks/radios/ranges, `describe`
  values, and `describe_click_label` (`Selected.` prefixes on selected trust
  controls). Reference parity for exact description strings is therefore
  represented through accessible labels/values and explicit visible text.
- Native meter bar uses fixed 220pt track plus proportional fill node (no
  percentage sizing in 0.0.25); values/limits/resets are also exposed as text
  and range semantics, not color alone.
- Full lead review/integration replay is still required; worker isolated green
  is provisional per contract.

## Public surface and registration

`src/services/` implements `anvil.services`:

- `initial() -> State`
- `update(mut s: State, intent: anvil.contracts.Intent, frame: FrameContext) -> Vec<Effect>`
- `receive(mut s: State, msg: BackendMsg, frame: FrameContext) -> Vec<Effect>`
- `view(s: State, frame: FrameContext, mut v: ui.View<Intent>)`

Additional projections/examples exported for the lead and tests include
`mcp_request_in_flight`, `mcp_load_in_flight`, `mcp_update_in_flight`,
`mcp_reload_in_flight`, `mcp_server_saving`, `mcp_server_field_pending`,
`mcp_server_effective_enabled`, `mcp_server_effective_trust`,
`mcp_server_update_error`, `mcp_summary_text`, `mcp_loading_text`,
`mcp_server_key`/tool/toggle/trust/controls/pending/error key helpers,
`copilot_auth_loading`, `copilot_start_in_flight`,
`copilot_disconnect_in_flight`, `copilot_poll_in_flight`, `copilot_connected`,
`copilot_account_label`, `copilot_provider_error`, `copilot_next_deadline`,
`copilot_state_text`, `copilot_poll_status_text`, `valid_external_url`,
`redact_copilot_secret`, `quota_request_in_flight`, `quota_status_text`,
`quota_unavailable_copy`, `percent_display`, `quota_limit_label`,
`format_reset_time`, `quota_meter_*` key/format helpers,
`quota_display_provider`, and scene constructors `scene_mcp`,
`scene_mcp_settings`, `scene_copilot`, `scene_quota`, `apply_scene(name)`
(`mcp`, `mcp-settings`, `copilot`, `quota`).

Registration instructions for the lead:

1. Compose `anvil.services.State` in the application state, route
   `Intent.Activate { owner: .Services, .. }` to `anvil.services.update`, route
   `BackendMsg { owner: .Services, .. }` to `anvil.services.receive`, and call
   `anvil.services.view` for the services surface.
2. View controls emit these stable lane-owned controls:
   `open_mcp`, `open_mcp_settings`, `mcp_reload`, `mcp_close`,
   `mcp_toggle_enabled`, `mcp_trust_ask`, `mcp_trust_auto`,
   `open_copilot`, `copilot_close`, `copilot_retry`, `copilot_start`,
   `copilot_disconnect`, `copilot_open_github`, `open_settings`,
   `open_quota`, `quota_close`, `quota_refresh`.
   Server names are passed in `value`; shortcut/topbar triggers should emit
   `open_mcp`/`open_copilot`/`open_settings` with `owner: .Services`.
3. Exported focus-return keys are `mcp-settings-trigger`,
   `copilot-trigger`, `settings-trigger`; shell topbar triggers should use the
   same keys so `Effect.Focus(key)` restores focus after Close/Escape.
4. `Operation.Models` currently carries no `include_quota` bit. This lane uses
   `Command.key.entity == "quota"` and `key.operation == "models"` for
   `GET /api/models` (include quota, 09.04), vs `entity == "catalog"` for the
   quota-free startup catalog. Request the lead/transport adapter honor this
   convention (or add a dedicated operation in a contract revision).
5. Copilot authorization and confirmed disconnect emit
   `Effect.Route(Intent.Activate { owner: .Shell, control: "refresh_catalog",
   value: "copilot_authorized" | "copilot_disconnected" })`. Request shell bind
   `refresh_catalog` to its existing catalog refresh while preserving the
   selected model and selection sequence.
6. The explicit GitHub device-activation button emits
   `Effect.Route(Intent.Activate { owner: .Host, control: "open_url",
   value: <validated https verification URI> })`. Never auto-open a browser.
7. Register the four deterministic scenes (`mcp`, `mcp-settings`, `copilot`,
   `quota`) with `anvil.services.apply_scene(name)`; scene states have open
   dialogs, synthetic servers/quota/flow and issue zero effects, network or
   disk calls. Closed dialogs render no nodes and leave no overlay.

## 09.01 — List and reload MCP servers

Observed behavior:

- Opening the MCP dialog on demand dispatches `Operation.Servers`
  (`GET /api/mcp/servers`) exactly once; no list/reload or PATCH happens before
  open, during render, or at startup.
- Reload dispatches `Operation.Reload` (`POST /api/mcp/reload`) only when open
  and no list/reload/update is in flight; duplicate clicks and direct helpers
  are dropped while in flight.
- Success replaces the entire list from the response. Failure keeps the last
  usable list, sets `mcp_phase = Failed` and an actionable error
  (`Could not load MCP servers: …` / `Could not reload MCP servers: …`);
  reload recovers. Initial failure shows "Not loaded" and no empty state.
- Close cancels outstanding requests, clears pending updates/errors, sets
  loading state to Idle, emits `Effect.Cancel` for in-flight keys and
  `Effect.Focus("mcp-settings-trigger")`; late list/reload replies after close
  or reopen are ignored. Reopen fetches fresh server truth.
- View displays transport (stdio/http), enabled/disabled, connected / error /
  disconnected, trust ask/auto, tool count, tool names, server errors, config
  help (`~/.anvil/mcp.json`, `ANVIL_MCP_CONFIG`), empty state, loading/error
  text, and keyboard Escape close. Closed dialog renders nothing.
- Tests: `tests/services/mcp_tests.blood` and scene/view tests cover none
  configured, disabled, disconnected, connected, error server, failed initial
  list, failed reload retaining list, stale list/reload ignored, duplicate
  reload prevention, keyboard close/focus return effects, and unrelated chat
  approval replies not touching MCP state.

Failing input + regression: stale gated list reply arriving after
close/reopen (`09.01 stale list and reload replies are ignored after close and
reopen`); failed reload retaining list (`09.01 lists and reloads MCP servers
on demand and retains views across failure`).

Expected vs actual UI: semantic keys and text follow the reference names
(`mcp-settings-*`, server/tool keys); Blood `pkg/ui` 0.0.25 lacks separate
description strings on nodes, so status is carried by visible text/badges,
`View.describe`, radio/switch/range roles, and `describe_click_label` rather
than a dedicated `description` field.

Evidence: inline synthetic fixtures in tests; deterministic `mcp` scene.

## 09.02 — Change server availability and trust

Observed behavior:

- Explicit enable/disable and Ask/Auto controls each dispatch a single-field
  `Operation.UpdateServer(UpdateMcpServerRequest)`:
  `{enabled: Some(bool)}` with `trust: None` or `{trust: Some(ask|auto)}` with
  `enabled: None`; the exact server name (including spaces, slash, non-ASCII,
  `?`, `#`, `%`) is `Command.key.entity` for transport percent-encoding.
  Opening, reloading and rendering never mutate trust or enabled state.
- Optimistic effective values include pending/queued edits; selecting the
  already-confirmed value is a no-op. Per-server at most one PATCH is in
  flight; same-server newer edits queue latest per field and dispatch after
  the reply (same-field re-edit kept as latest value). Different servers can
  update concurrently.
- Replies apply returned server lists using a per-server order watermark, so
  an older delayed full-list response applies its own server change without
  clobbering a newer confirmed edit for another server.
- Failure rolls back effective value to confirmed state, shows scoped error
  `Could not update MCP server <name>: <message>` on that server only, leaves
  other servers intact, and clears only on a later success. Double activation
  and direct repeat calls are deduplicated.
- Close/reconnect discard pending/queued updates/errors and cancel keys; late
  replies are ignored; open dialog reloads fresh truth after reconnect.
- Tests: `09.02 toggle and trust send single-field PATCH for encoded server
  names`, `rejected update rolls back and reports scoped error`, `duplicate
  activation while pending deduplicates`, `out-of-order replies preserve newer
  edit and apply own server change`, `same-server edits queue latest intent
  and dispatch after reply`, `same-field reedit while in flight delivers latest
  value`, `close discards pending update and reopens reads server truth`,
  `reconnect clears pending update and reloads open dialog`, `unrelated chat
  operation and approval reply leave MCP untouched`, `keys sanitize names and
  scenes are deterministic`.

Failing input + regression: encoded name `team docs/é?#%v1`; rejected disable
`server refused disable`; out-of-order older list reply; same-field re-edit
while pending; reconnect with gated PATCH.

Expected vs actual UI: explicit `Enable`/`Disable`, `Ask`, `Auto`, `Saving…`,
per-server error and trust explanation copy exist. Selected trust buttons use
`✓`, radio/selected state, and click labels beginning `Selected.`; no separate
node description property exists in Blood 0.0.25.

Evidence: deterministic `mcp-settings` scene with pending trust update and
scoped rollback error; synthetic tests.

## 09.03 — Connect and disconnect GitHub Copilot

Observed behavior:

- Opening fetches provider auth on demand (`Operation.Providers`); explicit
  start dispatches `Operation.DeviceStart`; polling dispatches
  `Operation.DevicePoll(DevicePollRequest{deviceCode})` only when the injected
  `FrameContext.now_seconds`/`Intent.Tick` reaches the scheduled deadline and
  never before the interval. Only one poll in flight; duplicate starts,
  disconnects and polls are dropped.
- Start displays `userCode`, `verificationUri`, interval and expiry; first
  poll at start time + interval; `Pending` schedules now + interval;
  `SlowDown` adds 5 seconds and reschedules now + new interval; both emit
  `Effect.WakeAt(min(next_poll, expires))`; no wake/deadline exists once the
  flow reaches a terminal state.
- Local expiry at or after `expiresAt` is terminal even with a poll in flight:
  cancels the pending poll key, clears flow, sets error
  `The device code expired — request a new code.`, and ignores late replies.
  Waiting timeout sends no poll. Server `Denied`/`Expired` are terminal with
  specific errors and no refresh or further polls.
- `Authorized` clears flow, records connected/account state, marks open usage
  stale if present, refreshes auth (`Operation.Providers`), routes shell
  catalog refresh, and stops polling; no stale reply can connect after close
  or reconnect.
- Disconnect waits for server confirmation (`Operation.Disconnect`); success
  clears account/connection, refreshes auth, routes catalog refresh and marks
  quota stale; failure keeps connected truth and shows
  `Could not disconnect GitHub Copilot: …`; retry works. Confirmed false flag
  reports non-confirmation.
- Device code is a credential: never rendered, never in error text (poll
  failures replace occurrences with `[redacted]`), cleared on close/reconnect,
  and `State`/`CopilotFlow` do not derive `Show`/Debug. No persistence/disk
  calls exist. Opening a browser is only an explicit `copilot_open_github`
  control that validates an http(s) URI and emits `open_url` for Host; never
  automatic.
- Tests: `copilot_tests.blood` covers pending/schedule/no-early-poll,
  slow_down, authorized refresh + catalog route + no polling after terminal,
  denied, server expired, local timeout with gated late reply, waiting timeout
  with no poll, close cancels/clears/ignores stale replies, close discards
  late auth/start/disconnect replies, poll failure redaction + new code,
  disconnect confirmation/refresh/catalog/failure retry, reconnect invalidates
  flow and reloads auth, explicit validated open-GitHub, deterministic scene
  and secret absence.

Failing input + regression: gated poll reply after local expiry; late
authorized poll after close; poll failure containing device code string; failed
disconnect; reconnect with in-flight poll.

Expected vs actual UI: dialog/flow/status/error/copy keys follow reference
names (`copilot-dialog`, `copilot-*`); no device code in rendered text,
accessibility labels or state helpers; no auto browser effect.

Evidence: deterministic `copilot` scene with placeholder device code
`fixture-device-code-sentinel` not rendered; synthetic tests.

## 09.04 — Show provider usage and resets

Observed behavior:

- Opening settings on demand dispatches `Operation.Models` with
  `key.entity == "quota"` exactly once (no background/polling loop); startup
  is untouched. Close clears quota/pending/stale/error and focuses
  `settings-trigger`. Reopen fetches fresh usage.
- Reply catalog only reads its `quota` field into lane state and does not
  mutate or replace any model catalog/default/selected model state (owned by
  shell); missing/null quota is preserved as `None` with explicit unavailable
  copy and zero invented meters. Ready/unavailable/loading/failed status texts
  match reference.
- Rolling/weekly/monthly meters show clamped rounded numeric `% used`, textual
  `Rate limited`, `Near limit`, `Limit reached` indications (not color-only),
  proportional bar fill width, and validated RFC 3339 reset text
  (`Resets YYYY-MM-DD HH:MM UTC[±HH:MM]`) or `Reset time unavailable` for
  empty/garbage/invalid calendar/offset cases.
- Explicit Refresh usage dispatches one request, guards duplicate clicks/calls
  while in flight, replaces quota on success, retains last confirmed quota and
  meters on failure with scoped error and
  `Refresh failed; showing last confirmed usage.`; initial failure shows
  unavailable with zero meters.
- Provider connection change callback `note_provider_change` marks open usage
  stale once without issuing any request or wake; explicit refresh clears
  stale. Close/reconnect cancel pending quota and ignore stale/old-generation
  replies; reconnect reloads open dialog fresh. Quota refresh leaves MCP state
  untouched.
- Tests: `quota_tests.blood` covers null/unavailable, 0/100/near-limit/
  clamping/rate-limited/meter accessibility text, valid+invalid reset times,
  refresh failure retaining last confirmed and no invented meters, explicit
  refresh success/replacement, stale close/reopen replies, stale marking
  without polling, reconnect invalidation/reload, cross-feature state
  isolation, and deterministic `quota` scene rendering.

Failing input + regression: `quota` timeout/error cases in
`09.04 refresh failure retains last confirmed quota and never invents meters`;
invalid times (`not-a-timestamp`, `2026-13-40T25:61:61Z`, `2026-02-29…`).

Expected vs actual UI: `settings-dialog`, `settings-usage-*` and meter keys
match reference; native bar uses fixed 220pt track with proportional fill node
because Blood 0.0.25 has no percentage-width box; no color-only limit signal.

Evidence: deterministic `quota` scene (0%, 100% rate-limited, 93% near limit)
and synthetic tests.
