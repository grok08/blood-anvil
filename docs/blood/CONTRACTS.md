# Integration contracts

These are behavioral specifications for the lead to translate into compiling Blood declarations before delegation. Names below describe responsibilities. Verify library symbols with the pinned compiler, package sources and a tiny compile test. Avoid guessing signatures from newer documentation.

## Dependency direction

- Shared contracts contain IDs, data and effects only. Schema implements codecs against them. Transport imports the contracts and codecs without UI imports. Host owns the Windows boundary and UI primitives. Runtime owns state transitions without host calls.
- Each feature exports state, initial state, update, view and deterministic examples as appropriate. Feature state embeds no direct reference to another feature's mutable state. Pass read-only projections and typed intents. Do not copy full history on every frame.
- The lead composes feature state and routes intents, effects, replies and scenes. Bind a real implementation for every production effect. Unhandled variants fail tests. Test doubles are selected only in deterministic scenes and tests. Keep file, process, network and platform calls out of render functions.
- Compile a sample feature and a fake effect round trip before freezing. Publish the exact namespace, public signatures, ownership and move rules, error types, time units, module discovery, test selection command and adapter points in `docs/blood/API.md`. Give workers the commit ID. If an interface changes, recompile all consumers before advancing.

## Data and lifecycle

| Boundary | Minimum information | Invariant |
|---|---|---|
| Scope | normalized server, generation, project/global, thread/new draft, private flag | A server change retires previous work, drafts and cached selections stay isolated |
| Request | scope, monotonically allocated request ID, operation, entity key | Replaceable reads accept only the latest matching result. Serialize writes per entity. Reconcile uncertain writes before retry |
| Reader | scope, thread, reader sequence, pending/current state, optional turn ID | Sequence survives delete and reconnect. A background stream never writes into selected-thread state by accident |
| Snapshot | thread metadata, all turns, active path, items, sources and citations | Retain off-path turns. Late snapshots cannot erase newer live deltas |
| Turn | stage, route, current turn ID, ordered items keyed by ID, attempts, approvals, usage, follow-ups, artifacts and finish state | Never infer turn completion from an item. Terminal display waits for the scheduler |
| Draft | scope, revision, text, selection, staged file IDs and persistence mode | Acknowledgements clear only the accepted revision. Incognito data never reaches disk |
| Effect | typed operation, request key, owned payload, optional cancellation token | Blocking work runs off the UI thread. Replies re-enter the same reducer. No lock held during network or rendering |
| Host | monotonic clock, next deadline, mailbox wake, clipboard, file dialogs, URL opening, window and accessibility | Sleep while idle. Coalesce wakes without losing events. Platform errors must surface to users |
| Fault | transport, HTTP status, schema path, truncated, user cancellation, superseded, filesystem or unavailable | Keep user-visible messages actionable. Never log response bodies with secrets, prompts, tokens or private data |

The worker mailbox must bound queued bytes and jobs, backpressure ordered deltas and reserve capacity for stop, steering and approvals. Release blocked workers on shutdown. Drain on one UI owner. Never spin, poll at a constant idle frequency or run synchronous HTTP in frame callbacks.

## Transport and correctness

Read [the desktop protocol](../desktop/PROTOCOL.md) in full. The authoritative inputs are [Zod](../../packages/protocol/src/index.ts), [Hono routes](../../apps/server/src/app.ts), the [web client](../../apps/web/src/api/client.ts) and server tests. Existing Rust fixtures and tests are an executable reference inside the fork. Generate a route-to-test and event-to-test manifest. Missing new tags fail coverage. Keep the original fixtures immutable.

1. Accept supported loopback HTTP endpoints only. Preserve CLI, environment, saved preference and default precedence. Unit-test that precedence without connecting to the user's default server. Use explicit isolated endpoints for live tests. Validate before connecting, reject remote redirects, encode segments and query values, bound response sizes and distinguish status from decode errors. Handle partial reads and writes, content length, chunked framing and normal connection closure. Use a tested Blood HTTP library if it supports incremental reads and cancellation. Otherwise scope the implementation to this explicit loopback contract.
2. Decode UTF-8 across arbitrary packet boundaries. Frame SSE using LF or CRLF, multiple data lines, comments, heartbeats and final pending blocks. Validate known events and report malformed payloads. Preserve unknown events safely. Require terminal completion unless explicitly superseded. Test one-byte splits, split multibyte characters, split CRLF, missing terminal, reset during a block and heartbeat-only intervals. No short whole-turn timeout.
3. Encode camelCase and exact tag names. Distinguish omitted parent, null root and explicit parent. Preserve snapshot kind/content versus event itemKind/delta. Test source numbers per turn, model overrides, read-only memory and selective verification. Enforce ten attachments and 20 MiB per file. Keep binary responses binary.
4. Accept a new stream only after successful response headers. Enqueue acceptance before packets. Until then keep the original reader, draft, uploads and scheduler. On rejection retain them. On acceptance atomically replace the sequence then close the old reader. Ignore retired callbacks. Exercise a natural completion racing either outcome. Stop uses turn ID. A false interrupted or resolved flag is meaningful.
5. Follow the [web scheduler](../../apps/web/src/stream/scheduler.ts). Bound pending prose to 20,000 UTF-16 units and release excess immediately. Pace about 22 units per 16.67 ms without splitting a scalar. Flush tool text per item every 50 ms even without prose. Replace discards buffered text for that item. Reasoning summaries remain separate. Drain within eight frames at terminal and flush while hidden. Inject a fake clock for all boundary tests.

## Interaction and rendering

Use [UI conventions](../desktop/UI_SPEC.md), [desktop lessons](../desktop/LESSONS.md), existing deterministic scenes and the web UI. Match the 264 logical pixel rail, approximately 736 pixel reading column, light and dark tokens, Segoe UI and licensed OpenMono fallback. Check Windows display scaling. Reserve composer space and keep scroll containers bounded. Store stable identities across server, thread, turn, item and content block. Restore focus after popovers. Render state using text as well as color.

- Plain Enter submits only outside preedit. Shift+Enter inserts a newline. Verify cursor, undo, text selection across wrapped lines, real clipboard operations in an isolated test session and keyboard-only navigation. Never read the operator's existing clipboard for tests.
- Parse incremental content into stable native blocks. Keep incomplete input visible. Use typed link targets, validated turn-local citation IDs, and a separate explicit action for external HTTP(S). Preserve exact source for copy. Do not parse citations inside code. Keep unsupported math clearly visible and record its parity status.
- Markdown-to-HTML conversion alone cannot satisfy native display. Test native font shaping, code, tables, diagrams and equations with hit testing. Reject active content, external resource fetches and unsafe links. Cap diagram, image and SVG size and complexity. Never feed untrusted markup to a privileged surface. Keep raw export available. Match the existing HTML handoff restrictions.
- Persist local preferences and drafts atomically with schema versioning, per-scope revision checks and recovery from corruption. Use a distinct Blood Anvil product ID, installer GUIDs, shortcuts, data roots, named locks, ports and process ownership. Never import the current Anvil profile implicitly. Track the exact spawned child and terminate only an owned instance.
