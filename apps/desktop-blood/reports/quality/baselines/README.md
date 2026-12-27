# Quality visual baselines

Baselines are intentionally not fabricated in this isolated worker checkout.

After the lead integrates the real `long-chat`, `accessibility` and `rendering`
scenes and the `--theme`, `--size` and `--scale` flags, generate the 28
`quality-visual-v1` captures in one deterministic run:

```powershell
pwsh -File apps/desktop-blood/tests/quality/tools/visual_regression.ps1 `
  -Exe target/blood-check/anvil-blood.exe `
  -OutputDir target/blood-check/runs/quality-visual/visual `
  -UpdateBaseline
```

Then review the generated `*.png` and `*.tree.json` pairs, commit only the small
sanitized baseline set under `apps/desktop-blood/reports/quality/baselines/visual/`,
and rerun without `-UpdateBaseline`. Until then the harness exits `2` (blocked:
missing baseline) rather than reporting a false pass.
