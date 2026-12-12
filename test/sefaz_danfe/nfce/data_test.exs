defmodule SefazDanfe.Nfce.DataTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.Nfce.Data
  alias SefazDanfe.QrCode
  alias SefazDanfe.Renderer
  alias SefazDanfe.Test.Fixtures
  alias SefazDanfe.Test.PdfText
  alias SefazDanfe.Test.QrDecoder

  defp text(pdf), do: pdf |> PdfText.pages() |> Enum.join("\n")

  describe "from_xml/2" do
    setup do
      assert {:ok, data} = Data.from_xml(Fixtures.xml("nfce", "consumer-identified-card"))
      %{data: data}
    end

    test "reads the receipt", %{data: data} do
      assert %{
               "homologation" => true,
               "canceled" => false,
               "model" => "65",
               "qr_code" => qr_code,
               "consultation_url" => "https://www.homologacao.nfce.fazenda.sp.gov.br/" <> _,
               "consumer" => %{"tax_id" => "111.444.777-35", "tax_id_kind" => "CPF"},
               "payments" => [%{"method" => "Cartão de Crédito"}, %{"method" => "Dinheiro"}],
               "change_amount" => "3,00",
               "totals" => %{"document_amount" => "5,00", "items_count" => 1}
             } = data

      assert data["access_key"] =~ ~r/\A\d{44}\z/
      assert is_binary(qr_code)
    end

    test "says when it is canceled" do
      xml = Fixtures.xml("nfce", "consumer-identified-card")
      assert {:ok, %{"canceled" => true}} = Data.from_xml(xml, canceled: true)
    end

    test "has no consumer when it is not identified" do
      assert {:ok, data} = Data.from_xml(Fixtures.xml("nfce", "consumer-unidentified"))
      assert data["consumer"] == nil or data["consumer"]["tax_id"] == nil
    end

    test "is an error, never a crash, for what is not an NFC-e" do
      assert {:error, _reason} = Data.from_xml("not xml")

      assert {:error, _reason} =
               Data.from_xml(~s(<nfeProc xmlns="http://example.com/other"><NFe/></nfeProc>))
    end

    test "the QR code symbol reads back as its text", %{data: data} do
      assert {:ok, symbol} = QrCode.encode(data["qr_code"])
      assert QrDecoder.decode(symbol) == data["qr_code"]
    end
  end

  describe "the PDF" do
    test "has the emitter, the payments, the access key and the consumer" do
      xml = Fixtures.xml("nfce", "consumer-identified-card")
      assert {:ok, data} = Data.from_xml(xml)
      assert {:ok, pdf} = Renderer.render(:nfce, data)

      content = text(pdf)
      assert String.starts_with?(pdf, "%PDF-")
      assert content =~ "DANFE NFC-e"
      assert content =~ "SEM VALOR FISCAL"
      assert content =~ "Cartão de Crédito"
      assert content =~ "Troco"
      assert content =~ "CPF: 111.444.777-35"
      assert content =~ "Protocolo de autorização: 135260000012345"
      assert content =~ data["access_key_formatted"]
    end

    test "says NFC-e CANCELADA when canceled" do
      xml = Fixtures.xml("nfce", "consumer-identified-card")
      assert {:ok, data} = Data.from_xml(xml, canceled: true)
      assert {:ok, pdf} = Renderer.render(:nfce, data)
      assert text(pdf) =~ "NFC-e CANCELADA"
    end

    test "is drawn without a QR code too" do
      xml = Fixtures.xml("nfce", "consumer-identified-card")
      assert {:ok, data} = Data.from_xml(xml)
      assert {:ok, pdf} = Renderer.render(:nfce, Map.put(data, "qr_code", nil))
      assert String.starts_with?(pdf, "%PDF-")
    end

    test "data without an access key cannot be drawn" do
      assert Renderer.render(:nfce, %{}) == {:error, :no_access_key}
    end
  end
end
