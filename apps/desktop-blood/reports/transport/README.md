# Transport lane handoff (01.04–01.06, 07.01)

Owner: transport lane. Implementation lives in `apps/desktop-blood/src/transport/`
(`namespace anvil.transport`). Tests live in `apps/desktop-blood/tests/transport/`
with the isolated loopback scripted server in `tests/transport/support/server.ts`.
Synthetic binary fixture: `fixtures/transport/binary.bin` (copied from the read-only
reference upload fixture).

## Public interfaces

- `Client` (`pub struct Client`) with `Client.new(base_url: str) -> Client fails { Fault }`
  and `Client.base_url(c: Client) -> str`.
- REST methods from API revision 2: `Client.health`, `Client.catalog(include_quota)`,
  `Client.list_projects`, `Client.create_project`, `Client.update_project`,
  `Client.delete_project`, `Client.list_threads`, `Client.get_thread_snapshot`,
  `Client.create_thread`, `Client.update_thread`, `Client.update_thread_memory_mode`,
  `Client.delete_thread`, `Client.revert_thread`, `Client.fork_thread`.
- Turn control and streams: `Client.open_turn`, `Client.open_steer`,
  `Client.interrupt_turn`, `Client.resolve_tool_approval`, `TurnStream.next`,
  `TurnStream.close`, `SseParser.new`, `SseParser.feed`, `SseParser.finish`,
  `SseParser.terminal_seen`.
- Attachments: `Client.upload_attachment`, `Client.download_attachment`,
  `Client.delete_attachment`, `DownloadedAttachment { content_type, data, filename }`.
- Every fallible network method declares `needs { std.sys.Net }` and fails with
  `anvil.contracts.Fault`; `TurnStream.close` needs `std.sys.Net` and is infallible.
- Registration: no shared/lead file was edited. The lead's kernel/dispatcher imports
  `anvil.transport` and provides `std.sys.Host` (or `std.sys.Net`) to call these
  methods directly. No scene or entry registration is performed by this lane.

## 01.04 — SSE framing

Observed behavior: pure byte-buffered framer accepts arbitrary chunk boundaries,
LF/CRLF/mixed endings, joined multi-line `data:` fields, comments/heartbeats,
multiple records per chunk, unknown tags via schema `TurnEvent.Unknown`, and flushes
an unterminated final record at `finish`. UTF-8 scalars and CRLF pairs split across
chunks stay intact. Malformed JSON, malformed known events and invalid UTF-8 return
`Fault { kind: .Schema }` without echoing payload content in the diagnostic message.
`terminal_seen` becomes true only after a decoded `turn/completed`; item completion is
never terminal.

Tests: `tests/transport/sse_tests.blood` (10 tests; see verification section).

## 01.05 — REST client

Observed behavior: `Client.new` accepts only `http://` loopback origins (`127.0.0.1`,
`localhost`, `[::1]`) with an explicit port 1–65535, normalizes one trailing slash,
and rejects credentials, remote hosts, paths, queries, fragments, whitespace and
control characters with `Fault.InvalidRequest` without echoing the endpoint.
Requests use HTTP/1.1 with `Connection: close`, no `Origin`, exact method/path/body,
JSON request bodies from schema encoders, RFC 3986 path-segment percent encoding and
`includeQuota=false` catalog query. Responses bound headers and bodies (8 MiB default,
4 KiB bounded error preview), parse status before decoding, handle `Content-Length`,
chunked framing and close-delimited bodies, never follow redirects, and map:
non-2xx / non-JSON errors to `.Http` with status (and parsed structured error code
when available), connection failures/timeouts to `.Transport`, malformed framing and
oversized/malicious lengths to `.Protocol`, truncated bodies to `.Truncated`, and
UTF-8/schema decode failures to `.Schema`. Failed writes send one request. Project
names/descriptions/instructions, fork titles and empty IDs are validated/trimmed
before any network request.

Tests: `tests/transport/rest_tests.blood` (15 tests; includes endpoint validation,
envelopes, exact request fixtures, escaped IDs, 404/409/503/502, schema vs HTTP vs
transport separation, redirect, truncation recovery, malicious lengths, chunked
framing, close-delimited/delayed responses and connection refusal).

## 01.06 — Turn transport

