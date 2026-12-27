# Schema lane report (01.01–01.03)

Fork: `C:\Users\Umesh Chandra\pet-peeves\blood-anvil`, branch `blood/implementation`.
Lane root: `apps/desktop-blood/src/schema`, `tests/schema`, `fixtures/schema`,
`reports/schema`. No files outside these lane directories were edited.

## 01.01 — Shared wire types and request codecs

Observed behavior:
- `anvil.schema` implements the frozen revision-2 public codec surface from
  `docs/blood/API.md` against `anvil.contracts` types without editing shared
  contracts: `decode_health`, `decode_catalog`, `decode_error_body`,
  `decode_projects`, `decode_project`, `decode_deleted`, `decode_threads`,
  `decode_thread_summary`, `decode_attachment`, `decode_profile`, `decode_fact`,
  `decode_feedback`, `decode_servers`, `decode_providers`,
  `decode_device_start`, `decode_device_poll`, and all 17 request encoders
  (`encode_create_project`, `encode_update_project`, `encode_create_thread`,
  `encode_update_thread`, `encode_update_thread_memory_mode`,
  `encode_fork_thread`, `encode_revert_thread`, `encode_start_turn`,
  `encode_steer_turn`, `encode_interrupt_turn`, `encode_resolve_tool_approval`,
  `encode_device_poll`, `encode_update_user_profile`,
  `encode_create_temporal_fact`, `encode_update_temporal_fact`,
  `encode_create_memory_feedback`, `encode_update_mcp_server`).
- Codecs enforce both Zod and Rust constraints: non-empty `min(1)` strings, exact
  enum spellings (including `snake_case`, `SCREAMING_SNAKE_CASE`, and camelCase
  item kinds), trimmed text limits for chart fields, skill kebab-case names,
  integer/numeric bounds, route constraints (`searchQueries <= 4`, non-empty
  entries), model profile budget ordering, and HTTPS device verification URLs.
  Unknown extra object keys are ignored.
- Request JSON uses exact camelCase keys and omits unset optional fields.
  `ParentTurnId` preserves all three forms (omitted, JSON `null`, explicit ID),
  and `NullableId`/`NullableText` preserve omitted vs null vs value. Model
  selection preserves `"auto"` and provider IDs verbatim. All memory modes and
  nullable/omitted cases have direct tests. `error`, `message`, `deleted`,
  `interrupted` and `resolved` events are decoded; false flags remain
  meaningful booleans.
- `CodecError { path, message }` is returned for malformed JSON, missing
  required fields, wrong types and invalid values; tests verify concrete paths
  (for example `turnId`) and non-empty messages.

Failing inputs and regression coverage:
- Missing required thread/project/`activeLeafTurnId` fields, missing `quota`
  (accepted as none), invalid skill names, budget greater than context window,
  bad route queries, negative durations/costs, null optional fields, malformed
  JSON and trailing data after a JSON value.
- Request fixtures: all 22 shared request fixtures are represented as compact
  Blood fixtures under `fixtures/schema/requests/` and compare byte-for-byte
  with encoder output (including wire names and omission of unset fields), then
  validate through the live Zod request schemas in
  `tests/schema/validate-fixtures.ts`.

## 01.02 — Complete turn event union

Observed behavior:
- `decode_turn_event` decodes all 16 current slash tags from
  `packages/protocol/src/events.ts` (`turn/started`, `turn/stage`,
  `item/started`, all item delta/replace/completed variants,
  `source/registered`, `memory/applied`, `attempt/recorded`,
  `turn/followups`, `tool/approvalRequired`, `tool/approvalResolved`,
  `turn/completed`).
- Unknown string tags return `TurnEvent.Unknown { tag, raw }` with the original
  JSON text preserved, including an empty-tag string; known tags with invalid
  payloads fail with `CodecError` (never fall back to `Unknown`).
- Typed tests cover camelCase IDs, replacement text (including empty text),
  optional usage/error/detail/model fields, approval decisions, source records,
  attempts, citations, followups, and an unknown event between two valid deltas.
- Blood event success fixtures exist for every live Zod event tag under
  `fixtures/schema/events/success/`; unknown and invalid fixtures are kept in
  separate directories. `tests/schema/validate-fixtures.ts` fails if an upstream
  event tag lacks a Blood success fixture.

Failing inputs and regression coverage:
- All six shared invalid event fixtures and all Zod constraint mutations fail:
  empty IDs, invalid stage/decision/subsystem/outcome, route query bounds, source
  id 0, negative duration, confidence outside 0..1, blank suggestion, negative
  cost, explicit null optionals, missing route/text, non-object JSON, missing or
  non-string `type`, and trailing data.

## 01.03 — Snapshot contracts, entities and chart parity

