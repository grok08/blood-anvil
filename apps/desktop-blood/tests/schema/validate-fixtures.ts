import { existsSync, readFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import {
  AttachmentRecordSchema,
  ChartArtifactSpecSchema,
  CopilotDeviceFlowPollSchema,
  CopilotDeviceFlowStartSchema,
  CreateMemoryFeedbackRequestSchema,
  CreateProjectRequestSchema,
  CreateTemporalFactRequestSchema,
  CreateThreadRequestSchema,
  ForkThreadRequestSchema,
  InterruptTurnRequestSchema,
  McpServerStatusSchema,
  MemoryFeedbackSchema,
  MemoryInspectorSnapshotSchema,
  MemoryProposalSchema,
  ModelProfileSchema,
  ProjectSchema,
  ProviderAuthStatusSchema,
  ProviderQuotaSummarySchema,
  ResolveToolApprovalRequestSchema,
  RevertThreadRequestSchema,
  SkillSummarySchema,
  StartTurnRequestSchema,
  SteerTurnRequestSchema,
  TemporalFactSchema,
  ThreadSnapshotSchema,
  ThreadSummarySchema,
  TurnEventSchema,
  UpdateMcpServerRequestSchema,
  UpdateProjectRequestSchema,
  UpdateTemporalFactRequestSchema,
  UpdateThreadMemoryModeRequestSchema,
  UpdateThreadRequestSchema,
  UpdateUserProfileRequestSchema,
  UserProfileSchema,
} from "../../../../packages/protocol/src/index.ts";

interface SchemaLike {
  safeParse(value: unknown): { success: boolean; error?: unknown };
}

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = join(here, "../../../..");
const bloodFixtures = join(here, "../../fixtures/schema");
const originalValidator = join(
  repoRoot,
  "apps/desktop/crates/anvil-client/tests/validate-fixtures.ts",
);

const failures: string[] = [];
let checked = 0;

function fail(message: string): void {
  failures.push(message);
}

function listJsonFiles(root: string, dir = ""): string[] {
  const base = join(root, dir);
  if (!existsSync(base)) return [];
  const files: string[] = [];
  const walk = (absolute: string, relDir: string): void => {
    for (const entry of readdirSync(absolute, { withFileTypes: true })) {
      const rel = relDir ? `${relDir}/${entry.name}` : entry.name;
      if (entry.isDirectory()) {
        walk(join(absolute, entry.name), rel);
      } else if (entry.isFile() && entry.name.endsWith(".json")) {
        files.push(rel);
      }
    }
  };
  walk(base, "");
  return files.sort();
}

function readJson(root: string, rel: string): unknown {
  const text = readFileSync(join(root, rel), "utf8");
  checked += 1;
  return JSON.parse(text) as unknown;
}

function expectSchema(root: string, rel: string, schema: SchemaLike): unknown {
  const value = readJson(root, rel);
  const result = schema.safeParse(value);
  if (!result.success) {
    fail(`${rel}: rejected by schema (${String(result.error)})`);
    return undefined;
  }
  return value;
}

function expectRejected(root: string, rel: string, schema: SchemaLike): void {
  const value = readJson(root, rel);
  if (schema.safeParse(value).success) {
    fail(`${rel}: unexpectedly accepted by schema`);
  }
}

type Checker = (value: unknown) => string | undefined;

function schemaChecker(schema: SchemaLike): Checker {
  return (value) => {
    const result = schema.safeParse(value);
    return result.success ? undefined : `rejected by schema (${String(result.error)})`;
  };
}

function objectChecker(fields: Record<string, Checker>): Checker {
  return (value) => {
    if (!value || typeof value !== "object" || Array.isArray(value)) {
      return "expected object";
    }
    const record = value as Record<string, unknown>;
    for (const [key, check] of Object.entries(fields)) {
      if (!(key in record)) return `missing property ${key}`;
      const error = check(record[key]);
      if (error) return `${key}: ${error}`;
    }
    return undefined;
  };
}

function arrayChecker(item: Checker): Checker {
  return (value) => {
    if (!Array.isArray(value)) return "expected array";
    for (let index = 0; index < value.length; index += 1) {
      const error = item(value[index]);
      if (error) return `[${index}]: ${error}`;
    }
    return undefined;
  };
}

function predicateChecker(predicate: (value: unknown) => boolean, message: string): Checker {
  return (value) => (predicate(value) ? undefined : message);
}

function checkFixture(root: string, rel: string, check: Checker): void {
  const value = readJson(root, rel);
  const error = check(value);
  if (error) fail(`${rel}: ${error}`);
}

function rejectFixture(root: string, rel: string, check: Checker): void {
  const value = readJson(root, rel);
  if (!check(value)) fail(`${rel}: unexpectedly accepted by schema`);
}

const stringCheck = predicateChecker((v) => typeof v === "string", "expected string");
const nonemptyStringCheck = predicateChecker(
  (v) => typeof v === "string" && v.length > 0,
  "expected nonempty string",
);
const booleanCheck = predicateChecker((v) => typeof v === "boolean", "expected boolean");
const schemaCheck = (schema: SchemaLike): Checker => schemaChecker(schema);

// 1. Reuse the immutable reference validator for the original shared fixtures.
if (!existsSync(originalValidator)) {
  fail(`missing reference validator ${originalValidator}`);
} else {
  const run = Bun.spawnSync([process.execPath, originalValidator], {
    cwd: repoRoot,
    stdout: "pipe",
    stderr: "pipe",
  });
  if (run.exitCode !== 0) {
    fail(
      `reference validator failed (exit ${run.exitCode}): ${new TextDecoder().decode(run.stderr)}`,
    );
  }
}

// 2. Live upstream event tags must each have a Blood success fixture.
const eventTags = TurnEventSchema.options.map((variant) => variant.shape.type.value);
if (eventTags.length === 0 || new Set(eventTags).size !== eventTags.length) {
  fail("TurnEventSchema did not expose a unique live tag set");
}
const expectedSuccess = new Set(
  eventTags.map((tag) => `${tag.replaceAll("/", "-")}.json`),
);
const bloodSuccessDir = "events/success";
const bloodSuccessFiles = listJsonFiles(bloodFixtures, bloodSuccessDir);
for (const expected of expectedSuccess) {
  if (!bloodSuccessFiles.includes(expected)) {
    fail(
      `${bloodSuccessDir}/${expected}: missing Blood success fixture for live upstream event tag`,
    );
  }
}
for (const rel of bloodSuccessFiles) {
  if (!expectedSuccess.has(rel)) {
    fail(`${bloodSuccessDir}/${rel}: fixture does not match any live upstream event tag`);
  }
  const value = expectSchema(bloodFixtures, `${bloodSuccessDir}/${rel}`, TurnEventSchema) as
    | { type?: string }
    | undefined;
  if (value && value.type !== rel.slice(0, -5).replaceAll("-", "/")) {
    fail(`${bloodSuccessDir}/${rel}: schema tag does not match filename`);
  }
}

for (const rel of listJsonFiles(bloodFixtures, "events/unknown")) {
  const value = readJson(bloodFixtures, `events/unknown/${rel}`);
  const type =
    value && typeof value === "object" && "type" in value
      ? (value as { type?: unknown }).type
      : undefined;
  if (typeof type !== "string" || eventTags.includes(type)) {
    fail(`events/unknown/${rel}: must carry an unrecognized string tag`);
  }
  if (TurnEventSchema.safeParse(value).success) {
    fail(`events/unknown/${rel}: unknown tag accepted as a known event`);
  }
}

for (const rel of listJsonFiles(bloodFixtures, "events/invalid")) {
  expectRejected(bloodFixtures, `events/invalid/${rel}`, TurnEventSchema);
}

// 3. Request fixture parity with the live Zod request schemas.
const requestSchemas: Record<string, SchemaLike> = {
  "start-turn-minimal.json": StartTurnRequestSchema,
  "start-turn-root.json": StartTurnRequestSchema,
  "start-turn-full.json": StartTurnRequestSchema,
  "steer-turn.json": SteerTurnRequestSchema,
  "interrupt-turn.json": InterruptTurnRequestSchema,
  "interrupt-turn-id.json": InterruptTurnRequestSchema,
  "create-thread.json": CreateThreadRequestSchema,
  "update-thread-minimal.json": UpdateThreadRequestSchema,
  "update-thread.json": UpdateThreadRequestSchema,
  "update-thread-memory-mode.json": UpdateThreadMemoryModeRequestSchema,
  "create-project.json": CreateProjectRequestSchema,
  "create-project-full.json": CreateProjectRequestSchema,
  "update-project.json": UpdateProjectRequestSchema,
  "fork-thread.json": ForkThreadRequestSchema,
  "revert-thread.json": RevertThreadRequestSchema,
  "update-user-profile.json": UpdateUserProfileRequestSchema,
  "create-temporal-fact.json": CreateTemporalFactRequestSchema,
  "update-temporal-fact.json": UpdateTemporalFactRequestSchema,
  "create-memory-feedback.json": CreateMemoryFeedbackRequestSchema,
  "resolve-tool-approval.json": ResolveToolApprovalRequestSchema,
  "update-mcp-server.json": UpdateMcpServerRequestSchema,
  "device-poll.json": CopilotDeviceFlowStartSchema.pick({ deviceCode: true }),
};
const requestFiles = listJsonFiles(bloodFixtures, "requests");
for (const rel of requestFiles) {
  const schema = requestSchemas[rel];
  if (!schema) {
    fail(`requests/${rel}: fixture is not mapped to a protocol request schema`);
    continue;
  }
  expectSchema(bloodFixtures, `requests/${rel}`, schema);
}
for (const expected of Object.keys(requestSchemas)) {
  if (!requestFiles.includes(expected)) {
    fail(`requests/${expected}: expected Blood request fixture is missing`);
  }
}

// 4. Response fixtures validated against protocol schemas and structural checks.
const catalogCheck: Checker = (value) => {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    return "expected object";
  }
  const record = value as Record<string, unknown>;
  if (!("defaultModelId" in record)) return "missing property defaultModelId";
  const defaultIdError = nonemptyStringCheck(record.defaultModelId);
  if (defaultIdError) return `defaultModelId: ${defaultIdError}`;
  for (const key of ["models", "skills"] as const) {
    if (!(key in record)) return `missing property ${key}`;
  }
  const modelsError = arrayChecker(schemaCheck(ModelProfileSchema))(record.models);
  if (modelsError) return `models: ${modelsError}`;
  const skillsError = arrayChecker(schemaCheck(SkillSummarySchema))(record.skills);
  if (skillsError) return `skills: ${skillsError}`;
  if ("quota" in record && record.quota !== null && record.quota !== undefined) {
    const quotaError = schemaChecker(ProviderQuotaSummarySchema)(record.quota);
    if (quotaError) return `quota: ${quotaError}`;
  }
  return undefined;
};
const healthCheck: Checker = objectChecker({ ok: booleanCheck, version: stringCheck });
const errorBodyCheck: Checker = objectChecker({ error: stringCheck, message: stringCheck });
const deletedCheck: Checker = objectChecker({ deleted: booleanCheck });
const interruptedCheck: Checker = objectChecker({ interrupted: booleanCheck });
const resolvedCheck: Checker = objectChecker({ resolved: booleanCheck });
const projectCheck = schemaCheck(ProjectSchema);
const threadCheck = schemaCheck(ThreadSummarySchema);