Observed behavior: `open_turn`/`open_steer` accept a reader only after 2xx headers
with `Content-Type: text/event-stream`; a refused open (including 409 JSON or a
cut-short chunked 409 preview) leaves the caller's existing reader untouched and
sends one request. A success response with a JSON content type is rejected as
`.Protocol` and cannot supersede a stream. `TurnStream` decodes HTTP fixed-length,
chunked and close-delimited response framing incrementally, emits SSE events in
order one record at a time (so a malformed record later in the same TCP read never
swallows prior valid events), maps EOF/body end without terminal to `.Truncated`,
maps malformed records to `.Schema`, preserves unknown tags, has no whole-turn
timeout, and makes `close` idempotent (`next` after close before terminal returns
`.Cancelled`, after terminal returns `.None`). Control calls (interrupt by turn ID,
approval resolution) run concurrently on separate connections while a stream reader
is open; exact camelCase bodies from schema encoders and escaped path segments are
verified. Attachment ID count is capped at 10 and empty IDs are rejected before
network I/O. Streams read via a dedicated nonblocking-safe completion path; a
cancelled scope `IoError` (ECANCELED) or reset surfaces as a Fault and closes the
socket.

Tests: `tests/transport/turn_tests.blood` (15 tests).

## 07.01 — Attachment transport

Observed behavior: `upload_attachment` validates filename, MIME type (defaults empty
to `application/octet-stream`, rejects header-breaking characters), optional trimmed
`threadId` (rejects empty/control characters) and the 20 MiB per-file cap before any
request. It hand-builds `multipart/form-data` with the `file` part first (original
bytes, raw UTF-8 filename with controls/quotes/backslashes replaced by `_`, MIME) and
an optional `threadId` part; the boundary is verified collision-free against payload,
filename, MIME and thread ID. Uploads parse the `attachment` envelope. Downloads
preserve `Content-Type`, exact bytes up to 20 MiB, and parse quoted/escaped/RFC 5987
`Content-Disposition` filenames including raw UTF-8 and parameter shadowing cases.
`delete_attachment` accepts unlinked deletion (`deleted:true`) and maps missing (404)
or linked (409) files to typed HTTP faults; `deleted:false` is a schema fault.

Tests: `tests/transport/attachment_tests.blood` (9 tests).

## Verification

Isolated runner commands only:

- `./scripts/blood/run.ps1 check src/transport` — snapshot `lane-e2550488df814003a8598757fcbbfcc1`,
  isolation `transport [transport,schema] check`; exited 1 and reported the test
  namespace qualification errors (`Client`, `SseParser`, `TurnStream` needed
  `anvil.transport.`), which were fixed. Production `anvil.transport` parsing and
  namespace resolution passed in that snapshot.
- `./scripts/blood/run.ps1 test tests/transport` — snapshot
  `lane-c75d4beff94a4fd5bfff4d21a84bd8d5`, isolation
  `transport [transport,schema] test tests/transport`; `picked=49 executed=10 passed=4
  failed=6 refused=39`. All 39 refuses were one production defect: a view escape of
  the authority slice in `parse_endpoint`; the 6 failures were test-helper ordering
  (events reversed in `feed_chunks`) plus one malformed multiline fixture JSON.
  Both were fixed (production-authority slice now owned; helper preserves order;
  fixture JSON valid).
- `./scripts/blood/run.ps1 test tests/transport` — snapshot
  `lane-7be764625f0e4747b16c3140bf3620fe`, isolation
  `transport [transport,schema] test tests/transport`; `picked=49 executed=48 passed=48
  failed=0 skipped=0 refused=1`. The single refusal was a test-only linear `listener`
  not consumed on the `?` exit in the connection-refusal test; fixed by closing the
  listener explicitly.
- `./scripts/blood/run.ps1 test tests/transport` — snapshot
  `lane-a320d1ccd2d448cd95c89780e64fc479`, isolation
  `transport [transport,schema] test tests/transport`; `listed=0 picked=49 executed=49
  passed=48 failed=1 skipped=0 refused=0`. The failure was the connection-refusal test
  timing out because the defer close left the test listener accepting a connection;
  fixed by reading the ephemeral port, closing the listener before connecting, then
  asserting the refusal.
- Final isolated `test tests/transport` run (verified checkout `51b0c64`, snapshot
  `lane-efe83ca18d1f49da90d6a9c827b2dd1f`, isolation
  `Isolation transport [transport,schema] test tests/transport`):
  `ok listed=0 picked=49 executed=49 passed=49 failed=0 skipped=0 refused=0`, exit 0.
  The lane has 49 tests: 10 SSE (01.04), 15 REST (01.05), 15 turn transport (01.06) and
  9 attachment tests (07.01). No bare compiler or integrated build was invoked by this
  lane.

## Unresolved integration calls

- Lead kernel/dispatcher: construct `Client` from the resolved server endpoint and
  call the public methods from transport-efficiency workers with `std.sys.Host` (or
  `std.sys.Net`) provided; adapt `TurnStream` to the runtime reader/mailbox contract
  (sequence acceptance before packets is runtime-owned). No shared files changed.
