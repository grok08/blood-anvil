// Isolated loopback scripted server for transport lane tests.
// Spawned by Blood tests as `bun tests/transport/support/server.ts <scenario>`.
// Prints `PORT=<port>` first, then serves deterministic synthetic responses.
import net from "node:net";
import fs from "node:fs";

const scenario = process.argv[2] ?? "default";
const fixtureRoot = "../desktop/crates/anvil-client/tests/fixtures";

function fixtureJson(rel: string): any {
  return JSON.parse(fs.readFileSync(`${fixtureRoot}/${rel}`, "utf8"));
}

function fixtureEventText(name: string): string {
  const obj = fixtureJson(`events/success/${name}.json`);
  return JSON.stringify(obj);
}

function httpDateNow(): string {
  return "2026-12-17T00:00:00.000Z";
}

type Part = {
  name: string;
  filename: string | null;
  contentType: string | null;
  size: number;
  hex?: string;
  text?: string;
  allByte?: number | null;
  dispositionRaw: string;
};

type Recorded = {
  method: string;
  target: string;
  path: string;
  headers: Record<string, string>;
  headerNames: string[];
  accept: string | null;
  contentType: string | null;
  origin: string | null;
  bodyLen: number;
  bodyText: string | null;
  bodyHex: string | null;
  parts?: Part[];
};

const records: Recorded[] = [];
const waiters: Array<() => void> = [];

function notify() {
  for (const w of waiters.slice()) {
    try { w(); } catch { /* ignore */ }
  }
}

function waitFor(pred: () => boolean): Promise<void> {
  return new Promise((resolve) => {
    if (pred()) { resolve(); return; }
    const check = () => {
      if (pred()) {
        const i = waiters.indexOf(check);
        if (i >= 0) waiters.splice(i, 1);
        clearInterval(timer);
        resolve();
      }
    };
    const timer = setInterval(check, 10);
    waiters.push(check);
  });
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function fnv1a(buf: Buffer): string {
  let h = 0xcbf29ce484222325n;
  const prime = 0x100000001b3n;
  const mask = 0xffffffffffffffffn;
  for (let i = 0; i < buf.length; i++) {
    h ^= BigInt(buf[i]);
    h = (h * prime) & mask;
  }
  return h.toString(16).padStart(16, "0");
}

function parsePartHeaders(headerText: string): { name: string; filename: string | null; contentType: string | null; dispositionRaw: string } {
  let name = "";
  let filename: string | null = null;
  let contentType: string | null = null;
  let dispositionRaw = "";
  for (const line of headerText.split("\r\n")) {
    const c = line.indexOf(":");
    if (c < 0) continue;
    const key = line.slice(0, c).trim().toLowerCase();
    const value = line.slice(c + 1).trim();
    if (key === "content-disposition") {
      dispositionRaw = value;
      const nm = /(?:^|;\s*)name="([^"]*)"/.exec(value);
      if (nm) name = nm[1];
      const fm = /(?:^|;\s*)filename="([^"]*)"/.exec(value);
      if (fm) filename = fm[1];
    } else if (key === "content-type") {
      contentType = value;
    }
  }
  return { name, filename, contentType, dispositionRaw };
}