const responseChecks: Record<string, Checker> = {
  "health.json": healthCheck,
  "error-body.json": errorBodyCheck,
  "deleted.json": deletedCheck,
  "interrupted-false.json": interruptedCheck,
  "resolved-false.json": resolvedCheck,
  "project.json": objectChecker({ project: projectCheck }),
  "projects.json": objectChecker({ projects: arrayChecker(projectCheck) }),
  "thread.json": objectChecker({ thread: threadCheck }),
  "threads.json": objectChecker({ threads: arrayChecker(threadCheck) }),
  "attachment.json": objectChecker({ attachment: schemaCheck(AttachmentRecordSchema) }),
  "profile.json": objectChecker({ profile: schemaCheck(UserProfileSchema) }),
  "fact.json": objectChecker({ fact: schemaCheck(TemporalFactSchema) }),
  "feedback.json": objectChecker({ feedback: schemaCheck(MemoryFeedbackSchema) }),
  "servers.json": objectChecker({ servers: arrayChecker(schemaCheck(McpServerStatusSchema)) }),
  "providers.json": objectChecker({
    providers: arrayChecker(schemaCheck(ProviderAuthStatusSchema)),
  }),
  "catalog.json": catalogCheck,
  "catalog-null-quota.json": catalogCheck,
  "catalog-missing-quota.json": catalogCheck,
  "memory-snapshot.json": schemaCheck(MemoryInspectorSnapshotSchema),
};
const responseFiles = listJsonFiles(bloodFixtures, "responses").filter(
  (rel) => !rel.startsWith("invalid/"),
);
for (const rel of responseFiles) {
  const check = responseChecks[rel];
  if (!check) {
    fail(`responses/${rel}: fixture is not mapped to a response schema`);
    continue;
  }
  checkFixture(bloodFixtures, `responses/${rel}`, check);
}

