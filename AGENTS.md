# sefaz_danfe

Elixir library: **DANFE, DANFE NFC-e, DACTE and DAMDFE as PDF**, from the authorized XML. It never
talks to the SEFAZ.

## Stack

- Elixir `~> 1.20` / OTP **29**, stdlib `JSON`
- `sefaz_nfe` reads the XML, `typst` (precompiled NIF) draws the PDF, `telemetry` for the span

## Rules

- Facade is `SefazDanfe` only (`render/2`, `data/2`).
- Typst is called in one place: `SefazDanfe.Renderer`. Templates are static
  (`priv/templates/*.typ`, `@external_resource`); the data goes in as JSON, never into the markup.
- Fonts are found through `Application.app_dir(:sefaz_danfe, "priv/fonts")`, never from the cwd.
- Code, names and docs in English; the text printed on the PDFs stays in Portuguese.
- No Ecto, Phoenix or app-specific code. Tests use static XML in `test/fixtures/xml` (synthetic data
  only, never a real CNPJ, CPF or name).
- Before finishing: `mix precommit` (format, compile with warnings as errors, credo --strict, test)
  and `mix dialyzer`.

## Golden tests

- `test/golden/golden_test.exs` renders the catalogue of `test/support/golden.ex` (a fixture XML plus
  options per case) and compares the normalized PDF text with `test/golden/expected/<case>.txt`
  (always runs) and a 50 dpi gray raster (`pdftoppm -gray`) with
  `test/golden/expected/<case>-<page>.pgm.gz` (tag `:golden_image`). A page passes while at most
  0.5% of its pixels move by more than 48 of 255.
- After an intended layout change, rewrite the expected files with
  `GOLDEN_UPDATE=1 mix test test/golden`, review the diff of the `.txt` files and look at the
  rasters (`gunzip -c X.pgm.gz > X.pgm`), then commit them.
- `test/golden/barcode_decode_test.exs` (tag `:barcode_decode`) rasterizes at 300 dpi and decodes the
  CODE-128 and QR codes with `zbarimg`.
- Both tags are excluded when `pdftoppm` (poppler-utils) or `zbarimg` (zbar-tools) is not installed;
  CI installs both.
- `mix run scripts/previews.exs` regenerates `guides/images/` (the previews of the layouts guide).
