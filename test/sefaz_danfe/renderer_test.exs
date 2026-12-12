defmodule SefazDanfe.RendererTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.Nfe.Data
  alias SefazDanfe.Renderer
  alias SefazDanfe.Test.Fixtures

  alias SefazDanfe.Test.PdfText

  defp pdf!(opts, data_opts \\ []) do
    {:ok, data} = opts |> Fixtures.proc_xml() |> Data.from_xml(data_opts)
    assert {:ok, pdf} = Renderer.render(:nfe, data)
    {pdf, data}
  end

  defp text(pdf), do: pdf |> PdfText.pages() |> Enum.join("\n")

  describe "the PDF" do
    test "is a PDF with the identification of the document" do
      {pdf, data} = pdf!(items: 1, environment: 1)

      assert String.starts_with?(pdf, "%PDF-")
      assert PdfText.page_count(pdf) == 1

      text = text(pdf)
      assert text =~ data["access_key_formatted"]
      assert text =~ "DANFE"
      assert text =~ "Documento Auxiliar da Nota Fiscal"
      assert text =~ "0 - ENTRADA"
      assert text =~ "1 - SAÍDA"
      assert text =~ "Nº 000.001.001"
      assert text =~ "Série 001"
      assert text =~ "Folha 1/1"
      assert text =~ "CHAVE DE ACESSO"
      assert text =~ "Consulta de autenticidade no portal nacional da NF-e"
      assert text =~ "www.nfe.fazenda.gov.br/portal ou no site da Sefaz Autorizadora"
      assert text =~ "135260000012345 - 13/10/2026 10:00:05"
      assert text =~ "NATUREZA DA OPERAÇÃO"
      assert text =~ "Venda de produção do estabelecimento"
      assert text =~ "INSCRIÇÃO ESTADUAL DO SUBSTITUTO TRIBUTÁRIO"
      assert text =~ "11.222.333/0001-81"
    end

    test "has the stub, the recipient, the billing, the taxes, the transport and the products" do
      {pdf, _data} = pdf!(items: 2, environment: 1)
      text = text(pdf)

      for expected <- [
            "RECEBEMOS DE",
            "IDENTIFICAÇÃO E ASSINATURA DO RECEBEDOR",
            "DESTINATÁRIO / REMETENTE",
            "Avenida Rio Branco, 156",
            "FATURA / DUPLICATAS",
            "001 · 13/11/2026 · R$ 126,00",
            "CÁLCULO DO IMPOSTO",
            "VALOR TOTAL DA NOTA",
            "BASE DE CÁLCULO IBS/CBS",
            "VALOR TOTAL DO IBS",
            "VALOR TOTAL DA CBS",
            "VALOR TOTAL DO IS",
            "TRANSPORTADOR / VOLUMES TRANSPORTADOS",
            "Transportadora Exemplo Ltda",
            "DADOS DOS PRODUTOS / SERVIÇOS",
            "PROD-0001",
            "PROD-0002",
            "Lote 77 validade 12/2027",
            "DADOS ADICIONAIS",
            "INFORMAÇÕES COMPLEMENTARES",
            "Pedido de compra 4521"
          ] do
        assert text =~ expected, expected
      end
    end

    test "has no tax-reform block when the XML has no such totals, and no ISSQN block without services" do
      {pdf, _data} = pdf!(reform: false)
      text = text(pdf)

      refute text =~ "VALOR TOTAL DO IBS"
      refute text =~ "CÁLCULO DO ISSQN"
    end

    test "has the ISSQN block when the XML has the total of services" do
      {pdf, _data} = pdf!(services: true)
      text = text(pdf)

      assert text =~ "CÁLCULO DO ISSQN"
      assert text =~ "INSCRIÇÃO MUNICIPAL"
      assert text =~ "55555"
      assert text =~ "VALOR DO ISSQN"
    end

    test "carries the key and the markers in the document properties" do
      {pdf, data} = pdf!([environment: 2], canceled: true)

      assert pdf =~ "DANFE " <> data["access_key"]
      assert pdf =~ "CANCELADA"
      assert pdf =~ "SEM VALOR FISCAL"
    end
  end

  describe "homologation and cancellation" do
    test "production, not cancelled: no band, no watermark" do
      {pdf, _data} = pdf!(environment: 1)
      text = text(pdf)

      refute text =~ "AMBIENTE DE HOMOLOGAÇÃO"
      refute text =~ ~r/^SEM VALOR FISCAL$/m
      refute text =~ "CANCELADA"
    end

    test "homologation: SEM VALOR FISCAL in the band, the watermark and the additional data" do
      {pdf, _data} = pdf!(environment: 2)
      text = text(pdf)

      assert text =~ "AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL"
      assert text =~ "NF-e emitida em ambiente de homologação - SEM VALOR FISCAL"
      assert text =~ ~r/^SEM VALOR FISCAL$/m
      refute text =~ "CANCELADA"
    end

    test "cancelled: CANCELADA in the band and as the watermark" do
      {pdf, _data} = pdf!([environment: 1], canceled: true)
      text = text(pdf)

      assert text =~ "NF-e CANCELADA"
      assert text =~ ~r/^CANCELADA$/m
      refute text =~ "AMBIENTE DE HOMOLOGAÇÃO"
      refute text =~ ~r/^SEM VALOR FISCAL$/m
    end

    test "cancelled in homologation says both" do
      {pdf, _data} = pdf!([environment: 2], canceled: true)
      text = text(pdf)

      assert text =~ "NF-e CANCELADA · AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL"
      assert text =~ ~r/^CANCELADA$/m
      assert text =~ ~r/^SEM VALOR FISCAL$/m
    end
  end

  describe "pagination" do
    test "many items break into pages, with the header and the column titles on each" do
      {pdf, data} = pdf!(items: 36)
      pages = PdfText.pages(pdf)

      assert PdfText.page_count(pdf) == 2
      assert length(pages) == 2
      [first, second] = pages

      assert first =~ "Folha 1/2"
      assert second =~ "Folha 2/2"

      for page <- pages do
        assert page =~ data["access_key_formatted"]
        assert page =~ "135260000012345 - 13/10/2026 10:00:05"
        assert page =~ "DESCRIÇÃO DO PRODUTO / SERVIÇO"
        assert page =~ "AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL"
      end

      assert first =~ "RECEBEMOS DE"
      refute second =~ "RECEBEMOS DE"
      assert first =~ "DESTINATÁRIO / REMETENTE"
      refute second =~ "DESTINATÁRIO / REMETENTE"
      assert first =~ "PROD-0001"
      refute first =~ "PROD-0036"
      assert second =~ "PROD-0036"
      assert second =~ "DADOS ADICIONAIS"
      refute first =~ "DADOS ADICIONAIS"
    end

    test "200 items page on without losing one" do
      {pdf, _data} = pdf!(items: 200)
      text = text(pdf)
      pages = PdfText.page_count(pdf)

      assert pages >= 4
      assert text =~ "Folha 1/#{pages}"
      assert text =~ "Folha #{pages}/#{pages}"
      assert text =~ "PROD-0001"
      assert text =~ "PROD-0100"
      assert text =~ "PROD-0200"
    end

    test "a single item keeps the additional data on the one page" do
      {pdf, _data} = pdf!(items: 1)

      assert PdfText.page_count(pdf) == 1
      assert text(pdf) =~ "DADOS ADICIONAIS"
      assert text(pdf) =~ "RESERVADO AO FISCO"
    end

    test "a long additional text is kept whole" do
      info = Enum.map_join(1..120, " ", &"Observacao numero #{&1} do contribuinte.")
      {pdf, _data} = pdf!(info: String.slice(info, 0, 4000))

      assert text(pdf) =~ "Observacao numero 1 do contribuinte."
    end
  end

  describe "long product codes" do
    test "render with the other columns intact, a short code left unbroken" do
      {pdf, _data} = pdf!(items: 2, code: "74572.2009.0G")
      text = text(pdf)

      assert PdfText.page_count(pdf) == 1
      assert text =~ "Caneta esferográfica azul modelo 1"
      assert text =~ "DADOS ADICIONAIS"

      {short, _data} = pdf!(items: 2, code: "A1")
      assert text(short) =~ "A1"
    end
  end

  describe "the gateway's payload fixtures" do
    for name <- Fixtures.nfe_names() do
      test "#{name} is drawn" do
        {:ok, data} = Fixtures.xml("nfe", unquote(name)) |> Data.from_xml()

        assert {:ok, pdf} = Renderer.render(:nfe, data)
        assert String.starts_with?(pdf, "%PDF-")
        assert text(pdf) =~ data["access_key_formatted"]
      end
    end
  end

  describe "text is text" do
    test "what the XML says never becomes markup of the layout" do
      hostile = ~S|#panic("x") *bold* _it_ <%= System.halt() %> $x$ [[ ]] \\ "quote"|
      {pdf, _data} = pdf!(info: hostile)

      assert String.starts_with?(pdf, "%PDF-")
      assert text(pdf) =~ ~S|#panic("x")|
      assert text(pdf) =~ "<%= System.halt() %>"
    end
  end

  describe "errors" do
    test "data without an access key cannot be drawn" do
      assert Renderer.render(:nfe, %{}) == {:error, :no_access_key}
    end

    test "a barcode that cannot be written" do
      assert {:error, {:barcode, :invalid}} = Renderer.render(:nfe, %{"access_key" => "123"})
    end

    test "data the layout cannot use is the compiler's error" do
      assert {:error, {:typst, reason}} =
               Renderer.render(:nfe, %{
                 "access_key" => "35261011222333000181550010000010011498138603"
               })

      assert is_binary(reason)
    end
  end
end
