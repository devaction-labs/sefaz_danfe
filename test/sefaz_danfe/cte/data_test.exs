defmodule SefazDanfe.Cte.DataTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.Cte.Data
  alias SefazDanfe.Renderer
  alias SefazDanfe.Test.Fixtures
  alias SefazDanfe.Test.PdfText

  defp text(pdf), do: pdf |> PdfText.pages() |> Enum.join("\n")

  describe "from_xml/2 of a CT-e" do
    setup do
      assert {:ok, data} = Data.from_xml(Fixtures.xml("cte", "cte"), 57)
      %{data: data}
    end

    test "reads the cteProc", %{data: data} do
      assert data["title"] == "DACTE"
      assert data["model"] == 57
      assert data["access_key"] =~ ~r/\A\d{44}\z/
      assert data["number"] == "000.000.001"
      assert data["series"] == "001"
      assert data["homologation"]
      assert data["protocol"]["text"] == "135260000012345 - 27/11/2026 10:00:05"
      assert data["origin"] == "SAO PAULO - SP"
      assert data["destination"] == "RIO DE JANEIRO - RJ"
      assert data["emitter"]["name"] == "EMPRESA TESTE LTDA"
      assert data["sender"]["name"] == "CTE EMITIDO EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL"
      assert data["sender"]["tax_id"] == "11.222.333/0001-81"
      assert data["amounts"]["total"] == "1.500,00"
      assert [%{"name" => "FRETE VALOR", "amount" => "1.500,00"}] = data["amounts"]["components"]
      assert data["icms"]["rate"] == "12,00"
      assert data["cargo"]["predominant_product"] == "AUTOPECAS"
      assert [%{"type" => "NF-e", "key" => _}] = data["cargo"]["documents"]
      assert data["modal_data"] == %{"rntrc" => "12345678"}
    end

    test "is JSON as it stands", %{data: data} do
      assert data |> JSON.encode!() |> JSON.decode!() == data
    end

    test "is drawn as a PDF with the cargo", %{data: data} do
      assert {:ok, pdf} = Renderer.render(:cte, data)
      assert String.starts_with?(pdf, "%PDF-")
      assert text(pdf) =~ "AUTOPECAS"
      assert text(pdf) =~ "DACTE"
    end
  end

  describe "from_xml/2 of a CT-e OS" do
    test "reads the cteOSProc and draws the service" do
      assert {:ok, data} = Data.from_xml(Fixtures.xml("cte", "cte-os"), 67)

      assert data["title"] == "DACTE OS"
      assert data["model"] == 67
      assert data["taker"]["name"] == "TOMADOR LTDA"
      assert data["service"]["description"] == "TRANSPORTE DE PASSAGEIROS"
      assert data["modal_data"]["plate"] == "ABC1D23"
      assert data["cargo"] == nil

      assert {:ok, pdf} = Renderer.render(:cte, data)
      assert text(pdf) =~ "TRANSPORTE DE PASSAGEIROS"
      assert text(pdf) =~ "ABC1D23"
    end
  end

  describe "unreadable input" do
    test "is an error, never a crash" do
      assert {:error, _reason} = Data.from_xml("not xml", 57)
      assert {:error, _reason} = Data.from_xml("<cteProc/>", 67)
    end
  end
end
