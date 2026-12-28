// Runs a scripted live session against the built executable and the isolated
// chat fixture. The script is a JSON array of [action, value] steps.
//
//   bun apps/desktop-blood/harness/live.ts <steps.json> [name]

import { spawn, type ChildProcess } from "node:child_process";
import { mkdirSync, readFileSync, rmSync } from "node:fs";
import { join } from "node:path";

const root = join(import.meta.dir, "..", "..", "..");
const exe = join(root, "target", "blood-check", "anvil-blood.exe");
const out = join(root, "target", "blood-check", "runs", "live", process.argv[3] ?? "run");
const profile = join(out, "profile");
rmSync(out, { recursive: true, force: true });
mkdirSync(profile, { recursive: true });
const steps = JSON.parse(readFileSync(process.argv[2]!, "utf8")) as [string, string?][];

const fixture = spawn("bun", [join(import.meta.dir, "chat_fixture.ts")], {
  stdio: ["pipe", "pipe", "inherit"],
});
const url = await new Promise<string>((resolve, reject) => {
  const timer = setTimeout(() => reject(new Error("fixture did not start")), 30_000);
  fixture.stdout!.on("data", (data) => {
    const match = String(data).match(/ANVIL_CHAT_FIXTURE (\S+)/);
    if (match) {
      clearTimeout(timer);
      resolve(match[1]!);
    }
  });
});

let app: ChildProcess;
function launch(): void {
  app = spawn(exe, [], {
    cwd: root,
    env: { ...process.env, ANVIL_SERVER_URL: url, LOCALAPPDATA: profile },
    stdio: "inherit",
  });
}

async function native(action: string, value = ""): Promise<void> {
  const child = Bun.spawn(
    ["powershell", "-NoProfile", "-File", join(import.meta.dir, "window.ps1"), String(app.pid), action, value],
    { stdout: action === "uia-tree" ? "inherit" : "ignore", stderr: "inherit" },
  );
  if ((await child.exited) !== 0) throw new Error(`window action ${action} failed`);
}

async function close(): Promise<void> {
  const exited = new Promise<number | null>((resolve) => app.once("exit", resolve));
  await native("close");
  const code = await Promise.race([exited, Bun.sleep(8000).then(() => "timeout" as const)]);
  console.log("app exit:", code);
  if (code !== 0) throw new Error("app did not exit cleanly");
}

type Snapshot = {
  sources?: unknown[];
  turns: { status: string; userText: string; items: { kind: string; content: { text: string } }[] }[];
};

async function report(): Promise<void> {
  const { threads } = (await (await fetch(`${url}/api/threads`)).json()) as { threads: { id: string; title: string }[] };
  for (const thread of threads) {
    const snapshot = (await (await fetch(`${url}/api/threads/${thread.id}`)).json()) as Snapshot;
    if (process.env.LIVE_DUMP) console.log(JSON.stringify(snapshot));
    console.log("thread", JSON.stringify(thread.title), JSON.stringify(snapshot.turns.map((turn) => [turn.userText, turn.status])));
  }
}

async function reportQualification(): Promise<void> {
  for (const path of ["/api/threads", "/api/mcp/servers", "/api/providers/auth", "/api/memory", "/fixture/counters"]) {
    const reply = await fetch(`${url}${path}`);
    if (!reply.ok) throw new Error(`Fixture report failed for ${path}: ${reply.status}`);
    console.log(path, JSON.stringify(await reply.json()));
  }
}

let failed = false;
try {
  launch();
  await Bun.sleep(2500);
  for (const [action, value = ""] of steps) {
    if (app!.exitCode !== null) throw new Error(`app exited with ${app!.exitCode} before ${action}`);
    if (action === "sleep") await Bun.sleep(Number(value));
    else if (action === "continue") fixture.stdin!.write("continue\n");
    else if (action === "shot") await native("shot", join(out, `${value}.png`));
    else if (action === "report") await report();
    else if (action === "report-qualification") await reportQualification();
    else if (action === "close") await close();
    else if (action === "restart") {
      await close();
      launch();
      await Bun.sleep(2500);
    } else await native(action, value.replace("{localhost}", url.replace("127.0.0.1", "localhost")));
    if (!["sleep", "shot", "report"].includes(action)) await Bun.sleep(400);
  }
} catch (error) {
  console.log(String(error));
  failed = true;
} finally {
  app!.kill();
  fixture.stdin!.write("shutdown\n");
}
process.exit(failed ? 1 : 0);
