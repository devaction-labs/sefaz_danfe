defmodule SefazDanfe.Mdfe.DataTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.Mdfe.Data
  alias SefazDanfe.QrCode
  alias SefazDanfe.Renderer
  alias SefazDanfe.Test.Fixtures
  alias SefazDanfe.Test.PdfText
  alias SefazDanfe.Test.QrDecoder

  defp text(pdf), do: pdf |> PdfText.pages() |> Enum.join("\n")

  setup do
    xml = Fixtures.xml("mdfe", "mdfe")
    assert {:ok, data} = Data.from_xml(xml)
    %{xml: xml, data: data}
  end

  describe "from_xml/2" do
    test "reads the identification, emitter, cargo, road and documents", %{data: data} do
      assert data["access_key"] =~ ~r/\A\d{44}\z/
      assert data["model"] == "58"
      assert data["series"] == "001"
      assert data["number"] == "000.000.001"
      assert data["homologation"] == true
      assert data["closed"] == false
      assert data["start_state"] == "SP"
      assert data["end_state"] == "RJ"
      assert data["protocol"]["number"] == "135260000012345"
      assert data["protocol"]["text"] =~ "135260000012345 - "
      assert data["emitter"]["name"] == "EMPRESA TESTE LTDA"
      assert data["cargo"]["predominant_product"] == "GRAOS DE SOJA"
      assert data["cargo"]["total_value"] == "15.000,00"
      assert data["cargo"]["quantity"] == "12.000,00"
      assert data["cargo"]["unit"] == "KG"
      assert data["cargo"]["nfe_count"] == "1"
      assert data["road"]["rntrc"] == "12345678"
      assert data["road"]["vehicle"]["plate"] == "ABC1D23"
      assert data["road"]["drivers"] == [%{"name" => "JOAO DA SILVA", "cpf" => "529.982.247-25"}]
      assert data["loading_municipalities"] == ["SAO PAULO"]
      assert [%{"city" => "RIO DE JANEIRO", "nfe_keys" => [key]}] = data["documents"]
      assert key =~ ~r/\A(\d{4} ){10}\d{4}\z/
    end

    test "says when it is closed", %{xml: xml} do
      assert {:ok, %{"closed" => true}} = Data.from_xml(xml, closed: true)
    end

    test "is an error, never a crash, for what is not an MDF-e" do
      assert {:error, _reason} = Data.from_xml("not xml")
      assert {:error, _reason} = Data.from_xml("<mdfeProc/>")
    end
  end

  describe "the QR code" do
    test "is rebuilt from the key when the mdfeProc carries none, and the symbol reads back as it",
         %{data: data} do
      assert data["qr_code"] ==
               "https://dfe-portal.svrs.rs.gov.br/mdfe/qrCode?chMDFe=#{data["access_key"]}&tpAmb=2"

      assert {:ok, symbol} = QrCode.encode(data["qr_code"])
      assert QrDecoder.decode(symbol) == data["qr_code"]
    end

    test "is the qrCodMDFe of the document when it has one", %{xml: xml, data: data} do
      url = "https://example.test/qr?chMDFe=#{data["access_key"]}&amp;tpAmb=2&amp;sign=abc="

      proc =
        String.replace(
          xml,
          "</MDFe>",
          "<infMDFeSupl><qrCodMDFe>#{url}</qrCodMDFe></infMDFeSupl></MDFe>",
          global: false
        )

      assert {:ok, %{"qr_code" => text}} = Data.from_xml(proc)
      assert text == String.replace(url, "&amp;", "&")
    end
  end

  describe "the PDF" do
    test "is the DAMDFE, open or closed", %{data: data} do
      assert {:ok, pdf} = Renderer.render(:mdfe, data)
      assert String.starts_with?(pdf, "%PDF-")

      text = text(pdf)
      assert text =~ "DAMDFE"
      assert text =~ "GRAOS DE SOJA"
      assert text =~ "ABC1D23"
      assert text =~ "JOAO DA SILVA"
      refute text =~ "ENCERRADO"

      assert {:ok, closed} = Renderer.render(:mdfe, Map.put(data, "closed", true))
      assert closed != pdf
      assert text(closed) =~ "ENCERRADO"
    end

    test "draws the QR code, and renders either way", %{data: data} do
      assert {:ok, with_qr} = Renderer.render(:mdfe, data)
      assert {:ok, without} = Renderer.render(:mdfe, Map.put(data, "qr_code", nil))
      assert byte_size(with_qr) > byte_size(without)
    end
  end
end
