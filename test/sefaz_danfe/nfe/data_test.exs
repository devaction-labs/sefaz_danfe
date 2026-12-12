defmodule SefazDanfe.Nfe.DataTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.Nfe.Data
  alias SefazDanfe.Test.Fixtures

  defp data!(xml, opts \\ []) do
    assert {:ok, data} = Data.from_xml(xml, opts)
    data
  end

  describe "a complete nfeProc" do
    setup do
      xml =
        Fixtures.proc_xml(items: 3, services: true, info: "Pedido 4521; entrega comercial.")

      %{data: data!(xml)}
    end

    test "identifies the document and the authorization", %{data: data} do
      assert %{
               "model" => "55",
               "series" => "001",
               "number" => "000.001.001",
               "operation_type" => 1,
               "operation_nature" => "Venda de produção do estabelecimento",
               "issued_on" => "13/10/2026",
               "issued_at" => "13/10/2026 10:00:00",
               "environment" => 2,
               "homologation" => true,
               "canceled" => false,
               "departure_on" => nil,
               "protocol" => %{
                 "number" => "135260000012345",
                 "authorized_at" => "13/10/2026 10:00:05",
                 "text" => "135260000012345 - 13/10/2026 10:00:05"
               }
             } = data

      assert data["access_key"] =~ ~r/\A\d{44}\z/

      assert data["access_key_formatted"] ==
               String.replace(data["access_key"], ~r/(\d{4})(?=\d)/, "\\1 ")
    end

    test "emitter and recipient, as the DANFE prints them", %{data: data} do
      assert %{
               "name" => "Empresa Teste LTDA",
               "tax_id" => "11.222.333/0001-81",
               "state_registration" => "111111111111",
               "municipal_registration" => "55555",
               "phone" => "(11) 3333-4444",
               "address" => %{
                 "street" => "Rua A, 10",
                 "district" => "Centro",
                 "city" => "Sao Paulo",
                 "state" => "SP",
                 "zip" => "01001-000"
               }
             } = data["emitter"]

      assert %{
               "tax_id" => "11.222.333/0001-81",
               "state_registration" => "12345678",
               "address" => %{"street" => "Avenida Rio Branco, 156", "zip" => "20040-003"}
             } = data["recipient"]
    end

    test "fatura and duplicatas", %{data: data} do
      assert %{
               "invoice" => %{"number" => "001", "net_amount" => "756,00"},
               "installments" => [
                 %{"number" => "001", "due_on" => "13/11/2026", "amount" => "126,00"},
                 %{"number" => "002", "due_on" => "13/12/2026", "amount" => "126,00"}
               ]
             } = data["billing"]
    end

    test "totals, with the reform's IBS, CBS and IS", %{data: data} do
      assert %{
               "icms_base" => "240,00",
               "icms_amount" => "28,80",
               "products_amount" => "750,00",
               "ipi_amount" => "12,00",
               "document_amount" => "756,00",
               "approximate_taxes_amount" => "75,00",
               "ibs_cbs_is" => %{
                 "ibs_cbs_base" => "240,00",
                 "ibs_amount" => "0,24",
                 "cbs_amount" => "2,16",
                 "is_amount" => "1,50",
                 "document_amount" => "756,00"
               }
             } = data["totals"]
    end

    test "transport and volumes", %{data: data} do
      assert %{
               "freight_mode" => "0-Remetente (CIF)",
               "carrier" => %{
                 "name" => "Transportadora Exemplo Ltda",
                 "tax_id" => "34.028.316/0001-03",
                 "city" => "Guarulhos",
                 "state" => "SP"
               },
               "volumes" => [
                 %{
                   "quantity" => "10",
                   "species" => "CAIXA",
                   "gross_weight" => "12,50",
                   "net_weight" => "12,00"
                 }
               ]
             } = data["transport"]
    end

    test "one entry per item, with the taxes of its line", %{data: data} do
      assert [first, second, third] = data["items"]

      assert %{
               "code" => "PROD-0001",
               "description" => "Caneta esferográfica azul modelo 1",
               "ncm" => "96081000",
               "tax_situation" => "000",
               "cfop" => "6101",
               "unit" => "CX",
               "quantity" => "10,00",
               "unit_price" => "25,00",
               "amount" => "250,00",
               "discount_amount" => "10,00",
               "icms_base" => "240,00",
               "icms_amount" => "28,80",
               "icms_rate" => "12,00",
               "ipi_amount" => "12,00",
               "ipi_rate" => "5,00",
               "additional_info" => nil,
               "traceability" => []
             } = first

      assert second["additional_info"] == "Lote 77 validade 12/2027"
      assert third["number"] == "3"
    end

    test "ISSQN and the additional information", %{data: data} do
      assert data["issqn"] == %{
               "municipal_registration" => "55555",
               "services_amount" => "500,00",
               "base" => "500,00",
               "amount" => "25,00"
             }

      assert data["additional_info"] == %{
               "taxpayer" => "Pedido 4521; entrega comercial.",
               "fisco" => nil
             }
    end

    test "is JSON as it stands (string keys, text and nil only)", %{data: data} do
      assert data |> JSON.encode!() |> JSON.decode!() == data
    end
  end

  describe "variations of the XML" do
    test "production and a cancelled document" do
      data = data!(Fixtures.proc_xml(environment: 1), canceled: true)
      assert %{"environment" => 1, "homologation" => false, "canceled" => true} = data
    end

    test "without the reform totals, the ISSQN or an additional text" do
      data = data!(Fixtures.proc_xml(reform: false))
      assert data["totals"]["ibs_cbs_is"] == nil
      assert data["issqn"] == nil
    end

    test "an NFe without the protocol has none (the key comes from its Id)" do
      data = data!(Fixtures.proc_xml(with_protocol: false))
      assert data["protocol"] == nil
      assert data["access_key"] =~ ~r/\A\d{44}\z/
    end
  end

  describe "the gateway's payload fixtures" do
    for name <- Fixtures.nfe_names() do
      test "#{name} is read in every block" do
        data = data!(Fixtures.xml("nfe", unquote(name)))

        assert data["access_key"] =~ ~r/\A\d{44}\z/
        assert data["protocol"]["number"] == "135260000012345"
        assert data["emitter"]["tax_id"] == "11.222.333/0001-81"
        assert [_ | _] = data["items"]
        assert data["totals"]["document_amount"] =~ ~r/\A[\d.]+,\d\d\z/
        assert Enum.all?(data["items"], &(&1["tax_situation"] =~ ~r/\A\d{3,4}\z/))
      end
    end

    test "the Simples Nacional one shows origin and CSOSN as O/CST" do
      data = data!(Fixtures.xml("nfe", "simples-nacional"))
      assert [%{"tax_situation" => situation} | _] = data["items"]
      assert String.length(situation) == 4
    end

    test "the pharma one lists the batches of each item" do
      data = data!(Fixtures.xml("nfe", "pharma-public-body"))
      traces = Enum.flat_map(data["items"], & &1["traceability"])

      assert [%{"batch" => batch, "quantity" => _, "manufactured_on" => _, "expires_on" => _} | _] =
               traces

      assert is_binary(batch)
    end
  end

  describe "what the XML does not have stays blank" do
    test "a document without recipient, billing, transport, totals or tax" do
      xml =
        ~s(<NFe xmlns="http://www.portalfiscal.inf.br/nfe"><infNFe Id="NFe35261011222333000181550010000010011498138603" versao="4.00">) <>
          ~s(<ide><cUF>35</cUF><cNF>49813860</cNF><natOp>Venda</natOp><mod>55</mod><serie>1</serie><nNF>7</nNF>) <>
          ~s(<dhEmi>2026-10-13T10:00:00-03:00</dhEmi><tpNF>1</tpNF><idDest>1</idDest><cMunFG>3550308</cMunFG><tpImp>1</tpImp>) <>
          ~s(<tpEmis>1</tpEmis><cDV>3</cDV><tpAmb>1</tpAmb><finNFe>1</finNFe><indFinal>1</indFinal><indPres>1</indPres>) <>
          ~s(<procEmi>0</procEmi><verProc>x</verProc></ide><emit><CPF>12345678909</CPF><xNome>Autonomo</xNome>) <>
          ~s(<enderEmit><xLgr>Rua</xLgr><nro>1</nro><xBairro>B</xBairro><cMun>3550308</cMun><xMun>SP</xMun><UF>SP</UF></enderEmit>) <>
          ~s(<IE>ISENTO</IE><CRT>1</CRT></emit>) <>
          ~s(<det nItem="1"><prod><cProd>1</cProd><cEAN>SEM GTIN</cEAN><xProd>X</xProd><NCM>00000000</NCM><CFOP>5102</CFOP>) <>
          ~s(<uCom>UN</uCom><qCom>1.0000</qCom><vUnCom>1.00</vUnCom><vProd>1.00</vProd><cEANTrib>SEM GTIN</cEANTrib>) <>
          ~s(<uTrib>UN</uTrib><qTrib>1.0000</qTrib><vUnTrib>1.00</vUnTrib><indTot>1</indTot></prod><imposto/></det>) <>
          ~s(</infNFe></NFe>)

      data = data!(xml)

      assert data["emitter"]["tax_id"] == "123.456.789-09"
      assert data["emitter"]["phone"] == nil
      assert data["recipient"] == nil
      assert data["billing"] == nil
      assert data["totals"] == nil
      assert data["transport"] == nil
      assert data["protocol"] == nil
      assert data["additional_info"] == nil

      assert [%{"tax_situation" => nil, "icms_amount" => "0,00", "ipi_amount" => "0,00"}] =
               data["items"]
    end
  end

  describe "a sparse document" do
    @head ~s(<NFe xmlns="http://www.portalfiscal.inf.br/nfe"><infNFe Id="NFe35261011222333000181550010000010011498138603" versao="4.00">) <>
            ~s(<ide><cUF>35</cUF><cNF>49813860</cNF><natOp>Venda</natOp><mod>55</mod><serie>1</serie><nNF>7</nNF>) <>
            ~s(<dhEmi>2026-10-13T10:00:00-03:00</dhEmi><tpNF>x</tpNF><idDest>1</idDest><cMunFG>3550308</cMunFG><tpImp>1</tpImp>) <>
            ~s(<tpEmis>1</tpEmis><cDV>3</cDV><finNFe>1</finNFe><indFinal>1</indFinal><indPres>1</indPres>) <>
            ~s(<procEmi>0</procEmi><verProc>x</verProc></ide>)

    test "has no emitter, an address-less recipient, installments without fatura and a vehicle" do
      xml =
        @head <>
          ~s(<dest><CNPJ>11222333000181</CNPJ><xNome>Cliente</xNome><indIEDest>9</indIEDest></dest>) <>
          ~s(<transp><modFrete>1</modFrete><veicTransp><placa>ABC1D23</placa><UF>SP</UF><RNTC>123456</RNTC></veicTransp></transp>) <>
          ~s(<cobr><dup><nDup>001</nDup><dVenc>2026-11-13</dVenc><vDup>10.00</vDup></dup></cobr>) <>
          ~s(</infNFe></NFe>)

      data = data!(xml)

      assert data["emitter"] == nil
      assert data["environment"] == nil
      assert data["homologation"] == false
      assert data["operation_type"] == nil
      assert data["recipient"]["address"] == nil
      assert data["recipient"]["name"] == "Cliente"
      assert data["billing"]["invoice"] == nil
      assert [%{"amount" => "10,00"}] = data["billing"]["installments"]

      assert data["transport"]["freight_mode"] == "1-Destinatário (FOB)"
      assert data["transport"]["carrier"] == nil

      assert data["transport"]["vehicle"] == %{
               "plate" => "ABC1D23",
               "state" => "SP",
               "rntc" => "123456"
             }

      assert data["transport"]["volumes"] == []
    end

    test "an address of no street has none to show" do
      xml =
        @head <>
          ~s(<dest><CNPJ>11222333000181</CNPJ><xNome>Cliente</xNome><enderDest><xBairro>Centro</xBairro></enderDest></dest>) <>
          ~s(</infNFe></NFe>)

      assert %{"street" => nil, "district" => "Centro"} = data!(xml)["recipient"]["address"]
    end
  end

  describe "unreadable input" do
    test "is an error, never a crash" do
      assert {:error, _reason} = Data.from_xml("not xml")

      assert {:error, _reason} =
               Data.from_xml(~s(<nfeProc xmlns="http://example.com/other"><NFe/></nfeProc>))

      assert {:error, {:xml, :dtd_forbidden}} = Data.from_xml("<!DOCTYPE x><a/>")
    end
  end
end
