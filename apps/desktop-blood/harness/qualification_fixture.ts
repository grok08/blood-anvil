import type { McpServerStatus } from "../../../packages/protocol/src/index.ts";
import type { ServerMcpManager } from "../../../apps/server/src/app.ts";
import type { SqliteMemoryStore } from "../../../apps/server/src/db/memory-store.ts";
import type { DagRepository } from "../../../apps/server/src/db/repository.ts";

export function qualificationServices() {
  const connected = {
    name: "fixture-notes", transport: "stdio", enabled: true, connected: true,
    trust: "ask", toolCount: 1, tools: ["read_note"],
  } satisfies McpServerStatus;
  const unavailable = {
    name: "fixture-offline", transport: "http", enabled: true, connected: false,
    trust: "ask", toolCount: 0, tools: [], error: "Fixture server is unavailable",
  } satisfies McpServerStatus;
  let notes: McpServerStatus = connected;
  let reloads = 0;
  let devicePolls = 0;
  let deviceGrants = 0;
  let quotaRequests = 0;
  const mcp: ServerMcpManager = {
    listServers: () => [notes, unavailable],
    async reload() {
      reloads++;
      return this.listServers();
    },
    async updateServer(name, patch) {
      if (name !== notes.name) throw new Error("Unknown fixture server");
      const enabled = patch.enabled ?? notes.enabled;
      notes = {
        ...connected,
        enabled,
        connected: enabled,
        trust: patch.trust ?? notes.trust,
        toolCount: enabled ? connected.toolCount : 0,
        tools: enabled ? connected.tools : [],
      };
      return this.listServers();
    },
  };

  async function fetch(input: string | URL | Request): Promise<Response> {
    const url = new URL(input instanceof Request ? input.url : input);
    if (url.origin === "http://127.0.0.1:1" && url.pathname === "/v1/usage") {
      quotaRequests++;
      return Response.json({
        usage: {
          rolling: { status: "ok", percent: 0, resetsAt: "2026-12-29T02:00:00Z" },
          weekly: { status: "ok", percent: 35, resetsAt: "2027-01-02T00:00:00Z" },
          monthly: { status: "rate-limited", percent: 100, resetsAt: "2027-01-01T00:00:00Z" },
        },
      });
    }
    if (url.origin === "https://github.com") {
      if (url.pathname === "/login/device/code") {
        deviceGrants++;
        devicePolls = 0;
        return Response.json({
          device_code: "fixture-device", user_code: "TEST-CODE",
          verification_uri: "https://example.com/device", interval: deviceGrants === 1 ? 1 : 6, expires_in: 60,
        });
      }
      if (url.pathname === "/login/oauth/access_token") {
        devicePolls++;
        return Response.json(
          devicePolls === 1 ? { error: "authorization_pending" } : { access_token: "fixture-copilot-token" },
        );
      }
    }
    return Response.json({ error: "Unexpected provider request from the qualification fixture" }, { status: 503 });
  }

  return { mcp, fetch, counters: () => ({ reloads, devicePolls, deviceGrants, quotaRequests }) };
}

export function seedQualificationMemory(repo: DagRepository, memory: SqliteMemoryStore): void {
  repo.createProject({ id: "fixture-alpha", name: "Fixture Alpha" });
  repo.createProject({ id: "fixture-beta", name: "Fixture Beta" });
  const thread = repo.createThread({
    id: "fixture-memory-thread", title: "Fixture memory conversation", projectId: "fixture-alpha",
  });
  const turnId = "fixture-memory-turn";
  const episodeId = "fixture-memory-episode";
  const summary = "Fixture discussion about SQLite checkpoints.";
  memory.insertEpisode({
    id: episodeId, userId: "local", threadId: thread.id, projectId: "fixture-alpha",
    topicTags: ["sqlite"], summary, createdAt: "2026-12-20T00:00:00Z",
    embedding: new Float32Array([1, 0, 0]),
  });
  repo.createTurn({
    id: turnId, threadId: thread.id, parentTurnId: null, clientMessageId: "fixture-memory-prompt",
    userText: "How should I review the database?", modelId: "opencode-go/deepseek-v4.1-flash",
  });
  repo.insertTurnItem({
    id: "fixture-memory-answer", turnId, seq: 1, role: "bubble", kind: "agentMessage",
    content: { text: "Review the *SQLite checkpoints* and **_write a short note_**." },
  });
  repo.insertTurnMemoryCitations(turnId, [{
    memoryId: episodeId, bucket: "PAST_CONVERSATION", summary, confidence: 0.95,
  }]);
  repo.completeTurn({ turnId, threadId: thread.id, status: "completed" });
}
