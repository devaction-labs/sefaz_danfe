defmodule SefazDanfe.Cte.Data do
  @moduledoc """
  The data of a DACTE, read from the `cteProc` (or `cteOSProc`) SEFAZ authorized: what the PDF is
  drawn from.

  Pure: it takes the XML (`SefazNfe.Builder.parse_cte/2`, `parse_cte_os/2`) and answers a map with
  string keys that the JSON encoder takes as is. Every value is already presented the Brazilian way
  (`SefazDanfe.Format`) and is `nil` when the XML does not have it: nothing is computed or invented.
  The blocks follow the DACTE of the MOC (road modal): the identification of the document at the top
  with the `protocol` of the authorization, the `emitter`, the `taker` and the parties of the
  service (`sender`, `recipient`, `dispatcher`, `receiver`), the `amounts` of the service and its
  `icms`, the `cargo` with the NF-e it carries (a CT-e) or the `service` (a CT-e OS), the road
  `modal` and the `additional_info`.
  """

  alias SefazDanfe.Contingency
  alias SefazDanfe.ContingencyCode
  alias SefazDanfe.Format
  alias SefazNfe.Builder

  @type t :: %{required(String.t()) => term()}

  @taker_roles %{
    "0" => :rem,
    "1" => :exped,
    "2" => :receb,
    "3" => :dest
  }

  @service_types %{
    "0" => "Normal",
    "1" => "Subcontratação",
    "2" => "Redespacho",
    "3" => "Redespacho intermediário",
    "4" => "Serviço vinculado a multimodal",
    "6" => "Transporte de pessoas",
    "7" => "Transporte de valores",
    "8" => "Excesso de bagagem"
  }

  @icms_labels %{
    "00" => "00 - Tributação normal do ICMS",
    "20" => "20 - Tributação com redução de BC do ICMS",
    "40" => "40 - ICMS isento",
    "41" => "41 - ICMS não tributado",
    "45" => "45 - ICMS isento, não tributado ou diferido",
    "51" => "51 - ICMS diferido",
    "60" => "60 - ICMS cobrado por substituição tributária",
    "90" => "90 - ICMS outros"
  }

  @doc "The DACTE data of the `cteProc` of a document of `model` (57 or 67) in `xml`."
  @spec from_xml(String.t(), 57 | 67) :: {:ok, t()} | {:error, term()}
  def from_xml(xml, 57) when is_binary(xml) do
    with {:ok, %{cte: cte} = parsed} <- Builder.parse_cte(xml, strict: false) do
      {:ok, build(cte, parsed[:protocol], 57)}
    end
  end

  def from_xml(xml, 67) when is_binary(xml) do
    with {:ok, %{cte_os: cte} = parsed} <- Builder.parse_cte_os(xml, strict: false) do
      {:ok, build(cte, parsed[:protocol], 67)}
    end
  end

  defp build(cte, protocol, model) do
    ide = cte[:ide] || %{}
    environment = integer(ide[:tp_amb])
    key = access_key(cte, protocol)

    %{
      "access_key" => key,
      "access_key_formatted" => Format.access_key(key),
      "environment" => environment,
      "homologation" => environment == 2,
      "model" => model,
      "title" => if(model == 67, do: "DACTE OS", else: "DACTE"),
      "subtitle" =>
        if(model == 67,
          do: "Documento Auxiliar do Conhecimento de Transporte Eletrônico para Outros Serviços",
          else: "Documento Auxiliar do Conhecimento de Transporte Eletrônico"
        ),
      "series" => Format.series(ide[:serie]),
      "number" => Format.number(ide[:n_ct]),
      "issued_at" => Format.datetime(ide[:dh_emi]),
      "operation_nature" => ide[:nat_op],
      "cfop" => ide[:cfop],
      "service_type" => Map.get(@service_types, ide[:tp_serv]),
      "modal" => "Rodoviário",
      "origin" => place(ide[:x_mun_ini], ide[:uf_ini]),
      "destination" => place(ide[:x_mun_fim], ide[:uf_fim]),
      "emission_type" => Contingency.emission_type(ide),
      "contingency" => Contingency.build(:cte, ide),
      "contingency_code" => contingency_code(cte, ide),
      "protocol" => protocol(protocol),
      "emitter" => emitter(cte[:emit]),
      "taker" => taker(cte, ide),
      "sender" => party(cte[:rem]),
      "recipient" => party(cte[:dest]),
      "dispatcher" => party(cte[:exped]),
      "receiver" => party(cte[:receb]),
      "amounts" => amounts(cte[:v_prest]),
      "icms" => icms(get_in(cte, [:imp, :icms])),
      "reform" => reform(cte[:imp]),
      "cargo" => cargo(cte[:inf_cte_norm]),
      "service" => service(cte[:inf_cte_norm]),
      "modal_data" => modal(cte[:inf_cte_norm]),
      "additional_info" => additional_info(cte[:compl])
    }
  end

  # The second barcode "Dados do CT-e" (DACTE MOC 3.00a, 2.18.2): FS-DA (5) only. The party is the
  # recipient, or the sender when the CT-e has no recipient (the manual says "destinatário ou remetente").
  defp contingency_code(cte, ide) do
    if ide[:tp_emis] == "5" do
      party = cte[:dest] || cte[:rem] || %{}
      address = party[:ender_dest] || party[:ender_reme] || %{}
      icms = icms_group(get_in(cte, [:imp, :icms]))

      ContingencyCode.build(%{
        uf: address[:uf],
        emission_type: Contingency.emission_type(ide),
        tax_id: party[:cnpj] || party[:cpf],
        amount: get_in(cte, [:v_prest, :v_t_prest]),
        own_icms?: not is_nil(icms[:v_icms]),
        st_icms?: not is_nil(icms[:v_icms_st_ret]),
        issued_at: ide[:dh_emi]
      })
    end
  end

  defp icms_group(%{} = icms), do: icms |> Map.values() |> List.first(%{})
  defp icms_group(_none), do: %{}

  defp access_key(cte, protocol) do
    case cte[:id] do
      "CTe" <> key -> key
      _no_id -> protocol && protocol[:ch_cte]
    end
  end

  defp integer(nil), do: nil

  defp integer(value) do
    case Integer.parse(value) do
      {number, ""} -> number
      _other -> nil
    end
  end

  defp place(city, uf), do: join([city, uf], " - ")

  defp join(parts, separator) do
    case Enum.reject(parts, &(&1 in [nil, ""])) do
      [] -> nil
      kept -> Enum.join(kept, separator)
    end
  end

  defp protocol(%{n_prot: number} = protocol) when is_binary(number) do
    authorized_at = Format.datetime(protocol[:dh_recbto])

    %{
      "number" => number,
      "authorized_at" => authorized_at,
      "text" => join([number, authorized_at], " - ")
    }
  end

  defp protocol(_protocol), do: nil

  defp emitter(nil), do: nil

  defp emitter(emit) do
    address = emit[:ender_emit] || %{}

    %{
      "name" => emit[:x_nome],
      "trade_name" => emit[:x_fant],
      "tax_id" => Format.tax_id(emit[:cnpj] || emit[:cpf]),
      "state_registration" => emit[:ie],
      "address" => address_text(address),
      "city" => place(address[:x_mun], address[:uf]),
      "zip" => Format.zip(address[:cep]),
      "phone" => Format.phone(address[:fone])
    }
  end

  defp taker(cte, ide) do
    case {ide[:toma3], ide[:toma4], cte[:toma]} do
      {%{toma: role}, _toma4, _os} -> party(cte[Map.fetch!(@taker_roles, role)])
      {_toma3, %{} = toma4, _os} -> party(toma4, :ender_toma)
      {_toma3, _toma4, %{} = toma} -> party(toma, :ender_toma)
      _none -> nil
    end
  end

  defp party(party), do: party(party, nil)

  defp party(nil, _address_key), do: nil

  defp party(party, address_key) do
    address = party[address_key || address_of(party)] || %{}

    %{
      "name" => party[:x_nome],
      "trade_name" => party[:x_fant],
      "tax_id" => Format.tax_id(party[:cnpj] || party[:cpf]),
      "state_registration" => party[:ie],
      "address" => address_text(address),
      "city" => place(address[:x_mun], address[:uf]),
      "zip" => Format.zip(address[:cep]),
      "phone" => Format.phone(party[:fone]),
      "country" => address[:x_pais]
    }
  end

  defp address_of(party) do
    Enum.find(
      [:ender_reme, :ender_dest, :ender_exped, :ender_receb, :ender_toma],
      &Map.has_key?(party, &1)
    )
  end

  defp address_text(address) do
    join(
      [
        join([address[:x_lgr], address[:nro]], ", "),
        address[:x_cpl],
        address[:x_bairro]
      ],
      " - "
    )
  end

  defp amounts(nil), do: nil

  defp amounts(v_prest) do
    %{
      "total" => Format.money(v_prest[:v_t_prest]),
      "receivable" => Format.money(v_prest[:v_rec]),
      "components" =>
        for component <- v_prest[:comp] || [] do
          %{"name" => component[:x_nome], "amount" => Format.money(component[:v_comp])}
        end
    }
  end

  defp icms(nil), do: nil

  defp icms(%{icms_sn: _}), do: %{"label" => "Simples Nacional"}

  defp icms(icms) do
    {_group, fields} = Enum.at(icms, 0)
    cst = fields[:cst]

    %{
      "label" => Map.get(@icms_labels, cst, cst),
      "base" => Format.money(fields[:v_bc] || fields[:v_bc_outra_uf] || fields[:v_bc_st_ret]),
      "rate" =>
        Format.percent(fields[:p_icms] || fields[:p_icms_outra_uf] || fields[:p_icms_st_ret]),
      "amount" =>
        Format.money(fields[:v_icms] || fields[:v_icms_outra_uf] || fields[:v_icms_st_ret]),
      "reduction" => Format.percent(fields[:p_red_bc] || fields[:p_red_bc_outra_uf])
    }
  end

  defp cargo(%{inf_carga: carga} = norm) do
    %{
      "predominant_product" => carga[:pro_pred],
      "value" => Format.money(carga[:v_carga]),
      "other_characteristics" => carga[:x_out_cat],
      "quantities" =>
        for quantity <- carga[:inf_q] || [] do
          %{
            "measure" => quantity[:tp_med],
            "quantity" => Format.quantity(quantity[:q_carga]),
            "unit" => Map.get(units(), quantity[:c_unid], quantity[:c_unid])
          }
        end,
      "documents" =>
        for nfe <- get_in(norm, [:inf_doc, :inf_nfe]) || [] do
          %{"type" => "NF-e", "key" => Format.access_key(nfe[:chave])}
        end
    }
  end

  defp cargo(_norm), do: nil

  defp units do
    %{
      "00" => "M3",
      "01" => "KG",
      "02" => "TON",
      "03" => "UNIDADE",
      "04" => "LITROS",
      "05" => "MMBTU"
    }
  end

  defp service(%{inf_servico: servico} = norm) do
    %{
      "description" => servico[:x_desc_serv],
      "quantity" => Format.quantity(get_in(servico, [:inf_q, :q_carga])),
      "documents" =>
        for reference <- norm[:inf_doc_ref] || [] do
          reference_document(reference)
        end
    }
  end

  defp service(_norm), do: nil

  defp reference_document(%{ch_bpe: key}),
    do: %{"type" => "BP-e", "key" => Format.access_key(key)}

  defp reference_document(reference) do
    %{
      "type" => "Outros",
      "key" => join([reference[:serie], reference[:n_doc]], "-"),
      "issued_on" => Format.date(reference[:d_emi])
    }
  end

  defp modal(%{inf_modal: %{rodo: rodo}}), do: %{"rntrc" => rodo[:rntrc]}

  defp modal(%{inf_modal: %{rodo_os: rodo}}) do
    vehicle = rodo[:veic] || %{}

    %{
      "charter_authorization" => rodo[:taf],
      "state_registration_number" => rodo[:nro_reg_estadual],
      "plate" => vehicle[:placa],
      "vehicle_state" => vehicle[:uf]
    }
  end

  defp modal(_norm), do: nil

  defp additional_info(nil), do: nil

  defp additional_info(compl) do
    %{
      "observations" => compl[:x_obs],
      "fields" =>
        for field <- compl[:obs_cont] || [] do
          %{"name" => field[:x_campo], "text" => field[:x_texto]}
        end
    }
  end

  # The reform group of the service (`IBSCBS` of `imp`): the CST and cClassTrib and the IBS and CBS
  # values; `nil` when the document does not carry it.
  defp reform(%{ibs_cbs: ibs_cbs} = imp) do
    group = ibs_cbs[:g_ibs_cbs] || %{}

    %{
      "cst" => ibs_cbs[:cst],
      "classification" => ibs_cbs[:c_class_trib],
      "base" => Format.money(group[:v_bc]),
      "ibs_amount" => Format.money(group[:v_ibs]),
      "cbs_rate" => Format.percent(get_in(group, [:g_cbs, :p_cbs])),
      "cbs_amount" => Format.money(get_in(group, [:g_cbs, :v_cbs])),
      "document_amount" => Format.money(imp[:v_tot_dfe])
    }
  end

  defp reform(_imp), do: nil
end
