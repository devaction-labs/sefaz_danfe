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
