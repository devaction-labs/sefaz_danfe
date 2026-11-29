# Renders the preview image of each layout (first page, 100 dpi PNG) into guides/images/.
#
#     mix run scripts/previews.exs
#
# Needs `pdftoppm` (poppler-utils). The XML are the synthetic fixtures of the test suite.

Code.require_file("test/support/fixtures.ex")

alias SefazDanfe.Test.Fixtures

out = Path.expand("guides/images")
File.mkdir_p!(out)

unless System.find_executable("pdftoppm"), do: raise("pdftoppm not found (poppler-utils)")

nfe = Fixtures.proc_xml(environment: 1)
nfce = Fixtures.xml("nfce", "consumer-identified-card")
cte = Fixtures.xml("cte", "cte")
mdfe = Fixtures.xml("mdfe", "mdfe")

previews = [
  {"danfe-portrait", nfe, []},
  {"danfe-landscape", nfe, [orientation: :landscape]},
  {"danfe-fsda", Fixtures.with_emission(nfe, "5"), []},
  {"danfce-80mm", nfce, []},
  {"danfce-58mm", nfce, [paper: :mm58]},
  {"danfce-offline", Fixtures.with_emission(nfce, "9"), []},
  {"dacte", cte, []},
  {"dacte-os", Fixtures.xml("cte", "cte-os"), []},
  {"damdfe", mdfe, []},
  {"damdfe-contingency", Fixtures.with_emission(mdfe, "2"), []}
]

tmp = Path.join(System.tmp_dir!(), "sefaz_danfe_previews")
File.mkdir_p!(tmp)

for {name, xml, opts} <- previews do
  {:ok, pdf} = SefazDanfe.render(xml, opts)
  pdf_path = Path.join(tmp, name <> ".pdf")
  File.write!(pdf_path, pdf)

  {_output, 0} =
    System.cmd(
      "pdftoppm",
      ["-png", "-r", "100", "-f", "1", "-l", "1", "-singlefile", pdf_path, Path.join(out, name)],
      stderr_to_stdout: true
    )

  IO.puts("#{name}.png")
end

File.rm_rf!(tmp)
