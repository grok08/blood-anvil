# Host rendering fixtures

`schema`-free copies of the read-only reference rendering fixtures, kept in
the host lane so isolated lane tests can read them relative to the package
working directory:

- `answer.md` — identical to `apps/desktop/tests/fixtures/rendering/answer.md`
- `charts.spec` — identical to `apps/desktop/tests/fixtures/rendering/charts.spec`

`src/host/rendering.blood` embeds the same content as constants so production
scenes never touch the filesystem or reference checkout; the tests assert the
fixtures and embedded constants stay in sync.
