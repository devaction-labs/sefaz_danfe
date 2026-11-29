defmodule SefazDanfe.OptionsTest do
  # not async: rendering emits the telemetry span that SefazDanfeTest listens to
  use ExUnit.Case, async: false

  alias SefazDanfe.Test.Fixtures
  alias SefazDanfe.Test.PdfText
  alias SefazDanfe.Test.QrDecoder

  @documents [
    {"nfe", "regime-normal-ibs-cbs"},
    {"nfce", "consumer-identified-card"},
    {"cte", "cte"},
    {"cte", "cte-os"},
    {"mdfe", "mdfe"}
  ]

  defp media_box(pdf) do
    [_all, w, h] = Regex.run(~r{/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)\s*\]}, pdf)
    {String.to_float(w) * 25.4 / 72, String.to_float(h) * 25.4 / 72}
  end

  describe ":logo" do
    for {kind, name} <- @documents, format <- [:png, :svg] do
      test "draws a #{format} logo in the #{name} #{kind}" do
        xml = Fixtures.xml(unquote(kind), unquote(name))
        logo = {unquote(format), logo(unquote(format))}

        assert {:ok, plain} = SefazDanfe.render(xml)
        assert {:ok, pdf} = SefazDanfe.render(xml, logo: logo)
        assert String.starts_with?(pdf, "%PDF-")
        assert pdf != plain
        assert PdfText.page_count(pdf) == PdfText.page_count(plain)
      end
    end

    test "is never part of the data" do
      xml = Fixtures.xml("nfe", "regime-normal-ibs-cbs")
      assert {:ok, data} = SefazDanfe.data(xml, logo: {:png, Fixtures.png()})
      refute Map.has_key?(data, "logo")
    end

    test "rejects what is not a PNG or an SVG" do
      xml = Fixtures.proc_xml()

      assert {:error, {:invalid_options, {:logo, :unknown_format}}} =
               SefazDanfe.render(xml, logo: {:gif, "GIF89a"})

      assert {:error, {:invalid_options, {:logo, :not_a_png}}} =
               SefazDanfe.render(xml, logo: {:png, "not a png"})

      assert {:error, {:invalid_options, {:logo, :not_an_svg}}} =
               SefazDanfe.render(xml, logo: {:svg, "<html></html>"})

      assert {:error, {:invalid_options, {:logo, :not_a_png}}} =
               SefazDanfe.render(xml, logo: {:png, Fixtures.svg()})

      assert {:error, {:invalid_options, {:logo, :expected_png_or_svg_tuple}}} =
               SefazDanfe.render(xml, logo: Fixtures.png())

      assert {:error, {:invalid_options, {:logo, _reason}}} = SefazDanfe.data(xml, logo: 1)
    end

    test "the logo bytes are a virtual file: Typst code inside them is not evaluated" do
      svg =
        ~S|<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><!-- #panic("x") --><rect width="10" height="10"/></svg>|

      assert {:ok, pdf} = SefazDanfe.render(Fixtures.proc_xml(), logo: {:svg, svg})
      assert String.starts_with?(pdf, "%PDF-")
    end
  end

  describe ":paper" do
    test "58 mm is a 58 mm wide page; 80 mm (the default) is 80 mm wide" do
      xml = Fixtures.xml("nfce", "consumer-identified-card")

      assert {:ok, narrow} = SefazDanfe.render(xml, paper: :mm58)
      assert {:ok, wide} = SefazDanfe.render(xml, paper: :mm80)
      assert {:ok, default} = SefazDanfe.render(xml)

      assert {width, _height} = media_box(narrow)
      assert_in_delta width, 58.0, 0.2
      assert {width, _height} = media_box(wide)
      assert_in_delta width, 80.0, 0.2
      assert default == wide
    end

    test "58 mm with many items grows in length, keeps every item and a decodable QR code" do
      xml = nfce_with_items(30)
      assert {:ok, %{"qr_code" => qr_text, "items" => items}} = SefazDanfe.data(xml)
      assert length(items) == 30

      assert {:ok, pdf} = SefazDanfe.render(xml, paper: :mm58)
      {width, height} = media_box(pdf)
      assert_in_delta width, 58.0, 0.2

      assert {:ok, one} =
               SefazDanfe.render(Fixtures.xml("nfce", "consumer-identified-card"), paper: :mm58)

      {_width, one_height} = media_box(one)
      assert height > one_height + 100

      text = pdf |> PdfText.pages() |> Enum.join(" ")
      assert text =~ "Item 30"

      assert {:ok, symbol} = SefazDanfe.QrCode.encode(qr_text)
      assert QrDecoder.decode(symbol) == qr_text
    end

    test "rejects any other paper" do
      xml = Fixtures.xml("nfce", "consumer-identified-card")

      assert {:error, {:invalid_options, {:paper, :a4}}} = SefazDanfe.render(xml, paper: :a4)
      assert {:error, {:invalid_options, {:paper, "58"}}} = SefazDanfe.render(xml, paper: "58")
    end

    test "is ignored by the other documents" do
      assert {:ok, pdf} = SefazDanfe.render(Fixtures.xml("cte", "cte"), paper: :mm58)
      {width, _height} = media_box(pdf)
      assert_in_delta width, 210.0, 0.5
    end
  end

  describe ":copy" do
    defp nfce_text(opts) do
      assert {:ok, pdf} =
               SefazDanfe.render(Fixtures.xml("nfce", "consumer-identified-card"), opts)

      pdf |> PdfText.pages() |> Enum.join(" ") |> String.replace(~r/\s+/, " ")
    end

    test ":establishment prints Via do Estabelecimento; :consumer (the default) does not" do
      assert nfce_text(copy: :establishment) =~ "Via do Estabelecimento"
      refute nfce_text(copy: :consumer) =~ "Via do Estabelecimento"
      refute nfce_text([]) =~ "Via do Estabelecimento"
    end

    test "is right after the emission date and time, on both papers" do
      for paper <- [:mm80, :mm58] do
        assert nfce_text(copy: :establishment, paper: paper) =~
                 ~r/Emissão \d\d\/\d\d\/\d{4} \d\d:\d\d:\d\d · Via do Estabelecimento/
      end
    end

    test "rejects any other copy" do
      xml = Fixtures.xml("nfce", "consumer-identified-card")

      assert {:error, {:invalid_options, {:copy, :third}}} = SefazDanfe.render(xml, copy: :third)

      assert {:error, {:invalid_options, {:copy, "consumer"}}} =
               SefazDanfe.data(xml, copy: "consumer")
    end

    test "is ignored by the other documents" do
      xml = Fixtures.xml("cte", "cte")
      assert {:ok, pdf} = SefazDanfe.render(xml, copy: :establishment)
      refute pdf |> PdfText.pages() |> Enum.join(" ") =~ "Via do Estabelecimento"
    end
  end

  defp logo(:png), do: Fixtures.png()
  defp logo(:svg), do: Fixtures.svg()

  # The NFC-e fixture with its only item repeated `count` times.
  defp nfce_with_items(count) do
    xml = Fixtures.xml("nfce", "consumer-identified-card")
    [det] = Regex.run(~r{<det nItem="1".*?</det>}s, xml)

    items =
      for n <- 1..count do
        det
        |> String.replace(~s(nItem="1"), ~s(nItem="#{n}"))
        |> String.replace(~r{<xProd>[^<]*</xProd>}, "<xProd>Item #{n}</xProd>")
      end

    String.replace(xml, det, Enum.join(items))
  end
end
