// Isolated integration tests for the Blood chat lane harness (03.07).
// Runs the real Bun/Hono/engine fixture in a child process on an ephemeral
// loopback port. No paid provider, real account, fixed port or user data.

import { expect, test } from "bun:test";
import { join } from "node:path";

const HARNESS_DIR = import.meta.dir;
const FIXTURE = join(HARNESS_DIR, "chat_fixture.ts");
const REPO_ROOT = join(HARNESS_DIR, "..", "..", "..");

type Fixture = {
  baseUrl: string;
  send: (line: string) => void;
  stop: () => Promise<{ exitCode: number; stderr: string }>;
  stderrText: () => string;
};

async function startFixture(): Promise<Fixture> {
  const child = Bun.spawn([process.execPath, FIXTURE], {
    cwd: REPO_ROOT,
    stdin: "pipe",
    stdout: "pipe",
    stderr: "pipe",
    env: { ...process.env, ANVIL_SERVER_URL: "" },
  });
  const stdoutReader = child.stdout.getReader();
  const decoder = new TextDecoder();
  let stdoutBuffer = "";
  let stderr = "";
  const stderrReader = child.stderr.getReader();
  const stderrPump = (async () => {
    for (;;) {
      const { done, value } = await stderrReader.read();
      if (done) break;
      stderr += decoder.decode(value, { stream: true });
    }
  })();

  const ready = await new Promise<{ line: string }>((resolve, reject) => {
    const timer = setTimeout(
      () => reject(new Error(`fixture did not become ready within 30s; stderr=${stderr}`)),
      30000,
    );
    (async () => {
      try {
        for (;;) {
          const newline = stdoutBuffer.indexOf("\n");
          if (newline >= 0) {
            const line = stdoutBuffer.slice(0, newline);
            stdoutBuffer = stdoutBuffer.slice(newline + 1);
            clearTimeout(timer);
            resolve({ line });
            return;
          }
          const { done, value } = await stdoutReader.read();
          if (done) {
            clearTimeout(timer);
            reject(new Error(`fixture exited before ready\nstdout=${stdoutBuffer}\nstderr=${stderr}`));
            return;
          }
          stdoutBuffer += decoder.decode(value, { stream: true });
        }
      } catch (error) {
        clearTimeout(timer);
        reject(error);
      }
    })();
  });
  const prefix = "ANVIL_CHAT_FIXTURE ";
  if (!ready.line.startsWith(prefix)) {
    throw new Error(`unexpected fixture ready line: ${ready.line}\nstderr=${stderr}`);
  }
  const baseUrl = ready.line.slice(prefix.length).trim();
  // Drain remaining stdout in the background so the process never blocks on a full pipe.
  const stdoutPump = (async () => {
    try {
      for (;;) {
        const { done } = await stdoutReader.read();
        if (done) break;
      }
    } catch {
      // stream closed
    }
  })();

  return {
    baseUrl,
    send(line: string) {
      const stdin = child.stdin as unknown as { write(data: string): void; flush(): void };
      stdin.write(`${line}\n`);
      stdin.flush();
    },
    stderrText() {
      return stderr;
    },
    async stop() {
      this.send("shutdown");
      const exitCode = await Promise.race([
        child.exited,
        new Promise<number>((resolve) =>
          setTimeout(() => {
            child.kill();
            resolve(124);
          }, 5000),
        ),
      ]);
      await Promise.race([stderrPump, new Promise<void>((resolve) => setTimeout(resolve, 1000))]);
      await Promise.race([stdoutPump, new Promise<void>((resolve) => setTimeout(resolve, 1000))]);
      return { exitCode, stderr };
    },
  };
}

type TurnEvent = {
  type: string;
  turnId?: string;
  delta?: string;
  status?: string;
  approvalId?: string;
  server?: string;
  toolName?: string;
  reason?: string;
  argsPreview?: string;
};

