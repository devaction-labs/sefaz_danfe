defmodule SefazDanfe.ContingencyCode do
  @moduledoc """
  The additional barcode of the documents printed in contingency on the security form (FS-DA, and
  FS-IA of the NF-e): "Dados da NF-e" (MOC 7.0, Anexo II, item 2.9.2) and "Dados do CT-e" (MOC
  3.00a of the DACTE, item 2.18.2). It is a Code 128 subset C of 36 digits, and the same 36 digits
  in nine blocks of four go printed in the box next to it.

  The layout, every field right aligned, zero padded and without formatting:

  | Field    | Size | Content                                                                     |
  | -------- | ---- | --------------------------------------------------------------------------- |
  | `cUF`    | 2    | IBGE code of the UF of the recipient (or sender); `99` for a foreign one     |
  | `tpEmis` | 1    | the emission type                                                           |
  | `CNPJ`   | 14   | CNPJ of the recipient (or sender), its CPF zero padded, zeros when foreign   |
  | `vNF`    | 14   | the total value in cents (`vNF` of the NF-e, `vTPrest` of the CT-e)         |
  | `ICMSp`  | 1    | `1` when the own ICMS is shown on the document, else `2`                    |
  | `ICMSs`  | 1    | `1` when the ICMS of the tax substitution is shown, else `2`                |
  | `DD`     | 2    | the day of the emission                                                     |
  | `DV`     | 1    | the check digit, modulo 11 as the one of the access key                     |

  Pure: `build/1` takes what the data modules read from the XML and answers the digits and their
  presentation.
  """

  @ibge %{
    "RO" => "11",
    "AC" => "12",
    "AM" => "13",
    "RR" => "14",
    "PA" => "15",
    "AP" => "16",
    "TO" => "17",
    "MA" => "21",
    "PI" => "22",
    "CE" => "23",
    "RN" => "24",
    "PB" => "25",
    "PE" => "26",
    "AL" => "27",
    "SE" => "28",
    "BA" => "29",
    "MG" => "31",
    "ES" => "32",
    "RJ" => "33",
    "SP" => "35",
    "PR" => "41",
    "SC" => "42",
    "RS" => "43",
    "MS" => "50",
    "MT" => "51",
    "GO" => "52",
    "DF" => "53"
  }

  @type input :: %{
          optional(:uf) => String.t() | nil,
          optional(:emission_type) => integer() | nil,
          optional(:tax_id) => String.t() | nil,
          optional(:amount) => String.t() | nil,
          optional(:own_icms?) => boolean(),
          optional(:st_icms?) => boolean(),
          optional(:issued_at) => String.t() | nil
        }

  @doc """
  The code of a document: `%{"digits" => "...36 digits...", "formatted" => "9999 9999 ..."}`.

    * `:uf` - the UF of the recipient or sender (`"EX"` or none for a foreign one);
    * `:emission_type` - the `tpEmis`;
    * `:tax_id` - the CNPJ (14 digits) or CPF (11 digits, zero padded) of the same party, `nil`
      when foreign; punctuation is ignored;
    * `:amount` - the total value as the XML writes it (`"252.00"`);
    * `:own_icms?` and `:st_icms?` - the ICMS flags;
    * `:issued_at` - the `dhEmi` (ISO 8601), of which the day is taken.
  """
  @spec build(input()) :: %{required(String.t()) => String.t()}
  def build(input) do
    body =
      IO.iodata_to_binary([
        uf_code(input[:uf]),
        pad(input[:emission_type], 1),
        tax_id(input[:tax_id]),
        cents(input[:amount]),
        flag(input[:own_icms?]),
        flag(input[:st_icms?]),
        day(input[:issued_at])
      ])

    digits = body <> Integer.to_string(check_digit(body))
    %{"digits" => digits, "formatted" => format(digits)}
  end

  @doc """
  The check digit of `digits`: modulo 11 with weights 2 to 9 from the right, as the access key's. It
  is `11 - rem(sum, 11)`, and 0 when the remainder is 0 or 1.
  """
  @spec check_digit(String.t()) :: 0..9
  def check_digit(digits) when is_binary(digits) do
    sum =
      digits
      |> String.to_charlist()
      |> Enum.reverse()
      |> Enum.with_index()
      |> Enum.reduce(0, fn {char, index}, sum -> sum + (char - ?0) * (rem(index, 8) + 2) end)

    case rem(sum, 11) do
      remainder when remainder < 2 -> 0
      remainder -> 11 - remainder
    end
  end

  @doc "The digits in blocks of four, separated by a space."
  @spec format(String.t()) :: String.t()
  def format(digits) do
    digits |> String.graphemes() |> Enum.chunk_every(4) |> Enum.map_join(" ", &Enum.join/1)
  end

  @doc "The IBGE code of a UF; 99 for `EX`, an unknown UF or none."
  @spec uf_code(String.t() | nil) :: String.t()
  def uf_code(uf), do: Map.get(@ibge, uf, "99")

  @doc "Whether a decimal as the XML writes it (`28.80`) is greater than zero."
  @spec positive?(String.t() | nil) :: boolean()
  def positive?(value) when is_binary(value) do
    case Decimal.parse(String.trim(value)) do
      {decimal, ""} -> Decimal.compare(decimal, 0) == :gt
      _invalid -> false
    end
  end

  def positive?(_value), do: false

  defp tax_id(nil), do: String.duplicate("0", 14)

  defp tax_id(value) do
    digits = String.replace(value, ~r/\D/, "")
    if byte_size(digits) in [11, 14], do: String.pad_leading(digits, 14, "0"), else: pad(nil, 14)
  end

  defp cents(nil), do: pad(nil, 14)

  defp cents(value) do
    with {decimal, ""} <- Decimal.parse(String.trim(value)),
         true <- Decimal.compare(decimal, 0) != :lt do
      decimal |> Decimal.mult(100) |> Decimal.round(0) |> Decimal.to_integer() |> pad(14)
    else
      _invalid -> pad(nil, 14)
    end
  end

  defp flag(true), do: "1"
  defp flag(_other), do: "2"

  defp day(<<_year::binary-4, ?-, _month::binary-2, ?-, day::binary-2, _rest::binary>>), do: day
  defp day(_other), do: "00"

  defp pad(nil, size), do: String.duplicate("0", size)

  defp pad(value, size),
    do: value |> Integer.to_string() |> String.pad_leading(size, "0") |> String.slice(-size, size)
end
