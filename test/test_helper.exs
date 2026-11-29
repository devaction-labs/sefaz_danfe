# The image goldens need pdftoppm and the barcode decoding needs pdftoppm and zbarimg (Debian:
# poppler-utils, zbar-tools). Without them those tests are skipped; the text goldens always run.
unless SefazDanfe.Test.Golden.tool?("pdftoppm") do
  IO.puts("pdftoppm not found: skipping :golden_image and :barcode_decode tests")
end

exclude =
  cond do
    not SefazDanfe.Test.Golden.tool?("pdftoppm") -> [:golden_image, :barcode_decode]
    not SefazDanfe.Test.Golden.tool?("zbarimg") -> [:barcode_decode]
    true -> []
  end

ExUnit.start(exclude: exclude)