async function* sseEvents(response: Response): AsyncIterable<TurnEvent> {
  if (!response.body) return;
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let buffer = "";
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });
      for (;;) {
        const match = /\r?\n\r?\n/.exec(buffer);
        if (!match || match.index === undefined) break;
        const block = buffer.slice(0, match.index);
        buffer = buffer.slice(match.index + match[0].length);
        const dataLines: string[] = [];
        for (const line of block.split(/\r?\n/)) {
          if (line.startsWith("data:")) dataLines.push(line.slice(5).trimStart());
        }
        if (dataLines.length === 0) continue;
        const payload = dataLines.join("\n");
        try {
          yield JSON.parse(payload) as TurnEvent;
        } catch {
          // ignore malformed block in this harness test; covered by transport tests
        }
      }
    }
  } finally {
    reader.releaseLock();
  }
}

async function createThread(baseUrl: string, title?: string): Promise<string> {
  const response = await fetch(`${baseUrl}/api/threads`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(title ? { title } : {}),
  });
  expect(response.status).toBe(201);
  const body = (await response.json()) as { thread: { id: string } };
  return body.thread.id;
}

async function getSnapshot(baseUrl: string, threadId: string): Promise<{
  thread: { activeLeafTurnId: string | null };
  turns: Array<{
    id: string;
    parentTurnId: string | null;
    status: string;
    userText: string;
    items: Array<{ kind: string; content: { text: string } }>;
  }>;
  activePathTurnIds: string[];
}> {
  const response = await fetch(`${baseUrl}/api/threads/${threadId}`);
  expect(response.status).toBe(200);
  return (await response.json()) as never;
}

function agentText(snapshot: { turns: Array<{ items: Array<{ kind: string; content: { text: string } }> }> }): string {
  return snapshot.turns
    .flatMap((turn) => turn.items)
    .filter((item) => item.kind === "agentMessage")
    .map((item) => item.content.text)
    .join("");
}

async function withFixture(run: (fixture: Fixture) => Promise<void>): Promise<void> {
  const fixture = await startFixture();
  try {
    await run(fixture);
  } finally {
    const report = await fixture.stop();
    expect(report.exitCode).toBe(0);
    expect(report.stderr.toLowerCase()).not.toContain("panic");
    expect(report.stderr.toLowerCase()).not.toContain("error:");
  }
}

test(
  "real Bun harness streams visible deltas, gates completion, and persists saved state",
  async () => {
    await withFixture(async (fixture) => {
      const threadId = await createThread(fixture.baseUrl);
      const prompt = "SUCCESS_TURN Describe the saved chat result.";
      const firstDelta = "Visible delta before completion ";
      const fullAnswer = "Visible delta before completion and saved final answer.";
      const response = await fetch(`${fixture.baseUrl}/api/threads/${threadId}/turns`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ input: prompt }),
      });
      expect(response.status).toBe(200);
      expect(response.headers.get("content-type") ?? "").toContain("text/event-stream");

      const events: TurnEvent[] = [];
      let deltaBeforeCompletion = false;
      let sawCompleted = false;
      let continued = false;
      for await (const event of sseEvents(response)) {
        events.push(event);
        if (event.type === "item/agentMessage/delta") {
          if (!sawCompleted && !continued) {
            deltaBeforeCompletion = true;
            continued = true;
            fixture.send("continue");
          }
        }
        if (event.type === "turn/completed") sawCompleted = true;
      }
      expect(deltaBeforeCompletion).toBe(true);
      expect(events.at(-1)?.type).toBe("turn/completed");
      expect(events.at(-1)?.status).toBe("completed");
      const streamedText = events
        .filter((event) => event.type === "item/agentMessage/delta")
        .map((event) => event.delta ?? "")
        .join("");
      expect(streamedText).toContain(firstDelta);
      expect(streamedText).toBe(fullAnswer);

      const snapshot = await getSnapshot(fixture.baseUrl, threadId);
      expect(snapshot.turns).toHaveLength(1);
      expect(snapshot.turns[0]!.status).toBe("completed");
      expect(snapshot.turns[0]!.userText).toBe(prompt);
      expect(agentText(snapshot)).toBe(fullAnswer);
      expect(snapshot.activePathTurnIds).toEqual([snapshot.turns[0]!.id]);
      expect(snapshot.thread.activeLeafTurnId).toBe(snapshot.turns[0]!.id);
    });
  },
  30000,
);

