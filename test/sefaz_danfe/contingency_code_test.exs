defmodule SefazDanfe.ContingencyCodeTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.ContingencyCode

  @input %{
    uf: "SP",
    emission_type: 2,
    tax_id: "11.222.333/0001-81",
    amount: "252.00",
    own_icms?: true,
    st_icms?: false,
    issued_at: "2026-10-13T10:00:00-03:00"
  }

  describe "check_digit/1" do
    test "is modulo 11 with weights 2 to 9 from the right (hand computed)" do
      # 35211222333000181000000000252001213: the weighted sum is 248, 248 rem 11 = 6, DV = 11 - 6 = 5
      assert ContingencyCode.check_digit("35211222333000181000000000252001213") == 5
    end

    test "is 0 when the remainder is 0 or 1" do
      # 99500000000000000000000000000012201: the weighted sum is 99, 99 rem 11 = 0
      assert ContingencyCode.check_digit("99500000000000000000000000000012201") == 0
      # a lone 1 in the first position (weight 2) is a sum of 2: remainder 2, DV 9; a 5 in the
      # second to last position (weight 3) is a sum of 15: remainder 4, DV 7; the sum 12 (a 6
      # at weight 2) is remainder 1: DV 0
      assert ContingencyCode.check_digit("00000000000000000000000000000000006") == 0
    end
  end

  describe "build/1" do
    test "lays out the 36 digits: cUF, tpEmis, CNPJ, vNF in cents, ICMSp, ICMSs, DD, DV" do
      assert %{"digits" => digits, "formatted" => formatted} = ContingencyCode.build(@input)
      assert digits == "352" <> "11222333000181" <> "00000000025200" <> "12" <> "13" <> "5"
      assert String.length(digits) == 36
      assert formatted == "3521 1222 3330 0018 1000 0000 0025 2001 2135"
    end

    test "a CPF is zero padded to 14 digits" do
      digits = ContingencyCode.build(%{@input | tax_id: "529.982.247-25"})["digits"]
      assert String.slice(digits, 3, 14) == "00052998224725"
    end

    test "a foreign party has cUF 99 and a CNPJ of zeros" do
      for uf <- ["EX", nil] do
        digits = ContingencyCode.build(%{@input | uf: uf, tax_id: nil})["digits"]
        assert String.slice(digits, 0, 2) == "99"
        assert String.slice(digits, 3, 14) == "00000000000000"
      end
    end

    test "the ICMS flags are 1 when shown and 2 when not" do
      for {own, st, flags} <- [
            {true, true, "11"},
            {true, false, "12"},
            {false, true, "21"},
            {false, false, "22"}
          ] do
        digits = ContingencyCode.build(%{@input | own_icms?: own, st_icms?: st})["digits"]
        assert String.slice(digits, 31, 2) == flags
      end
    end

    test "the value is in cents with no separator, rounded" do
      assert String.slice(
               ContingencyCode.build(%{@input | amount: "1234567.89"})["digits"],
               17,
               14
             ) ==
               "00000123456789"

      assert String.slice(ContingencyCode.build(%{@input | amount: nil})["digits"], 17, 14) ==
               "00000000000000"
    end

    test "the day is the one of the emission" do
      assert String.slice(
               ContingencyCode.build(%{@input | issued_at: "2026-02-03T00:00:00-03:00"})[
                 "digits"
               ],
               33,
               2
             ) ==
               "03"
    end

    test "the last digit is the check digit of the first 35" do
      %{"digits" => digits} = ContingencyCode.build(@input)
      {body, dv} = String.split_at(digits, 35)
      assert String.to_integer(dv) == ContingencyCode.check_digit(body)
    end
  end

  test "uf_code/1 maps the UFs to their IBGE codes" do
    assert ContingencyCode.uf_code("SP") == "35"
    assert ContingencyCode.uf_code("DF") == "53"
    assert ContingencyCode.uf_code("EX") == "99"
  end

  test "positive?/1" do
    assert ContingencyCode.positive?("28.80")
    refute ContingencyCode.positive?("0.00")
    refute ContingencyCode.positive?(nil)
    refute ContingencyCode.positive?("abc")
  end
end
