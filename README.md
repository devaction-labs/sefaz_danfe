# sefaz_danfe

The printed auxiliary documents of the Brazilian electronic fiscal documents, as PDF, drawn from
the authorized XML with [Typst](https://typst.app) (a precompiled NIF: no external binary, no
browser):

| XML                                              | Document            |
| ------------------------------------------------ | ------------------- |
| `nfeProc` / `NFe`, model 55                      | DANFE (portrait or landscape) |
| `nfeProc` / `NFe`, model 65                      | DANFE NFC-e (80 mm) |
| `cteProc` / `CTe` (57), `cteOSProc` / `CTeOS` (67) | DACTE             |
| `mdfeProc` / `MDFe`                              | DAMDFE              |

The XML is read with the parser of [`sefaz_nfe`](https://github.com/devaction-labs/sefaz_nfe).
Nothing here talks to the SEFAZ, a database or a web framework.

## Installation

```elixir
def deps do
  [
    {:sefaz_danfe, "~> 0.1.0"}
  ]
end
```

## Usage

```elixir
xml = File.read!("nfe-proc.xml")

{:ok, pdf} = SefazDanfe.render(xml)
File.write!("danfe.pdf", pdf)

# the structured, already formatted data the PDF is drawn from
{:ok, data} = SefazDanfe.data(xml)
data["number"]
#=> "000.001.001"
```

The document is recognised from the XML. Options:

  * `orientation: :auto | :portrait | :landscape` - the page of the DANFE of an NF-e (model 55). `:auto`
    (the default) follows the `tpImp` of the XML: 2 is landscape (A4 on its side, with the canhoto
    vertical on the left), anything else is portrait. Ignored for the other documents;
  * `canceled: true` - the NF-e or NFC-e was canceled (event 110111): the PDF says so;
  * `closed: true` - the MDF-e was closed: the PDF says so.

Errors are tagged tuples: `{:error, :unsupported_document}`, `{:error, {:unreadable, reason}}`,
`{:error, {:invalid_options, reason}}`, `{:error, {:typst, reason}}`.

`SefazDanfe.render/2` is a telemetry span on `[:sefaz_danfe, :render]` with
`%{type: :nfe | :nfce | :cte | :mdfe}` in its metadata.

## Fonts

The package ships IBM Plex Sans (Regular, Bold and Condensed), licensed under the SIL Open Font
License 1.1: see `priv/fonts/OFL.txt`. They are loaded from the package's `priv` directory; nothing
is downloaded at run time.

## License

Apache-2.0. See [LICENSE](LICENSE).
