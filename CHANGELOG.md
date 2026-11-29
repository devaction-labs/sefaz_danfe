# Changelog

## Unreleased

### Added

- `SefazDanfe.render/2` and `SefazDanfe.data/2`: DANFE (NF-e 55), DANFE NFC-e (65), DACTE
  (CT-e 57 and CT-e OS 67) and DAMDFE (MDF-e 58) from the authorized XML, extracted from the
  TaxDoc application. The document is detected from the XML; the options are `:canceled` and
  `:closed`.
- Landscape DANFE of the NF-e (`tpImp` 2): A4 on its side with the vertical canhoto on the left,
  every block of the portrait, several sheets and the cancel and homologation marks. New option
  `orientation: :auto | :portrait | :landscape` (default `:auto`, from the `tpImp` of the XML);
  `SefazDanfe.data/2` carries `print_type`.
- Telemetry span `[:sefaz_danfe, :render]`.
