defmodule SefazDanfe.Barcode do
  @moduledoc """
  Code 128 subset C (ISO/IEC 15417), the barcode the DANFE prints for the access key.

  Subset C encodes two digits per symbol, so the 44 digits of an access key are 22 symbols between
  a start symbol and a check symbol, followed by the stop pattern: 277 modules in all. `encode/1`
  gives the bars as `{offset, width}` pairs in modules, which the layout draws as rectangles.
  """

  @patterns ~w(
    212222 222122 222221 121223 121322 131222 122213 122312 132212 221213
    221312 231212 112232 122132 122231 113222 123122 123221 223211 221132
    221231 213212 223112 312131 311222 321122 321221 312212 322112 322211
    212123 212321 232121 111323 131123 131321 112313 132113 132311 211313
    231113 231311 112133 112331 132131 113123 113321 133121 313121 211331
    231131 213113 213311 213131 311123 311321 331121 312113 312311 332111
    314111 221411 431111 111224 111422 121124 121421 141122 141221 112214
    112412 122114 122411 142112 142211 241211 221114 413111 241112 134111
    111242 121142 121241 114212 124112 124211 411212 421112 421211 212141
    214121 412121 111143 111341 131141 114113 114311 411113 411311 113141
    114131 311141 411131 211412 211214 211232 2331112
  )

  @start_c 105
  @stop 106

  @type bars :: [{non_neg_integer(), pos_integer()}]

  @doc "The widths of every symbol, as the table lists them (value 0 to 106)."
  @spec patterns() :: [String.t()]
  def patterns, do: @patterns

  @doc """
  The symbol values of `digits` in subset C: start, one value per pair of digits, the check symbol
  and the stop.

  `{:error, :invalid}` unless `digits` is a non-empty string of digits of even length.
  """
  @spec symbols(String.t()) :: {:ok, [0..106]} | {:error, :invalid}
  def symbols(digits) when is_binary(digits) and digits != "" do
    if Regex.match?(~r/\A(\d\d)+\z/, digits) do
      values = for <<pair::binary-size(2) <- digits>>, do: String.to_integer(pair)
      {:ok, [@start_c | values] ++ [checksum(values), @stop]}
    else
      {:error, :invalid}
    end
  end

  def symbols(_digits), do: {:error, :invalid}

  @doc "The check symbol: the start value plus each value times its position, modulo 103."
  @spec checksum([0..99]) :: 0..102
  def checksum(values) do
    values
    |> Enum.with_index(1)
    |> Enum.reduce(@start_c, fn {value, position}, sum -> sum + value * position end)
    |> rem(103)
  end

  @doc """
  The bars of `digits` as `{offset, width}` in modules, from the left edge of the first bar. The
  total width is `modules/1`.
  """
  @spec encode(String.t()) :: {:ok, bars()} | {:error, :invalid}
  def encode(digits) do
    with {:ok, symbols} <- symbols(digits) do
      widths = Enum.flat_map(symbols, &widths/1)

      {:ok, bars(widths)}
    end
  end

  defp widths(symbol) do
    @patterns |> Enum.at(symbol) |> String.graphemes() |> Enum.map(&String.to_integer/1)
  end

  defp bars(widths) do
    {bars, _offset} =
      widths
      |> Enum.with_index()
      |> Enum.reduce({[], 0}, fn
        {width, index}, {bars, offset} when rem(index, 2) == 0 ->
          {[{offset, width} | bars], offset + width}

        {width, _index}, {bars, offset} ->
          {bars, offset + width}
      end)

    Enum.reverse(bars)
  end

  @doc "The width of the code of `digits` in modules (`11 * (pairs + 2) + 13`)."
  @spec modules(String.t()) :: pos_integer()
  def modules(digits), do: 11 * (div(byte_size(digits), 2) + 2) + 13
end
