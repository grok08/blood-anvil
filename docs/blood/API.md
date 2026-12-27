# Blood Anvil API and integration contract — revision 1

Frozen by the lead after the baseline proof recorded in
[reports/lead/baseline.md](../../apps/desktop-blood/reports/lead/baseline.md).
Lead commit: the `lead: freeze Blood contracts and verify baseline` commit on
`blood/implementation`. Starting SHA: `30a4d0df04405f0698093c582cf9c6ab5691c2bc`.
Any change to this file, `apps/desktop-blood/src/contracts/`, the package root,
lockfiles, the application entry, the effect dispatcher, the scene registry,
cross-lane tests or `scripts/blood/` requires a contract revision recorded by
the lead in `docs/blood/STATUS.md` before workers consume it.

## Toolchain and commands

- Blood 0.0.25 (`#02fef4fd`) Windows x64, SHA-256
  `5a1b0c39c73243f5371d05e60f9f9880255f1d8e3b5069a86c4c77f4bf81b914`.
- LLVM/Clang/LLD 21.1.8 Windows x64, SHA-256
  `7a5386c26497db1691f320121e5b113364dd0274b98e55f15f4dbc00c0450113`.
- Visual Studio Build Tools 2022 (`Launch-VsDevShell.ps1 -Arch amd64
  -HostArch amd64 -SkipAutomaticLocation`), Windows SDK 10.0.26100.0. Native
  tests and builds need the developer environment; the run script loads it.
- Local tools live under ignored `target/blood-check/{bin,llvm}`. No
  system-wide install and no Rust/Cargo dependency.
- `apps/desktop-blood/package.lock` pins 15 dependencies to Blood tag
  `v0.0.25` / commit `427981f4d5a53da52eaa1f70b75170bd23c2de46`. Do not edit it
  by hand; request a lead `blood pkg lock --offline` run through `run.ps1`.

Every Blood invocation goes through the lead's serialized build slot:

```powershell
./scripts/blood/run.ps1 check
./scripts/blood/run.ps1 test tests/<lane>            # lane tests
./scripts/blood/run.ps1 test tests/<lane>/<file>.blood
./scripts/blood/run.ps1 build -o "..\..\target\blood-check\anvil-blood.exe"
./scripts/blood/run.ps1 pkg lock --offline
./scripts/blood/verify.ps1                            # full gate (lead)
```

Never run `blood` directly in parallel with another compiler invocation; the
script serializes with the `BloodAnvilBuildSlot` mutex, loads the developer
environment and prepends the pinned tools. `blood test` exits `2` when no test
matches, `1` on failure/refusal, `0` on success. `tests/lead` is the lead's
baseline suite. Nonzero executed counts are required in every report.

## Package layout and ownership

Package root: `apps/desktop-blood` (name `anvil-blood`, entry
`anvil.main.main`). Blood discovers every `.blood` file under the package root
recursively unless a nested directory has its own `package.blood`. Test files
under `tests/<lane>/` are discovered and selected by path. Tests execute with
the package root as the working directory, so fixtures are addressed as
`fixtures/<lane>/<name>` and may use read-only reference fixtures under
`../desktop/crates/anvil-client/tests/fixtures/...` with
`provide { std.sys.Host }` and `std.sys.Fs.read_text`.

| Path | Owner | Contents |
|---|---|---|
| `package.blood`, `package.lock` | lead | package root, dependencies, entry, lockfile |
| `src/contracts/` (`namespace anvil.contracts`) | lead | wire data model, requests, envelopes, events, scopes, effects-to-be, faults |
| `src/kernel/` (`namespace anvil.main`) | lead | application entry, effect dispatcher, scene registry, cross-lane composition |
| `src/host/` (`namespace anvil.host`) | host lane | native window, lifecycle, input, palette, fonts, scenes/capture, CLI flags |
| `src/schema/` (`namespace anvil.schema`) | schema lane | JSON codecs against `anvil.contracts` |
| `src/transport/` (`namespace anvil.transport`) | transport lane | SSE framing, HTTP client, requests, streams, attachments |
| `src/runtime/` (`namespace anvil.runtime`) | runtime lane | clock, mailbox/workers, scheduler, turn reducer, app state/poll |
| `src/<lane>/` (B–D) | lane | feature surface per `LANES.md` |
| `tests/<lane>/` | lane | tests; sibling `*_tests.blood` alongside implementation also allowed |
| `fixtures/<lane>/` | lane | synthetic fixtures; original Rust fixtures stay immutable and read-only |
| `reports/<lane>/` | lane | committed small reports and sanitized evidence |
| `target/blood-check/runs/<run>/<lane>/` | lane | generated captures and scratch evidence (ignored) |

