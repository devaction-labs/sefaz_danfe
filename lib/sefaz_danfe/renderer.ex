defmodule SefazDanfe.Renderer do
  @moduledoc """
  Draws the PDF of a document from the data `SefazDanfe.data/2` reads: the one place that calls
  Typst.

  The layouts are `priv/templates/{danfe,danfce,dacte,damdfe}.typ`, compiled by Typst (the `typst`
  package, a precompiled NIF: no external binary and no browser). A template is static: the data
  goes in as a JSON file of Typst's virtual file system, never interpolated into the markup, so
  nothing in an XML can be read as Typst. The fonts are the ones in `priv/fonts` (IBM Plex Sans, SIL
  OFL), loaded from disk through `Application.app_dir/2`: no font and no package is fetched at run
  time.

  The bars of the access key come from `SefazDanfe.Barcode` and the QR code from
  `SefazDanfe.QrCode`; the templates draw both as rectangles.
  """

  alias SefazDanfe.Barcode
  alias SefazDanfe.QrCode

  @templates_dir Path.expand("../../priv/templates", __DIR__)

  @templates Map.new([:nfe, :nfce, :cte, :mdfe], fn type ->
               file = %{nfe: "danfe", nfce: "danfce", cte: "dacte", mdfe: "damdfe"}[type]
               path = Path.join(@templates_dir, file <> ".typ")
               {type, {path, File.read!(path)}}
             end)

  for {_type, {path, _source}} <- @templates do
    @external_resource path
  end

  @type type :: :nfe | :nfce | :cte | :mdfe

  @doc """
  The PDF of `data` (the map `SefazDanfe.data/2` answers for a document of `type`).

  `opts` are the options that shape the drawing, already validated by `SefazDanfe`: `:logo`
  (`{:png | :svg, binary}`, a virtual file of the template) and `:paper` (`:mm80` or `:mm58`, the
  NFC-e receipt).

  Errors: `{:error, :no_access_key}` for data without the key, `{:error, {:barcode, reason}}` and
  `{:error, {:qr_code, reason}}` for a key or QR text that cannot be encoded, and
  `{:error, {:typst, reason}}` when Typst cannot compile the layout with that data.
  """
  @spec render(type(), map(), keyword()) :: {:ok, binary()} | {:error, term()}
  def render(type, data, opts \\ [])

  def render(type, %{"access_key" => key} = data, opts)
      when type in [:nfe, :nfce, :cte, :mdfe] and is_binary(key) do
    with {:ok, payload} <- payload(type, key, data) do
      typst(type, Map.merge(payload, layout(opts)), assets(opts))
    end
  end

  def render(type, _data, _opts) when type in [:nfe, :nfce, :cte, :mdfe],
    do: {:error, :no_access_key}

  @doc """
  Checks a `:logo` option: `{:png, binary}` or `{:svg, binary}` whose bytes are of that format
  (the PNG signature; an `<svg` element). `:ok` or `{:error, {:logo, reason}}`.
  """
  @spec check_logo(term()) :: :ok | {:error, {:logo, term()}}
  def check_logo({:png, <<137, "PNG\r\n", 26, 10, _rest::binary>>}), do: :ok

  def check_logo({:svg, binary}) when is_binary(binary) do
    if binary |> binary_part(0, min(byte_size(binary), 4096)) |> String.contains?("<svg"),
      do: :ok,
      else: {:error, {:logo, :not_an_svg}}
  end

  def check_logo({:png, binary}) when is_binary(binary), do: {:error, {:logo, :not_a_png}}

  def check_logo({format, _binary}) when format not in [:png, :svg],
    do: {:error, {:logo, :unknown_format}}

  def check_logo(_logo), do: {:error, {:logo, :expected_png_or_svg_tuple}}

  # What the templates read next to the data: the paper of the receipt and the logo's format.
  defp layout(opts) do
    base = %{"paper" => opts |> Keyword.get(:paper, :mm80) |> Atom.to_string()}

    case Keyword.get(opts, :logo) do
      {format, _binary} -> Map.put(base, "logo", Atom.to_string(format))
      nil -> base
    end
  end

  # The logo is a virtual file, read by the template as bytes: it is never part of the markup.
  defp assets(opts) do
    case Keyword.get(opts, :logo) do
      {_format, binary} -> [{"logo", binary}]
      nil -> []
    end
  end

  defp payload(:nfce, _key, data) do
    with {:ok, qr} <- qr(data["qr_code"]) do
      {:ok, %{"danfe" => data, "qr" => qr}}
    end
  end

  defp payload(type, key, data) do
    with {:ok, bars} <- barcode(key),
         {:ok, qr} <- qr(if(type == :mdfe, do: data["qr_code"])) do
      barcode = %{"modules" => Barcode.modules(key), "bars" => bars}
      {:ok, put_qr(%{key_of(type) => data, "barcode" => barcode}, type, qr)}
    end
  end

  defp key_of(:nfe), do: "danfe"
  defp key_of(:cte), do: "dacte"
  defp key_of(:mdfe), do: "damdfe"

  defp put_qr(payload, :mdfe, qr), do: Map.put(payload, "qr", qr)
  defp put_qr(payload, _type, _qr), do: payload

  defp barcode(key) do
    case Barcode.encode(key) do
      {:ok, bars} -> {:ok, Enum.map(bars, &Tuple.to_list/1)}
      {:error, reason} -> {:error, {:barcode, reason}}
    end
  end

  defp qr(nil), do: {:ok, nil}

  defp qr(text) do
    case QrCode.encode(text) do
      {:ok, symbol} -> {:ok, symbol}
      {:error, reason} -> {:error, {:qr_code, reason}}
    end
  end

  defp typst(type, payload, assets) do
    {_path, source} = Map.fetch!(@templates, type)

    case Typst.render_to_pdf(source, [],
           assets: [{"data.json", JSON.encode!(payload)} | assets],
           extra_fonts: [Application.app_dir(:sefaz_danfe, "priv/fonts")]
         ) do
      {:ok, pdf} -> {:ok, pdf}
      {:error, reason} -> {:error, {:typst, reason}}
    end
  end
end