function parseMultipart(body: Buffer, boundary: string): Part[] {
  const delim = Buffer.from(`--${boundary}`);
  const positions: number[] = [];
  let at = 0;
  while (true) {
    const found = body.indexOf(delim, at);
    if (found < 0) break;
    positions.push(found);
    at = found + delim.length;
  }
  const parts: Part[] = [];
  for (let i = 0; i < positions.length; i++) {
    let start = positions[i] + delim.length;
    if (start + 1 < body.length && body[start] === 45 && body[start + 1] === 45) break;
    if (start + 1 < body.length && body[start] === 13 && body[start + 1] === 10) start += 2;
    else if (start < body.length && body[start] === 10) start += 1;
    else continue;
    let end: number;
    if (i + 1 < positions.length) {
      end = positions[i + 1];
      if (end >= 2 && body[end - 2] === 13 && body[end - 1] === 10) end -= 2;
    } else {
      end = body.length;
    }
    if (end < start) continue;
    const part = body.subarray(start, end);
    const headerEnd = part.indexOf("\r\n\r\n");
    if (headerEnd < 0) continue;
    const headers = part.subarray(0, headerEnd).toString("utf8");
    const payload = part.subarray(headerEnd + 4);
    const parsed = parsePartHeaders(headers);
    const p: Part = {
      name: parsed.name,
      filename: parsed.filename,
      contentType: parsed.contentType,
      size: payload.length,
      dispositionRaw: parsed.dispositionRaw,
    };
    if (payload.length <= 65536) {
      p.hex = payload.toString("hex");
    }
    p.allByte = payload.length > 0 && payload.every((b) => b === payload[0]) ? payload[0] : null;
    try {
      p.text = new TextDecoder("utf-8", { fatal: true }).decode(payload);
    } catch {
      p.text = undefined;
    }
    parts.push(p);
  }
  return parts;
}

function boundaryOf(contentType: string | undefined): string | null {
  if (!contentType) return null;
  const m = /boundary=([^;]+)/i.exec(contentType);
  return m ? m[1].trim() : null;
}

function rawResponse(socket: net.Socket, status: number, headers: Array<[string, string]>, body: Buffer | string = "") {
  if (socket.destroyed) return;
  const b = typeof body === "string" ? Buffer.from(body) : body;
  let head = `HTTP/1.1 ${status} ${statusText(status)}\r\n`;
  for (const [k, v] of headers) head += `${k}: ${v}\r\n`;
  head += "Connection: close\r\n";
  if (!headers.some(([k]) => k.toLowerCase() === "content-length" || k.toLowerCase() === "transfer-encoding")) {
    head += `Content-Length: ${b.length}\r\n`;
  }
  head += "\r\n";
  socket.write(head);
  if (b.length > 0) socket.write(b);
  socket.end();
}

function statusText(status: number): string {
  switch (status) {
    case 200: return "OK";
    case 201: return "Created";
    case 302: return "Found";
    case 404: return "Not Found";
    case 409: return "Conflict";
    case 413: return "Payload Too Large";
    case 500: return "Internal Server Error";
    case 502: return "Bad Gateway";
    case 503: return "Service Unavailable";
    default: return "Status";
  }
}

function json(socket: net.Socket, status: number, value: any) {
  rawResponse(socket, status, [["Content-Type", "application/json"]], JSON.stringify(value));
}

function startChunked(socket: net.Socket, contentType: string, status = 200) {
  if (socket.destroyed) return;
  socket.write(`HTTP/1.1 ${status} ${statusText(status)}\r\nContent-Type: ${contentType}\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n`);
}

function writeChunk(socket: net.Socket, data: Buffer | string) {
  if (socket.destroyed) return;
  const b = typeof data === "string" ? Buffer.from(data) : data;
  if (b.length === 0) return;
  socket.write(`${b.length.toString(16)}\r\n`);
  socket.write(b);
  socket.write("\r\n");
}

function endChunked(socket: net.Socket) {
  if (socket.destroyed) return;
  socket.write("0\r\n\r\n");
  socket.end();
}

function sseRecord(data: string): string {
  return `event: turn-event\ndata: ${data}\n\n`;
}

function sseEventText(name: string): string {
  return sseRecord(fixtureEventText(name));
}

function deltaJson(threadId: string, turnId: string, itemId: string, delta: string): string {
  return JSON.stringify({ type: "item/agentMessage/delta", threadId, turnId, itemId, delta });
}

function completedJson(threadId: string, turnId: string, status = "completed"): string {
  return JSON.stringify({ type: "turn/completed", threadId, turnId, status });
}

