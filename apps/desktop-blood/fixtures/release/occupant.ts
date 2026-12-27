// Unrelated loopback listener used to prove Blood Anvil fails closed on port
// conflicts and never adopts or terminates an existing service. Modes:
//   wrong  - answers every request with HTML (wrong service)
//   health - answers /api/health with the exact Blood Anvil health contract
import { createServer } from "node:net";

const port = Number.parseInt(process.argv[2] ?? "0", 10);
const mode = process.argv[3] ?? "wrong";
const logPath = process.argv[4] ?? "";

async function log(line: string): Promise<void> {
  if (!logPath) return;
  const { appendFileSync } = await import("node:fs");
  try {
    appendFileSync(logPath, `${line}\n`);
  } catch {
    // best-effort test log under the ignored build tree
  }
}

const body =
  mode === "health"
    ? '{"ok":true,"version":"0.1.0"}'
    : "<html><body>unrelated service</body></html>";
const contentType = mode === "health" ? "application/json" : "text/html";

const server = createServer((socket) => {
  socket.once("data", (chunk) => {
    const firstLine = chunk.toString("utf8").split("\r\n")[0] ?? "";
    void log(`request ${firstLine}`);
    socket.end(
      `HTTP/1.1 200 OK\r\nContent-Type: ${contentType}\r\nContent-Length: ${body.length}\r\nConnection: close\r\n\r\n${body}`,
    );
  });
});

await new Promise<void>((resolve, reject) => {
  server.once("error", reject);
  server.listen(port, "127.0.0.1", () => resolve());
});
void log(`listening ${port} ${mode}`);