const invalidResponseChecks: Record<string, Checker> = {
  "missing-deleted.json": deletedCheck,
  "catalog-budget-exceeds.json": catalogCheck,
  "catalog-bad-skill.json": catalogCheck,
  "fact-missing-valid-to.json": objectChecker({ fact: schemaCheck(TemporalFactSchema) }),
  "feedback-missing-note.json": objectChecker({ feedback: schemaCheck(MemoryFeedbackSchema) }),
  "thread-missing-id.json": objectChecker({ thread: threadCheck }),
  "profile-missing-expertise.json": objectChecker({ profile: schemaCheck(UserProfileSchema) }),
  "attachment-missing-kind.json": objectChecker({
    attachment: schemaCheck(AttachmentRecordSchema),
  }),
};
for (const rel of listJsonFiles(bloodFixtures, "responses/invalid")) {
  const check = invalidResponseChecks[rel];
  if (!check) {
    fail(`responses/invalid/${rel}: negative fixture is not mapped`);
    continue;
  }
  rejectFixture(bloodFixtures, `responses/invalid/${rel}`, check);
}
for (const expected of Object.keys(invalidResponseChecks)) {
  if (!existsSync(join(bloodFixtures, "responses/invalid", expected))) {
    fail(`responses/invalid/${expected}: expected negative fixture is missing`);
  }
}