function healthBody(): string {
  return `{"ok":true,"version":"0.1.0"}`;
}

function catalogBody(): any {
  return {
    defaultModelId: "opencode-go/deepseek-v4.1-flash",
    models: [{
      id: "opencode-go/deepseek-v4.1-flash",
      provider: "opencode-go",
      tier: "fast",
      contextWindow: 128000,
      effectiveContextBudget: 96000,
      capabilities: { nativeReasoning: true, strictJsonSchema: false, parallelToolCalls: true, vision: false },
      calibration: {
        verbosityBias: "balanced",
        needsExplicitOutlineOnDeep: true,
        needsCriticOnDeep: true,
        recommendedTemperature: 0.2,
        maxToolSchemaDepth: 3,
      },
    }],
    skills: [{ name: "deep-research", description: "Research with citations." }],
    quota: null,
  };
}

function threadFixture(): any {
  return fixtureJson("snapshots/success/multi-branch-thread.json").thread;
}

function projectFixture(): any {
  return fixtureJson("projects/success/project.json");
}

function hasRecord(pred: (r: Recorded) => boolean): boolean {
  return records.some(pred);
}

function multipartRecord(req: Recorded, id: string): any {
  const file = (req.parts ?? []).find((p) => p.name === "file");
  const thread = (req.parts ?? []).find((p) => p.name === "threadId");
  const filename = file?.filename ?? "unknown.bin";
  const mime = file?.contentType ?? "application/octet-stream";
  const size = file?.size ?? 0;
  const kind = mime.startsWith("image/") ? "image" : mime === "text/plain" ? "text" : mime === "text/csv" ? "csv" : mime === "application/pdf" ? "pdf" : "binary";
  return {
    attachment: {
      id,
      threadId: thread?.text ?? null,
      turnId: null,
      filename,
      mimeType: mime,
      sizeBytes: size,
      kind,
      createdAt: httpDateNow(),
    },
  };
}

