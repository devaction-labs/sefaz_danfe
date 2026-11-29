defmodule SefazDanfe.Mdfe.Data do
  @moduledoc """
  The data of a DAMDFE, read from the `mdfeProc` SEFAZ authorized (with the closeout appended, once it
  is registered): what the PDF is drawn from.

  Pure: it takes the XML (`SefazNfe.Builder.parse_mdfe/2`) and answers a map with string keys that
  the JSON encoder takes as is. Every value is already presented the Brazilian way
  (`SefazDanfe.Format`) and is `nil` when the XML does not have it: nothing is computed or
  invented. The blocks follow the DAMDFE of the MOC (Anexo II): the identification of the document
  and its `protocol`, the `emitter`, the `cargo`, the road modal (`road`: RNTRC, the tractor vehicle
  and its drivers), the `loading_municipalities` and the `documents` by unloading municipality.

  `opts` takes `:closed` (default `false`): the DAMDFE of a closed MDF-e says so.
  """

  alias SefazDanfe.Contingency
  alias SefazDanfe.Format
  alias SefazNfe.Builder
  alias SefazNfe.Endpoints
  alias SefazNfe.MDFe.QRCode

  @type t :: %{required(String.t()) => term()}

  @emitter_types %{
    "1" => "Prestador de serviço de transporte",
    "2" => "Transportador de carga própria",
    "3" => "Prestador de serviço de transporte que emitirá CT-e Globalizado"
  }
  @cargo_types %{
    "01" => "Granel sólido",
    "02" => "Granel líquido",
    "03" => "Frigorificada",
    "04" => "Conteinerizada",
    "05" => "Carga Geral",
    "06" => "Neogranel",
    "07" => "Perigosa (granel sólido)",
    "08" => "Perigosa (granel líquido)",
    "09" => "Perigosa (carga frigorificada)",
    "10" => "Perigosa (conteinerizada)",
    "11" => "Perigosa (carga geral)"
  }
  @units %{"01" => "KG", "02" => "TON"}

  @doc "The DAMDFE data of the `mdfeProc` (or the `MDFe`) in `xml`; `{:error, reason}` when it cannot be read."
  @spec from_xml(String.t(), keyword()) :: {:ok, t()} | {:error, term()}
  def from_xml(xml, opts \\ []) when is_binary(xml) do
    with {:ok, %{mdfe: mdfe} = parsed} <- Builder.parse_mdfe(xml, strict: false) do
      {:ok, build(mdfe, parsed, Keyword.get(opts, :closed, false))}
    end
  end

  defp qr_code(%{qr_cod_mdfe: text}, _key, _ide) when is_binary(text) and text != "", do: text

  defp qr_code(_supl, key, %{tp_emis: "1", tp_amb: tp_amb}) when is_binary(key) do
    environment = if tp_amb == "1", do: :production, else: :homologation

    case Endpoints.mdfe_qr_code_url(environment) do
      {:ok, base} -> QRCode.qr_code(base, key, tp_amb, nil)
      {:error, _reason} -> nil
    end
  end

  defp qr_code(_supl, _key, _ide), do: nil

  defp build(mdfe, %{protocol: protocol} = parsed, closed?) do
    ide = mdfe[:ide] || %{}
    environment = integer(ide[:tp_amb])
    key = access_key(mdfe, protocol)
    rodo = get_in(mdfe, [:inf_modal, :rodo]) || %{}
    tot = mdfe[:tot] || %{}
    groups = get_in(mdfe, [:inf_doc, :inf_mun_descarga]) || []

    %{
      "access_key" => key,
      "access_key_formatted" => Format.access_key(key),
      "environment" => environment,
      "homologation" => environment == 2,
      "closed" => closed?,
      "model" => ide[:mod],
      "series" => Format.series(ide[:serie]),
      "number" => Format.number(ide[:n_mdf]),
      "emitter_type" => Map.get(@emitter_types, ide[:tp_emit]),
      "issued_on" => Format.date(ide[:dh_emi]),
      "issued_at" => Format.datetime(ide[:dh_emi]),
      "start_state" => ide[:uf_ini],
      "end_state" => ide[:uf_fim],
      "planned_trip_start_at" => Format.datetime(ide[:dh_ini_viagem]),
      "emission_type" => Contingency.emission_type(ide),
      "contingency" => Contingency.build(:mdfe, ide),
      "protocol" => protocol(protocol),
      "qr_code" => qr_code(parsed[:supl], key, ide),
      "emitter" => emitter(mdfe[:emit]),
      "cargo" => cargo(tot, mdfe[:prod_pred]),
      "road" => road(rodo),
      "loading_municipalities" => for(m <- ide[:inf_mun_carrega] || [], do: m[:x_mun_carrega]),
      "documents" => Enum.map(groups, &group/1),
      "additional_info" => get_in(mdfe, [:inf_adic, :inf_cpl])
    }
  end

  defp access_key(mdfe, protocol) do
    case mdfe[:id] do
      "MDFe" <> key -> key
      _no_id -> protocol && protocol[:ch_mdfe]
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
      "tax_id" => Format.tax_id(emit[:cnpj] || emit[:cpf]),
      "state_registration" => emit[:ie],
      "phone" => Format.phone(address[:fone]),
      "street" => [address[:x_lgr], address[:nro]] |> Enum.reject(&is_nil/1) |> Enum.join(", "),
      "district" => address[:x_bairro],
      "city" => address[:x_mun],
      "state" => address[:uf],
      "zip" => Format.zip(address[:cep])
    }
  end

  defp cargo(tot, product) do
    product = product || %{}

    %{
      "type" => Map.get(@cargo_types, product[:tp_carga]),
      "predominant_product" => product[:x_prod],
      "total_value" => Format.money(tot[:v_carga]),
      "unit" => Map.get(@units, tot[:c_unid]),
      "quantity" => Format.quantity(tot[:q_carga], 4),
      "nfe_count" => tot[:q_nfe],
      "cte_count" => tot[:q_cte]
    }
  end

  defp road(rodo) do
    vehicle = rodo[:veic_tracao] || %{}

    %{
      "rntrc" => get_in(rodo, [:inf_antt, :rntrc]),
      "vehicle" => %{
        "plate" => vehicle[:placa],
        "renavam" => vehicle[:renavam],
        "tare_weight" => vehicle[:tara],
        "capacity_kg" => vehicle[:cap_kg],
        "state" => vehicle[:uf]
      },
      "drivers" =>
        for driver <- vehicle[:condutor] || [] do
          %{"name" => driver[:x_nome], "cpf" => Format.tax_id(driver[:cpf])}
        end
    }
  end

  defp group(group) do
    %{
      "city_code" => group[:c_mun_descarga],
      "city" => group[:x_mun_descarga],
      "nfe_keys" => for(n <- group[:inf_nfe] || [], do: Format.access_key(n[:ch_nfe])),
      "cte_keys" => for(c <- group[:inf_cte] || [], do: Format.access_key(c[:ch_cte]))
    }
  end
end