Rules: one writer per lane; the lead alone writes Git history, shared
contracts, the package root/lockfile, the application entry, the effect
dispatcher, the scene registry, cross-lane tests, scripts and the status
ledger. If a lane needs a shared type, function or dependency, send the lead a
minimal typed change request and keep building pure tests meanwhile. Workers do
not commit, stash, reset, clean, create worktrees or touch sibling checkouts.
Run `./scripts/blood/preflight.ps1` from the fork root before writing.

Handoff report format: `apps/desktop-blood/reports/<lane>/README.md`, one
section per behavioral ID containing: observed behavior; tests run with exact
commands and counts; failing input plus regression test; expected versus
actual UI; evidence paths; unresolved integration calls. A worker's isolated
green is provisional until the lead replays it.

## Conventions and units

- Blood field names are `snake_case`; codecs map every field to the exact
  wire `camelCase` spelling. Tagged events use the exact slash tags from
  `packages/protocol/src/events.ts`. Snapshot items use `kind`/`content`;
  streamed items use `itemKind`/`deltas` (codec concern).
- IDs stay opaque `str` values. Counters (`generation`, `request_id`, stream
  `seq`) are `u64`, start at 1 and never decrease. A server change increments
  generation and retires all previous work, drafts and cached selections.
- Clocks and deadlines: runtime clock values are monotonic seconds (`f64`);
  scheduler defaults are `max_prose_buffer_chars = 20_000`,
  `chars_per_frame = 22`, `frame_duration_secs = 0.01667`,
  `tool_batch_secs = 0.050`, `max_drain_frames = 8`. UI `cmds.after` takes
  `std.time.Duration`; host code converts between milliseconds and seconds at
  the host boundary only. No periodic idle timer, ever.
- Errors cross lanes as `anvil.contracts.Fault`: `kind` (InvalidRequest, Http,
  Transport, Protocol, Schema, Truncated, Cancelled, Superseded, Filesystem,
  Unavailable, Runtime), human `message`, optional `http_status`, optional
  `schema_path`. Faults never include response bodies with secrets, prompts,
  credentials or tokens. Zod-style absence vs null is explicit in request
  models (`ParentTurnId`, `NullableId`, `NullableText`).
- Test doubles live only in tests or deterministic scenes. No production code
  may reach a placeholder, mock success path or silent fallback. Unhandled
  effect variants must fail tests.

## Shared data model (`anvil.contracts`)

- `src/contracts/wire.blood`: enums for roles/stages/kinds/buckets/route/
  flags/model catalog/status codes; `RouteDecision`, `ExperimentFlags`,
  `PartialExperimentFlags`, `ModelSelection`, `ModelCapabilities`,
  `ModelCalibration`, `ModelProfile`, `SkillSummary`, `ProviderUsageMeter`,
  `ProviderQuotaSummary`, `ModelCatalog`, `Health`, `SourceRecord`,
  `AttemptRecord`, `TokenUsage`, `TurnError`, `MemoryCitation`, and the
  `TurnEvent` union (all 16 known tags plus `Unknown { tag, raw }`).
- `src/contracts/api.blood`: memory/profile/project/fact/feedback types;
  `AttachmentRecord`, `ThreadSummary`, `TurnItemContent`, `TurnItemRecord`,
  `TurnRecord`, `ThreadSnapshot`; provider auth and device-flow types;
  `McpServerStatus`; all request structs; response envelopes
  (`ProjectsResponse`, `ProjectResponse`, `ThreadsResponse`,
  `ThreadResponse`, `DeletedResponse`, `InterruptResponse`,
  `ApprovalResolvedResponse`, `ProfileResponse`, `FactResponse`,
  `FeedbackResponse`, `AttachmentResponse`, `ServersResponse`,
  `ProvidersResponse`, `DevicePollResponse`); chart artifact types.