Observed behavior:
- `decode_thread_snapshot` maps bare snapshots to `anvil.contracts.ThreadSnapshot`
  including all turns (off-path siblings retained), ordered active path,
  items in wire order with `seq`, `kind`/`content` (not streamed
  `itemKind`/`deltas`), sources, memory citations, attachments, nullable
  `route`/`usage`/`error`/`completedAt`/`parentTurnId`, and defaulted
  `memoryCitations`/`attachments` when omitted.
- Multi-branch and null-route/default-array shared snapshot fixtures decode with
  typed assertions on every branch and item sequence. Missing required nullable
  fields, null defaulted arrays, missing thread IDs and invalid snapshots fail.
- `decode_chart_spec` validates all chart success fixtures (12 accepted) and
  rejects every shared invalid chart fixture plus inline missing data/rows,
  empty arrays, invalid enums/column keys/series names, nested/array row values,
  blank/overlong titles, null flags and trailing JSON. Trimmed character limits
  count Unicode scalars (a 160-character multibyte title is accepted, 161
  rejected). `data` takes precedence over `rows`, and at least one non-empty
  row source is required.
- Memory inspector snapshots, memory proposals (all three tagged kinds),
  profiles, facts, feedback, MCP servers, provider auth, device flow start/poll,
  attachments, projects, threads and envelope decoders consume the shared
  reference fixtures read-only as well as Blood response fixtures.

Failing inputs and regression coverage:
- Shared snapshot invalid fixtures and inline missing `route`, `parentTurnId`,
  `usage`, `error`, `completedAt`, `activeLeafTurnId`, null default arrays and
  missing required fields; chart invalid fixtures and inline negative cases;
  response invalid fixtures for missing thread ID, profile map, attachment kind,
  fact validTo, feedback note and deleted flag; invalid device flow URL/expiry/
  interval/status and null optional fields.

## Tests, commands and evidence

Isolation line (from the lead's isolated runner):
`Isolation schema [schema] test tests/schema`
`Isolation schema [schema] check `

Commands run:
- `./scripts/blood/run.ps1 check src/schema`
- `./scripts/blood/run.ps1 test tests/schema`
- `bun apps/desktop-blood/tests/schema/validate-fixtures.ts`

Results:
- `validate-fixtures.ts`: passed —
  `Validated 72 Blood schema fixtures against 16 live event tags, 22 requests and 19 response envelopes; reference validator passed.`
- `./scripts/blood/run.ps1 test tests/schema`: passed —
  `Isolation schema [schema] test tests/schema` followed by
  `ok listed=0 picked=25 executed=25 passed=25 failed=0 skipped=0 refused=0`, exit 0.
- `./scripts/blood/run.ps1 check src/schema`: passed —
  `Isolation schema [schema] check` followed by `ok: check`, exit 0.

## Public interfaces and integration

- Namespace: `anvil.schema`; error type `CodecError { path: str, message: str }`.
- All public functions match `docs/blood/API.md` revision 2 decoder/encoder
  signatures exactly, including:
  `decode_turn_event`, `decode_health`, `decode_catalog`, `decode_error_body`,
  `decode_projects`, `decode_project`, `decode_deleted`, `decode_threads`,
  `decode_thread_summary`, `decode_thread_snapshot`, `decode_interrupted`,
  `decode_resolved`, `decode_attachment`, `decode_memory_snapshot`,
  `decode_memory_proposal`, `decode_profile`, `decode_fact`, `decode_feedback`,
  `decode_servers`, `decode_providers`, `decode_device_start`,
  `decode_device_poll`, `decode_chart_spec`, and the 17 `encode_*` request
  functions listed in 01.01.
- Internal helpers are `priv fn` inside the same namespace; no shared/manifest
  edits, no registration calls required beyond discovery under `src/schema`.
- Known consumer: `src/transport/sse.blood` already calls
  `anvil.schema.decode_turn_event` and catches `anvil.schema.CodecError`.
- Missing dependencies: none for codec scope. Transport/composer remain
  responsible for the 10-attachment-count and 20 MiB file transport limits per
  the frozen API; schema encoders preserve all supplied attachment IDs up to and
  including 10 (tested).

## Evidence paths

- Implementation: `apps/desktop-blood/src/schema/{common,wire,events,catalog,entities,decoders,charts,encode}.blood`
- Tests: `apps/desktop-blood/tests/schema/{events_test,catalog_test,protocol_core_test,snapshots_test,helpers}.blood`, `validate-fixtures.ts`
- Fixtures: `apps/desktop-blood/fixtures/schema/{events,requests,responses}`
- Validator output: `Validated 72 Blood schema fixtures...` (not committed as generated log)
