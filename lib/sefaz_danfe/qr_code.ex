defmodule SefazDanfe.QrCode do
  @moduledoc """
  A QR Code (ISO/IEC 18004, model 2) encoder for the DANFE NFC-e: byte mode, error correction level
  M (the level the NFC-e manual asks for), versions 1 to 14, the best of the eight masks.

  `encode/1` answers the symbol as the runs of dark modules of each row, which the layout draws as
  rectangles (the quiet zone is the layout's):

      {:ok, %{size: 45, runs: [[row, column, length], ...]}}

  A text that does not fit version 14 (362 bytes) is `{:error, :too_long}`.

  Everything is a pure function of the text; the tables are those of the standard for level M.
  """

  import Bitwise

  @blocks %{
    1 => {10, [{1, 16}]},
    2 => {16, [{1, 28}]},
    3 => {26, [{1, 44}]},
    4 => {18, [{2, 32}]},
    5 => {24, [{2, 43}]},
    6 => {16, [{4, 27}]},
    7 => {18, [{4, 31}]},
    8 => {22, [{2, 38}, {2, 39}]},
    9 => {22, [{3, 36}, {2, 37}]},
    10 => {26, [{4, 43}, {1, 44}]},
    11 => {30, [{1, 50}, {4, 51}]},
    12 => {22, [{6, 36}, {2, 37}]},
    13 => {22, [{8, 37}, {1, 38}]},
    14 => {24, [{4, 40}, {5, 41}]}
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
    9 => [6, 26, 46],
    10 => [6, 28, 50],
    11 => [6, 30, 54],
    12 => [6, 32, 58],
    13 => [6, 34, 62],
    14 => [6, 26, 46, 66]
  }

  @remainder %{1 => 0, 2 => 7, 3 => 7, 4 => 7, 5 => 7, 6 => 7, 14 => 3}

  {exp, _} =
    Enum.map_reduce(0..509, 1, fn _i, x ->
      next = x * 2
      {x, if(next > 255, do: bxor(next, 0x11D), else: next)}
    end)

  @exp List.to_tuple(exp)
  @log exp |> Enum.take(255) |> Enum.with_index() |> Map.new()

  @type symbol :: %{size: pos_integer(), runs: [[non_neg_integer()]]}

  @doc "The QR Code of `text`."
  @spec encode(String.t()) :: {:ok, symbol()} | {:error, :too_long}
  def encode(text) when is_binary(text) do
    case version(byte_size(text)) do
      nil ->
        {:error, :too_long}

      version ->
        size = 17 + 4 * version
        codewords = text |> data_codewords(version) |> add_correction(version) |> bits(version)
        {base, function} = function_patterns(version, size)
        placed = place_data(base, function, codewords, size)

        {_penalty, modules} =
          0..7
          |> Enum.map(&finish(placed, function, &1, version, size))
          |> Enum.min_by(&elem(&1, 0))

        {:ok, %{size: size, runs: runs(modules, size)}}
    end
  end

  defp version(length) do
    Enum.find(1..14, fn version ->
      {_ec, groups} = Map.fetch!(@blocks, version)
      data = groups |> Enum.map(fn {blocks, size} -> blocks * size end) |> Enum.sum()
      header = if version <= 9, do: 12, else: 20
      length * 8 + header <= data * 8
    end)
  end

  defp data_codewords(text, version) do
    {_ec, groups} = Map.fetch!(@blocks, version)
    total = groups |> Enum.map(fn {blocks, size} -> blocks * size end) |> Enum.sum()
    count_bits = if version <= 9, do: 8, else: 16

    stream =
      <<0b0100::4, byte_size(text)::size(count_bits), text::binary>>

    capacity = total * 8
    terminator = min(4, capacity - bit_size(stream))
    stream = <<stream::bitstring, 0::size(terminator)>>
    padding = rem(8 - rem(bit_size(stream), 8), 8)
    stream = <<stream::bitstring, 0::size(padding)>>

    pad_bytes =
      [0xEC, 0x11]
      |> Stream.cycle()
      |> Enum.take(total - div(bit_size(stream), 8))
      |> :binary.list_to_bin()

    :binary.bin_to_list(<<stream::bitstring, pad_bytes::binary>>)
  end

  defp add_correction(data, version) do
    {ec, groups} = Map.fetch!(@blocks, version)
    generator = generator(ec)

    {blocks, []} =
      Enum.flat_map_reduce(groups, data, fn {count, size}, rest ->
        Enum.map_reduce(1..count, rest, fn _i, rest -> Enum.split(rest, size) end)
      end)

    corrections = Enum.map(blocks, &remainder(&1, generator))
    interleave(blocks) ++ interleave(corrections)
  end

  defp interleave(blocks) do
    width = blocks |> Enum.map(&length/1) |> Enum.max()

    for index <- 0..(width - 1), block <- blocks, index < length(block) do
      Enum.at(block, index)
    end
  end

  defp bits(codewords, version) do
    body = for byte <- codewords, into: <<>>, do: <<byte::8>>
    padding = Map.get(@remainder, version, 0)
    stream = <<body::bitstring, 0::size(padding)>>
    for <<bit::1 <- stream>>, do: bit
  end

  defp generator(degree) do
    Enum.reduce(0..(degree - 1), [1], fn i, poly -> poly_mul(poly, [1, exp(i)]) end)
  end

  defp poly_mul(p, q) do
    product =
      for {a, i} <- Enum.with_index(p), {b, j} <- Enum.with_index(q), reduce: %{} do
        acc -> Map.update(acc, i + j, mul(a, b), &bxor(&1, mul(a, b)))
      end

    for index <- 0..(length(p) + length(q) - 2), do: Map.fetch!(product, index)
  end

  defp remainder(data, [_leading | coefficients]) do
    Enum.reduce(data, List.duplicate(0, length(coefficients)), fn byte, [lead | rest] ->
      factor = bxor(byte, lead)

      rest
      |> Kernel.++([0])
      |> Enum.zip(coefficients)
      |> Enum.map(fn {r, c} -> bxor(r, mul(c, factor)) end)
    end)
  end

  defp exp(power), do: elem(@exp, power)
  defp mul(0, _b), do: 0
  defp mul(_a, 0), do: 0
  defp mul(a, b), do: elem(@exp, Map.fetch!(@log, a) + Map.fetch!(@log, b))

  defp function_patterns(version, size) do
    modules =
      %{}
      |> finders(size)
      |> timing(size)
      |> alignments(version, size)

    function = modules |> Map.keys() |> MapSet.new()
    function = MapSet.union(function, reserved(version, size))
    {Map.put(modules, {size - 8, 8}, 1), MapSet.put(function, {size - 8, 8})}
  end

  defp finders(modules, size) do
    Enum.reduce([{0, 0}, {0, size - 7}, {size - 7, 0}], modules, fn {row, col}, acc ->
      for dr <- -1..7, dc <- -1..7, inside?(row + dr, col + dc, size), reduce: acc do
        acc -> Map.put(acc, {row + dr, col + dc}, finder_module(dr, dc))
      end
    end)
  end

  defp finder_module(dr, dc) do
    dark? =
      dr in 0..6 and dc in 0..6 and
        (dr in [0, 6] or dc in [0, 6] or (dr in 2..4 and dc in 2..4))

    if dark?, do: 1, else: 0
  end

  defp inside?(row, col, size), do: row in 0..(size - 1) and col in 0..(size - 1)

  defp timing(modules, size) do
    Enum.reduce(8..(size - 9), modules, fn i, acc ->
      value = if rem(i, 2) == 0, do: 1, else: 0
      acc |> Map.put({6, i}, value) |> Map.put({i, 6}, value)
    end)
  end

  defp alignments(modules, version, size) do
    positions = Map.fetch!(@alignment, version)
    last = size - 7

    centers =
      for row <- positions,
          col <- positions,
          {row, col} not in [{6, 6}, {6, last}, {last, 6}],
          do: {row, col}

    Enum.reduce(centers, modules, fn {row, col}, acc ->
      for dr <- -2..2, dc <- -2..2, reduce: acc do
        acc -> Map.put(acc, {row + dr, col + dc}, alignment_module(dr, dc))
      end
    end)
  end

  defp alignment_module(dr, dc), do: if(max(abs(dr), abs(dc)) == 1, do: 0, else: 1)

  defp reserved(version, size) do
    format =
      for i <- 0..8, {row, col} <- [{8, i}, {i, 8}], do: {row, col}

    format =
      format ++
        for i <- 0..7, {row, col} <- [{8, size - 1 - i}, {size - 1 - i, 8}], do: {row, col}

    versions =
      if version >= 7 do
        for i <- 0..5,
            j <- 0..2,
            {row, col} <- [{i, size - 11 + j}, {size - 11 + j, i}],
            do: {row, col}
      else
        []
      end

    MapSet.new(format ++ versions)
  end

  defp place_data(modules, function, bits, size) do
    columns =
      Enum.take_every((size - 1)..1//-1, 2) |> Enum.map(&if(&1 <= 6, do: &1 - 1, else: &1))

    positions =
      columns
      |> Enum.with_index()
      |> Enum.flat_map(fn {col, index} ->
        rows = if rem(index, 2) == 0, do: (size - 1)..0//-1, else: 0..(size - 1)

        for row <- rows, c <- [col, col - 1], not MapSet.member?(function, {row, c}), do: {row, c}
      end)

    bits = bits ++ List.duplicate(0, max(0, length(positions) - length(bits)))

    positions
    |> Enum.zip(bits)
    |> Enum.reduce(modules, fn {position, bit}, acc -> Map.put(acc, position, bit) end)
  end

  defp finish(placed, function, mask, version, size) do
    masked =
      Map.new(placed, fn {{row, col} = position, value} ->
        if MapSet.member?(function, position) or not masked?(mask, row, col),
          do: {position, value},
          else: {position, bxor(value, 1)}
      end)

    modules = masked |> draw_format(mask, size) |> draw_version(version, size)
    {penalty(modules, size), modules}
  end

  defp masked?(0, row, col), do: rem(row + col, 2) == 0
  defp masked?(1, row, _col), do: rem(row, 2) == 0
  defp masked?(2, _row, col), do: rem(col, 3) == 0
  defp masked?(3, row, col), do: rem(row + col, 3) == 0
  defp masked?(4, row, col), do: rem(div(row, 2) + div(col, 3), 2) == 0
  defp masked?(5, row, col), do: rem(row * col, 2) + rem(row * col, 3) == 0
  defp masked?(6, row, col), do: rem(rem(row * col, 2) + rem(row * col, 3), 2) == 0
  defp masked?(7, row, col), do: rem(rem(row + col, 2) + rem(row * col, 3), 2) == 0

  defp draw_format(modules, mask, size) do
    data = mask
    remainder = Enum.reduce(1..10, data, fn _i, rem -> bxor(rem <<< 1, (rem >>> 9) * 0x537) end)
    bits = bxor(data <<< 10 ||| remainder, 0x5412)
    bit = fn i -> bits >>> i &&& 1 end

    first =
      for(i <- 0..5, do: {{i, 8}, bit.(i)}) ++
        [{{7, 8}, bit.(6)}, {{8, 8}, bit.(7)}, {{8, 7}, bit.(8)}] ++
        for i <- 9..14, do: {{8, 14 - i}, bit.(i)}

    second =
      for(i <- 0..7, do: {{8, size - 1 - i}, bit.(i)}) ++
        for i <- 8..14, do: {{size - 15 + i, 8}, bit.(i)}

    Enum.reduce(first ++ second, modules, fn {position, value}, acc ->
      Map.put(acc, position, value)
    end)
  end

  defp draw_version(modules, version, _size) when version < 7, do: modules

  defp draw_version(modules, version, size) do
    remainder =
      Enum.reduce(1..12, version, fn _i, rem -> bxor(rem <<< 1, (rem >>> 11) * 0x1F25) end)

    bits = version <<< 12 ||| remainder

    Enum.reduce(0..17, modules, fn i, acc ->
      value = bits >>> i &&& 1
      a = size - 11 + rem(i, 3)
      b = div(i, 3)
      acc |> Map.put({b, a}, value) |> Map.put({a, b}, value)
    end)
  end

  defp penalty(modules, size) do
    rows = for row <- 0..(size - 1), do: for(col <- 0..(size - 1), do: modules[{row, col}])
    columns = for col <- 0..(size - 1), do: for(row <- 0..(size - 1), do: modules[{row, col}])
    lines = rows ++ columns

    runs = lines |> Enum.map(&run_penalty/1) |> Enum.sum()
    blocks = block_penalty(rows)
    finders = lines |> Enum.map(&finder_penalty/1) |> Enum.sum()

    dark = modules |> Map.values() |> Enum.sum()
    total = size * size
    balance = (div(abs(dark * 20 - total * 10) + total - 1, total) - 1) * 10

    runs + blocks + finders + balance
  end

  defp run_penalty(line) do
    line
    |> Enum.chunk_by(& &1)
    |> Enum.map(&length/1)
    |> Enum.map(fn
      5 -> 3
      length when length > 5 -> length - 2
      _short -> 0
    end)
    |> Enum.sum()
  end

  defp block_penalty(rows) do
    rows
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [a, b] ->
      a
      |> Enum.zip(b)
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.count(fn [{p, q}, {r, s}] -> p == q and q == r and r == s end)
    end)
    |> Enum.sum()
    |> Kernel.*(3)
  end

  @finder_a [1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0]
  @finder_b [0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1]

  defp finder_penalty(line) do
    line
    |> Enum.chunk_every(11, 1, :discard)
    |> Enum.count(&(&1 == @finder_a or &1 == @finder_b))
    |> Kernel.*(40)
  end

  defp runs(modules, size) do
    for row <- 0..(size - 1),
        run <-
          0..(size - 1)
          |> Enum.map(&modules[{row, &1}])
          |> Enum.with_index()
          |> Enum.chunk_by(&elem(&1, 0))
          |> Enum.filter(&(elem(hd(&1), 0) == 1)),
        do: [row, run |> hd() |> elem(1), length(run)]
  end
end
