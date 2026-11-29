defmodule SefazDanfe.BarcodeDecodeTest do
  # not async: rendering emits the telemetry span that SefazDanfeTest listens to
  use ExUnit.Case, async: false

  alias SefazDanfe.Test.Golden

  @moduletag :barcode_decode
  @moduletag :tmp_dir

  # every symbol zbarimg finds on every page, at 300 dpi
  defp symbols(golden, dir) do
    pdf = Golden.render!(golden)

    for path <- Golden.rasterize_png(pdf, dir, 300), line <- decode(path), do: line
  end

  defp decode(path) do
    {output, _status} = System.cmd("zbarimg", ["--raw", "-q", path], stderr_to_stdout: true)
    output |> String.split("\n", trim: true) |> Enum.map(&String.trim/1)
  end

  defp data!(%{xml: xml, opts: opts}) do
    {:ok, data} = SefazDanfe.data(xml, opts)
    data
  end

  describe "CODE-128C of the access key" do
    for %{name: name} = golden <-
          Golden.cases(
            ~w(nfe-portrait nfe-landscape nfe-multi-sheet-portrait nfe-multi-sheet-landscape
                   nfe-canceled nfe-epec nfe-logo dacte dacte-os damdfe)
          ) do
      @golden Macro.escape(golden)

      test "#{name} decodes to the access key", %{tmp_dir: dir} do
        golden = unquote(@golden)
        assert data!(golden)["access_key"] in symbols(golden, dir)
      end
    end
  end

  describe "the second barcode of FS-DA" do
    for %{name: name} = golden <- Golden.cases(~w(nfe-fsda dacte-fsda)) do
      @golden Macro.escape(golden)

      test "#{name} decodes the access key and the Dados code", %{tmp_dir: dir} do
        golden = unquote(@golden)
        data = data!(golden)
        symbols = symbols(golden, dir)

        assert data["access_key"] in symbols
        assert data["contingency_code"]["digits"] in symbols
        assert String.length(data["contingency_code"]["digits"]) == 36
      end
    end
  end

  describe "QR codes" do
    for %{name: name} = golden <- Golden.cases(~w(nfce-80mm nfce-58mm nfce-offline damdfe)) do
      @golden Macro.escape(golden)

      test "#{name} decodes to the QR text of the data", %{tmp_dir: dir} do
        golden = unquote(@golden)
        qr = data!(golden)["qr_code"]

        assert is_binary(qr)
        assert qr in symbols(golden, dir)
      end
    end
  end
end
