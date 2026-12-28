// Drives the built Blood executable against the isolated chat fixture server and
// records what the native window shows. Input is posted to the app's own window
// handle, so nothing is typed into other programs.
//
//   bun apps/desktop-blood/harness/native_e2e.ts

import { spawn } from "node:child_process";
import { mkdirSync, mkdtempSync } from "node:fs";
import { join } from "node:path";

const root = join(import.meta.dir, "..", "..", "..");
const exe = join(root, "target", "blood-check", "anvil-blood.exe");
const out = join(root, "target", "blood-check", "runs", "e2e");
mkdirSync(out, { recursive: true });
const profile = mkdtempSync(join(out, "profile-"));

const fixture = spawn("bun", [join(import.meta.dir, "chat_fixture.ts")], {
  stdio: ["pipe", "pipe", "inherit"],
});
const url = await new Promise<string>((resolve, reject) => {
  const timer = setTimeout(() => reject(new Error("fixture did not start")), 30_000);
  fixture.stdout.on("data", (data) => {
    const match = String(data).match(/ANVIL_CHAT_FIXTURE (\S+)/);
    if (match) {
      clearTimeout(timer);
      resolve(match[1]!);
    }
  });
});

const app = spawn(exe, [], {
  env: { ...process.env, ANVIL_SERVER_URL: url, LOCALAPPDATA: profile },
  stdio: "inherit",
});
app.once("exit", (code, signal) => console.log("app exited early:", code, signal));

async function native(action: string, value = ""): Promise<void> {
  const child = Bun.spawn(
    ["powershell", "-NoProfile", "-File", join(import.meta.dir, "window.ps1"), String(app.pid), action, value],
    { stdout: "inherit", stderr: "inherit" },
  );
  if ((await child.exited) !== 0) throw new Error(`window action ${action} failed`);
}

type Snapshot = { turns: { status: string; items: { kind: string; content: { text: string } }[] }[] };

async function latestSnapshot(): Promise<Snapshot | undefined> {
  const { threads } = (await (await fetch(`${url}/api/threads`)).json()) as { threads: { id: string }[] };
  if (!threads[0]) return undefined;
  return (await (await fetch(`${url}/api/threads/${threads[0].id}`)).json()) as Snapshot;
}

let failed = false;
try {
  await Bun.sleep(2500);
  await native("shot", join(out, "1-start.png"));
  // Composer editor position in the fixed 1024x720 window.
  await native("click", process.env.E2E_CLICK ?? "600,558");
  await native("type", "hello from blood");
  await Bun.sleep(500);
  await native("shot", join(out, "2-typed.png"));
  await native("enter");
  await Bun.sleep(2500);
  await native("shot", join(out, "3-streaming.png"));
  const mid = await latestSnapshot();
  console.log("server mid-stream:", JSON.stringify(mid?.turns.map((turn) => turn.status)));
  failed = mid?.turns.at(-1)?.status !== "running";
  fixture.stdin.write("continue\n");
  await Bun.sleep(2500);
  await native("shot", join(out, "4-completed.png"));
  const done = await latestSnapshot();
  const answer = done?.turns.at(-1)?.items.find((item) => item.kind === "agentMessage")?.content.text;
  console.log("server final:", done?.turns.at(-1)?.status, JSON.stringify(answer));
  failed ||= done?.turns.at(-1)?.status !== "completed";
  await native("close");
  const code = await Promise.race([
    new Promise<number | null>((resolve) => app.once("exit", resolve)),
    Bun.sleep(8000).then(() => "timeout" as const),
  ]);
  console.log("app exit:", code);
  failed ||= code !== 0;
} finally {
  app.kill();
  fixture.stdin.write("shutdown\n");
}
process.exit(failed ? 1 : 0);
