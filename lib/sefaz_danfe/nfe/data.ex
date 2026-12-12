defmodule SefazDanfe.Nfe.Data do
  @moduledoc """
  The data of a DANFE, read from the `nfeProc` SEFAZ authorized: what the PDF is drawn from.

  Pure: it takes the XML (`SefazNfe.Builder.parse_nfe/2`) and answers a map with string keys that
  the JSON encoder takes as is. Every value is already presented the Brazilian way
  (`SefazDanfe.Format`) and is `nil` when the XML does not have it: nothing is computed or
  invented. The blocks follow the DANFE of the MOC (Anexo II): `emitter`, `recipient`, `billing`
  (fatura and duplicatas), `totals`, `transport`, `items`, `issqn` and `additional_info`, with the
  identification of the document and the `protocol` of the authorization at the top.

  `opts` takes `:canceled` (default `false`): the DANFE of a cancelled NF-e says so.
  """

  alias SefazDanfe.Contingency
  alias SefazDanfe.ContingencyCode
  alias SefazDanfe.Format
  alias SefazNfe.Builder

  @type t :: %{required(String.t()) => term()}

  @freight_modes %{
    "0" => "0-Remetente (CIF)",
    "1" => "1-Destinatário (FOB)",
    "2" => "2-Terceiros",
    "3" => "3-Próprio remetente",
    "4" => "4-Próprio destinatário",
    "9" => "9-Sem transporte"
  }

  @doc """
  The DANFE data of the `nfeProc` (or the `NFe`) in `xml`; `{:error, reason}` when it cannot be read.
  """
  @spec from_xml(String.t(), keyword()) :: {:ok, t()} | {:error, term()}
  def from_xml(xml, opts \\ []) when is_binary(xml) do
    with {:ok, %{nfe: nfe} = parsed} <- Builder.parse_nfe(xml, strict: false) do
      {:ok, build(nfe, parsed[:protocol], Keyword.get(opts, :canceled, false))}
    end
  end

  defp build(nfe, protocol, canceled?) do
    ide = nfe[:ide] || %{}
    environment = integer(ide[:tp_amb])
    key = access_key(nfe, protocol)

    %{
      "access_key" => key,
      "access_key_formatted" => Format.access_key(key),
      "environment" => environment,
      "homologation" => environment == 2,
      "canceled" => canceled?,
      "model" => ide[:mod],
      "series" => Format.series(ide[:serie]),
      "number" => Format.number(ide[:n_nf]),
      "operation_type" => integer(ide[:tp_nf]),
      "print_type" => integer(ide[:tp_imp]),
      "operation_nature" => ide[:nat_op],
      "issued_on" => Format.date(ide[:dh_emi]),
      "issued_at" => Format.datetime(ide[:dh_emi]),
      "departure_on" => Format.date(ide[:dh_saida_ent]),
      "departure_time" => Format.time(ide[:dh_saida_ent]),
      "emission_type" => Contingency.emission_type(ide),
      "contingency" => Contingency.build(:nfe, ide),
      "contingency_code" => contingency_code(nfe, ide),
      "protocol" => protocol(protocol),
      "emitter" => emitter(nfe[:emit]),
      "recipient" => recipient(nfe[:dest]),
      "billing" => billing(nfe[:cobr]),
      "totals" => totals(nfe[:total]),
      "transport" => transport(nfe[:transp]),
      "items" => Enum.map(nfe[:det] || [], &item/1),
      "issqn" => issqn(nfe),
      "additional_info" => additional_info(nfe[:inf_adic])
    }
  end

  # The second barcode "Dados da NF-e" (MOC 7, Anexo II, 2.9.2): FS-IA (2) and FS-DA (5) only.
  defp contingency_code(nfe, ide) do
    if ide[:tp_emis] in ["2", "5"] do
      dest = nfe[:dest] || %{}
      icms = get_in(nfe, [:total, :icms_tot]) || %{}

      ContingencyCode.build(%{
        uf: get_in(dest, [:ender_dest, :uf]),
        emission_type: Contingency.emission_type(ide),
        tax_id: dest[:cnpj] || dest[:cpf],
        amount: icms[:v_nf],
        own_icms?: ContingencyCode.positive?(icms[:v_icms]),
        st_icms?: ContingencyCode.positive?(icms[:v_st]),
        issued_at: ide[:dh_emi]
      })
    end
  end

  defp access_key(nfe, protocol) do
    case nfe[:id] do
      "NFe" <> key -> key
      _no_id -> protocol && protocol[:ch_nfe]
    end
  end

  defp integer(nil), do: nil

  defp integer(value) do
    case Integer.parse(value) do
      {number, ""} -> number
      _other -> nil
    end
  end

  defp protocol(%{n_prot: number} = protocol) when is_binary(number) do
    authorized_at = Format.datetime(protocol[:dh_recbto])

    %{
      "number" => number,
      "authorized_at" => authorized_at,
      "text" => Enum.join(Enum.reject([number, authorized_at], &is_nil/1), " - ")
    }
  end

  defp protocol(_protocol), do: nil

  defp emitter(nil), do: nil

  defp emitter(emit) do
    %{
      "name" => emit[:x_nome],
      "trade_name" => emit[:x_fant],
      "tax_id" => Format.tax_id(emit[:cnpj] || emit[:cpf]),
      "state_registration" => emit[:ie],
      "substitute_state_registration" => emit[:ie_st],
      "municipal_registration" => emit[:im],
      "phone" => Format.phone(get_in(emit, [:ender_emit, :fone])),
      "address" => address(emit[:ender_emit])
    }
  end

  defp recipient(nil), do: nil

  defp recipient(dest) do
    %{
      "name" => dest[:x_nome],
      "tax_id" => Format.tax_id(dest[:cnpj] || dest[:cpf] || dest[:id_estrangeiro]),
      "state_registration" => dest[:ie],
      "phone" => Format.phone(get_in(dest, [:ender_dest, :fone])),
      "address" => address(dest[:ender_dest])
    }
  end

  defp address(nil), do: nil

  defp address(address) do
    street =
      [address[:x_lgr], address[:nro], address[:x_cpl]]
      |> Enum.reject(&blank?/1)
      |> Enum.join(", ")

    %{
      "street" => blank_to_nil(street),
      "district" => address[:x_bairro],
      "city" => address[:x_mun],
      "state" => address[:uf],
      "zip" => Format.zip(address[:cep])
    }
  end

  defp billing(nil), do: nil

  defp billing(cobr) do
    fat = cobr[:fat]

    %{
      "invoice" =>
        fat &&
          %{
            "number" => fat[:n_fat],
            "original_amount" => Format.money(fat[:v_orig]),
            "discount_amount" => Format.money(fat[:v_desc]),
            "net_amount" => Format.money(fat[:v_liq])
          },
      "installments" =>
        for dup <- cobr[:dup] || [] do
          %{
            "number" => dup[:n_dup],
            "due_on" => Format.date(dup[:d_venc]),
            "amount" => Format.money(dup[:v_dup])
          }
        end
    }
  end

  defp totals(nil), do: nil

  defp totals(total) do
    icms = total[:icms_tot] || %{}

    %{
      "icms_base" => Format.money(icms[:v_bc]),
      "icms_amount" => Format.money(icms[:v_icms]),
      "icms_exempted_amount" => Format.money(icms[:v_icms_deson]),
      "fcp_amount" => Format.money(icms[:v_fcp]),
      "icms_st_base" => Format.money(icms[:v_bc_st]),
      "icms_st_amount" => Format.money(icms[:v_st]),
      "products_amount" => Format.money(icms[:v_prod]),
      "freight_amount" => Format.money(icms[:v_frete]),
      "insurance_amount" => Format.money(icms[:v_seg]),
      "discount_amount" => Format.money(icms[:v_desc]),
      "import_tax_amount" => Format.money(icms[:v_ii]),
      "ipi_amount" => Format.money(icms[:v_ipi]),
      "pis_amount" => Format.money(icms[:v_pis]),
      "cofins_amount" => Format.money(icms[:v_cofins]),
      "other_expenses_amount" => Format.money(icms[:v_outro]),
      "document_amount" => Format.money(icms[:v_nf]),
      "approximate_taxes_amount" => Format.money(icms[:v_tot_trib]),
      "ibs_cbs_is" => reform_totals(total)
    }
  end

  defp reform_totals(total) do
    ibs_cbs = total[:ibs_cbs_tot]
    selective = total[:is_tot]

    if ibs_cbs || selective do
      %{
        "ibs_cbs_base" => Format.money(ibs_cbs[:v_bc_ibs_cbs]),
        "ibs_amount" => Format.money(get_in(ibs_cbs, [:g_ibs, :v_ibs])),
        "cbs_amount" => Format.money(get_in(ibs_cbs, [:g_cbs, :v_cbs])),
        "is_amount" => Format.money(selective && selective[:v_is]),
        "document_amount" => Format.money(total[:v_nf_tot])
      }
    end
  end

  defp transport(nil), do: nil

  defp transport(transp) do
    carrier = transp[:transporta]
    vehicle = transp[:veic_transp]

    %{
      "freight_mode" => @freight_modes[transp[:mod_frete]],
      "carrier" =>
        carrier &&
          %{
            "name" => carrier[:x_nome],
            "tax_id" => Format.tax_id(carrier[:cnpj] || carrier[:cpf]),
            "state_registration" => carrier[:ie],
            "address" => carrier[:x_ender],
            "city" => carrier[:x_mun],
            "state" => carrier[:uf]
          },
      "vehicle" =>
        vehicle &&
          %{"plate" => vehicle[:placa], "state" => vehicle[:uf], "rntc" => vehicle[:rntc]},
      "volumes" =>
        for vol <- transp[:vol] || [] do
          %{
            "quantity" => vol[:q_vol],
            "species" => vol[:esp],
            "brand" => vol[:marca],
            "number" => vol[:n_vol],
            "gross_weight" => Format.quantity(vol[:peso_b], 3),
            "net_weight" => Format.quantity(vol[:peso_l], 3)
          }
        end
    }
  end

  defp item(det) do
    prod = det[:prod] || %{}
    imposto = det[:imposto] || %{}

    %{
      "number" => det[:n_item],
      "code" => prod[:c_prod],
      "description" => prod[:x_prod],
      "additional_info" => det[:inf_ad_prod],
      "traceability" => Enum.map(prod[:rastro] || [], &trace/1),
      "ncm" => prod[:ncm],
      "tax_situation" => tax_situation(imposto[:icms]),
      "cfop" => prod[:cfop],
      "unit" => prod[:u_com],
      "quantity" => Format.quantity(prod[:q_com]),
      "unit_price" => Format.quantity(prod[:v_un_com]),
      "amount" => Format.money(prod[:v_prod]),
      "discount_amount" => zero_money(prod[:v_desc]),
      "icms_base" => zero_money(icms(imposto[:icms])[:v_bc]),
      "icms_amount" => zero_money(icms(imposto[:icms])[:v_icms]),
      "icms_rate" => zero_percent(icms(imposto[:icms])[:p_icms]),
      "ipi_amount" => zero_money(get_in(imposto, [:ipi, :ipi_trib, :v_ipi])),
      "ipi_rate" => zero_percent(get_in(imposto, [:ipi, :ipi_trib, :p_ipi])),
      "reform" => item_reform(imposto)
    }
  end

  # The reform groups of the item (`IBSCBS` and `IS`): the CST and cClassTrib, the base and the
  # IBS, CBS and IS values. `nil` when the item carries neither group.
  defp item_reform(imposto) do
    ibs_cbs = imposto[:ibs_cbs]
    selective = imposto[:is]

    if ibs_cbs || selective do
      %{
        "cst" => ibs_cbs && ibs_cbs[:cst],
        "classification" => ibs_cbs && ibs_cbs[:c_class_trib],
        "ibs_cbs_base" => Format.money(get_in(ibs_cbs, [:g_ibs_cbs, :v_bc])),
        "ibs_rate" => ibs_rate(get_in(ibs_cbs, [:g_ibs_cbs])),
        "ibs_amount" => Format.money(get_in(ibs_cbs, [:g_ibs_cbs, :v_ibs])),
        "cbs_rate" => Format.percent(get_in(ibs_cbs, [:g_ibs_cbs, :g_cbs, :p_cbs])),
        "cbs_amount" => Format.money(get_in(ibs_cbs, [:g_ibs_cbs, :g_cbs, :v_cbs])),
        "is_cst" => selective && selective[:cst_is],
        "is_classification" => selective && selective[:c_class_trib_is],
        "is_amount" => Format.money(selective && selective[:v_is])
      }
    end
  end

  # The IBS rate of an item is the sum of the state and the municipal ones.
  defp ibs_rate(nil), do: nil

  defp ibs_rate(group) do
    rates =
      [get_in(group, [:g_ibs_uf, :p_ibs_uf]), get_in(group, [:g_ibs_mun, :p_ibs_mun])]
      |> Enum.reject(&is_nil/1)
      |> Enum.map(&Decimal.new/1)

    if rates != [],
      do: rates |> Enum.reduce(&Decimal.add/2) |> Decimal.to_string(:normal) |> Format.percent()
  end

  defp zero_money(nil), do: Format.money("0")
  defp zero_money(value), do: Format.money(value)

  defp zero_percent(nil), do: Format.percent("0")
  defp zero_percent(value), do: Format.percent(value)

  defp trace(rastro) do
    %{
      "batch" => rastro[:n_lote],
      "quantity" => Format.quantity(rastro[:q_lote]),
      "manufactured_on" => Format.date(rastro[:d_fab]),
      "expires_on" => Format.date(rastro[:d_val])
    }
  end

  defp icms(%{} = icms), do: icms |> Map.values() |> List.first(%{})
  defp icms(_no_icms), do: %{}

  defp tax_situation(icms) do
    group = icms(icms)

    case group[:orig] do
      nil -> nil
      origin -> origin <> (group[:cst] || group[:csosn] || "")
    end
  end

  defp issqn(nfe) do
    if tot = get_in(nfe, [:total, :issqn_tot]) do
      %{
        "municipal_registration" => get_in(nfe, [:emit, :im]),
        "services_amount" => Format.money(tot[:v_serv]),
        "base" => Format.money(tot[:v_bc]),
        "amount" => Format.money(tot[:v_iss])
      }
    end
  end

  defp additional_info(nil), do: nil

  defp additional_info(inf) do
    %{
      "taxpayer" => inf[:inf_cpl],
      "fisco" => inf[:inf_ad_fisco]
    }
  end

  defp blank?(value), do: is_nil(value) or value == ""
  defp blank_to_nil(""), do: nil
  defp blank_to_nil(value), do: value
end
