defmodule SefazDanfe.Test.Fixtures do
  @moduledoc false

  alias SefazNfe.Builder

  @dir Path.expand("../fixtures/xml", __DIR__)

  @doc """
  The `nfeProc` of an NF-e with `items` items (default 1), with duplicatas and a carrier.

  Options: `:environment` (1 or 2, default 2), `:with_protocol` (default `true`), `:reform`
  (default `true`: the IBS/CBS and IS totals), `:info` (the `infCpl`), `:services` (adds the
  ISSQN total), `:code` (the product code of every item) and `:number`.
  """
  @spec proc_xml(keyword()) :: String.t()
  def proc_xml(opts \\ []) do
    {nfe, key} = nfe(opts)
    {:ok, %{xml: xml}} = Builder.build_nfe(nfe)

    if Keyword.get(opts, :with_protocol, true) do
      wrap(xml, key, nfe.ide.tp_amb)
    else
      ~s(<?xml version="1.0" encoding="UTF-8"?>) <> xml
    end
  end

  @doc "The names of the static `nfeProc` fixtures (`test/fixtures/xml/nfe/NAME.xml`)."
  @spec nfe_names() :: [String.t()]
  def nfe_names do
    @dir |> Path.join("nfe/*.xml") |> Path.wildcard() |> Enum.map(&Path.basename(&1, ".xml"))
  end

  @doc "The static XML `NAME.xml` of the fixture directory `kind` (`nfe`, `nfce`, `cte`, `mdfe`)."
  @spec xml(String.t(), String.t()) :: String.t()
  def xml(kind, name), do: @dir |> Path.join("#{kind}/#{name}.xml") |> File.read!()

  @doc """
  `xml` with its `tpEmis` set to `tp_emis` and, unless `contingency: false`, a `dhCont` and an
  `xJust` closing the `ide`.
  """
  @spec with_emission(String.t(), String.t(), keyword()) :: String.t()
  def with_emission(xml, tp_emis, opts \\ []) do
    xml =
      String.replace(xml, ~r{<tpEmis>\d</tpEmis>}, "<tpEmis>#{tp_emis}</tpEmis>", global: false)

    if Keyword.get(opts, :contingency, true) do
      String.replace(
        xml,
        "</ide>",
        "<dhCont>2026-10-13T09:30:00-03:00</dhCont><xJust>Falha na conexao com a SEFAZ autorizadora</xJust></ide>",
        global: false
      )
    else
      xml
    end
  end

  @doc """
  An NFC-e `xml` with the reform totals (`ISTot` and `IBSCBSTot`) after its `ICMSTot`.
  """
  @spec with_nfce_reform(String.t()) :: String.t()
  def with_nfce_reform(xml) do
    String.replace(
      xml,
      "</ICMSTot>",
      "</ICMSTot><ISTot><vIS>0.50</vIS></ISTot>" <>
        "<IBSCBSTot><vBCIBSCBS>5.00</vBCIBSCBS><gIBS><vIBS>0.01</vIBS></gIBS><gCBS><vCBS>0.05</vCBS></gCBS></IBSCBSTot>",
      global: false
    )
  end

  @doc """
  An NF-e `xml` whose `total/vNFTot` (the total with IBS/CBS/IS) is `amount`, leaving `vNF` alone.
  """
  @spec with_vnftot(String.t(), String.t()) :: String.t()
  def with_vnftot(xml, amount) do
    String.replace(xml, ~r{<vNFTot>[^<]*</vNFTot>}, "<vNFTot>#{amount}</vNFTot>", global: false)
  end

  @doc """
  A CT-e `xml` with the reform group (`IBSCBS` and `vTotDFe`) closing its `imp`.
  """
  @spec with_cte_reform(String.t()) :: String.t()
  def with_cte_reform(xml) do
    String.replace(
      xml,
      "</ICMS></imp>",
      "</ICMS><IBSCBS><CST>000</CST><cClassTrib>000001</cClassTrib><gIBSCBS><vBC>1500.00</vBC>" <>
        "<vIBS>1.50</vIBS><gCBS><pCBS>0.9000</pCBS><vCBS>13.50</vCBS></gCBS></gIBSCBS></IBSCBS>" <>
        "<vTotDFe>1500.00</vTotDFe></imp>",
      global: false
    )
  end

  @doc "`xml` of an NF-e without the `IBSCBS` and `IS` groups of its items."
  @spec without_item_reform(String.t()) :: String.t()
  def without_item_reform(xml) do
    xml
    |> String.replace(~r{<IBSCBS>.*?</IBSCBS>}s, "")
    |> String.replace(~r{<IS>.*?</IS>}s, "")
  end

  @doc "A PNG of `size` x `size` pixels, a solid blue square."
  @spec png(pos_integer()) :: binary()
  def png(size \\ 40) do
    row = <<0>> <> :binary.copy(<<0, 80, 200>>, size)

    body =
      chunk("IHDR", <<size::32, size::32, 8, 2, 0, 0, 0>>) <>
        chunk("IDAT", :zlib.compress(:binary.copy(row, size))) <> chunk("IEND", <<>>)

    <<137, "PNG\r\n", 26, 10>> <> body
  end

  defp chunk(type, data) do
    <<byte_size(data)::32>> <> type <> data <> <<:erlang.crc32(type <> data)::32>>
  end

  @doc "A small SVG logo."
  @spec svg() :: binary()
  def svg do
    ~s(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 40"><rect width="100" height="40" fill="#0050c8"/>) <>
      ~s(<circle cx="20" cy="20" r="12" fill="white"/></svg>)
  end

  defp wrap(xml, key, environment) do
    protocol =
      ~s(<protNFe versao="4.00"><infProt><tpAmb>#{environment}</tpAmb><verAplic>SP_NFE_PL_009_V4</verAplic>) <>
        ~s(<chNFe>#{key}</chNFe><dhRecbto>2026-10-13T10:00:05-03:00</dhRecbto><nProt>135260000012345</nProt>) <>
        ~s(<digVal>abc=</digVal><cStat>100</cStat><xMotivo>Autorizado o uso da NF-e</xMotivo></infProt></protNFe>)

    ~s(<?xml version="1.0" encoding="UTF-8"?><nfeProc xmlns="http://www.portalfiscal.inf.br/nfe" versao="4.00">) <>
      xml <> protocol <> "</nfeProc>"
  end

  @doc "The layout map (`infNFe`) of that NF-e and its access key."
  @spec nfe(keyword()) :: {map(), String.t()}
  def nfe(opts \\ []) do
    count = Keyword.get(opts, :items, 1)

    {:ok, %{nfe: base}} =
      @dir |> Path.join("base-layout.xml") |> File.read!() |> Builder.parse_nfe()

    template = hd(base.det)

    det =
      for n <- 1..count do
        put_in(template, [:prod, :c_prod], code(opts, n))
        |> put_in([:prod, :x_prod], "Caneta esferográfica azul modelo #{n}")
        |> Map.delete(:n_item)
      end

    det = Enum.map(det, &with_info/1)
    amount = Decimal.mult(Decimal.new("252.00"), count)

    nfe =
      base
      |> Map.delete(:id)
      |> update_in([:ide], &Map.delete(&1, :c_dv))
      |> Map.put(:det, det)
      |> put_in([:ide, :tp_amb], to_string(Keyword.get(opts, :environment, 2)))
      |> put_in([:ide, :n_nf], to_string(Keyword.get(opts, :number, 1001)))
      |> put_in([:total, :icms_tot, :v_nf], dec(amount))
      |> put_in([:total, :icms_tot, :v_prod], dec(Decimal.mult(Decimal.new("250.00"), count)))
      |> put_in([:total, :v_nf_tot], dec(amount))
      |> Map.put(:cobr, %{
        fat: %{n_fat: "001", v_orig: dec(amount), v_liq: dec(amount)},
        dup: [
          %{n_dup: "001", d_venc: "2026-11-13", v_dup: "126.00"},
          %{n_dup: "002", d_venc: "2026-12-13", v_dup: "126.00"}
        ]
      })
      |> put_in([:inf_adic, :inf_cpl], Keyword.get(opts, :info, base.inf_adic.inf_cpl))
      |> reform(Keyword.get(opts, :reform, true))
      |> services(Keyword.get(opts, :services, false))

    {:ok, %{access_key: key}} = Builder.build_nfe(nfe)
    {Map.put(nfe, :id, "NFe" <> key), key}
  end

  defp code(opts, n),
    do: Keyword.get(opts, :code, "PROD-#{String.pad_leading("#{n}", 4, "0")}")

  defp with_info(%{prod: %{x_prod: "Caneta esferográfica azul modelo 2"}} = det),
    do: Map.put(det, :inf_ad_prod, "Lote 77 validade 12/2027")

  defp with_info(det), do: det

  defp reform(nfe, true), do: put_in(nfe, [:total, :is_tot], %{v_is: "1.50"})

  defp reform(nfe, false),
    do: update_in(nfe, [:total], &(&1 |> Map.delete(:ibs_cbs_tot) |> Map.delete(:v_nf_tot)))

  defp services(nfe, true),
    do:
      put_in(nfe, [:total, :issqn_tot], %{
        v_serv: "500.00",
        v_bc: "500.00",
        v_iss: "25.00",
        d_compet: "2026-10-13"
      })
      |> put_in([:emit, :im], "55555")

  defp services(nfe, false), do: nfe

  defp dec(decimal), do: decimal |> Decimal.round(2) |> Decimal.to_string(:normal)
end