test(
  "real Bun harness refuses stale steer with 409 then accepts a valid steer branch",
  async () => {
    await withFixture(async (fixture) => {
      const threadId = await createThread(fixture.baseUrl, "Steer test");
      const slowResponse = await fetch(`${fixture.baseUrl}/api/threads/${threadId}/turns`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ input: "SLOW_TURN initial slow prompt" }),
      });
      expect(slowResponse.status).toBe(200);
      const slowEvents: TurnEvent[] = [];
      let sawSlowPartialResolve!: () => void;
      const sawSlowPartial = new Promise<void>((resolve) => {
        sawSlowPartialResolve = resolve;
      });
      const slowDrain = (async () => {
        for await (const event of sseEvents(slowResponse)) {
          slowEvents.push(event);
          if (event.type === "item/agentMessage/delta" && (event.delta ?? "").includes("Slow partial answer before ")) {
            sawSlowPartialResolve();
          }
        }
      })();
      await Promise.race([
        sawSlowPartial,
        new Promise((_, reject) => setTimeout(() => reject(new Error("no slow partial")), 8000)),
      ]);
      const running = await getSnapshot(fixture.baseUrl, threadId);
      const rootTurnId = running.thread.activeLeafTurnId!;
      expect(rootTurnId).toBeTruthy();
      expect(running.turns[0]!.status).toBe("running");

      const refused = await fetch(`${fixture.baseUrl}/api/threads/${threadId}/steer`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ expectedTurnId: "trn_wrong_expected", input: "Stale steer" }),
      });
      expect(refused.status).toBe(409);
      const refusedBody = (await refused.json()) as { error?: string; message?: string };
      expect(refusedBody.error).toBe("SteerConflictError");

      const steerResponse = await fetch(`${fixture.baseUrl}/api/threads/${threadId}/steer`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          expectedTurnId: rootTurnId,
          input: "STEER_CONTINUE Use sqlite for the recovery branch.",
        }),
      });
      expect(steerResponse.status).toBe(200);
      const steerEvents: TurnEvent[] = [];
      let continued = false;
      for await (const event of sseEvents(steerResponse)) {
        steerEvents.push(event);
        if (
          !continued &&
          event.type === "item/agentMessage/delta" &&
          (event.delta ?? "").includes("Steered continuation partial ")
        ) {
          continued = true;
          fixture.send("continue");
        }
      }
      expect(steerEvents.at(-1)?.type).toBe("turn/completed");
      expect(steerEvents.at(-1)?.status).toBe("completed");
      await Promise.race([
        slowDrain,
        new Promise<void>((_, reject) => setTimeout(() => reject(new Error("slow stream did not close")), 8000)),
      ]);
      expect(slowEvents.at(-1)?.type).toBe("turn/completed");
      expect(slowEvents.at(-1)?.status).toBe("interrupted");

      const snapshot = await getSnapshot(fixture.baseUrl, threadId);
      expect(snapshot.turns).toHaveLength(2);
      const root = snapshot.turns.find((turn) => turn.id === rootTurnId)!;
      const steered = snapshot.turns.find((turn) => turn.id !== rootTurnId)!;
      expect(root.status).toBe("interrupted");
      expect(steered.status).toBe("completed");
      expect(steered.parentTurnId).toBe(rootTurnId);
      expect(steered.userText).toContain("STEER_CONTINUE");
      expect(snapshot.activePathTurnIds).toEqual([rootTurnId, steered.id]);
      expect(snapshot.thread.activeLeafTurnId).toBe(steered.id);
      expect(agentText({ turns: [steered] })).toContain("completed steering branch.");
    });
  },
  30000,
);

