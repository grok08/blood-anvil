# OpenMono host fixtures

These SFNT (`.ttf`) faces are lane-owned conversions of the bundled OpenMono
1.001 WOFF2 assets in `apps/web/public/fonts/openmono-1.001/`:

- `OpenMono-Regular.ttf` ← `OpenMono-Regular.woff2`
- `OpenMono-Bold.ttf` ← `OpenMono-Bold.woff2`
- `OpenMono-Italic.ttf` ← `OpenMono-Italic.woff2`

The pinned Windows `ui` package loads faces through DirectWrite, which reads
SFNT font files and does not decode WOFF2. Converting the existing licensed
faces preserves the Anvil typography without adding a dependency or modifying
`package.blood`/`package.lock`. The conversion was performed with fontTools
4.66.0 (WOFF2 decompression via Node zlib Brotli, no table subsetting or
renaming); the faces retain their original family names and glyph coverage
(5,378/5,378/5,383 glyphs). `OFL.txt` is copied verbatim from the reference
font directory and must ship with the faces.

`anvil.host.register_fonts` registers the three faces into `ui.FACE_USER` slots
16/17/18. If a face is missing or rejected by the host, the corresponding code
sample falls back to the system monospace slot (`ui.FACE_MONO`) and the semantic
tree reports `"openmono": "Cascadia Mono (fallback)"` or
`"OpenMono (partial fallback)"`; no silent claim of bundled rendering is made.