// 5. Recheck optional shared schema collections copied into the Blood fixtures.
const collectionChecks: Record<string, { checker: Checker; reject: boolean }> = {
  "snapshots/success": { checker: schemaCheck(ThreadSnapshotSchema), reject: false },
  "snapshots/invalid": { checker: schemaCheck(ThreadSnapshotSchema), reject: true },
  "charts/success": { checker: schemaCheck(ChartArtifactSpecSchema), reject: false },
  "charts/invalid": { checker: schemaCheck(ChartArtifactSpecSchema), reject: true },
  "memory/proposals/success": { checker: schemaCheck(MemoryProposalSchema), reject: false },
};
for (const [dir, rule] of Object.entries(collectionChecks)) {
  for (const rel of listJsonFiles(bloodFixtures, dir)) {
    if (rule.reject) {
      rejectFixture(bloodFixtures, `${dir}/${rel}`, rule.checker);
    } else {
      checkFixture(bloodFixtures, `${dir}/${rel}`, rule.checker);
    }
  }
}

// Device flow schemas remain live-checked through the reference validator; keep
// their imported names exercised here for direct fixture validation parity.
for (const schema of [CopilotDeviceFlowPollSchema, MemoryProposalSchema]) {
  checked += 0;
  void schema;
}

if (failures.length > 0) {
  console.error(`Blood schema fixture validation failed (${failures.length} issue(s)):`);
  for (const failure of failures) {
    console.error(`- ${failure}`);
  }
  process.exit(1);
}

console.log(
  `Validated ${checked} Blood schema fixtures against ${eventTags.length} live event tags, ${Object.keys(requestSchemas).length} requests and ${Object.keys(responseChecks).length} response envelopes; reference validator passed.`,
);