test(
  "real Bun harness interrupts a running turn by turn id and persists interrupted state",
  async () => {
    await withFixture(async (fixture) => {
      const threadId = await createThread(fixture.baseUrl, "Stop test");
      const partial = "Slow partial answer before ";
      const response = await fetch(`${fixture.baseUrl}/api/threads/${threadId}/turns`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ input: "SLOW_TURN stop request waits for interrupt" }),
      });
      expect(response.status).toBe(200);
      const events: TurnEvent[] = [];
      let partialResolve!: () => void;
      const sawPartial = new Promise<void>((resolve) => {
        partialResolve = resolve;
      });
      const drain = (async () => {
        for await (const event of sseEvents(response)) {
          events.push(event);
          if (event.type === "item/agentMessage/delta" && (event.delta ?? "").includes(partial)) {
            partialResolve();
          }
        }
      })();
      await Promise.race([
        sawPartial,
        new Promise((_, reject) => setTimeout(() => reject(new Error("no stop partial")), 8000)),
      ]);
      const running = await getSnapshot(fixture.baseUrl, threadId);
      const turnId = running.thread.activeLeafTurnId!;
      expect(running.turns[0]!.status).toBe("running");
      const interrupt = await fetch(`${fixture.baseUrl}/api/threads/${threadId}/interrupt`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ turnId }),
      });
      expect(interrupt.status).toBe(200);
      expect(await interrupt.json()).toEqual({ interrupted: true });
      await Promise.race([
        drain,
        new Promise<void>((_, reject) => setTimeout(() => reject(new Error("stream did not close on stop")), 8000)),
      ]);
      expect(events.at(-1)?.type).toBe("turn/completed");
      expect(events.at(-1)?.status).toBe("interrupted");
      const snapshot = await getSnapshot(fixture.baseUrl, threadId);
      expect(snapshot.turns[0]!.status).toBe("interrupted");
      expect(snapshot.turns[0]!.userText).toContain("SLOW_TURN");
      expect(agentText(snapshot)).toContain(partial);
    });
  },
  30000,
);

