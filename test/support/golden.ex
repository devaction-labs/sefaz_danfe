defmodule SefazDanfe.Test.Golden do
  @moduledoc false

  # The catalogue of golden cases (a fixture XML plus the options) and the helpers that turn a PDF
  # into the two things the goldens compare: its normalized text and its low resolution raster.

  alias SefazDanfe.Test.Fixtures
  alias SefazDanfe.Test.PdfText

  @expected Path.expand("../golden/expected", __DIR__)

  # a pixel differs when its gray level moves by more than this (of 255)
  @pixel_threshold 48
  # a page matches while this share of its pixels (or fewer) differs
  @max_diff_ratio 0.005

  @type kind :: :nfe | :nfce | :cte | :mdfe
  @type golden_case :: %{
          name: String.t(),
          kind: kind(),
          xml: String.t(),
          opts: keyword(),
          fsda?: boolean()
        }

  @doc "The catalogue, in a stable order."
  @spec cases() :: [golden_case()]
  def cases do
    nfe = Fixtures.proc_xml(environment: 1)
    landscape = String.replace(nfe, "<tpImp>1</tpImp>", "<tpImp>2</tpImp>")
    many = Fixtures.proc_xml(environment: 1, items: 45)
    nfce = Fixtures.xml("nfce", "consumer-identified-card")
    cte = Fixtures.xml("cte", "cte")
    mdfe = Fixtures.xml("mdfe", "mdfe")

    [
      case!("nfe-portrait", :nfe, nfe),
      case!("nfe-landscape", :nfe, landscape),
      case!("nfe-multi-sheet-portrait", :nfe, many),
      case!("nfe-multi-sheet-landscape", :nfe, many, orientation: :landscape),
      case!("nfe-canceled", :nfe, nfe, canceled: true),
      case!("nfe-homologation", :nfe, Fixtures.proc_xml(environment: 2)),
      case!("nfe-fsda", :nfe, Fixtures.with_emission(nfe, "5"), fsda?: true),
      case!("nfe-epec", :nfe, Fixtures.with_emission(nfe, "4")),
      case!("nfe-logo", :nfe, nfe, logo: {:png, Fixtures.png(120)}),
      case!("nfce-80mm", :nfce, nfce),
      case!("nfce-58mm", :nfce, nfce, paper: :mm58),
      case!("nfce-offline", :nfce, Fixtures.with_emission(nfce, "9")),
      case!("nfce-reform", :nfce, Fixtures.with_nfce_reform(nfce)),
      case!("dacte", :cte, cte),
      case!("dacte-os", :cte, Fixtures.xml("cte", "cte-os")),
      case!("dacte-reform", :cte, Fixtures.with_cte_reform(cte)),
      case!("dacte-fsda", :cte, Fixtures.with_emission(cte, "5"), fsda?: true),
      case!("damdfe", :mdfe, mdfe),
      case!("damdfe-closed", :mdfe, mdfe, closed: true),
      case!("damdfe-contingency", :mdfe, Fixtures.with_emission(mdfe, "2"))
    ]
  end

  @doc "The cases called `names`."
  @spec cases([String.t()]) :: [golden_case()]
  def cases(names), do: Enum.filter(cases(), &(&1.name in names))

  defp case!(name, kind, xml, opts \\ []) do
    {fsda?, opts} = Keyword.pop(opts, :fsda?, false)
    %{name: name, kind: kind, xml: xml, opts: opts, fsda?: fsda?}
  end

  @doc "The PDF of a case."
  @spec render!(golden_case()) :: binary()
  def render!(%{xml: xml, opts: opts}) do
    {:ok, pdf} = SefazDanfe.render(xml, opts)
    pdf
  end

  @doc """
  The text of the PDF, normalized: one text run per line, whitespace collapsed, blank lines gone,
  the streams numbered. Nothing in a render depends on the clock (no creation date is embedded),
  so there is no time-dependent value to strip.
  """
  @spec text(binary()) :: String.t()
  def text(pdf) do
    pdf
    |> PdfText.pages()
    |> Enum.with_index(1)
    |> Enum.map_join("\n", fn {stream, index} -> "== #{index} ==\n" <> normalize(stream) end)
    |> Kernel.<>("\n")
  end

  defp normalize(stream) do
    stream
    |> String.split("\n")
    |> Enum.map(&(&1 |> String.replace(~r/\s+/u, " ") |> String.trim()))
    |> Enum.reject(&(&1 == ""))
    |> Enum.join("\n")
  end

  @doc "Whether the tool `name` is on the PATH."
  @spec tool?(String.t()) :: boolean()
  def tool?(name), do: System.find_executable(name) != nil

  @doc "Whether `GOLDEN_UPDATE=1` asks for the expected files to be rewritten."
  @spec update?() :: boolean()
  def update?, do: System.get_env("GOLDEN_UPDATE") in ["1", "true"]

  @doc "The path of an expected file."
  @spec expected_path(String.t()) :: Path.t()
  def expected_path(file), do: Path.join(@expected, file)

  @doc """
  Compares `actual` with the expected text file of `name`, or rewrites the file when updating.
  Returns `:ok` or `{:error, message}`.
  """
  @spec check_text(String.t(), String.t()) :: :ok | {:error, String.t()}
  def check_text(name, actual) do
    path = expected_path(name <> ".txt")

    cond do
      update?() ->
        File.write!(path, actual)

      not File.exists?(path) ->
        {:error, "#{path} is missing: run GOLDEN_UPDATE=1 mix test test/golden"}

      File.read!(path) == actual ->
        :ok

      true ->
        {:error,
         "text of #{name} changed (diff it against #{path}); " <>
           "if intended, run GOLDEN_UPDATE=1 mix test test/golden"}
    end
  end

  @doc """
  Rasterizes every page of `pdf` as 8 bit gray netpbm (`pdftoppm -gray`) at `dpi`, inside `dir`.
  Returns `[{width, height, pixels}]`, one per page.
  """
  @spec rasterize(binary(), Path.t(), pos_integer()) :: [
          {pos_integer(), pos_integer(), binary()}
        ]
  def rasterize(pdf, dir, dpi) do
    File.mkdir_p!(dir)
    pdf_path = Path.join(dir, "doc.pdf")
    File.write!(pdf_path, pdf)

    {_output, 0} =
      System.cmd("pdftoppm", ["-gray", "-r", to_string(dpi), pdf_path, Path.join(dir, "page")],
        stderr_to_stdout: true
      )

    dir |> Path.join("page-*.pgm") |> Path.wildcard() |> Enum.sort() |> Enum.map(&read_pgm/1)
  end

  @doc "Rasterizes at `dpi` to PNG files (`pdftoppm -png`) and returns their paths."
  @spec rasterize_png(binary(), Path.t(), pos_integer()) :: [Path.t()]
  def rasterize_png(pdf, dir, dpi) do
    File.mkdir_p!(dir)
    pdf_path = Path.join(dir, "doc.pdf")
    File.write!(pdf_path, pdf)

    {_output, 0} =
      System.cmd("pdftoppm", ["-png", "-r", to_string(dpi), pdf_path, Path.join(dir, "hi")],
        stderr_to_stdout: true
      )

    dir |> Path.join("hi-*.png") |> Path.wildcard() |> Enum.sort()
  end

  defp read_pgm(path) do
    <<"P5", rest::binary>> = File.read!(path)
    [_blank, width, height, "255", pixels] = Regex.split(~r/\s+/, rest, parts: 5)
    {w, h} = {String.to_integer(width), String.to_integer(height)}
    ^w = div(byte_size(pixels), h)
    {w, h, pixels}
  end

  @doc """
  Compares the raster `pages` with the expected `<name>-<page>.pgm.gz` files (or rewrites them when
  updating). Returns `:ok` or `{:error, message}`.
  """
  @spec check_images(String.t(), [{pos_integer(), pos_integer(), binary()}]) ::
          :ok | {:error, String.t()}
  def check_images(name, pages) do
    if update?() do
      for path <- stale(name), do: File.rm!(path)

      for {{width, height, pixels}, index} <- Enum.with_index(pages, 1) do
        data = "P5\n#{width} #{height}\n255\n" <> pixels
        File.write!(expected_path("#{name}-#{index}.pgm.gz"), :zlib.gzip(data))
      end

      :ok
    else
      compare_pages(name, pages)
    end
  end

  defp stale(name) do
    @expected |> Path.join("#{name}-[0-9]*.pgm.gz") |> Path.wildcard()
  end

  defp compare_pages(name, pages) do
    expected = length(stale(name))

    if expected == length(pages) do
      pages
      |> Enum.with_index(1)
      |> Enum.find_value(:ok, fn {page, index} -> compare_page(name, index, page) end)
    else
      {:error,
       "#{name}: #{length(pages)} pages rendered, #{expected} expected " <>
         "(GOLDEN_UPDATE=1 mix test test/golden rewrites them)"}
    end
  end

  defp compare_page(name, index, {width, height, pixels}) do
    path = expected_path("#{name}-#{index}.pgm.gz")

    <<"P5\n", header::binary>> = path |> File.read!() |> :zlib.gunzip()
    [size, "255", expected] = String.split(header, "\n", parts: 3)

    if size == "#{width} #{height}" do
      ratio = diff_ratio(pixels, expected)

      if ratio <= @max_diff_ratio do
        nil
      else
        {:error,
         "#{name} page #{index}: #{Float.round(ratio * 100, 3)}% of the pixels differ " <>
           "(limit #{@max_diff_ratio * 100}%); compare with #{path}"}
      end
    else
      {:error, "#{name} page #{index}: raster is #{width} #{height}, expected #{size}"}
    end
  end

  # The share of pixels whose gray level moved by more than the threshold.
  defp diff_ratio(a, b), do: diff_count(a, b, 0) / max(byte_size(a), 1)

  defp diff_count(<<x, a::binary>>, <<y, b::binary>>, count) when abs(x - y) > @pixel_threshold,
    do: diff_count(a, b, count + 1)

  defp diff_count(<<_x, a::binary>>, <<_y, b::binary>>, count), do: diff_count(a, b, count)
  defp diff_count(<<>>, <<>>, count), do: count
end
