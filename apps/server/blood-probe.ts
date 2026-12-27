import { TurnEngine } from "@anvil/engine";
import { createModelGateway } from "@anvil/models";
import { createBuiltinSkillRegistry } from "@anvil/skills";
import { createAnvilServerApp } from "./src/app.ts";
import { DagRepository } from "./src/db/repository.ts";

const repo = new DagRepository(":memory:");
const skills = await createBuiltinSkillRegistry();
const gateway = createModelGateway({
  openCodeGo: { apiKey: "test-key", baseUrl: "http://127.0.0.1:1" }, env: {},
});
let released = false;
const gate = Promise.withResolvers<void>();
const engine = new TurnEngine({
  gateway, skills,
  streamExecutor: () => ({
    chunks: (async function* () {
      yield { type: "text-delta" as const, text: "BLOOD_FIRST" };
      await gate.promise;
      yield { type: "text-delta" as const, text: "BLOOD_LAST" };
    })(),
    async getUsage() {
      return { inputTokens: 10, outputTokens: 10, reasoningTokens: 0, cachedInputTokens: 0, totalTokens: 20 };
    },
  }),
});
const app = createAnvilServerApp({repo, skills, gateway, engine});
const server = Bun.serve({hostname: "127.0.0.1", port: 0, fetch: app.fetch});
try {
  const {thread} = await (await fetch(new URL("/api/threads", server.url), {
    method: "POST", headers: {"Content-Type":"application/json"}, body: "{}"
  })).json() as {thread:{id:string}};
  const body = JSON.stringify({input:"Say hello"});
  const request = [
    `POST /api/threads/${thread.id}/turns HTTP/1.1`, `Host: 127.0.0.1:${server.port}`,
    "Content-Type: application/json", "Connection: close", `Content-Length: ${body.length}`, "", body
  ].join("\r\n");
  const p = Bun.spawn(["./target/blood-check/wire.exe", String(server.port)], {
    stdin: new TextEncoder().encode(request), stdout: "pipe", stderr: "inherit"
  });
  const timer = setTimeout(() => {gate.resolve(); p.kill()}, 15000);
  let raw = "";
  try {
    for await (const bytes of p.stdout) {
      raw += Buffer.from(bytes).toString();
      if (!released && raw.includes("BLOOD_FIRST")) {
        console.log("First delta received through Blood before second was released");
        released = true;
        gate.resolve();
      }
    }
    console.log(raw.slice(0,150), raw.length, "bytes", raw.match(/"type":"[^"]+"/g));
    if (await p.exited !== 0 || !released || !raw.includes("BLOOD_LAST") ||
        !raw.includes("turn/completed") || !raw.includes("text/event-stream")) throw Error("Streaming failed");
  } finally {clearTimeout(timer)}
} finally {gate.resolve(); server.stop(true); repo.close()}
