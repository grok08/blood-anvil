# Blood Anvil fork instructions

This checkout is an independent desktop port. All orchestration and implementation belongs exclusively in `C:\Users\Umesh Chandra\pet-peeves\blood-anvil` on `blood/implementation`. Run `./scripts/blood/preflight.ps1` from the fork root before writing. On mismatch stop and report. Never use sibling checkouts or their live servers, profiles, environment files, credentials or Git metadata. No remotes, publishing, push, linked worktrees or changes to main. Restrict worker writes to the assigned lane. Only the lead commits.

Read [the orchestration brief](docs/blood/ORCHESTRATOR.md), [implementation plan](docs/blood/PLAN.md), [contracts](docs/blood/CONTRACTS.md), [ownership](docs/blood/LANES.md) and [coverage](docs/blood/COVERAGE.md). Keep implementation in `apps/desktop-blood/`, new scripts in `scripts/blood/` and tracking in `docs/blood/`. The existing Rust client, server, web app, packages, probes and historical desktop docs are read-only references. Original phase cards define behaviors. Their edit paths, stop instructions, approvals and existing pass results apply only to the old implementation.

For a requested DeepSeek delegation call `delegate_task` with `target: { providerInstanceId: "opencode", model: "opencode-go/deepseek-v4.1-flash", options: { variant: "high" } }`. Do not substitute another model. Only delegate when requested by the user or the active orchestration assignment. Workers never recursively delegate.

# Anvil repository guide

Read these files before changing matching subsystems:

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): locked Bun/Hono/Drizzle/Vite stack, module dependency rules, `TurnEvent` protocol, and Milestone 0 through Milestone 4 exit gates. Read before adding dependencies, creating packages, or designing cross-package interfaces.
- [docs/ENGINEERING_LESSONS.md](docs/ENGINEERING_LESSONS.md): verified wire-protocol facts, Bun 1.4 / TypeScript 7 / Zod v4 gotchas, search/extraction/citation traps, and eval benchmark rules from prior sessions. Read before editing `packages/models`, `packages/tools`, `packages/engine`, `packages/evals`, provider adapters, or benchmark rubrics.

Verification commands (use `;` between commands in Windows PowerShell 5.1):

- `bun test` runs all workspace tests.
- `bun run typecheck` runs `tsc --noEmit` across every workspace package.

Session wrap-up:

- When the user ends or wraps up a session ("end session", "finish session", "wrap up", "done for today", or "capture lessons"), run [.agents/skills/session-retro/SKILL.md](.agents/skills/session-retro/SKILL.md) before closing out.