- `src/contracts/effect.blood`: `Scope`, `RequestKey`, `FaultKind`, `Fault`,
  `Fault.is_definite_rejection`, `default_server_url()` (`http://127.0.0.1:3001`),
  `SERVER_ENV_VAR` (`ANVIL_SERVER_URL`), attachment limits (10 per turn,
  20 MiB per file).

## Schema lane API (`anvil.schema`)

Codecs parse with `std.json.Cursor`/validators as needed, enforce
`z.string().min(1)`, enum spellings, numeric bounds, `.max(10)` attachments,
trimmed length limits and route constraints (`searchQueries <= 4`, nonempty
entries), accept unknown extra object keys, and report `CodecError { path,
message }`. Decoders named below return unwrapped domain values or the named
response type; XML/JSON escaping follows RFC 8259. Required public functions
(exact names; additional helpers are welcome):

```
pub struct CodecError { pub path: str, pub message: str }

// turn events
pub fn decode_turn_event(text: str) -> anvil.contracts.TurnEvent fails { CodecError }
    // known tag + invalid payload fails; unknown string tag => TurnEvent.Unknown with raw JSON preserved

// health, catalog, errors
pub fn decode_health(text: str) -> Health fails { CodecError }
pub fn decode_catalog(text: str) -> ModelCatalog fails { CodecError }
pub fn decode_error_body(text: str) -> ErrorBody fails { CodecError }

// projects
pub fn decode_projects(text: str) -> Vec<Project> fails { CodecError }        // { projects: [...] }
pub fn decode_project(text: str) -> Project fails { CodecError }              // { project: {...} }
pub fn decode_deleted(text: str) -> bool fails { CodecError }                 // { deleted: true }
pub fn encode_create_project(request: CreateProjectRequest) -> str
pub fn encode_update_project(request: UpdateProjectRequest) -> str

// threads and snapshots
pub fn decode_threads(text: str) -> Vec<ThreadSummary> fails { CodecError }   // { threads: [...] }
pub fn decode_thread_summary(text: str) -> ThreadSummary fails { CodecError } // { thread: {...} }
pub fn decode_thread_snapshot(text: str) -> ThreadSnapshot fails { CodecError } // bare snapshot
pub fn encode_create_thread(request: CreateThreadRequest) -> str
pub fn encode_update_thread(request: UpdateThreadRequest) -> str
pub fn encode_update_thread_memory_mode(request: UpdateThreadMemoryModeRequest) -> str
pub fn encode_fork_thread(request: ForkThreadRequest) -> str
pub fn encode_revert_thread(request: RevertThreadRequest) -> str

// turn control
pub fn encode_start_turn(request: StartTurnRequest) -> str
pub fn encode_steer_turn(request: SteerTurnRequest) -> str
pub fn encode_interrupt_turn(request: InterruptTurnRequest) -> str
pub fn decode_interrupted(text: str) -> bool fails { CodecError }             // { interrupted: bool }
pub fn encode_resolve_tool_approval(request: ResolveToolApprovalRequest) -> str
pub fn decode_resolved(text: str) -> bool fails { CodecError }                // { resolved: bool }

// attachments, memory, mcp, providers, charts
pub fn decode_attachment(text: str) -> AttachmentRecord fails { CodecError }  // { attachment: {...} }
pub fn decode_memory_snapshot(text: str) -> MemoryInspectorSnapshot fails { CodecError }
pub fn decode_memory_proposal(text: str) -> MemoryProposal fails { CodecError }
pub fn decode_profile(text: str) -> UserProfile fails { CodecError }          // { profile: {...} }
pub fn decode_fact(text: str) -> TemporalFact fails { CodecError }            // { fact: {...} }
pub fn decode_feedback(text: str) -> MemoryFeedback fails { CodecError }      // { feedback: {...} }
pub fn decode_servers(text: str) -> Vec<McpServerStatus> fails { CodecError } // { servers: [...] }
pub fn decode_providers(text: str) -> Vec<ProviderAuthStatus> fails { CodecError } // { providers: [...] }
pub fn decode_device_start(text: str) -> CopilotDeviceFlowStart fails { CodecError }
pub fn decode_device_poll(text: str) -> CopilotDeviceFlowPoll fails { CodecError }
pub fn encode_device_poll(request: DevicePollRequest) -> str
pub fn encode_update_user_profile(request: UpdateUserProfileRequest) -> str
pub fn encode_create_temporal_fact(request: CreateTemporalFactRequest) -> str
pub fn encode_update_temporal_fact(request: UpdateTemporalFactRequest) -> str
pub fn encode_create_memory_feedback(request: CreateMemoryFeedbackRequest) -> str
pub fn encode_update_mcp_server(request: UpdateMcpServerRequest) -> str
pub fn decode_chart_spec(text: str) -> ChartArtifactSpec fails { CodecError }
```