async function handle(socket: net.Socket, req: Recorded) {
  const path = req.path;
  const target = req.target;
  switch (scenario) {
    case "rest_health_catalog": {
      if (path === "/api/health") rawResponse(socket, 200, [["Content-Type", "application/json"]], healthBody());
      else if (path === "/api/models") rawResponse(socket, 200, [["Content-Type", "application/json"]], JSON.stringify(catalogBody()));
      else json(socket, 404, { error: "NotFound", message: "unknown" });
      return;
    }
    case "rest_listing": {
      if (path === "/api/projects") json(socket, 200, { projects: [projectFixture()] });
      else if (path === "/api/threads") json(socket, 200, { threads: [threadFixture()] });
      else if (path === "/api/threads/thr_branch") rawResponse(socket, 200, [["Content-Type", "application/json"]], JSON.stringify(fixtureJson("snapshots/success/multi-branch-thread.json")));
      else if (path === "/api/threads/thr_minimal") rawResponse(socket, 200, [["Content-Type", "application/json"]], JSON.stringify(fixtureJson("snapshots/success/null-route-default-arrays.json")));
      else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "rest_thread_writes": {
      let body: any = {};
      try { body = JSON.parse(req.bodyText ?? "{}"); } catch { body = {}; }
      if (req.method === "POST" && path === "/api/threads") {
        const t = threadFixture();
        t.id = "thr_created";
        if (body.title !== undefined) t.title = body.title;
        if (body.memoryMode !== undefined) t.memoryMode = body.memoryMode;
        if (body.projectId === null) t.projectId = null;
        else if (typeof body.projectId === "string") t.projectId = body.projectId;
        json(socket, 201, { thread: t });
      } else if (req.method === "POST" && path.endsWith("/revert")) {
        rawResponse(socket, 200, [["Content-Type", "application/json"]], JSON.stringify(fixtureJson("snapshots/success/multi-branch-thread.json")));
      } else if (req.method === "POST" && path.endsWith("/fork")) {
        rawResponse(socket, 200, [["Content-Type", "application/json"]], JSON.stringify(fixtureJson("snapshots/success/multi-branch-thread.json")));
      } else if (req.method === "PATCH") {
        const t = threadFixture();
        t.title = body.title !== undefined ? body.title : "Renamed";
        t.memoryMode = body.memoryMode !== undefined ? body.memoryMode : "incognito";
        if (body.projectId === null) t.projectId = null;
        else if (typeof body.projectId === "string") t.projectId = body.projectId;
        else t.projectId = "proj_anvil";
        json(socket, 200, { thread: t });
      } else if (req.method === "DELETE") {
        json(socket, 200, { deleted: true });
      } else {
        json(socket, 404, { error: "NotFound", message: "missing" });
      }
      return;
    }
    case "rest_project_writes": {
      const p = projectFixture();
      if (req.method === "POST") {
        try {
          const body = JSON.parse(req.bodyText ?? "{}");
          p.name = body.name ?? p.name;
          p.description = body.description ?? p.description;
          p.customInstructions = body.customInstructions ?? p.customInstructions;
        } catch { /* ignore */ }
        json(socket, 201, { project: p });
      } else if (req.method === "PATCH") {
        try {
          const body = JSON.parse(req.bodyText ?? "{}");
          if (body.name !== undefined) p.name = body.name;
          if (body.description !== undefined) p.description = body.description;
          if (body.customInstructions !== undefined) p.customInstructions = body.customInstructions;
        } catch { /* ignore */ }
        json(socket, 200, { project: p });
      } else if (req.method === "DELETE") {
        json(socket, 200, { deleted: true });
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "rest_redirect": {
      rawResponse(socket, 302, [["Location", "http://example.com/elsewhere"]]);
      return;
    }
    case "rest_error_404": {
      json(socket, 404, { error: "NotFound", message: "private-value" });
      return;
    }
    case "rest_error_409": {
      json(socket, 409, { error: "SteerConflictError", message: "Another turn is active on this thread" });
      return;
    }
    case "rest_error_503": {
      rawResponse(socket, 503, [["Content-Type", "text/plain"]], "plain failure");
      return;
    }
    case "rest_error_502_huge": {
      rawResponse(socket, 502, [["Content-Type", "text/plain"]], "gateway failure ".repeat(600));
      return;
    }
    case "rest_schema_bad_json": {
      rawResponse(socket, 200, [["Content-Type", "application/json"]], "not json");
      return;
    }
    case "rest_schema_false_deleted": {
      rawResponse(socket, 200, [["Content-Type", "application/json"]], `{"deleted":false}`);
      return;
    }
    case "rest_schema_bad_threads": {
      rawResponse(socket, 200, [["Content-Type", "application/json"]], `{"threads":"not-an-array"}`);
      return;
    }
    case "rest_bad_health_shape": {
      rawResponse(socket, 200, [["Content-Type", "application/json"]], `{"ok":"yes","version":"0.1.0"}`);
      return;
    }
    case "rest_bad_utf8": {
      rawResponse(socket, 200, [["Content-Type", "application/json"]], Buffer.from([0xff, 0xfe, 0xfd]));
      return;
    }
    case "rest_truncated_then_ok": {
      const count = records.filter((r) => r.path === "/api/health").length;
      if (count === 1) {
        rawResponse(socket, 200, [["Content-Type", "application/json"], ["Content-Length", "20"]], "short");
      } else {
        rawResponse(socket, 200, [["Content-Type", "application/json"]], healthBody());
      }
      return;
    }
    case "rest_malicious_length": {
      rawResponse(socket, 200, [["Content-Type", "application/json"], ["Content-Length", "999999999000"]], "");
      return;
    }
    case "rest_oversize_length": {
      rawResponse(socket, 200, [["Content-Type", "application/json"], ["Content-Length", "8388609"]], "");
      return;
    }
    case "rest_chunked_ok": {
      startChunked(socket, "application/json");
      const body = healthBody();
      for (let i = 0; i < body.length; i += 7) {
        writeChunk(socket, body.slice(i, i + 7));
      }
      endChunked(socket);
      return;
    }
    case "rest_chunked_truncated": {
      startChunked(socket, "application/json");
      writeChunk(socket, `{"ok":true,`);
      socket.end();
      return;
    }
    case "rest_chunked_bad_size": {
      startChunked(socket, "application/json");
      socket.write("zzzz\r\n");
      socket.end();
      return;
    }
    case "rest_chunked_huge": {
      startChunked(socket, "application/json");
      socket.write("900000\r\n");
      setTimeout(() => { if (!socket.destroyed) socket.end(); }, 100);
      return;
    }
    case "rest_conflict_headers": {
      rawResponse(socket, 200, [["Content-Type", "application/json"], ["Content-Length", "2"], ["Content-Length", "3"]], "{}");
      return;
    }
    case "rest_no_length_close": {
      // No Content-Length: body ends at connection close.
      socket.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nConnection: close\r\n\r\n");
      socket.write(healthBody());
      socket.end();
      return;
    }
    case "rest_delayed": {
      await sleep(180);
      rawResponse(socket, 200, [["Content-Type", "application/json"]], healthBody());
      return;
    }
    case "stream_control_gate": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        await waitFor(() => hasRecord((r) => r.method === "GET" && r.path === "/api/health"));
        const good = `event: turn-event\ndata: ${deltaJson("thr_01", "trn_01", "itm_01", "Hello")}\n\n` + sseRecord(completedJson("thr_01", "trn_01"));
        for (let i = 0; i < good.length; i += 5) {
          writeChunk(socket, good.slice(i, i + 5));
        }
        endChunked(socket);
      } else if (path === "/api/health") {
        rawResponse(socket, 200, [["Content-Type", "application/json"]], healthBody());
      } else {
        json(socket, 404, { error: "NotFound", message: "missing" });
      }
      return;
    }
    case "stream_fragmented": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        const payload = ": keep-alive\r\n\r\n" +
          sseRecord(deltaJson("thr_01", "trn_01", "itm_01", "café — 日本語 🚀 λ")) +
          ": heartbeat\n\n" +
          sseRecord(deltaJson("thr_01", "trn_01", "itm_01", " tail")) +
          sseRecord(completedJson("thr_01", "trn_01"));
        const bytes = Buffer.from(payload, "utf8");
        let at = 0;
        let step = 0;
        while (at < bytes.length) {
          const n = Math.min(3 + (step % 4), bytes.length - at);
          writeChunk(socket, bytes.subarray(at, at + n));
          at += n;
          step += 1;
          if (step % 17 === 0) await sleep(8);
        }
        endChunked(socket);
      } else {
        json(socket, 404, { error: "NotFound", message: "missing" });
      }
      return;
    }
    case "stream_steer_valid": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        await waitFor(() => hasRecord((r) => r.path.endsWith("/steer")));
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_01")));
        endChunked(socket);
      } else if (req.method === "POST" && path.endsWith("/steer")) {
        startChunked(socket, "text/event-stream");
        await waitFor(() => hasRecord((r) => r.path.endsWith("/turns")));
        writeChunk(socket, sseRecord(deltaJson("thr_01", "trn_02", "itm_steer", "Steered answer")));
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_02")));
        endChunked(socket);
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_steer_refused": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, sseRecord(deltaJson("thr_01", "trn_01", "itm_01", "Hello")));
        await waitFor(() => hasRecord((r) => r.path.endsWith("/steer")));
        await sleep(15);
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_01")));
        endChunked(socket);
      } else if (path.endsWith("/steer")) {
        json(socket, 409, { error: "SteerConflictError", message: "Another turn is active on this thread" });
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_steer_cut_short": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        await waitFor(() => hasRecord((r) => r.path.endsWith("/steer")));
        await sleep(15);
        writeChunk(socket, sseRecord(deltaJson("thr_01", "trn_01", "itm_01", "Hello")));
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_01")));
        endChunked(socket);
      } else if (path.endsWith("/steer")) {
        startChunked(socket, "application/json", 409);
        writeChunk(socket, `{"error":"SteerConflictError","message":"Another turn is active"`);
        await sleep(10);
        socket.destroy();
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_steer_json": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        await waitFor(() => hasRecord((r) => r.path.endsWith("/steer")));
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_01")));
        endChunked(socket);
      } else if (path.endsWith("/steer")) {
        rawResponse(socket, 200, [["Content-Type", "application/json"]], "{}");
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_controls": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, sseEventText("tool-approvalRequired"));
        await waitFor(() => hasRecord((r) => r.path.endsWith("/interrupt")) && hasRecord((r) => r.path.includes("/approvals/")));
        await sleep(15);
        writeChunk(socket, sseEventText("turn-completed"));
        endChunked(socket);
      } else if (path.includes("/approvals/")) {
        json(socket, 404, { error: "NotFound", message: "Pending tool approval \"apr_01\" not found or expired" });
      } else if (path.endsWith("/interrupt")) {
        json(socket, 200, { interrupted: false });
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_interrupt_true": {
      if (path.endsWith("/interrupt")) json(socket, 200, { interrupted: true });
      else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_truncated": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, ": keep-alive\n\n");
        writeChunk(socket, sseRecord(deltaJson("thr_01", "trn_01", "itm_01", "Hello")));
        endChunked(socket);
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_reset": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, sseRecord(deltaJson("thr_01", "trn_01", "itm_01", "before reset")));
        writeChunk(socket, 'data: {"type":"item/agentMessage/delta"');
        await sleep(20);
        try {
          (socket as any).resetAndDestroy();
        } catch {
          socket.destroy();
        }
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_no_final_blank": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, `event: turn-event\ndata: ${deltaJson("thr_01", "trn_01", "itm_01", "flushed")}`);
        endChunked(socket);
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_unknown": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, sseRecord(deltaJson("thr_01", "trn_01", "itm_01", "before")));
        writeChunk(socket, sseRecord(JSON.stringify({ type: "tool/progress", threadId: "thr_01", turnId: "trn_01", percent: 42 })));
        writeChunk(socket, sseRecord(deltaJson("thr_01", "trn_01", "itm_01", "after")));
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_01")));
        endChunked(socket);
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_malformed": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, sseRecord(deltaJson("thr_01", "trn_01", "itm_01", "ok")));
        writeChunk(socket, sseRecord("{not json}"));
        await sleep(50);
        endChunked(socket);
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "stream_heartbeat": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        for (let i = 0; i < 3; i++) {
          writeChunk(socket, ": keep-alive\n\n");
          await sleep(35);
        }
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_01")));
        endChunked(socket);
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "id_encoding": {
      if (req.method === "POST" && path.endsWith("/turns")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_01")));
        endChunked(socket);
      } else if (req.method === "POST" && path.endsWith("/steer")) {
        startChunked(socket, "text/event-stream");
        writeChunk(socket, sseRecord(completedJson("thr_01", "trn_02")));
        endChunked(socket);
      } else if (req.method === "POST" && path.endsWith("/interrupt")) {
        json(socket, 200, { interrupted: true });
      } else if (req.method === "POST" && path.includes("/approvals/")) {
        json(socket, 200, { resolved: true });
      } else json(socket, 404, { error: "NotFound", message: "missing" });
      return;
    }
    case "attach_binary": {
      if (req.method === "POST" && path === "/api/attachments") {
        json(socket, 201, multipartRecord(req, "att_binary01"));
      } else if (req.method === "GET" && path.startsWith("/api/attachments/")) {
        const bytes = fs.readFileSync("fixtures/transport/binary.bin");
        rawResponse(socket, 200, [
          ["Content-Type", "application/octet-stream"],
          ["Content-Disposition", 'inline; filename="binary.bin"'],
          ["X-Content-Type-Options", "nosniff"],
        ], bytes);
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_unicode": {
      if (req.method === "POST" && path === "/api/attachments") {
        json(socket, 201, multipartRecord(req, "att_unicode1"));
      } else if (req.method === "GET" && path.startsWith("/api/attachments/")) {
        rawResponse(socket, 200, [
          ["Content-Type", "application/octet-stream"],
          ["Content-Disposition", 'inline; filename="café-日本語 résumé.bin"'],
        ], Buffer.from([0, 255, 65]));
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_unsafe": {
      if (req.method === "POST" && path === "/api/attachments") {
        json(socket, 201, multipartRecord(req, "att_unsafe01"));
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_20mib": {
      if (req.method === "POST" && path === "/api/attachments") {
        json(socket, 201, multipartRecord(req, "att_exact001"));
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_413": {
      if (req.method === "POST" && path === "/api/attachments") {
        json(socket, 413, { error: "PayloadTooLarge", message: "Attachment exceeds 20 MB limit" });
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_404": {
      json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_409_then_ok": {
      if (req.method === "DELETE" && path.includes("att_linked01")) {
        json(socket, 409, { error: "Conflict", message: "Attachment is already linked to a turn" });
      } else if (req.method === "DELETE") {
        json(socket, 200, { deleted: true });
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_delete_false": {
      json(socket, 200, { deleted: false });
      return;
    }
    case "attach_download_escape": {
      if (req.method === "GET" && path.startsWith("/api/attachments/")) {
        rawResponse(socket, 200, [
          ["Content-Type", "text/plain; charset=utf-8"],
          ["Content-Disposition", "inline; filename*=UTF-8''caf%C3%A9.txt"],
        ], "hi");
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_download_disposition": {
      if (req.method === "GET" && path.startsWith("/api/attachments/")) {
        const id = path.slice("/api/attachments/".length);
        const headersFor: Record<string, string> = {
          xfilename: 'inline; xfilename="wrong.bin"; filename="right.bin"',
          quoted: 'inline; filename="caf\\é.bin"',
          note: 'inline; note="filename=\\"evil.bin\\""; filename="right.bin"',
          star: `inline; filename*=UTF-8''wrong.bin; filename="right.bin"`,
          starfallback: `inline; xfilename="wrong.bin"; filename*=UTF-8''caf%C3%A9.bin`,
          unicode: 'inline; filename="日本語.bin"',
          escaped: 'inline; filename="a\\"b\\\\c.bin"',
        };
        const cd = headersFor[id] ?? 'inline; filename="fallback.bin"';
        rawResponse(socket, 200, [
          ["Content-Type", "application/octet-stream"],
          ["Content-Disposition", cd],
        ], Buffer.from([1, 2, 3]));
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_download_oversize": {
      if (req.method === "GET" && path.startsWith("/api/attachments/")) {
        rawResponse(socket, 200, [
          ["Content-Type", "application/octet-stream"],
          ["Content-Length", "20971521"],
        ], "");
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_download_truncated": {
      if (req.method === "GET" && path.startsWith("/api/attachments/")) {
        rawResponse(socket, 200, [
          ["Content-Type", "application/octet-stream"],
          ["Content-Length", "5"],
        ], "hi");
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "attach_boundary_collision": {
      if (req.method === "POST" && path === "/api/attachments") {
        json(socket, 201, multipartRecord(req, "att_bdx01"));
      } else json(socket, 404, { error: "NotFound", message: "Attachment not found" });
      return;
    }
    case "default": {
      json(socket, 200, { ok: true });
      return;
    }
    default: {
      json(socket, 404, { error: "NotFound", message: `unknown scenario ${scenario}` });
      return;
    }
  }
}

function processRequest(socket: net.Socket, rawHead: string, body: Buffer) {
  const lines = rawHead.split("\r\n");
  const requestLine = lines[0] ?? "";
  const firstSpace = requestLine.indexOf(" ");
  const lastSpace = requestLine.lastIndexOf(" ");
  if (firstSpace < 0 || lastSpace <= firstSpace) {
    socket.destroy();
    return;
  }
  const method = requestLine.slice(0, firstSpace);
  const target = requestLine.slice(firstSpace + 1, lastSpace);
  const path = target.split("?")[0];
  const headers: Record<string, string> = {};
  const headerNames: string[] = [];
  for (let i = 1; i < lines.length; i++) {
    const c = lines[i].indexOf(":");
    if (c < 0) continue;
    const key = lines[i].slice(0, c).trim().toLowerCase();
    const value = lines[i].slice(c + 1).trim();
    headerNames.push(key);
    headers[key] = value;
  }
  if (path === "/__recorded") {
    rawResponse(socket, 200, [["Content-Type", "application/json"]], JSON.stringify({ requests: records }));
    return;
  }
  const rec: Recorded = {
    method,
    target,
    path,
    headers,
    headerNames,
    accept: headers["accept"] ?? null,
    contentType: headers["content-type"] ?? null,
    origin: headers["origin"] ?? null,
    bodyLen: body.length,
    bodyText: null,
    bodyHex: null,
  };
  try {
    rec.bodyText = new TextDecoder("utf-8", { fatal: true }).decode(body);
  } catch {
    rec.bodyText = null;
  }
  if (body.length <= 65536) {
    rec.bodyHex = body.toString("hex");
  }
  const ct = headers["content-type"];
  if (ct && ct.toLowerCase().startsWith("multipart/form-data")) {
    const boundary = boundaryOf(ct);
    if (boundary) rec.parts = parseMultipart(body, boundary);
    rec.bodyText = null;
  }
  records.push(rec);
  notify();
  Promise.resolve(handle(socket, rec)).catch((err) => {
    try {
      process.stderr.write(`server error: ${String(err)}\n`);
    } catch { /* ignore */ }
    if (!socket.destroyed) socket.destroy();
  });
}

const server = net.createServer((socket) => {
  let chunks: Buffer[] = [];
  let received = 0;
  let headerDone = false;
  let headerText = "";
  let contentLength = 0;
  let handled = false;
  socket.on("data", (chunk: Buffer) => {
    if (handled) return;
    chunks.push(chunk);
    received += chunk.length;
    if (!headerDone) {
      const joined = Buffer.concat(chunks);
      const idx = joined.indexOf("\r\n\r\n");
      if (idx < 0) {
        chunks = [joined];
        return;
      }
      headerText = joined.subarray(0, idx).toString("utf8");
      const cl = /^content-length:\s*(\d+)/im.exec(headerText);
      contentLength = cl ? parseInt(cl[1], 10) : 0;
      const rest = joined.subarray(idx + 4);
      chunks = rest.length > 0 ? [rest] : [];
      received = rest.length;
      headerDone = true;
    }
    if (headerDone && received >= contentLength) {
      handled = true;
      const full = chunks.length === 1 ? chunks[0] : Buffer.concat(chunks, received);
      const body = full.subarray(0, contentLength);
      processRequest(socket, headerText, body);
    }
  });
  socket.on("error", () => { /* client may close mid-stream */ });
});

server.on("error", (err) => {
  process.stderr.write(`server listen error: ${String(err)}\n`);
  process.exit(1);
});

server.listen(0, "127.0.0.1", () => {
  const addr = server.address();
  if (addr && typeof addr === "object") {
    process.stdout.write(`PORT=${addr.port}\n`);
  } else {
    process.stderr.write("no address\n");
    process.exit(1);
  }
});
