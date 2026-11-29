# Changelog

## Unreleased

### Added

- `SefazDanfe.render/2` and `SefazDanfe.data/2`: DANFE (NF-e 55), DANFE NFC-e (65), DACTE
  (CT-e 57 and CT-e OS 67) and DAMDFE (MDF-e 58) from the authorized XML, extracted from the
  TaxDoc application. The document is detected from the XML; the options are `:canceled` and
  `:closed`.
- Contingency notices by `tpEmis`: NF-e FS-IA/FS-DA and EPEC, NFC-e offline ("EMITIDA EM
  CONTINGÊNCIA", "Pendente de autorização"), CT-e FS-DA and EPEC, MDF-e contingency; SVC prints as
  a normal emission. The entry time (`dhCont`) and the reason (`xJust`) go in the additional data.
  The data maps carry `"emission_type"` and `"contingency"` (and `"print_type"` for the NFC-e).
- `:logo` option (`{:png, binary}` or `{:svg, binary}`): drawn in the emitter block of the DANFE
  (portrait and landscape), DANFE NFC-e, DACTE and DAMDFE; passed to Typst as a virtual file.
- `:paper` option for the DANFE NFC-e: `:mm80` (default) or `:mm58`.
- `SefazDanfe.Contingency`.
- Landscape DANFE of the NF-e (`tpImp` 2): A4 on its side with the vertical canhoto on the left,
  every block of the portrait, several sheets and the cancel and homologation marks. New option
  `orientation: :auto | :portrait | :landscape` (default `:auto`, from the `tpImp` of the XML);
  `SefazDanfe.data/2` carries `print_type`. The landscape DANFE also carries the contingency
  notices and the logo.
- Telemetry span `[:sefaz_danfe, :render]`.

### Changed

- `{:error, {:invalid_options, :not_a_boolean}}` is now `{:invalid_options, {:not_a_boolean, key}}`.
- `sefaz_nfe` is `~> 0.4.3 or ~> 0.5.0`.
