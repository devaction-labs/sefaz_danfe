# Changelog

## Unreleased

### Added

- `SefazDanfe.render/2` and `SefazDanfe.data/2`: DANFE (NF-e 55), DANFE NFC-e (65), DACTE
  (CT-e 57 and CT-e OS 67) and DAMDFE (MDF-e 58) from the authorized XML, extracted from the
  TaxDoc application. The document is detected from the XML; the options are `:canceled` and
  `:closed`.
- Telemetry span `[:sefaz_danfe, :render]`.