Schema tests must consume the original fixtures read-only and add Blood
fixtures under `fixtures/schema/`. Coverage: all 16 event success fixtures,
unknown and invalid event fixtures, snapshot success/invalid fixtures, plus
every fixture collection the Bun validator checks. A Bun validator script
lives under `tests/schema/` (or reuses the original validator for coverage)
and must fail when an upstream event tag lacks a Blood success fixture. Chart
normalization/CSV parity is an artifact-lane concern; schema only decodes.

## Transport lane API (`anvil.transport`)

Endpoint inputs: `Client.new(base_url)` accepts only `http://` loopback hosts
(`127.0.0.1`, `localhost`, `[::1]`) with an explicit port; trailing slash is
normalized away; any other scheme, host, credential, path or query fails with
`Fault { kind: .InvalidRequest }`. Responses are bounded (default 8 MiB; 20 MiB
+ headers for attachment download); error bodies are read bounded and parsed
via `decode_error_body` when possible, otherwise surfaced as HTTP status.
Non-2xx maps to `Fault { kind: .Http, http_status: Some(status) }`; transport
failures map to `.Transport`; decode failures to `.Schema`; non-JSON error
bodies remain HTTP failures. Redirects to non-loopback targets are rejected.

```
pub struct Client
pub fn Client.new(base_url: str) -> Client fails { Fault }
pub fn Client.base_url(c: Client) -> str

pub fn Client.health(c: Client) -> Health fails { Fault }
pub fn Client.catalog(c: Client, include_quota: bool) -> ModelCatalog fails { Fault }
pub fn Client.list_projects(c: Client) -> Vec<Project> fails { Fault }
pub fn Client.create_project(c: Client, request: CreateProjectRequest) -> Project fails { Fault }
pub fn Client.update_project(c: Client, project_id: str, request: UpdateProjectRequest) -> Project fails { Fault }
pub fn Client.delete_project(c: Client, project_id: str) fails { Fault }
pub fn Client.list_threads(c: Client) -> Vec<ThreadSummary> fails { Fault }
pub fn Client.get_thread_snapshot(c: Client, thread_id: str) -> ThreadSnapshot fails { Fault }
pub fn Client.create_thread(c: Client, request: CreateThreadRequest) -> ThreadSummary fails { Fault }
pub fn Client.update_thread(c: Client, thread_id: str, request: UpdateThreadRequest) -> ThreadSummary fails { Fault }
pub fn Client.update_thread_memory_mode(c: Client, thread_id: str, mode: ThreadMemoryMode) -> ThreadSummary fails { Fault }
pub fn Client.delete_thread(c: Client, thread_id: str) fails { Fault }
pub fn Client.revert_thread(c: Client, thread_id: str, request: RevertThreadRequest) -> ThreadSnapshot fails { Fault }
pub fn Client.fork_thread(c: Client, thread_id: str, request: ForkThreadRequest) -> ThreadSnapshot fails { Fault }

pub fn Client.open_turn(c: Client, thread_id: str, request: StartTurnRequest) -> TurnStream fails { Fault }
pub fn Client.open_steer(c: Client, thread_id: str, request: SteerTurnRequest) -> TurnStream fails { Fault }
    // success only after 2xx headers with Content-Type: text/event-stream;
    // refusals (e.g. 409) return Fault.Http and leave the caller's current reader alone
pub fn Client.interrupt_turn(c: Client, thread_id: str, request: InterruptTurnRequest) -> bool fails { Fault }
pub fn Client.resolve_tool_approval(c: Client, thread_id: str, approval_id: str, request: ResolveToolApprovalRequest) -> bool fails { Fault }

pub fn Client.upload_attachment(c: Client, thread_id: Option<str>, filename: str, mime_type: str, data: [u8]) -> AttachmentRecord fails { Fault }
pub struct DownloadedAttachment { pub content_type: str, pub data: Vec<u8>, pub filename: Option<str> }
pub fn Client.download_attachment(c: Client, attachment_id: str) -> DownloadedAttachment fails { Fault }
pub fn Client.delete_attachment(c: Client, attachment_id: str) fails { Fault }

pub struct TurnStream
pub fn TurnStream.next(mut s: TurnStream) -> Option<TurnEvent> fails { Fault }
    // Ordered decoded events; unknown tags surface via TurnEvent.Unknown.
    // None only after terminal completion. EOF without terminal => Fault.Truncated.
    // Malformed known event or invalid JSON => Fault.Schema at that record.
pub fn TurnStream.close(mut s: TurnStream)   // idempotent; cancels/unblocks the reader

pub struct SseParser
pub fn SseParser.new() -> SseParser
pub fn SseParser.feed(mut p: SseParser, chunk: [u8]) -> Vec<TurnEvent> fails { Fault }
pub fn SseParser.finish(mut p: SseParser) -> Vec<TurnEvent> fails { Fault }
pub fn SseParser.terminal_seen(p: SseParser) -> bool
    // Pure framing over arbitrary byte chunks: LF/CRLF/mixed, multi-line data,
    // comments/heartbeats skipped, final unterminated block flushed at finish,
    // UTF-8 scalars split across chunks reassembled before decoding.
```

