# History lane fixtures

Behavioral IDs 05.01-05.04 use deterministic synthetic in-memory fixtures
defined in `tests/history/support.blood` (`branch_tree`, `snapshot_with`,
`make_turn`, `summary`) and the fork/manage builders in
`tests/history/fork_tests.blood` and `tests/history/thread_tests.blood`.

They mirror the shapes of the read-only reference fixtures
`apps/desktop/crates/anvil-client/tests/fixtures/snapshots/success/multi-branch-thread.json`
and `apps/desktop/tests/fixtures/history/fixture.ts` without reading,
copying or mutating them at test time. No fixture here contains real
credentials, user data, prompts from a live account or network endpoints.
