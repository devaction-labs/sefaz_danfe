defmodule SefazDanfe do
  @moduledoc """
  The printed auxiliary documents of the Brazilian electronic fiscal documents, drawn from the
  authorized XML: the DANFE of an NF-e (model 55), the DANFE NFC-e (model 65), the DACTE of a CT-e
  (57) or CT-e OS (67) and the DAMDFE of an MDF-e (58).

  The XML is read with the parser of `sefaz_nfe`. The document is recognised from the XML itself:

  | XML                                        | Document        |
  | ------------------------------------------ | --------------- |
  | `nfeProc` / `NFe` with `mod` 55            | DANFE           |
  | `nfeProc` / `NFe` with `mod` 65            | DANFE NFC-e     |
  | `cteProc` / `CTe` (57), `cteOSProc` / `CTeOS` (67) | DACTE   |
  | `mdfeProc` / `MDFe`                        | DAMDFE          |

      {:ok, pdf} = SefazDanfe.render(File.read!("nfe-proc.xml"))
      File.write!("danfe.pdf", pdf)

      {:ok, data} = SefazDanfe.data(File.read!("nfe-proc.xml"))
      data["number"]
      #=> "000.001.001"

  ## Options

    * `:canceled` - the NF-e or NFC-e is canceled (event 110111): the PDF says so. Default `false`.
    * `:closed` - the MDF-e is closed (encerrado): the PDF says so. Default `false`.
    * `:logo` - the emitter's logo, `{:png, binary}` or `{:svg, binary}` (the format is named, not
      guessed; the bytes are checked against it). Drawn in the emitter block of the DANFE, DANFE
      NFC-e, DACTE and DAMDFE inside a fixed box, scaled to fit without distortion. Default `nil`
      (no logo).
    * `:paper` - the width of the DANFE NFC-e receipt: `:mm80` (default) or `:mm58`.
    * `:copy` - the copy of the DANFE NFC-e: `:consumer` (default) or `:establishment`, which prints
      "Via do Estabelecimento" next to the emission date and time.
    * `:orientation` - the page of the DANFE of an NF-e (model 55): `:portrait`, `:landscape` or
      `:auto` (the default), which follows the `tpImp` of the XML (2 is landscape, anything else
      is portrait). The landscape DANFE has the canhoto on the left, vertical, as the MOC
      (Anexo II) lays it out. Ignored for the other documents.

  An option that does not apply to the document is accepted and ignored.

  ## Errors

    * `{:error, :unsupported_document}` - the XML is not one of the documents above;
    * `{:error, {:invalid_options, reason}}` - an unknown option or a value the option does not accept
      (`{:invalid_options, {:logo, reason}}`, `{:invalid_options, {:paper, value}}`, `{:invalid_options, {:copy, value}}`,
      `{:invalid_options, {:orientation, value}}`, `{:invalid_options, {:not_a_boolean, key}}`);
    * `{:error, {:unreadable, reason}}` - the XML cannot be parsed;
    * `{:error, :no_access_key}`, `{:error, {:barcode, reason}}`, `{:error, {:qr_code, reason}}` -
      the document has no usable access key or QR text;
    * `{:error, {:typst, reason}}` - Typst could not compile the layout.

  ## Telemetry

  `render/2` is a `:telemetry.span/3` on `[:sefaz_danfe, :render]`: the `:start` and `:stop` events
  (and `:exception`) carry `%{type: :nfe | :nfce | :cte | :mdfe}`. The `:stop` metadata also has
  `result: :ok | :error`. A document that is not supported emits nothing.
  """

  alias SefazDanfe.Cte
  alias SefazDanfe.Mdfe
  alias SefazDanfe.Nfce
  alias SefazDanfe.Nfe
  alias SefazDanfe.Renderer

  @type type :: Renderer.type()
  @type reason :: :unsupported_document | {:unreadable, term()} | term()

  # The options that shape the drawing (Renderer), as opposed to the ones that shape the data.
  @render_options [:logo, :paper, :orientation, :copy]

  @defaults [
    canceled: false,
    closed: false,
    logo: nil,
    paper: :mm80,
    orientation: :auto,
    copy: :consumer
  ]

  @root ~r/<(?:[\w.-]+:)?(nfeProc|NFe|cteProc|CTe|cteOSProc|CTeOS|mdfeProc|MDFe)[\s>\/]/
  @model ~r/<(?:[\w.-]+:)?mod>\s*(\d+)\s*</

  @doc """
  The PDF of the document in `xml`, or `{:error, reason}`. See the module documentation for the
  options and the errors.
  """
  @spec render(String.t(), keyword()) :: {:ok, binary()} | {:error, reason()}
  def render(xml, opts \\ []) when is_binary(xml) do
    with {:ok, opts} <- validate(opts),
         {:ok, type, model} <- detect(xml) do
      :telemetry.span([:sefaz_danfe, :render], %{type: type}, fn ->
        result = do_render(type, model, xml, opts)
        {result, %{type: type, result: if(match?({:ok, _}, result), do: :ok, else: :error)}}
      end)
    end
  end

  @doc """
  The data of the document in `xml`: a map with string keys, every value presented the Brazilian
  way and `nil` when the XML does not have it; what the PDF is drawn from.
  """
  @spec data(String.t(), keyword()) :: {:ok, map()} | {:error, reason()}
  def data(xml, opts \\ []) when is_binary(xml) do
    with {:ok, opts} <- validate(opts),
         {:ok, type, model} <- detect(xml) do
      read(type, model, xml, opts)
    end
  end

  defp do_render(type, model, xml, opts) do
    with {:ok, data} <- read(type, model, xml, opts) do
      render_opts =
        opts
        |> Keyword.take(@render_options)
        |> Keyword.put(:orientation, orientation(type, data, opts[:orientation]))

      Renderer.render(type, data, render_opts)
    end
  end

  defp orientation(:nfe, data, :auto),
    do: if(data["print_type"] == 2, do: :landscape, else: :portrait)

  defp orientation(:nfe, _data, orientation), do: orientation
  defp orientation(_type, _data, _orientation), do: :portrait

  defp read(:nfe, _model, xml, opts),
    do: unreadable(Nfe.Data.from_xml(xml, canceled: opts[:canceled]))

  defp read(:nfce, _model, xml, opts),
    do: unreadable(Nfce.Data.from_xml(xml, canceled: opts[:canceled]))

  defp read(:cte, model, xml, _opts), do: unreadable(Cte.Data.from_xml(xml, model))

  defp read(:mdfe, _model, xml, opts),
    do: unreadable(Mdfe.Data.from_xml(xml, closed: opts[:closed]))

  defp unreadable({:ok, data}), do: {:ok, data}
  defp unreadable({:error, reason}), do: {:error, {:unreadable, reason}}

  defp validate(opts) when is_list(opts) do
    with true <- Keyword.keyword?(opts),
         {:ok, opts} <- Keyword.validate(opts, @defaults),
         :ok <- check_all(opts) do
      {:ok, opts}
    else
      false -> {:error, {:invalid_options, :not_a_keyword_list}}
      {:error, {:invalid_options, _reason}} = error -> error
      {:error, unknown} -> {:error, {:invalid_options, {:unknown, unknown}}}
    end
  end

  defp validate(_opts), do: {:error, {:invalid_options, :not_a_keyword_list}}

  defp check_all(opts) do
    Enum.find_value(opts, :ok, fn {key, value} ->
      case check(key, value) do
        :ok -> nil
        {:error, reason} -> {:error, {:invalid_options, reason}}
      end
    end)
  end

  # One clause per option: adding an option is one default and one clause.
  defp check(key, value) when key in [:canceled, :closed] do
    if is_boolean(value), do: :ok, else: {:error, {:not_a_boolean, key}}
  end

  defp check(:logo, nil), do: :ok
  defp check(:logo, logo), do: Renderer.check_logo(logo)

  defp check(:paper, paper) when paper in [:mm80, :mm58], do: :ok
  defp check(:paper, paper), do: {:error, {:paper, paper}}

  defp check(:copy, copy) when copy in [:consumer, :establishment], do: :ok
  defp check(:copy, copy), do: {:error, {:copy, copy}}

  defp check(:orientation, orientation) when orientation in [:auto, :portrait, :landscape],
    do: :ok

  defp check(:orientation, orientation), do: {:error, {:orientation, orientation}}

  defp detect(xml) do
    case Regex.run(@root, xml, capture: :all_but_first) do
      [root] when root in ["nfeProc", "NFe"] -> by_model(xml)
      [root] when root in ["cteProc", "CTe"] -> {:ok, :cte, 57}
      [root] when root in ["cteOSProc", "CTeOS"] -> {:ok, :cte, 67}
      [root] when root in ["mdfeProc", "MDFe"] -> {:ok, :mdfe, 58}
      _other -> {:error, :unsupported_document}
    end
  end

  defp by_model(xml) do
    case Regex.run(@model, xml, capture: :all_but_first) do
      ["55"] -> {:ok, :nfe, 55}
      ["65"] -> {:ok, :nfce, 65}
      _other -> {:error, :unsupported_document}
    end
  end
end
