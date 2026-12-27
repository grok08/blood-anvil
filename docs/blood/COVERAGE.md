# Parity register

One row per original task. These links identify the existing acceptance cases, fixtures and scene names. Read the corresponding Rust integration tests and the latest corrections in [desktop progress](../desktop/PROGRESS.md). Translate Rune mechanisms to Blood. The old allowed paths, Rust commands, status updates and stop instructions are historical. For 00.01 substitute Blood package isolation, locks, clean build and reproducibility. For 00.02–00.04 prove the new app's window, assets and rendering independently of the probe.

| ID | Owner | Wave | Reference acceptance card |
|---|---|---|---|
| 00.01 | host | A | [Pin the Blood package and toolchain](../desktop/phases/00-foundation/01-cargo-workspace.md) |
| 00.02 | host | A | [Open a deterministic native window](../desktop/phases/00-foundation/02-minimal-window.md) |
| 00.03 | host | A | [Load the Anvil palette and OpenMono](../desktop/phases/00-foundation/03-theme-fonts.md) |
| 00.04 | host | A | [Decide whether the renderer is viable](../desktop/phases/00-foundation/04-rendering-probe.md) |
| 01.01 | schema | A | [Define the shared wire types](../desktop/phases/01-client/01-protocol-core.md) |
| 01.02 | schema | A | [Decode the complete turn event union](../desktop/phases/01-client/02-turn-events.md) |
| 01.03 | schema | A | [Validate snapshots against Zod and Rust](../desktop/phases/01-client/03-snapshot-contracts.md) |
| 01.04 | transport | A | [Frame server-sent events correctly](../desktop/phases/01-client/04-sse-parser.md) |
| 01.05 | transport | A | [Implement basic REST operations](../desktop/phases/01-client/05-rest-client.md) |
| 01.06 | transport | A | [Open and control turn streams](../desktop/phases/01-client/06-turn-transport.md) |
| 02.01 | runtime | A | [Connect workers to the UI thread](../desktop/phases/02-shell/01-app-runtime.md) |
| 02.02 | shell | B | [Load the local catalog and threads](../desktop/phases/02-shell/02-startup.md) |
| 02.03 | shell | B | [Group and select conversations](../desktop/phases/02-shell/03-sidebar.md) |
| 02.04 | shell | B | [Select a model from the catalog](../desktop/phases/02-shell/04-model-picker.md) |
| 02.05 | shell | B | [Show the selected conversation](../desktop/phases/02-shell/05-timeline.md) |
| 03.01 | composer | B | [Edit and persist scoped drafts](../desktop/phases/03-chat/01-composer.md) |
| 03.02 | runtime | A | [Pace streamed output with one clock](../desktop/phases/03-chat/02-scheduler.md) |
| 03.03 | runtime | A | [Reduce events into live per-thread state](../desktop/phases/03-chat/03-turn-state.md) |
| 03.04 | chat | B | [Stream the first answer into the timeline](../desktop/phases/03-chat/04-send-turn.md) |
| 03.05 | chat | B | [Steer and interrupt a running turn](../desktop/phases/03-chat/05-steer-stop.md) |
| 03.06 | chat | B | [Resolve tool approvals inside chat](../desktop/phases/03-chat/06-approvals.md) |
| 03.07 | chat | B | [Prove recovery against the Anvil server](../desktop/phases/03-chat/07-chat-integration.md) |
| 04.01 | rich | B | [Render streaming and saved Markdown](../desktop/phases/04-answers/01-markdown.md) |
| 04.02 | answers | C | [Convert validated citations to local links](../desktop/phases/04-answers/02-citation-parser.md) |
| 04.03 | answers | C | [Open the correct source from a citation](../desktop/phases/04-answers/03-sources.md) |
| 04.04 | answers | C | [Summarize and expand the work behind an answer](../desktop/phases/04-answers/04-work-timeline.md) |
| 04.05 | answers | C | [Finish the answer action row](../desktop/phases/04-answers/05-answer-actions.md) |
| 05.01 | history | C | [Compute branches from the saved thread](../desktop/phases/05-history/01-dag.md) |
| 05.02 | history | C | [Switch siblings and start a branch](../desktop/phases/05-history/02-branch-switch.md) |
| 05.03 | history | C | [Fork a conversation into a new thread](../desktop/phases/05-history/03-fork.md) |
| 05.04 | history | C | [Rename and delete threads safely](../desktop/phases/05-history/04-thread-management.md) |
| 06.01 | memory | C | [Manage projects and thread membership](../desktop/phases/06-memory/01-projects.md) |
| 06.02 | memory | C | [Select the active thread’s memory mode](../desktop/phases/06-memory/02-memory-mode.md) |
| 06.03 | memory | C | [Inspect applied memory in context](../desktop/phases/06-memory/03-memory-inspector.md) |
| 06.04 | memory | C | [Edit the profile and temporal facts](../desktop/phases/06-memory/04-profile-facts.md) |
| 06.05 | memory | C | [Manage episodes and memory feedback](../desktop/phases/06-memory/05-memory-feedback.md) |
| 07.01 | transport | A | [Upload and retrieve attachment bytes](../desktop/phases/07-attachments/01-attachment-transport.md) |
| 07.02 | files | C | [Accept files from the picker and drop target](../desktop/phases/07-attachments/02-file-input.md) |
| 07.03 | files | C | [Manage attachment chips and removal](../desktop/phases/07-attachments/03-staging.md) |
| 07.04 | files | C | [Send files with a prompt or steer](../desktop/phases/07-attachments/04-attachment-send.md) |
| 08.01 | artifacts | C | [Normalize chart data and CSV](../desktop/phases/08-artifacts/01-chart-data.md) |
| 08.02 | artifacts | C | [Present completed artifacts consistently](../desktop/phases/08-artifacts/02-artifact-cards.md) |
| 08.03 | artifacts | C | [Display native charts and sortable tables](../desktop/phases/08-artifacts/03-chart-views.md) |
| 08.04 | artifacts | C | [Export artifacts and preview safe SVG](../desktop/phases/08-artifacts/04-artifact-export.md) |
| 08.05 | artifacts | C | [Provide a safe HTML preview path](../desktop/phases/08-artifacts/05-html-handoff.md) |
| 09.01 | services | C | [List and reload MCP servers](../desktop/phases/09-services/01-mcp-status.md) |
| 09.02 | services | C | [Change server availability and trust](../desktop/phases/09-services/02-mcp-settings.md) |
| 09.03 | services | C | [Connect and disconnect GitHub Copilot](../desktop/phases/09-services/03-copilot.md) |
| 09.04 | services | C | [Show provider usage and resets](../desktop/phases/09-services/04-quota.md) |
| 10.01 | compare | D | [Run a candidate against a saved answer](../desktop/phases/10-polish/01-comparison.md) |
| 10.02 | compare | D | [Restore or adopt a comparison result](../desktop/phases/10-polish/02-adopt-result.md) |
| 10.03 | preferences | C | [Navigate entirely by keyboard](../desktop/phases/10-polish/03-shortcuts.md) |
| 10.04 | preferences | C | [Persist appearance and server selection](../desktop/phases/10-polish/04-preferences.md) |
| 11.01 | quality | D | [Measure and tune long conversations](../desktop/phases/11-release/01-performance.md) |
| 11.02 | quality | D | [Verify keyboard and assistive access](../desktop/phases/11-release/02-accessibility.md) |
| 11.03 | release | D | [Supervise an optional local server](../desktop/phases/11-release/03-server-lifecycle.md) |
| 11.04 | release | D | [Produce a local Windows distribution](../desktop/phases/11-release/04-windows-package.md) |
| 11.05 | release | D | [Qualify the Windows build for handoff](../desktop/phases/11-release/05-release-check.md) |

For every original named test record a corresponding Blood test or an explicit platform-specific replacement with a reason. Include negative cases added in final phase reviews. Preserve equivalent user outcomes when a particular widget or implementation detail is platform-specific. A missing scenario is a gap.
