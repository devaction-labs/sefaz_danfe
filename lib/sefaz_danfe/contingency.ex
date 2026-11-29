defmodule SefazDanfe.Contingency do
  @moduledoc """
  The contingency of a document, read from its `ide`: `tpEmis` (the emission type) and, when the
  XML has them, `dhCont` (when the contingency began) and `xJust` (why).

  The data maps of the four documents carry `"emission_type"` (the `tpEmis` number) and
  `"contingency"`: `nil` for a normal emission (`tpEmis` 1), otherwise

      %{"mode" => "fs_da", "entered_at" => "13/10/2026 09:30:00", "reason" => "..."}

  `"mode"` names the emission type (`"fs_ia"`, `"fs_da"`, `"epec"`, `"svc_an"`, `"svc_rs"`,
  `"svc_sp"`, `"offline"` or `"contingency"`), `"entered_at"` and `"reason"` are `nil` when the XML
  does not have them. Whether the printed document carries a notice is decided by the layout from
  `"emission_type"`: the SVC modes (`tpEmis` 6 and 7 of the NF-e, 7 and 8 of the CT-e) print like a
  normal emission.
  """

  alias SefazDanfe.Format

  @modes %{
    nfe: %{"2" => "fs_ia", "4" => "epec", "5" => "fs_da", "6" => "svc_an", "7" => "svc_rs"},
    nfce: %{"9" => "offline"},
    cte: %{"4" => "epec", "5" => "fs_da", "7" => "svc_rs", "8" => "svc_sp"},
    mdfe: %{"2" => "contingency"}
  }

  @type type :: :nfe | :nfce | :cte | :mdfe

  @doc "The `\"emission_type\"` (the `tpEmis` number) of an `ide`, `nil` when it has none."
  @spec emission_type(map()) :: integer() | nil
  def emission_type(ide) do
    case Integer.parse(ide[:tp_emis] || "") do
      {number, ""} -> number
      _other -> nil
    end
  end

  @doc "The `\"contingency\"` map of an `ide` of a document of `type`, `nil` for a normal emission."
  @spec build(type(), map()) :: map() | nil
  def build(type, ide) do
    case ide[:tp_emis] do
      tp_emis when tp_emis in [nil, "1"] ->
        nil

      tp_emis ->
        %{
          "mode" => Map.get(@modes[type], tp_emis, "contingency"),
          "entered_at" => Format.datetime(ide[:dh_cont]),
          "reason" => ide[:x_just]
        }
    end
  end
end