Attachment upload is a hand-built multipart body with a `file` part (original
bytes, filename, MIME type) and an optional trimmed `threadId` part (omitted
when `None`). Uploads enforce 20 MiB per file; turn requests enforce 10
attachment IDs. The transport tests stand up an isolated loopback test server
(with chunked SSE, delayed packets, 409, non-JSON errors, connection refusal
and concurrent control while a stream is open); no production provider or
paid call is ever used. Multipart/boundary details live in the transport
report.

## Runtime lane API (`anvil.runtime`)

Owns behavioral IDs 02.01, 03.02, 03.03. The runtime never imports host or UI
and never performs network I/O directly:

- Clock: injected `f64` seconds; `FakeClock` for tests and deterministic scenes
  with explicit `advance(secs)`.
- Startup resolution (`resolve_startup`) implements CLI `--server` >
  `ANVIL_SERVER_URL` > saved preference > `http://127.0.0.1:3001`, strips
  trailing canonical slashes, rejects malformed or non-loopback URLs with
  `Fault.InvalidRequest`, and preserves unknown scene/UI flags for the host.
- `Command` (UI -> worker) carries `generation` and `request_id` for every
  operation listed in the transport API, plus start/steer/interrupt/approval
  and attachment operations.
- `BackendMsg` (worker/reader -> UI) carries `generation`, `request_id` and a
  payload: request reply or failure `Fault`, stream packet `{ thread_id, seq,
  event: TurnEvent }`, or stream closed `{ thread_id, error }`. Streams carry
  the thread ID and monotonic sequence so a background reader can never write
  into another thread's state. Stale generations, stale request IDs, retired
  reader sequences and dropped receivers are rejected without mutation.
- Bounded buffers: command queue 64, inbox 1024 messages, 8 concurrent
  command workers, at most 64 messages drained per poll with the 65th left for
  the next poll. Blocked workers and readers release on shutdown; no idle
  work, no constant polling and no lock held across I/O or rendering.
- Scheduler (`StreamScheduler`): ports `apps/web/src/stream/scheduler.ts`
  exactly — bounded prose queue (20,000 UTF-16 units, excess released
  immediately without splitting a Unicode scalar), frame pacing ≈22 units per
  16.67 ms with elapsed-frame scaling clamped to [0.5, 6] frames, reasoning
  released immediately, tool output batched per item every 50 ms even without
  prose, `replace` discards buffered text for that item only, hidden state
  flushes, completion drains prose within 8 frames, terminal flush resolves
  the completion barrier once, and no deadline is exposed when queues are
  empty. The web clock and options are injected.
