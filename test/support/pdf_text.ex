defmodule SefazDanfe.Test.PdfText do
  @moduledoc false

  @doc "The number of pages (`/Type/Pages/Count`)."
  @spec page_count(binary()) :: non_neg_integer()
  def page_count(pdf) do
    [_all, count] = Regex.run(~r{/Type/Pages/Count (\d+)}, pdf)
    String.to_integer(count)
  end

  @doc "The text of each content stream, in order, one text run per line."
  @spec pages(binary()) :: [String.t()]
  def pages(pdf) do
    objects = objects(pdf)
    cmaps = cmaps(objects)
    fonts = fonts(objects, cmaps)

    for {_number, _dict, data} <- objects, text = text(data, fonts), text != "", do: text
  end

  defp objects(pdf) do
    ~r/(\d+) 0 obj\n(.*?)endobj/s
    |> Regex.scan(pdf)
    |> Enum.map(fn [_all, number, body] ->
      case String.split(body, "stream\n", parts: 2) do
        [dict, rest] ->
          data = rest |> String.split("\nendstream", parts: 2) |> hd()
          {String.to_integer(number), dict, inflate(dict, data)}

        [dict] ->
          {String.to_integer(number), dict, ""}
      end
    end)
  end

  defp inflate(dict, data) do
    if dict =~ "FlateDecode", do: :zlib.uncompress(data), else: data
  end

  defp cmaps(objects) do
    for {number, _dict, data} <- objects, data =~ "beginbfchar", into: %{} do
      pairs = Regex.scan(~r/<([0-9A-F]{4})> <([0-9A-F]+)>/, data)

      {number,
       Map.new(pairs, fn [_all, glyph, unicode] ->
         {String.to_integer(glyph, 16), decode(unicode)}
       end)}
    end
  end

  defp decode(hex), do: hex |> Base.decode16!() |> :unicode.characters_to_binary({:utf16, :big})

  defp fonts(objects, cmaps) do
    to_unicode =
      for {number, dict, _data} <- objects,
          [_all, ref] <- [Regex.run(~r{/Type/Font/Subtype/Type0.*?/ToUnicode (\d+) 0 R}, dict)],
          into: %{},
          do: {number, cmaps[String.to_integer(ref)]}

    for {_number, dict, _data} <- objects,
        [_all, list] <- [Regex.run(~r{/Font<<(.*?)>>}, dict)],
        [_all, name, ref] <- Regex.scan(~r{/(\w+) (\d+) 0 R}, list),
        into: %{},
        do: {name, to_unicode[String.to_integer(ref)]}
  end

  @run ~r{/(\w+) [\d.]+ Tf [^\[]*\[}s

  defp text(data, fonts) do
    if data =~ "BT" do
      @run
      |> Regex.scan(data, return: :index)
      |> Enum.map_join("\n", fn [{start, length}, {font_start, font_length}] ->
        font = binary_part(data, font_start, font_length)
        rest = binary_part(data, start + length, byte_size(data) - start - length)
        cmap = Map.get(fonts, font, %{})

        rest
        |> array()
        |> Enum.flat_map(&glyphs/1)
        |> Enum.map_join(&Map.get(cmap, &1, "?"))
      end)
    else
      ""
    end
  end

  defp array(<<?], _rest::binary>>), do: []
  defp array(<<?(, rest::binary>>), do: string(rest, 1, [])
  defp array(<<_other, rest::binary>>), do: array(rest)

  defp string(<<?\\, char, rest::binary>>, depth, acc),
    do: string(rest, depth, [<<?\\, char>> | acc])

  defp string(<<?(, rest::binary>>, depth, acc), do: string(rest, depth + 1, ["(" | acc])

  defp string(<<?), rest::binary>>, 1, acc),
    do: [acc |> Enum.reverse() |> IO.iodata_to_binary() |> unescape() | array(rest)]

  defp string(<<?), rest::binary>>, depth, acc), do: string(rest, depth - 1, [")" | acc])
  defp string(<<char, rest::binary>>, depth, acc), do: string(rest, depth, [<<char>> | acc])

  defp glyphs(bytes), do: for(<<glyph::16 <- bytes>>, do: glyph)

  defp unescape(literal), do: unescape(literal, [])

  defp unescape(<<>>, acc), do: acc |> Enum.reverse() |> IO.iodata_to_binary()

  defp unescape(<<?\\, d1, d2, d3, rest::binary>>, acc)
       when d1 in ?0..?7 and d2 in ?0..?7 and d3 in ?0..?7,
       do: unescape(rest, [<<List.to_integer([d1, d2, d3], 8)>> | acc])

  defp unescape(<<?\\, d1, d2, rest::binary>>, acc) when d1 in ?0..?7 and d2 in ?0..?7,
    do: unescape(rest, [<<List.to_integer([d1, d2], 8)>> | acc])

  defp unescape(<<?\\, d1, rest::binary>>, acc) when d1 in ?0..?7,
    do: unescape(rest, [<<d1 - ?0>> | acc])

  defp unescape(<<?\\, ?n, rest::binary>>, acc), do: unescape(rest, ["\n" | acc])
  defp unescape(<<?\\, ?r, rest::binary>>, acc), do: unescape(rest, ["\r" | acc])
  defp unescape(<<?\\, ?t, rest::binary>>, acc), do: unescape(rest, ["\t" | acc])
  defp unescape(<<?\\, ?b, rest::binary>>, acc), do: unescape(rest, ["\b" | acc])
  defp unescape(<<?\\, ?f, rest::binary>>, acc), do: unescape(rest, ["\f" | acc])
  defp unescape(<<?\\, char, rest::binary>>, acc), do: unescape(rest, [<<char>> | acc])
  defp unescape(<<char, rest::binary>>, acc), do: unescape(rest, [<<char>> | acc])
end
