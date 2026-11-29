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

    test "EPEC prints the EPEC notice and labels the protocol box" do
      xml = Fixtures.with_emission(nfe(), "4")

      assert {:ok, %{"emission_type" => 4, "contingency" => %{"mode" => "epec"}}} =
               SefazDanfe.data(xml)

      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = flat(pdf)

      assert text =~
               "DANFE impresso em contingência - EPEC regularmente recebido pela Receita Federal do Brasil"

      assert text =~ "REGISTRO DO EPEC"
      assert text =~ "135260000012345"
    end

    test "SVC-AN and SVC-RS print as a normal emission, protocol included" do
      for tp_emis <- ["6", "7"] do
        xml = Fixtures.with_emission(nfe(), tp_emis)

        assert {:ok, %{"contingency" => %{"mode" => "svc" <> _}}} = SefazDanfe.data(xml)
        assert {:ok, pdf} = SefazDanfe.render(xml)
        text = flat(pdf)
        refute text =~ "CONTINGÊNCIA"
        refute text =~ "Justificativa"
        assert text =~ "135260000012345"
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
    test "offline (tpEmis 9) says it was issued in contingency and is pending" do
      xml = Fixtures.with_emission(nfce(), "9") |> String.replace(~r{<protNFe.*</protNFe>}s, "")

      assert {:ok, %{"emission_type" => 9, "contingency" => %{"mode" => "offline"}}} =
               SefazDanfe.data(xml)

      assert {:ok, pdf} = SefazDanfe.render(xml)
      text = flat(pdf)
      assert text =~ "EMITIDA EM CONTINGÊNCIA"
      assert text =~ "Pendente de autorização"
      assert text =~ "Entrada em contingência: 13/10/2026 09:30:00"
    end

    test "offline but already authorized is no longer pending" do
      xml = Fixtures.with_emission(nfce(), "9")
      assert {:ok, pdf} = SefazDanfe.render(xml)
      assert flat(pdf) =~ "EMITIDA EM CONTINGÊNCIA"
      refute flat(pdf) =~ "Pendente de autorização"
    end

    test "an online emission prints no notice and exposes the print type" do
      assert {:ok, %{"emission_type" => 1, "contingency" => nil, "print_type" => 4}} =
               SefazDanfe.data(nfce())

      assert {:ok, pdf} = SefazDanfe.render(nfce())
      refute flat(pdf) =~ "CONTINGÊNCIA"
    end
  end

  describe "CT-e" do
    test "FS-DA and EPEC print their notices" do
      assert {:ok, %{"emission_type" => 5, "contingency" => %{"mode" => "fs_da"}}} =
               SefazDanfe.data(Fixtures.with_emission(cte(), "5"))

      assert {:ok, fs_da} = SefazDanfe.render(Fixtures.with_emission(cte(), "5"))

      assert flat(fs_da) =~
               "DACTE EM CONTINGÊNCIA - IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS"

      assert flat(fs_da) =~ "Justificativa: Falha na conexao"

      assert {:ok, epec} = SefazDanfe.render(Fixtures.with_emission(cte(), "4"))
      assert flat(epec) =~ "DACTE impresso em contingência - EPEC regularmente recebido"
    end

    test "SVC-RS and SVC-SP print as normal" do
      for tp_emis <- ["7", "8"] do
        assert {:ok, pdf} = SefazDanfe.render(Fixtures.with_emission(cte(), tp_emis))
        refute flat(pdf) =~ "CONTINGÊNCIA"
      end
    end
  end

  describe "MDF-e" do
    test "tpEmis 2 prints the contingency notice" do
      xml = Fixtures.with_emission(mdfe(), "2")

      # the MDF-e layout has no dhCont / xJust
      assert {:ok,
              %{
                "emission_type" => 2,
                "contingency" => %{"mode" => "contingency", "entered_at" => nil, "reason" => nil}
              }} = SefazDanfe.data(xml)

      assert {:ok, pdf} = SefazDanfe.render(xml)
      assert flat(pdf) =~ "DAMDFE EM CONTINGÊNCIA - IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS"
    end

    test "a normal emission prints no notice" do
      assert {:ok, pdf} = SefazDanfe.render(mdfe())
      refute flat(pdf) =~ "CONTINGÊNCIA"
    end
  end
end
