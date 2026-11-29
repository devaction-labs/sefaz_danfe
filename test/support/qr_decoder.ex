defmodule SefazDanfe.Test.QrDecoder do
  @moduledoc false

  import Bitwise

  @groups %{
    1 => [{1, 16}],
    2 => [{1, 28}],
    3 => [{1, 44}],
    4 => [{2, 32}],
    5 => [{2, 43}],
    6 => [{4, 27}],
    7 => [{4, 31}],
    8 => [{2, 38}, {2, 39}],
    9 => [{3, 36}, {2, 37}]
  }
  @alignment %{
    1 => [],
    2 => [6, 18],
    3 => [6, 22],
    4 => [6, 26],
    5 => [6, 30],
    6 => [6, 34],
    7 => [6, 22, 38],
    8 => [6, 24, 42],
    9 => [6, 26, 46]
  }

  @doc "The text of the symbol `%{size: _, runs: _}` (`TaxDoc.Danfe.QrCode.encode/1`)."
  @spec decode(%{size: pos_integer(), runs: [[non_neg_integer()]]}) :: String.t()
  def decode(%{size: size, runs: runs}) do
    dark =
      for [row, col, length] <- runs, offset <- 0..(length - 1), into: MapSet.new() do
        {row, col + offset}
      end

    version = div(size - 17, 4)
    mask = mask(dark, size)

    bits =
      for {row, col} <- zigzag(size, version) do
        bit = if MapSet.member?(dark, {row, col}), do: 1, else: 0
        if masked?(mask, row, col), do: bxor(bit, 1), else: bit
      end

    codewords = for <<byte::8 <- bit_string(bits)>>, do: byte
    data = deinterleave(codewords, Map.fetch!(@groups, version))

    <<0b0100::4, length::8, text::binary-size(length), _rest::bitstring>> =
      :binary.list_to_bin(data)

    text
  end

  defp bit_string(bits), do: for(bit <- bits, into: <<>>, do: <<bit::1>>)

  defp mask(dark, size) do
    bit = fn position -> if MapSet.member?(dark, position), do: 1, else: 0 end

    first =
      for(i <- 0..5, do: bit.({i, 8})) ++
        [bit.({7, 8}), bit.({8, 8}), bit.({8, 7})] ++ for i <- 9..14, do: bit.({8, 14 - i})

    second =
      for(i <- 0..7, do: bit.({8, size - 1 - i})) ++
        for i <- 8..14, do: bit.({size - 15 + i, 8})

    true = first == second
    value = first |> Enum.with_index() |> Enum.reduce(0, fn {b, i}, acc -> acc ||| b <<< i end)
    0 = bxor(value, 0x5412) >>> 13 &&& 3
    bxor(value, 0x5412) >>> 10 &&& 7
  end

  defp masked?(0, row, col), do: rem(row + col, 2) == 0
  defp masked?(1, row, _col), do: rem(row, 2) == 0
  defp masked?(2, _row, col), do: rem(col, 3) == 0
  defp masked?(3, row, col), do: rem(row + col, 3) == 0
  defp masked?(4, row, col), do: rem(div(row, 2) + div(col, 3), 2) == 0
  defp masked?(5, row, col), do: rem(row * col, 2) + rem(row * col, 3) == 0
  defp masked?(6, row, col), do: rem(rem(row * col, 2) + rem(row * col, 3), 2) == 0
  defp masked?(7, row, col), do: rem(rem(row + col, 2) + rem(row * col, 3), 2) == 0

  defp zigzag(size, version) do
    pairs = Enum.take_every((size - 1)..1//-1, 2)

    pairs
    |> Enum.map(&if(&1 <= 6, do: &1 - 1, else: &1))
    |> Enum.with_index()
    |> Enum.flat_map(fn {col, index} ->
      rows = if rem(index, 2) == 0, do: (size - 1)..0//-1, else: 0..(size - 1)

      for row <- rows, c <- [col, col - 1], not function?(row, c, size, version), do: {row, c}
    end)
  end

  defp function?(row, col, size, version) do
    (row <= 8 and col <= 8) or (row <= 8 and col >= size - 8) or (row >= size - 8 and col <= 8) or
      row == 6 or col == 6 or alignment?(row, col, size, version)
  end

  defp alignment?(row, col, size, version) do
    positions = Map.fetch!(@alignment, version)
    last = size - 7

    Enum.any?(positions, fn r ->
      Enum.any?(positions, fn c ->
        {r, c} not in [{6, 6}, {6, last}, {last, 6}] and abs(row - r) <= 2 and abs(col - c) <= 2
      end)
    end)
  end

  defp deinterleave(codewords, groups) do
    sizes = Enum.flat_map(groups, fn {count, size} -> List.duplicate(size, count) end)
    total = Enum.sum(sizes)
    width = Enum.max(sizes)

    order =
      for index <- 0..(width - 1),
          {size, block} <- Enum.with_index(sizes),
          index < size,
          do: {block, index}

    placed = codewords |> Enum.take(total) |> Enum.zip(order)

    placed
    |> Enum.sort_by(fn {_byte, {block, index}} -> {block, index} end)
    |> Enum.map(&elem(&1, 0))
  end
end
