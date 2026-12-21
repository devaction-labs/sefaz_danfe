defmodule SefazDanfe.ReformTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.Cte
  alias SefazDanfe.Nfce
  alias SefazDanfe.Nfe
  alias SefazDanfe.Test.Fixtures
  alias SefazDanfe.Test.PdfText

  defp text(pdf), do: pdf |> PdfText.pages() |> Enum.join("\n")

  defp with_item_is(xml) do
    String.replace(
      xml,
      "<IBSCBS>",
      "<IS><CSTIS>000</CSTIS><cClassTribIS>000001</cClassTribIS><vBCIS>240.00</vBCIS>" <>
        "<pIS>0.5000</pIS><vIS>1.20</vIS></IS><IBSCBS>"
    )
  end

  describe "the items of the DANFE" do
    test "carry the IBS/CBS group read from the XML" do
      assert {:ok, data} = Nfe.Data.from_xml(Fixtures.proc_xml(items: 2))

      assert [%{"reform" => reform}, %{"reform" => _other}] = data["items"]

      assert %{
               "cst" => "000",
               "classification" => "000001",
               "ibs_cbs_base" => "240,00",
               "ibs_rate" => "0,10",
               "ibs_amount" => "0,24",
               "cbs_rate" => "0,90",
               "cbs_amount" => "2,16",
               "is_cst" => nil,
               "is_amount" => nil
             } = reform
    end

    test "carry the IS group too" do
      xml = 1 |> then(&Fixtures.proc_xml(items: &1)) |> with_item_is()
      assert {:ok, data} = Nfe.Data.from_xml(xml)

      assert %{"is_cst" => "000", "is_classification" => "000001", "is_amount" => "1,20"} =
               hd(data["items"])["reform"]
    end

    test "have no reform when the XML does not carry it" do
      xml = Fixtures.without_item_reform(Fixtures.proc_xml(items: 2))
      assert {:ok, data} = Nfe.Data.from_xml(xml)
      assert Enum.all?(data["items"], &(&1["reform"] == nil))
    end

    test "are printed in the portrait and in the landscape DANFE" do
      xml = Fixtures.proc_xml(items: 2) |> with_item_is()

      for orientation <- [:portrait, :landscape] do
        assert {:ok, pdf} = SefazDanfe.render(xml, orientation: orientation)
        text = text(pdf)

        assert text =~ "IBS/CBS CST 000 cClassTrib 000001"
        assert text =~ "BC R$ 240,00"
        assert text =~ "IBS R$ 0,24"
        assert text =~ "CBS R$ 2,16"
        assert text =~ "IS R$ 1,20"
      end
    end

    test "print nothing about the reform when the items have none" do
      xml = Fixtures.without_item_reform(Fixtures.proc_xml(items: 2))
      assert {:ok, pdf} = SefazDanfe.render(xml)
      refute text(pdf) =~ "cClassTrib"
    end
  end

  describe "the totals of the DANFE NF-e when vNFTot differs from vNF" do
    setup do
      xml = Fixtures.with_vnftot(Fixtures.proc_xml(), "254.40")
      assert xml =~ "<vNF>252.00</vNF>"
      assert xml =~ "<vNFTot>254.40</vNFTot>"
      %{xml: xml}
    end

    test "keep vNF as the document amount and vNFTot as the amount with IBS/CBS/IS", %{xml: xml} do
      assert {:ok, data} = Nfe.Data.from_xml(xml)

      assert data["totals"]["document_amount"] == "252,00"
      assert data["totals"]["ibs_cbs_is"]["document_amount"] == "254,40"
    end

    test "print both amounts in the portrait and in the landscape DANFE", %{xml: xml} do
      for orientation <- [:portrait, :landscape] do
        assert {:ok, pdf} = SefazDanfe.render(xml, orientation: orientation)
        text = text(pdf)

        assert text =~ "252,00"
        assert text =~ "254,40"
      end
    end
  end

  describe "the totals of the DANFE NFC-e" do
    test "carry the IBS, CBS and IS amounts" do
      xml = "nfce" |> Fixtures.xml("consumer-identified-card") |> Fixtures.with_nfce_reform()
      assert {:ok, data} = Nfce.Data.from_xml(xml)

      assert %{
               "ibs_cbs_base" => "5,00",
               "ibs_amount" => "0,01",
               "cbs_amount" => "0,05",
               "is_amount" => "0,50"
             } = data["totals"]["ibs_cbs_is"]
    end

    test "are printed in the receipt, 80 mm and 58 mm" do
      xml = "nfce" |> Fixtures.xml("consumer-identified-card") |> Fixtures.with_nfce_reform()

      for paper <- [:mm80, :mm58] do
        assert {:ok, pdf} = SefazDanfe.render(xml, paper: paper)
        assert text(pdf) =~ "TRIBUTOS DA REFORMA"
      end
    end

    test "are absent when the XML has no reform totals" do
      xml = Fixtures.xml("nfce", "consumer-identified-card")
      assert {:ok, data} = Nfce.Data.from_xml(xml)
      assert data["totals"]["ibs_cbs_is"] == nil

      assert {:ok, pdf} = SefazDanfe.render(xml)
      refute text(pdf) =~ "TRIBUTOS DA REFORMA"
    end
  end

  describe "the DACTE" do
    test "carries the reform group of the service" do
      xml = "cte" |> Fixtures.xml("cte") |> Fixtures.with_cte_reform()
      assert {:ok, data} = Cte.Data.from_xml(xml, 57)

      assert %{
               "cst" => "000",
               "classification" => "000001",
               "base" => "1.500,00",
               "ibs_amount" => "1,50",
               "cbs_rate" => "0,90",
               "cbs_amount" => "13,50",
               "document_amount" => "1.500,00"
             } = data["reform"]
    end

    test "prints the block of the reform for the CT-e" do
      xml = "cte" |> Fixtures.xml("cte") |> Fixtures.with_cte_reform()
      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = text(pdf)

      assert text =~ "INFORMAÇÕES DA REFORMA TRIBUTÁRIA (IBS/CBS)"
      assert text =~ "VALOR DA CBS"
      assert text =~ "13,50"
    end

    test "has no reform block when the XML has no such group" do
      xml = Fixtures.xml("cte", "cte")
      assert {:ok, data} = Cte.Data.from_xml(xml, 57)
      assert data["reform"] == nil

      assert {:ok, pdf} = SefazDanfe.render(xml)
      refute text(pdf) =~ "REFORMA TRIBUTÁRIA"
    end
  end
end
