defmodule SefazDanfe.Nfe.LandscapeTest do
  # not async: the telemetry test of SefazDanfeTest listens to every render
  use ExUnit.Case, async: false

  alias SefazDanfe.Test.Fixtures
  alias SefazDanfe.Test.PdfText

  defp text(pdf), do: pdf |> PdfText.pages() |> Enum.join("\n")

  defp landscape_xml(xml), do: String.replace(xml, "<tpImp>1</tpImp>", "<tpImp>2</tpImp>")

  # the width and the height of the first page, in points
  defp page_size(pdf) do
    [_all, width, height] = Regex.run(~r{/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)}, pdf)
    {String.to_float(width), String.to_float(height)}
  end

  defp landscape?(pdf) do
    {width, height} = page_size(pdf)
    assert_in_delta width, 841.89, 0.5
    assert_in_delta height, 595.28, 0.5
    true
  end

  defp portrait?(pdf) do
    {width, height} = page_size(pdf)
    assert_in_delta width, 595.28, 0.5
    assert_in_delta height, 841.89, 0.5
    true
  end

  describe "orientation: :landscape" do
    for name <- Fixtures.nfe_names() do
      test "draws the #{name} fixture on a landscape A4 sheet" do
        xml = Fixtures.xml("nfe", unquote(name))

        assert {:ok, pdf} = SefazDanfe.render(xml, orientation: :landscape)
        assert String.starts_with?(pdf, "%PDF-")
        assert landscape?(pdf)

        text = text(pdf)
        assert text =~ "DANFE"
        assert text =~ "RECEBEMOS DE"
        assert text =~ "Folha 1/1"
        assert {:ok, data} = SefazDanfe.data(xml)
        assert String.replace(text, ~r/\s+/, "") =~ data["access_key"]
      end
    end

    test "every block of the portrait DANFE is there" do
      xml = Fixtures.proc_xml(items: 3, services: true)
      assert {:ok, pdf} = SefazDanfe.render(xml, orientation: :landscape)
      text = text(pdf)

      for block <- [
            "CHAVE DE ACESSO",
            "Natureza da operação",
            "Protocolo de autorização de uso",
            "Destinatário / Remetente",
            "Fatura / Duplicatas",
            "Cálculo do imposto",
            "Valor total do IBS",
            "Transportador / Volumes transportados",
            "Dados dos produtos / serviços",
            "Cálculo do ISSQN",
            "Dados adicionais",
            "Lote 77 validade 12/2027"
          ] do
        assert String.downcase(text) =~ String.downcase(block), "missing: #{block}"
      end
    end

    test "empty tax columns are 0,00 and a long code still draws" do
      xml = Fixtures.proc_xml(code: String.duplicate("ABCDEFGHIJ", 6))

      assert {:ok, pdf} = SefazDanfe.render(xml, orientation: :landscape)
      assert text(pdf) =~ "0,00"
      assert landscape?(pdf)
    end

    test "many items make many sheets: header repeated, additional data on the last one only" do
      xml = Fixtures.proc_xml(items: 45, info: "Observação do contribuinte ZZTOP")

      assert {:ok, pdf} = SefazDanfe.render(xml, orientation: :landscape)
      assert PdfText.page_count(pdf) == 2

      assert [first, last] = pdf |> PdfText.pages() |> page_texts()
      assert first =~ "Folha 1/2"
      assert last =~ "Folha 2/2"
      assert first =~ "CÓDIGO" or first =~ "Código"
      assert last =~ "CÓDIGO" or last =~ "Código"
      assert first =~ "RECEBEMOS DE"
      refute last =~ "RECEBEMOS DE"
      refute first =~ "ZZTOP"
      assert last =~ "ZZTOP"
    end

    test "says canceled and homologation like the portrait" do
      assert {:ok, pdf} =
               SefazDanfe.render(Fixtures.proc_xml(environment: 2),
                 orientation: :landscape,
                 canceled: true
               )

      text = text(pdf)
      assert text =~ "NF-e CANCELADA"
      assert text =~ "AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL"
      assert text =~ "CANCELADA"
      assert text =~ "SEM VALOR FISCAL"

      assert {:ok, production} =
               SefazDanfe.render(Fixtures.proc_xml(environment: 1), orientation: :landscape)

      refute text(production) =~ "NF-e CANCELADA"
      refute text(production) =~ "AMBIENTE DE HOMOLOGAÇÃO"
    end
  end

  # the text of a page is the one stream with a "Folha N/M"; the other streams are not text
  defp page_texts(streams), do: Enum.filter(streams, &(&1 =~ "Folha "))

  describe "orientation: :auto" do
    test "tpImp 1 is portrait" do
      assert {:ok, pdf} = SefazDanfe.render(Fixtures.xml("nfe", "icms-st"))
      assert portrait?(pdf)
    end

    test "tpImp 2 is landscape" do
      xml = landscape_xml(Fixtures.xml("nfe", "icms-st"))

      assert {:ok, data} = SefazDanfe.data(xml)
      assert data["print_type"] == 2
      assert {:ok, pdf} = SefazDanfe.render(xml)
      assert landscape?(pdf)
      assert {:ok, ^pdf} = SefazDanfe.render(xml, orientation: :auto)
    end

    test "a forced :portrait wins over tpImp 2" do
      xml = landscape_xml(Fixtures.xml("nfe", "icms-st"))

      assert {:ok, pdf} = SefazDanfe.render(xml, orientation: :portrait)
      assert portrait?(pdf)
    end

    test "a forced :landscape wins over tpImp 1" do
      xml = Fixtures.xml("nfe", "icms-st")

      assert {:ok, data} = SefazDanfe.data(xml)
      assert data["print_type"] == 1
      assert {:ok, pdf} = SefazDanfe.render(xml, orientation: :landscape)
      assert landscape?(pdf)
    end

    test "is ignored for the NFC-e, the CT-e and the MDF-e" do
      for {kind, name} <- [{"nfce", "consumer-identified-card"}, {"cte", "cte"}, {"mdfe", "mdfe"}] do
        xml = Fixtures.xml(kind, name)
        assert {:ok, plain} = SefazDanfe.render(xml)
        assert {:ok, ^plain} = SefazDanfe.render(xml, orientation: :landscape)
      end
    end
  end

  describe "landscape with the notices and the logo" do
    defp landscape_nfe, do: landscape_xml(Fixtures.proc_xml(environment: 1))

    defp flat(pdf), do: pdf |> text() |> String.replace(~r/\s+/, " ")

    test "FS-DA prints the notice, the entry time and the reason" do
      xml = Fixtures.with_emission(landscape_nfe(), "5")

      assert {:ok, pdf} = SefazDanfe.render(xml)
      assert landscape?(pdf)
      text = flat(pdf)
      assert text =~ "DANFE EM CONTINGÊNCIA - IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS"
      assert text =~ "Entrada em contingência: 13/10/2026 09:30:00"
      assert text =~ "Justificativa: Falha na conexao com a SEFAZ autorizadora"
    end

    test "FS-DA prints the second barcode: DADOS DA NF-E in the protocol box, no consulta URL" do
      xml = Fixtures.with_emission(landscape_nfe(), "5")

      assert {:ok, %{"contingency_code" => %{"digits" => digits, "formatted" => formatted}}} =
               SefazDanfe.data(xml)

      assert String.length(digits) == 36

      assert {:ok, pdf} = SefazDanfe.render(xml)
      assert landscape?(pdf)
      text = flat(pdf)
      assert text =~ "DADOS DA NF-E"
      assert text =~ formatted
      refute text =~ "Consulta de autenticidade"
      refute text =~ "135260000012345"
    end

    test "EPEC prints the EPEC notice and labels the protocol box" do
      xml = Fixtures.with_emission(landscape_nfe(), "4")

      assert {:ok, pdf} = SefazDanfe.render(xml)
      assert landscape?(pdf)
      text = flat(pdf)

      assert text =~
               "DANFE impresso em contingência - EPEC regularmente recebida pela Receita Federal do Brasil"

      assert text =~ "PROTOCOLO DE AUTORIZAÇÃO DO EPEC"
      assert text =~ "135260000012345"
    end

    test "SVC prints as a normal emission" do
      xml = Fixtures.with_emission(landscape_nfe(), "6")

      assert {:ok, pdf} = SefazDanfe.render(xml)
      refute flat(pdf) =~ "IMPRESSO EM"
      assert flat(pdf) =~ "Entrada em contingência: 13/10/2026 09:30:00"
    end

    test "draws a PNG logo in the emitter block" do
      xml = landscape_nfe()

      assert {:ok, plain} = SefazDanfe.render(xml)
      assert {:ok, pdf} = SefazDanfe.render(xml, logo: {:png, Fixtures.png()})
      assert landscape?(pdf)
      assert pdf != plain
      assert text(pdf) =~ text(plain)
    end

    test "FS-DA with a logo draws both" do
      xml = Fixtures.with_emission(landscape_nfe(), "5")

      assert {:ok, pdf} =
               SefazDanfe.render(xml, orientation: :landscape, logo: {:png, Fixtures.png()})

      assert landscape?(pdf)
      assert flat(pdf) =~ "Entrada em contingência"
    end
  end

  test "rejects an orientation that is not :auto, :portrait or :landscape" do
    xml = Fixtures.proc_xml()

    assert {:error, {:invalid_options, {:orientation, :sideways}}} =
             SefazDanfe.render(xml, orientation: :sideways)

    assert {:error, {:invalid_options, {:orientation, "landscape"}}} =
             SefazDanfe.data(xml, orientation: "landscape")
  end
end
