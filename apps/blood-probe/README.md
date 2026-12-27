# Anvil on Blood — Windows feasibility, 2026-12-27

**Proceed with a limited prototype. Keep Rune as the shipping candidate.** The Windows build and basic interaction risks are lower than the upstream experimental label suggested. The largest remaining question is native rich text with live incremental updates.

## Observations

Tested from Anvil f5e15c9 with [Blood 0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25) for Windows x64, LLVM 21.1.8, Visual Studio Build Tools 2022 17.14.34 and Windows SDK 10.0.26100.0. Packages locked to 427981f4d5a53da52eaa1f70b75170bd23c2de46. [Windows support is experimental](https://github.com/anomalyco/blood/blob/v0.0.25/docs/windows-bootstrap.md). No Rust toolchain was needed for these probes. Blood UI uses native C sources through FFI.

- The standalone probe built, loaded D3D12, Intel graphics modules and DirectWrite, responded to messages and exited with code 0. Module presence alone does not identify the active GPU adapter.
- One smoke run measured 366 ms from process launch to a window handle, 134,934,528 bytes working set for five rows and 143,945,728 for 1,000. EXE size was 1,311,232 bytes. The harness starts hidden and explicitly shows the window. Handle time excludes presentation. No direct speed or memory comparison with the full Rune app is valid.
- Windows UI Automation exposed the final sample row. Synthetic text input survived the switch to 1,000 plain rows and twelve wheel events. Row one moved 432 physical pixels. This tests scrolling and state, not frame pacing or virtualization. The harness assumes the default window layout on the primary display.
- Two conversion tests passed for Markdown with code and a link to HTML, and Mermaid to labeled SVG. Neither format was drawn in the window.
- The real Anvil server and TurnEngine ran on an ephemeral loopback port with in-memory SQLite and a synthetic model. The Bun runner supplied a request to the Blood Winsock client and withheld the second delta until the first arrived via Blood stdout. HTTP 200, SSE content type, both deltas and turn/completed arrived. The client forwards raw bytes. HTTP decoding, SSE framing, JSON validation, cancellation, and streaming into the UI remain separate work. The runner uses ASCII markers and is only a smoke test. Server typecheck passed.

## Reproduce

Use PowerShell 7 in an x64 Visual Studio developer shell at the repository root. Put Blood, clang and lld-link on the process PATH. With the locally unpacked tools in this worktree, run the following.

```powershell
& 'C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/Common7/Tools/Launch-VsDevShell.ps1' -Arch amd64 -HostArch amd64 -SkipAutomaticLocation
$root = "$pwd\target\blood-check"
New-Item -ItemType Directory -Force $root
$env:Path = "$root\bin;$root\llvm\bin;$env:Path"
bun install --frozen-lockfile --ignore-scripts
Push-Location apps/blood-probe
blood check
blood build -o "$root\anvil-probe.exe"
Push-Location wire
blood check
blood build -o "$root\wire.exe"
Pop-Location
Push-Location rich
blood test
Pop-Location
Pop-Location
./apps/blood-probe/smoke.ps1
bun apps/server/blood-probe.ts
bun run --filter '@anvil/server' typecheck
```

Without the developer shell Clang missed math.h and Blood reported a generic depfile error compiling d3d12_win.c. Check the SDK include paths first. The generated tools and EXEs are local only.

## Before approving a rewrite

Require one integrated stream with cancellation, selectable styled Markdown and code, clickable citations, diagrams, math and charts. Test multiline editing, IME, clipboard, keyboard navigation and a real screen reader. Measure frame times on mixed long histories, visible startup and idle memory against an equivalent Rune scene. Verify a packaged build on a clean machine. None of those gates passed by implication from these smoke tests.
