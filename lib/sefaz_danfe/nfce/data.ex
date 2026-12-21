defmodule SefazDanfe.Nfce.Data do
  @moduledoc """
  The data of a DANFE NFC-e, read from the `nfeProc` SEFAZ authorized: what the 80 mm or 58 mm receipt is
  drawn from.

  Pure, like `SefazDanfe.Nfe.Data` (the NF-e's): it takes the XML and answers a map with string keys
  that the JSON encoder takes as is, every value presented the Brazilian way
  (`SefazDanfe.Format`) and `nil` when the XML does not have it. The blocks follow the manual of
  the DANFE NFC-e: `emitter`, `items`, `totals`, `payments`, `consumer`, the access key and the
  `protocol`, and the QR code (`qr_code`) with the address to consult the document
  (`consultation_url`) from its `infNFeSupl`.

  `opts` takes `:canceled` (default `false`): the DANFE of a cancelled NFC-e says so.
  """

  alias SefazDanfe.Contingency
  alias SefazDanfe.Format
  alias SefazNfe.Builder

  @type t :: %{required(String.t()) => term()}

  @payment_methods %{
    "01" => "Dinheiro",
    "02" => "Cheque",
    "03" => "Cartão de Crédito",
    "04" => "Cartão de Débito",
    "05" => "Crédito Loja",
    "10" => "Vale Alimentação",
    "11" => "Vale Refeição",
    "12" => "Vale Presente",
    "13" => "Vale Combustível",
    "14" => "Duplicata Mercantil",
    "15" => "Boleto Bancário",
    "16" => "Depósito Bancário",
    "17" => "Pagamento Instantâneo (PIX)",
    "18" => "Transferência bancária",
    "19" => "Programa de fidelidade",
    "90" => "Sem pagamento",
    "99" => "Outros"
  }

  @doc "The DANFE NFC-e data of the `nfeProc` (or the `NFe`) in `xml`; `{:error, reason}` when it cannot be read."
  @spec from_xml(String.t(), keyword()) :: {:ok, t()} | {:error, term()}
  def from_xml(xml, opts \\ []) when is_binary(xml) do
    with {:ok, %{nfe: nfe} = parsed} <- Builder.parse_nfe(xml, strict: false) do
      {:ok, build(nfe, parsed, Keyword.get(opts, :canceled, false))}
    end
  end

  defp build(nfe, parsed, canceled?) do
    ide = nfe[:ide] || %{}
    environment = integer(ide[:tp_amb])
    protocol = parsed[:protocol]
    key = access_key(nfe, protocol)
    supl = parsed[:supl] || %{}

    %{
      "access_key" => key,
      "access_key_formatted" => Format.access_key(key),
      "environment" => environment,
      "homologation" => environment == 2,
      "canceled" => canceled?,
      "model" => ide[:mod],
      "series" => Format.series(ide[:serie]),
      "number" => Format.number(ide[:n_nf]),
      "issued_at" => Format.datetime(ide[:dh_emi]),
      "print_type" => integer(ide[:tp_imp]),
      "emission_type" => Contingency.emission_type(ide),
      "contingency" => Contingency.build(:nfce, ide),
      "protocol" => protocol(protocol),
      "emitter" => emitter(nfe[:emit]),
      "consumer" => consumer(nfe[:dest]),
      "items" => Enum.map(nfe[:det] || [], &item/1),
      "totals" => totals(nfe),
      "payments" => payments(nfe[:pag]),
      "change_amount" => Format.money(get_in(nfe, [:pag, :v_troco])),
      "additional_info" => additional_info(nfe[:inf_adic]),
      "qr_code" => supl[:qr_code],
      "consultation_url" => supl[:url_chave]
    }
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
    address = emit[:ender_emit] || %{}

    %{
      "name" => emit[:x_nome],
      "trade_name" => emit[:x_fant],
      "tax_id" => Format.tax_id(emit[:cnpj]),
      "state_registration" => emit[:ie],
      "phone" => Format.phone(address[:fone]),
      "address" => address(address)
    }
  end

  defp consumer(nil), do: nil

  defp consumer(dest) do
    {kind, id} =
      cond do
        dest[:cpf] -> {"CPF", Format.tax_id(dest[:cpf])}
        dest[:cnpj] -> {"CNPJ", Format.tax_id(dest[:cnpj])}
        dest[:id_estrangeiro] -> {"ID estrangeiro", dest[:id_estrangeiro]}
        true -> {nil, nil}
      end

    %{
      "name" => dest[:x_nome],
      "tax_id_kind" => kind,
      "tax_id" => id,
      "address" => address(dest[:ender_dest])
    }
  end

  defp address(nil), do: nil
  defp address(address) when map_size(address) == 0, do: nil

  defp address(address) do
    street =
      [address[:x_lgr], address[:nro], address[:x_cpl]]
      |> Enum.reject(&(&1 in [nil, ""]))
      |> Enum.join(", ")

    %{
      "street" => if(street == "", do: nil, else: street),
      "district" => address[:x_bairro],
      "city" => address[:x_mun],
      "state" => address[:uf],
      "zip" => Format.zip(address[:cep])
    }
  end

  defp item(det) do
    prod = det[:prod] || %{}

    %{
      "number" => det[:n_item],
      "code" => prod[:c_prod],
      "description" => prod[:x_prod],
      "additional_info" => det[:inf_ad_prod],
      "unit" => prod[:u_com],
      "quantity" => Format.quantity(prod[:q_com]),
      "unit_price" => Format.quantity(prod[:v_un_com]),
      "amount" => Format.money(prod[:v_prod])
    }
  end

  defp totals(nfe) do
    icms = get_in(nfe, [:total, :icms_tot]) || %{}

    %{
      "items_count" => length(nfe[:det] || []),
      "products_amount" => Format.money(icms[:v_prod]),
      "discount_amount" => Format.money(positive(icms[:v_desc])),
      "other_amount" => Format.money(other(icms)),
      "document_amount" => Format.money(icms[:v_nf]),
      "approximate_taxes_amount" => Format.money(icms[:v_tot_trib]),
      "ibs_cbs_is" => reform_totals(nfe[:total])
    }
  end

  # The reform totals (`IBSCBSTot`, `ISTot`); `nil` when the document carries neither.
  defp reform_totals(nil), do: nil

  defp reform_totals(total) do
    ibs_cbs = total[:ibs_cbs_tot]
    selective = total[:is_tot]

    if ibs_cbs || selective do
      %{
        "ibs_cbs_base" => Format.money(ibs_cbs[:v_bc_ibs_cbs]),
        "ibs_amount" => Format.money(get_in(ibs_cbs, [:g_ibs, :v_ibs])),
        "cbs_amount" => Format.money(get_in(ibs_cbs, [:g_cbs, :v_cbs])),
        "is_amount" => Format.money(selective && selective[:v_is])
      }
    end
  end

  defp other(icms) do
    sum =
      [icms[:v_frete], icms[:v_seg], icms[:v_outro]]
      |> Enum.reject(&is_nil/1)
      |> Enum.map(&Decimal.new/1)
      |> Enum.reduce(Decimal.new(0), &Decimal.add/2)

    if Decimal.gt?(sum, 0), do: Decimal.to_string(sum, :normal)
  end

  defp positive(nil), do: nil

  defp positive(value) do
    if Decimal.gt?(Decimal.new(value), 0), do: value
  end

  defp payments(nil), do: []

  defp payments(pag) do
    for payment <- pag[:det_pag] || [] do
      code = payment[:t_pag]

      %{
        "method_code" => code,
        "method" => payment[:x_pag] || Map.get(@payment_methods, code, code),
        "amount" => Format.money(payment[:v_pag])
      }
    end
  end

  defp additional_info(nil), do: nil

  defp additional_info(inf) do
    %{"taxpayer" => inf[:inf_cpl], "fisco" => inf[:inf_ad_fisco]}
  end
end
