# Quality lane fixtures

Deterministic, synthetic fixtures for tasks 11.01 and 11.02. No personal data,
credentials, network endpoints, live accounts or persisted profiles are used.

| File | Format | Purpose |
| --- | --- | --- |
| `long_chat_1000.txt` | key=value lines; `\n` decodes to newline; `{n}` expands to turn ordinal | Mixed 1,000-turn conversation fixture (revision `quality-2026-12-27-r1`) with 12 answer variants and a 120-chunk streaming tail. Variants cover plain prose, bullets, ordered steps, Rust code, table, validated citation, heading/quote, link/inline code, inline+fenced math, Mermaid, inert HTML artifact, and multilingual/bidi/long token text. |
| `keyboard_scenarios.txt` | `id \| sequence \| expected \| evidence` | Twelve keyboard-only certification scenarios: send, steer, approval, source drawer, export, quick switcher, memory menu, disabled controls, modal focus, virtualized long chat, reduced motion and error announcement. |
| `uia_expectations.txt` | `id \| scene \| name fragment \| invokable \| focusable \| notes` | Live Windows UI Automation assertions for the `accessibility` and `long-chat` scenes. |
| `screen_reader_checklist.txt` | `id \| narration expectation \| evidence required \| notes` | Manual live Narrator/NVDA checklist. Never auto-passed; operator evidence is tracked separately by `manual_evidence.ps1`. |
| `visual_matrix.txt` | metadata `# key=value`; cases `case_id \| scene \| theme \| scale \| width \| height \| flags` | 28 visual/tree regression cases over `long-chat`, `accessibility` and `rendering`, light and dark themes, 100% and 120% text scale, wide (1024x720), compact (720x640) and narrow (480x720). |
| `benchmark_matrix.txt` | metadata `# key=value`; cases `case_id \| kind \| scene \| theme \| scale \| width \| height \| repetitions` | 17 benchmark cases covering startup (first handle/tree/interactive), memory, idle CPU, render/settle, scroll and input latency with warmup 1 and at least 5 repetitions. |

The canonical fixture parser and invariant checks live in
`apps/desktop-blood/src/quality/fixture.blood` and are exercised by
`tests/quality/fixture_tests.blood`. The live harness scripts in
`tests/quality/tools/` read the pipe-delimited files directly.

`long_chat_1000.txt` must be parsed deterministically: 1,000 sequential turns on
one parent chain, every declared variant represented (first four variants 84
turns, remaining eight 83), 83 turns each with sources, memory citations and
artifacts, and a lossless 120-chunk burst. Unknown extra keys are ignored so
additive fixture fields do not break older parsers.
