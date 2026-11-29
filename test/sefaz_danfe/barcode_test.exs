defmodule SefazDanfe.BarcodeTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.Barcode

  @key "35261011222333000181550010000010011498138603"

  describe "the table of symbols" do
    test "has the 107 symbols of Code 128" do
      assert length(Barcode.patterns()) == 107
    end

    test "every symbol is 11 modules wide (the stop 13) with an even total of bars" do
      {stop, symbols} = List.pop_at(Barcode.patterns(), 106)

      for pattern <- symbols do
        widths = digits(pattern)
        assert length(widths) == 6, pattern
        assert Enum.sum(widths) == 11, pattern
        assert widths |> Enum.take_every(2) |> Enum.sum() |> rem(2) == 0, pattern
        assert Enum.all?(widths, &(&1 in 1..4)), pattern
      end

      assert stop == "2331112"
      assert Enum.sum(digits(stop)) == 13
    end

    test "no two symbols are alike" do
      patterns = Barcode.patterns()
      assert Enum.uniq(patterns) == patterns
    end

    test "the start symbols are the ones of the standard" do
      assert Enum.slice(Barcode.patterns(), 103..105) == ["211412", "211214", "211232"]
    end
  end

  describe "symbols/1" do
    test "is the start C, a value per pair of digits, the check symbol and the stop" do
      assert Barcode.symbols("1234") == {:ok, [105, 12, 34, 82, 106]}
      assert Barcode.symbols("00") == {:ok, [105, 0, 2, 106]}
    end

    test "rejects what is not an even number of digits" do
      assert Barcode.symbols("123") == {:error, :invalid}
      assert Barcode.symbols("12a4") == {:error, :invalid}
      assert Barcode.symbols("") == {:error, :invalid}
      assert Barcode.symbols(nil) == {:error, :invalid}
    end
  end

  test "checksum/1 is the start value plus each value times its position, modulo 103" do
    assert Barcode.checksum([]) == 2
    assert Barcode.checksum([99, 99]) == rem(105 + 99 + 198, 103)
  end

  describe "encode/1" do
    test "draws the key in 277 modules, ending on the last bar of the stop" do
      assert {:ok, bars} = Barcode.encode(@key)
      assert Barcode.modules(@key) == 277
      assert {offset, width} = List.last(bars)
      assert offset + width == 277
      assert {0, 2} = hd(bars)
    end

    test "the bars decode back to the key, with a valid check symbol" do
      assert {:ok, bars} = Barcode.encode(@key)
      assert decode(bars) == {:ok, @key}
    end

    test "the bars of every key decode back to it" do
      for key <- ["00", "9999", "0123456789", String.duplicate("97", 22)] do
        assert {:ok, bars} = Barcode.encode(key)
        assert decode(bars) == {:ok, key}
      end
    end

    test "bars never touch: a space lies between two of them" do
      assert {:ok, bars} = Barcode.encode(@key)

      assert bars
             |> Enum.chunk_every(2, 1, :discard)
             |> Enum.all?(fn [{offset, width}, {next, _}] -> next > offset + width end)
    end

    test "rejects what symbols/1 rejects" do
      assert Barcode.encode("123") == {:error, :invalid}
    end
  end

  defp decode(bars) do
    widths = elements(bars)

    {symbols, rest} =
      Enum.map_reduce(1..div(length(widths) - 7, 6), widths, fn _n, widths ->
        {symbol, rest} = Enum.split(widths, 6)
        {Enum.find_index(Barcode.patterns(), &(&1 == Enum.join(symbol))), rest}
      end)

    with [105 | values] <- symbols,
         {data, [check]} <- Enum.split(values, -1),
         true <- check == Barcode.checksum(data),
         true <- Enum.join(rest) == "2331112" do
      {:ok, Enum.map_join(data, &String.pad_leading(Integer.to_string(&1), 2, "0"))}
    else
      _invalid -> :error
    end
  end

  defp elements(bars) do
    {widths, _end} =
      Enum.flat_map_reduce(bars, 0, fn {offset, width}, position ->
        gap = if offset > position, do: [offset - position], else: []
        {gap ++ [width], offset + width}
      end)

    widths
  end

  defp digits(pattern), do: pattern |> String.graphemes() |> Enum.map(&String.to_integer/1)
end