- Turn reducer (`TurnState`): maps every `TurnEvent` into per-thread live
  state keyed by stream sequence and server turn; items/summaries/sources/
  approvals/artifacts indexed by wire IDs; retains stage, route, usage,
  attempts and follow-ups; one live turn per thread; late/obsolete packets and
  replaced text cannot resurrect discarded drafts; completion applies exactly
  once after scheduler drain; pending approvals are tracked even when their
  thread is hidden.
- App state (`AppState`): connection generation, selected server/scope,
  pending request table, per-thread states, and `poll(now_secs)` that drains
  due scheduled work in order and returns true only for a visible change.
  Empty inbox with no due work returns false and schedules nothing.
- Runtime tests use a fake transport and clock; the production transport
  adapter is composed by the lead in `src/kernel/` (no runtime file may name a
  concrete transport construction or UI view).

Exact Blood signatures for the runtime surface are owned by the runtime lane
and must be reported in `reports/runtime/README.md` at handoff. The lead
adapts the production transport and host to those signatures; any change to
the shared `anvil.contracts` data or fault vocabulary is a contract revision.

## Host lane API (`anvil.host`)

Owns behavioral IDs 00.01 (with the lead's package), 00.02, 00.03, 00.04.
Provides the native window, app loop, theme/fonts, deterministic headless
scenes and capture tooling:

- `pub fn run() -> u8` in `namespace anvil.host` (the lead's
  `anvil.main.main` delegates to it). Opens the real Windows window through the
  pinned `pkg/ui`; returns `0` clean close, `2` open failure, non-zero on
  refused startup flags.
- CLI contract on the built executable:
  - no flags: normal interactive app (placeholder shell until feature lanes
    land);
  - `--scene <empty|theme-dark|rendering>` selects the deterministic,
    no-network, no-persistence scene with fixed clock and synthetic catalog;
  - `--snap <path>` writes the pixel capture (PNG when renderer readback is
    available; any limitation is recorded explicitly, never faked);
  - `--tree <path>` writes the semantic tree (labels/roles/values/bounds) in a
    deterministic JSON or line format documented in the host report;
  - `--settle` settles layout/frame work and exits;
  - `--at <ms>` advances the deterministic clock to the given time before
    capture.
- Theme: single adapter map for light and dark tokens from `docs/desktop/
  UI_SPEC.md` (background/foreground `#ffffff/#171717` light,
  `#000000/#ededed` dark; card/sidebar `#fafafa/#fafafa` light,
  `#0f0f0f/#0a0a0a` dark; muted/border `#f0f0f0/#e5e5e5` light,
  `#191919/#262626` dark; secondary text `#525252` light, `#b3b3b3` dark;
  brand/fill `#245cb4/#2c67c5` light, `#52a1ff/#2c67c5` dark; warning/
  destructive `#876016/#b91c1c` light, `#f1ca80/#f87171` dark). System UI sans
  (Segoe UI on Windows) and bundled regular/bold/italic OpenMono with system
  fallback and OFL license retained (`apps/web/public/fonts/openmono-1.001/`).
- 00.02 shell: labeled shell, bounded content region, accessible focusable
  control, clean close, `empty` scene, deterministic semantic tree.
- 00.04 `rendering` scene: table, Rust and TypeScript fences, Mermaid, inline
  and fenced equations, both link forms, composer, bar and line charts from a
  sample spec; drives link clicks and text entry; records first/delayed
  frames, visible startup, idle working set, text-only rebuild and binary
  size; records math/Mermaid fallback parity explicitly.
- Headless tests use `ui.Scene.open` + `ui.FakeShell` + `ui.OutlineText` (no
  window), plus at least one live Windows smoke run. Evidence captures are
  written under `target/blood-check/runs/<run>/host/`; representative
  sanitized captures may be committed under `reports/host/`.

## Lead composition (`anvil.main`)

`src/kernel/main.blood` is the only package entry. The lead writes the effect
dispatcher that binds production transport to runtime intents, the scene
registry, cross-lane integration tests and `docs/blood/STATUS.md`. Wave A exit
proof (lead-integrated): real Windows host; decode a saved snapshot; replay a
fragmented SSE stream through the bounded mailbox into the live reducer;
malformed data, no idle work, cancellation and clean shutdown all verified;
all Wave A lane tests replayed on the integrated checkout; ledger rows carry
reviewed evidence or an explicit blocker.

## Revision 2 shared dispatch and feature registration

Revision 2 extends revision 1. The declarations in src/contracts/dispatch.blood
are authoritative for all lanes. Runtime uses anvil.contracts.Command and
BackendMsg directly. Transport adapters receive Operation with RequestKey
(scope.thread_id identifies the thread, entity the resource or approval ID).
Every reply preserves owner and key, including failures. Accepted precedes
Packet and Closed for the same reader sequence. Reject stale generations.
Runtime supplies poll and scheduler implementation, with seconds injected.
Host supplies the native adapter. Lead binds effects and owns scene routing.

For shell, composer, chat, rich, answers, history, memory, files, artifacts,
services, preferences and compare, export these in anvil.<lane>, using fully
qualified anvil.contracts names for the types below. State is lane local.

    pub fn initial() -> State
    pub fn update(mut s: State, intent: Intent, frame: FrameContext) -> Vec<Effect>
    pub fn receive(mut s: State, msg: BackendMsg, frame: FrameContext) -> Vec<Effect>
    pub fn view(s: State, frame: FrameContext, mut v: ui.View<Intent>)

Borrow inputs, clone only retained data, return owned effects. Use Activate
with stable lane-owned control keys and route cross-feature changes through
typed intents. Document additional projections and request missing variants.
Tests/lead/dispatch.blood demonstrates the fake backend and native view.
Use FrameContext.now_seconds as the injected clock. Deterministic scenes use
the headless presentation test pattern, no network or disk effects, and a
synthetic ModelCatalog with empty models and skills for unavailable state.
Quality consumes host scene flags and trees. Release consumes the executable
from verify.ps1 and returns owned lifecycle events through its own adapter.

## Revision 2.1 optional lane verification

When another lane has incomplete source, run ./scripts/blood/lane.ps1 schema
or ./scripts/blood/lane.ps1 transport -Dependencies schema from the fork root.
The script copies selected inputs and reference fixtures under a fresh ignored
target/blood-check/runs/lane-* directory and uses the same build mutex.
Supply all transitive dependencies. Results are provisional. The full
verify.ps1 gate remains mandatory. No production declarations changed.

## Revision 2.2 mandatory worker isolation

Supersedes optional isolation above. Follow WORKER.md for worker commands.
Only the lead runs verify.ps1 or run.ps1 check --integrated and
run.ps1 test --integrated. Bare check and test fail closed. Checks take a
lane selector, tests retain their original path and filter arguments.
Dependencies follow transitive anvil namespace references in source and
tests. Explicit -Dependencies remains available for indirect references.
The same build mutex protects native compilation. New snapshots log queue,
start and exit under target/blood-check/runs/lane-*/verification.txt.

## Revision 2.4 bounded isolated checks

The worker commands are unchanged. Only unfiltered isolated check commands
may share a slot. Tests include native linking and remain exclusive. Integrated
checks, package operations and all other builds retain BloodAnvilBuildSlot.
The primary check holds that mutex until its partner finishes. A single
auto-reset invitation and a second mutex admit at most one partner. Arrivals
without an invitation wait. Existing legacy invocations keep their mutex.

Run ./scripts/blood/trial.ps1 from the fork root to qualify this machine.
It builds independent schema and services check snapshots with private
scratch and --db directories, frozen dependencies and separate output logs.
Only successful overlap within memory limits writes the ignored local
target/blood-check/parallel-v1.ok marker. With no marker or insufficient
memory the runner uses the legacy slot. Admission requires at least 2816 MiB
available physical and 3584 MiB available commit. Measurement failure defaults
to serial execution. The trial requires 1024 MiB physical and 2048 MiB
commit remaining during sampling. Admission is bounded to two and does not
cancel an existing compiler if available memory subsequently falls.