test(
  "real Bun harness resolves approvals live and rejects a consumed approval with 404",
  async () => {
    await withFixture(async (fixture) => {
      const threadId = await createThread(fixture.baseUrl, "Approval test");
      const response = await fetch(`${fixture.baseUrl}/api/threads/${threadId}/turns`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          input: "APPROVAL_TURN Use the notes tool to save approved fixture content.",
        }),
      });
      expect(response.status).toBe(200);
      const events: TurnEvent[] = [];
      let approvalResolve!: (event: TurnEvent) => void;
      const approvalSeen = new Promise<TurnEvent>((resolve) => {
        approvalResolve = resolve;
      });
      const decisionPromise = (async () => {
        const approval = await approvalSeen;
        expect(approval.server).toBe("notes");
        expect(approval.toolName).toBe("write_note");
        expect(approval.reason ?? "").toContain("requires approval");
        expect(approval.argsPreview ?? "").toContain("approved-by-desktop");
        const resolveResponse = await fetch(
          `${fixture.baseUrl}/api/threads/${threadId}/approvals/${approval.approvalId}`,
          {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ decision: "approve" }),
          },
        );
        expect(resolveResponse.status).toBe(200);
        expect(await resolveResponse.json()).toEqual({ resolved: true });
        return approval.approvalId!;
      })();
      for await (const event of sseEvents(response)) {
        events.push(event);
        if (event.type === "tool/approvalRequired") approvalResolve(event);
      }
      const approvalId = await decisionPromise;
      expect(events.at(-1)?.type).toBe("turn/completed");
      expect(events.at(-1)?.status).toBe("completed");
      const snapshot = await getSnapshot(fixture.baseUrl, threadId);
      expect(snapshot.turns[0]!.status).toBe("completed");
      expect(agentText(snapshot)).toContain("Approval completed:");
      expect(agentText(snapshot)).toContain("approved-by-desktop");
      const duplicate = await fetch(
        `${fixture.baseUrl}/api/threads/${threadId}/approvals/${approvalId}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ decision: "approve" }),
        },
      );
      expect(duplicate.status).toBe(404);
    });
  },
  30000,
);

test(
  "isolated loopback test double can truncate SSE without a terminal event while saved snapshot reloads",
  async () => {
    const partialSse =
      'data: {"type":"turn/started","threadId":"thread-trunc","turnId":"turn-trunc","clientMessageId":"msg-trunc","route":{"taskType":"quick_fact","effort":"instant","answerShape":"concise_direct","needsWebSearch":false,"searchQueries":[],"needsCodeSandbox":false,"memoryDepth":"none","candidateSkillNames":[],"shouldClarify":false}}\n\n' +
      'data: {"type":"item/started","threadId":"thread-trunc","turnId":"turn-trunc","itemId":"itm-trunc","role":"bubble","itemKind":"agentMessage"}\n\n' +
      'data: {"type":"item/agentMessage/delta","threadId":"thread-trunc","turnId":"turn-trunc","itemId":"itm-trunc","delta":"Partial delta before EOF "}\n\n';
    const savedSnapshot = {
      thread: {
        id: "thread-trunc",
        userId: "local",
        projectId: null,
        title: "Truncated stream recovery",
        memoryMode: "full",
        activeLeafTurnId: "turn-saved",
        createdAt: "2026-12-16T10:00:00.000Z",
        updatedAt: "2026-12-16T10:00:05.000Z",
      },
      turns: [
        {
          id: "turn-saved",
          threadId: "thread-trunc",
          parentTurnId: null,
          clientMessageId: "client-turn-saved",
          userText: "Previously saved question",
          status: "completed",
          route: null,
          modelId: "opencode-go/deepseek-v4.1-flash",
          usage: null,
          error: null,
          createdAt: "2026-12-16T10:00:00.000Z",
          completedAt: "2026-12-16T10:00:05.000Z",
          items: [
            {
              id: "item-turn-saved-answer",
              turnId: "turn-saved",
              seq: 1,
              role: "bubble",
              kind: "agentMessage",
              content: { text: "Previously saved answer after reload." },
              createdAt: "2026-12-16T10:00:01.000Z",
            },
          ],
          sources: [],
          memoryCitations: [],
          attachments: [],
        },
      ],
      activePathTurnIds: ["turn-saved"],
    };
    const server = Bun.serve({
      port: 0,
      hostname: "127.0.0.1",
      fetch(request) {
        const url = new URL(request.url);
        if (request.method === "POST" && url.pathname === "/api/threads/thread-trunc/turns") {
          const stream = new ReadableStream<Uint8Array>({
            start(controller) {
              controller.enqueue(new TextEncoder().encode(partialSse));
              controller.close();
            },
          });
          return new Response(stream, {
            status: 200,
            headers: { "Content-Type": "text/event-stream" },
          });
        }
        if (request.method === "GET" && url.pathname === "/api/threads/thread-trunc") {
          return Response.json(savedSnapshot);
        }
        return new Response("not found", { status: 404 });
      },
    });
    try {
      const baseUrl = `http://${server.hostname}:${server.port}`;
      const turnResponse = await fetch(`${baseUrl}/api/threads/thread-trunc/turns`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ input: "TRUNCATED_TURN Stream a partial answer then end." }),
      });
      expect(turnResponse.status).toBe(200);
      const raw = await turnResponse.text();
      expect(raw).toContain("Partial delta before EOF ");
      expect(raw).not.toContain("turn/completed");
      const reload = await fetch(`${baseUrl}/api/threads/thread-trunc`);
      const body = (await reload.json()) as { turns: Array<{ id: string; status: string }> };
      expect(body.turns[0]!.id).toBe("turn-saved");
      expect(body.turns[0]!.status).toBe("completed");
    } finally {
      server.stop(true);
    }
  },
);
