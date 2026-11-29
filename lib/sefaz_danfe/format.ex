defmodule SefazDanfe.Format do
  @moduledoc """
  The Brazilian presentation of the values of a DANFE: tax ids, CEP, dates, money, quantities and
  the access key. Every function takes what the XML holds (text, `nil` when absent) and answers
  text, or `nil` when there is nothing to show, so a missing field stays blank.
  """

  @doc "A CNPJ (digits or letters, 14) as `00.000.000/0000-00`, a CPF (11) as `000.000.000-00`."
  @spec tax_id(String.t() | nil) :: String.t() | nil
  def tax_id(nil), do: nil

  def tax_id(value) do
    case String.upcase(value) do
      <<a::binary-2, b::binary-3, c::binary-3, d::binary-4, e::binary-2>> ->
        "#{a}.#{b}.#{c}/#{d}-#{e}"

      <<a::binary-3, b::binary-3, c::binary-3, d::binary-2>> ->
        if cpf?(value), do: "#{a}.#{b}.#{c}-#{d}", else: value

      other ->
        other
    end
  end

  defp cpf?(value), do: Regex.match?(~r/\A\d{11}\z/, value)

  @doc "A CEP as `00000-000`."
  @spec zip(String.t() | nil) :: String.t() | nil
  def zip(<<a::binary-5, b::binary-3>>), do: a <> "-" <> b
  def zip(value), do: value

  @doc "A phone as `(00) 0000-0000` or `(00) 00000-0000` when it has the area code, as is otherwise."
  @spec phone(String.t() | nil) :: String.t() | nil
  def phone(<<area::binary-2, rest::binary>> = value) when byte_size(value) in [10, 11] do
    if Regex.match?(~r/\A\d+\z/, value) do
      {head, tail} = String.split_at(rest, byte_size(rest) - 4)
      "(#{area}) #{head}-#{tail}"
    else
      value
    end
  end

  def phone(value), do: value

  @doc "The date of an ISO 8601 date or date-time as `dd/mm/yyyy`, as the issuer wrote it (no zone shift)."
  @spec date(String.t() | nil) :: String.t() | nil
  def date(<<year::binary-4, ?-, month::binary-2, ?-, day::binary-2, _rest::binary>>),
    do: "#{day}/#{month}/#{year}"

  def date(_value), do: nil

  @doc "The time of an ISO 8601 date-time as `HH:MM:SS`, as the issuer wrote it."
  @spec time(String.t() | nil) :: String.t() | nil
  def time(<<_date::binary-10, ?T, time::binary-8, _rest::binary>>), do: time
  def time(_value), do: nil

  @doc "An ISO 8601 date-time as `dd/mm/yyyy HH:MM:SS`."
  @spec datetime(String.t() | nil) :: String.t() | nil
  def datetime(value) do
    case {date(value), time(value)} do
      {nil, _time} -> nil
      {date, nil} -> date
      {date, time} -> date <> " " <> time
    end
  end

  @doc "A decimal as money: two places, `.` for thousands and `,` for decimals (`1.234,50`)."
  @spec money(String.t() | nil) :: String.t() | nil
  def money(value), do: number(value, 2, 2)

  @doc """
  A decimal with at least 2 places and the ones that matter up to `max` (default 10), as quantities
  and unit prices are written (`10.0000` is `10,00`; `25.1234500000` is `25,12345`).
  """
  @spec quantity(String.t() | nil, pos_integer()) :: String.t() | nil
  def quantity(value, max \\ 10), do: number(value, 2, max)

  @doc "A rate as a percentage with 2 to 4 places (`12.0000` is `12,00`)."
  @spec percent(String.t() | nil) :: String.t() | nil
  def percent(value), do: number(value, 2, 4)

  defp number(nil, _min, _max), do: nil

  defp number(value, min, max) do
    case Regex.run(~r/\A(-?)(\d+)(?:\.(\d+))?\z/, String.trim(value)) do
      [_all, sign, int | fraction] ->
        fraction = fraction |> List.first("") |> fit(min, max)
        sign <> group(int) <> if(fraction == "", do: "", else: "," <> fraction)

      _not_a_number ->
        value
    end
  end

  defp fit(fraction, min, max) do
    kept = fraction |> String.slice(0, max) |> String.trim_trailing("0")
    String.pad_trailing(kept, min, "0")
  end

  defp group(int) do
    int
    |> String.reverse()
    |> String.replace(~r/(\d{3})(?=\d)/, "\\1.")
    |> String.reverse()
  end

  @doc "The 44 digits of an access key in groups of four."
  @spec access_key(String.t() | nil) :: String.t() | nil
  def access_key(nil), do: nil

  def access_key(key),
    do: key |> String.graphemes() |> Enum.chunk_every(4) |> Enum.map_join(" ", &Enum.join/1)

  @doc "The number of the document as `000.000.001` (9 digits in groups of three)."
  @spec number(String.t() | integer() | nil) :: String.t() | nil
  def number(nil), do: nil

  def number(value) do
    value
    |> to_string()
    |> String.pad_leading(9, "0")
    |> String.replace(~r/(\d{3})(?=\d)/, "\\1.")
  end

  @doc "The series of the document with 3 digits (`001`)."
  @spec series(String.t() | integer() | nil) :: String.t() | nil
  def series(nil), do: nil
  def series(value), do: value |> to_string() |> String.pad_leading(3, "0")
end
