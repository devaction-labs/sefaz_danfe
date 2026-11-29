defmodule SefazDanfe.NoticesTest do
  # not async: rendering emits the telemetry span that SefazDanfeTest listens to
  use ExUnit.Case, async: false

  alias SefazDanfe.Test.Fixtures
  alias SefazDanfe.Test.PdfText

  defp text(pdf), do: pdf |> PdfText.pages() |> Enum.join("\n")
  defp flat(pdf), do: pdf |> text() |> String.replace(~r/\s+/, " ")

  defp nfe, do: Fixtures.proc_xml(environment: 1)
  defp nfce, do: Fixtures.xml("nfce", "consumer-identified-card")
  defp cte, do: Fixtures.xml("cte", "cte")
  defp mdfe, do: Fixtures.xml("mdfe", "mdfe")

  describe "NF-e" do
    test "FS-IA and FS-DA print the technical problems notice, the entry time and the reason" do
      for tp_emis <- ["2", "5"] do
        xml = Fixtures.with_emission(nfe(), tp_emis)

        assert {:ok, %{"emission_type" => type, "contingency" => contingency}} =
                 SefazDanfe.data(xml)

        assert type == String.to_integer(tp_emis)
        assert %{"entered_at" => "13/10/2026 09:30:00", "reason" => "Falha" <> _} = contingency

        assert {:ok, pdf} = SefazDanfe.render(xml)
        text = flat(pdf)
        assert text =~ "DANFE EM CONTINGÊNCIA - IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS"
        assert text =~ "Entrada em contingência: 13/10/2026 09:30:00"
        assert text =~ "Justificativa: Falha na conexao com a SEFAZ autorizadora"
      end
    end

    test "FS-IA and FS-DA print the second barcode DADOS DA NF-E in place of the consulta URL" do
      for tp_emis <- ["2", "5"] do
        xml = Fixtures.with_emission(nfe(), tp_emis)

        assert {:ok, %{"contingency_code" => %{"digits" => digits, "formatted" => formatted}}} =
                 SefazDanfe.data(xml)

        # the NF-e fixture: recipient in RJ (33) with CNPJ 11222333000181, vNF 252,00, ICMS 28,80, no ST, day 13
        assert String.slice(digits, 0, 35) ==
                 "33#{tp_emis}11222333000181000000000252001213"

        assert formatted == SefazDanfe.ContingencyCode.format(digits)

        assert {:ok, pdf} = SefazDanfe.render(xml)
        text = flat(pdf)
        assert text =~ "DADOS DA NF-E"
        assert text =~ formatted
        refute text =~ "Consulta de autenticidade"
        refute text =~ "135260000012345"
        refute text =~ "Protocolo de autorização de uso"
      end

      assert {:ok, pdf} = SefazDanfe.render(nfe())
      assert flat(pdf) =~ "Consulta de autenticidade"
    end

    test "the code is only in the data of FS-IA and FS-DA" do
      for tp_emis <- ["1", "4", "6", "7"] do
        assert {:ok, %{"contingency_code" => nil}} =
                 SefazDanfe.data(Fixtures.with_emission(nfe(), tp_emis))
      end
    end

    test "EPEC prints the EPEC notice, labels the protocol box and keeps the consulta URL" do
      xml = Fixtures.with_emission(nfe(), "4")

      assert {:ok, %{"emission_type" => 4, "contingency" => %{"mode" => "epec"}}} =
               SefazDanfe.data(xml)

      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = flat(pdf)

      assert text =~
               "DANFE impresso em contingência - EPEC regularmente recebida pela Receita Federal do Brasil"

      assert text =~ "PROTOCOLO DE AUTORIZAÇÃO DO EPEC"
      assert text =~ "135260000012345"
      assert text =~ "Consulta de autenticidade"
      refute text =~ "DADOS DA NF-E"
      assert text =~ "Entrada em contingência: 13/10/2026 09:30:00"
    end

    test "SVC-AN and SVC-RS print as a normal emission, protocol and dhCont line included" do
      for tp_emis <- ["6", "7"] do
        xml = Fixtures.with_emission(nfe(), tp_emis)

        assert {:ok, %{"contingency" => %{"mode" => "svc" <> _}}} = SefazDanfe.data(xml)
        assert {:ok, pdf} = SefazDanfe.render(xml)
        text = flat(pdf)
        refute text =~ "DANFE EM CONTINGÊNCIA"
        refute text =~ "DANFE impresso"
        assert text =~ "Entrada em contingência: 13/10/2026 09:30:00"
        assert text =~ "Justificativa: Falha na conexao com a SEFAZ autorizadora"
        assert text =~ "135260000012345"
        assert text =~ "Consulta de autenticidade"
      end
    end

    test "a normal emission has no contingency" do
      assert {:ok, %{"emission_type" => 1, "contingency" => nil}} = SefazDanfe.data(nfe())
      assert {:ok, pdf} = SefazDanfe.render(nfe())
      refute flat(pdf) =~ "CONTINGÊNCIA"
    end

    test "a contingency without dhCont and xJust still prints the notice" do
      xml = Fixtures.with_emission(nfe(), "5", contingency: false)

      assert {:ok, %{"contingency" => %{"entered_at" => nil, "reason" => nil}}} =
               SefazDanfe.data(xml)

      assert {:ok, pdf} = SefazDanfe.render(xml)
      assert flat(pdf) =~ "IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS"
      assert flat(pdf) =~ "DADOS DA NF-E"
      refute flat(pdf) =~ "Justificativa"
    end

    test "the notice, the cancelation and the homologation banners coexist" do
      xml = Fixtures.proc_xml(environment: 2) |> Fixtures.with_emission("5")
      assert {:ok, pdf} = SefazDanfe.render(xml, canceled: true)
      text = flat(pdf)
      assert text =~ "NF-e CANCELADA"
      assert text =~ "SEM VALOR FISCAL"
      assert text =~ "EM CONTINGÊNCIA"
    end
  end

  describe "NFC-e" do
    defp offline_xml, do: Fixtures.with_emission(nfce(), "9")

    defp count(text, part), do: text |> String.split(part) |> length() |> Kernel.-(1)

    test "offline (tpEmis 9) prints the notice twice, pending, without dhCont and xJust" do
      xml = offline_xml() |> String.replace(~r{<protNFe.*</protNFe>}s, "")

      assert {:ok,
              %{
                "emission_type" => 9,
                "contingency" => %{"mode" => "offline", "entered_at" => "13/10/2026 09:30:00"}
              }} = SefazDanfe.data(xml)

      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = flat(pdf)
      assert count(text, "EMITIDA EM CONTINGÊNCIA") == 2
      assert count(text, "Pendente de autorização") == 2
      refute text =~ "Entrada em contingência"
      refute text =~ "Justificativa"
    end

    test "offline with a protocol is still pending and prints no protocol line" do
      assert {:ok, %{"protocol" => %{"number" => _}}} = SefazDanfe.data(offline_xml())
      assert {:ok, pdf} = SefazDanfe.render(offline_xml())
      text = flat(pdf)
      assert count(text, "EMITIDA EM CONTINGÊNCIA") == 2
      assert count(text, "Pendente de autorização") == 2
      refute text =~ "Protocolo de autorização:"
    end

    test "the notice is below the header and below the identification, in order" do
      assert {:ok, pdf} = SefazDanfe.render(offline_xml())
      text = flat(pdf)

      assert text =~
               ~r/Documento Auxiliar.*EMITIDA EM CONTINGÊNCIA.*Pendente de autorização.*NFC-e nº.*Emissão.*EMITIDA EM CONTINGÊNCIA/
    end

    test "an online emission prints no notice, no pending and exposes the print type" do
      assert {:ok, %{"emission_type" => 1, "contingency" => nil, "print_type" => 4}} =
               SefazDanfe.data(nfce())

      assert {:ok, pdf} = SefazDanfe.render(nfce())
      refute flat(pdf) =~ "CONTINGÊNCIA"
      refute flat(pdf) =~ "Pendente de autorização"
      assert flat(pdf) =~ "Protocolo de autorização:"
    end
  end

  describe "CT-e" do
    test "FS-DA prints the notice, the dhCont line and the second barcode DADOS DO CT-E" do
      xml = Fixtures.with_emission(cte(), "5")

      assert {:ok,
              %{
                "emission_type" => 5,
                "contingency" => %{"mode" => "fs_da"},
                "contingency_code" => %{"digits" => digits, "formatted" => formatted}
              }} = SefazDanfe.data(xml)

      # recipient 99999999000191 in SP (35), vTPrest 1.500,00, ICMS00 with vICMS, no ST, day 29
      assert String.slice(digits, 0, 35) ==
               "35" <> "5" <> "99999999000191" <> "00000000150000" <> "12" <> "29"

      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = flat(pdf)
      assert text =~ "DACTE EM CONTINGÊNCIA - IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS"
      assert text =~ "Justificativa: Falha na conexao"
      assert text =~ "DADOS DO CT-E"
      assert text =~ formatted
      refute text =~ "Consulta de autenticidade"
      refute text =~ "135260000012345"
    end

    test "EPEC prints no notice (the manuals define none) but keeps the dhCont line" do
      xml = Fixtures.with_emission(cte(), "4")

      assert {:ok, %{"contingency" => %{"mode" => "epec"}, "contingency_code" => nil}} =
               SefazDanfe.data(xml)

      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = flat(pdf)
      refute text =~ "EPEC"
      refute text =~ "DACTE EM CONTINGÊNCIA"
      refute text =~ "DADOS DO CT-E"
      assert text =~ "Entrada em contingência: 13/10/2026 09:30:00"
      assert text =~ "Consulta de autenticidade"
    end

    test "offline (tpEmis 2) prints no notice, only the dhCont line" do
      xml = Fixtures.with_emission(cte(), "2")
      assert {:ok, %{"contingency" => %{"mode" => "contingency"}}} = SefazDanfe.data(xml)
      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = flat(pdf)
      refute text =~ "CONTINGÊNCIA -"
      assert text =~ "Entrada em contingência: 13/10/2026 09:30:00"
    end

    test "SVC-RS and SVC-SP print as normal" do
      for tp_emis <- ["7", "8"] do
        assert {:ok, pdf} = SefazDanfe.render(Fixtures.with_emission(cte(), tp_emis))
        refute flat(pdf) =~ "CONTINGÊNCIA"
      end
    end
  end

  describe "MDF-e" do
    test "tpEmis 2 prints EMISSÃO EM CONTINGÊNCIA in the place of the protocol, with no banner" do
      xml = Fixtures.with_emission(mdfe(), "2")

      # the MDF-e layout has no dhCont / xJust
      assert {:ok,
              %{
                "emission_type" => 2,
                "contingency" => %{"mode" => "contingency", "entered_at" => nil, "reason" => nil}
              }} = SefazDanfe.data(xml)

      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = flat(pdf)
      assert text =~ "EMISSÃO EM CONTINGÊNCIA"
      refute text =~ "DAMDFE EM CONTINGÊNCIA"
      refute text =~ "PROBLEMAS TÉCNICOS"
      # in the protocol box: the label of the box comes right before the text
      assert text =~ ~r/PROTOCOLO DE AUTORIZAÇÃO DE USO\s*EMISSÃO EM CONTINGÊNCIA/
      refute text =~ "135260000012345"
    end

    test "a normal emission prints no notice" do
      assert {:ok, pdf} = SefazDanfe.render(mdfe())
      refute flat(pdf) =~ "CONTINGÊNCIA"
    end
  end
end
