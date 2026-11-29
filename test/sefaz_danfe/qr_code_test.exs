defmodule SefazDanfe.QrCodeTest do
  use ExUnit.Case, async: true

  import Bitwise

  alias SefazDanfe.QrCode

  @url "https://www.homologacao.nfce.fazenda.sp.gov.br/qrcode?p=35261011222333000181650010000010011662100459|3|2"

  defp modules(text) do
    {:ok, %{size: size, runs: runs}} = QrCode.encode(text)

    dark =
      for [row, col, length] <- runs,
          offset <- 0..(length - 1),
          into: MapSet.new(),
          do: {row, col + offset}

    {size, dark}
  end

  defp size(text), do: text |> modules() |> elem(0)

  describe "encode/1" do
    test "picks the smallest version that holds the text (byte mode, level M)" do
      assert size("A") == 21
      assert size(String.duplicate("a", 14)) == 21
      assert size(String.duplicate("a", 15)) == 25
      assert size(String.duplicate("a", 26)) == 25
      assert size(String.duplicate("a", 27)) == 29
      assert size(String.duplicate("a", 122)) == 45
      assert size(String.duplicate("a", 123)) == 49
      assert size(String.duplicate("a", 213)) == 57
      assert size(String.duplicate("a", 214)) == 61
      assert size(String.duplicate("a", 362)) == 73
    end

    test "a text that does not fit version 14 is too long" do
      assert {:error, :too_long} = QrCode.encode(String.duplicate("a", 363))
    end

    test "the NFC-e QR code of an online emission is version 6" do
      assert size(@url) == 41
    end

    test "has the three finder patterns, the timing patterns and the dark module" do
      {size, dark} = modules(@url)

      for {row, col} <- [{0, 0}, {0, size - 7}, {size - 7, 0}] do
        for dr <- 0..6, dc <- 0..6 do
          expected = dr in [0, 6] or dc in [0, 6] or (dr in 2..4 and dc in 2..4)
          assert MapSet.member?(dark, {row + dr, col + dc}) == expected
        end
      end

      for i <- 8..(size - 9) do
        assert MapSet.member?(dark, {6, i}) == (rem(i, 2) == 0)
        assert MapSet.member?(dark, {i, 6}) == (rem(i, 2) == 0)
      end

      assert MapSet.member?(dark, {size - 8, 8})
    end

    test "carries a valid format information: level M and a mask, in both copies" do
      {size, dark} = modules(@url)
      bit = fn position -> if MapSet.member?(dark, position), do: 1, else: 0 end

      first =
        for(i <- 0..5, do: bit.({i, 8})) ++
          [bit.({7, 8}), bit.({8, 8}), bit.({8, 7})] ++ for i <- 9..14, do: bit.({8, 14 - i})

      second =
        for(i <- 0..7, do: bit.({8, size - 1 - i})) ++
          for i <- 8..14, do: bit.({size - 15 + i, 8})

      assert first == second
      value = first |> Enum.with_index() |> Enum.reduce(0, fn {b, i}, acc -> acc ||| b <<< i end)
      data = bxor(value, 0x5412) >>> 10

      assert data >>> 3 == 0
      remainder = Enum.reduce(1..10, data, fn _i, rem -> bxor(rem <<< 1, (rem >>> 9) * 0x537) end)
      assert bxor(value, 0x5412) == (data <<< 10 ||| remainder)
    end

    test "is the same symbol every time" do
      assert QrCode.encode(@url) == QrCode.encode(@url)
    end

    test "takes any bytes, accents included" do
      assert {:ok, %{size: 29}} = QrCode.encode("Consumidor não identificado")
    end

    test "the runs are the dark modules of each row, left to right, and never touch" do
      {:ok, %{size: size, runs: runs}} = QrCode.encode(@url)

      assert Enum.all?(runs, fn [row, col, length] ->
               row in 0..(size - 1) and col >= 0 and length >= 1 and col + length <= size
             end)

      by_row = Enum.group_by(runs, &hd/1)

      for {_row, row_runs} <- by_row do
        row_runs
        |> Enum.chunk_every(2, 1, :discard)
        |> Enum.each(fn [[_, col, length], [_, next, _]] -> assert next > col + length end)
      end
    end
  end
end
