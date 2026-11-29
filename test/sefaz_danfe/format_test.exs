defmodule SefazDanfe.FormatTest do
  use ExUnit.Case, async: true

  alias SefazDanfe.Format

  test "tax_id/1: CNPJ (also alphanumeric) and CPF, anything else as is" do
    assert Format.tax_id("11222333000181") == "11.222.333/0001-81"
    assert Format.tax_id("12abc34501de35") == "12.ABC.345/01DE-35"
    assert Format.tax_id("12345678909") == "123.456.789-09"
    assert Format.tax_id("ABC123") == "ABC123"
    assert Format.tax_id("ABCDEFGHIJK") == "ABCDEFGHIJK"
    assert Format.tax_id(nil) == nil
  end

  test "zip/1 and phone/1" do
    assert Format.zip("01001000") == "01001-000"
    assert Format.zip("123") == "123"
    assert Format.zip(nil) == nil

    assert Format.phone("1133334444") == "(11) 3333-4444"
    assert Format.phone("11987654321") == "(11) 98765-4321"
    assert Format.phone("3333-4444") == "3333-4444"
    assert Format.phone("11-3333-444") == "11-3333-444"
    assert Format.phone(nil) == nil
  end

  test "dates and times are the issuer's, with no shift of zone" do
    assert Format.date("2026-10-13T10:00:05-03:00") == "13/10/2026"
    assert Format.date("2026-10-13") == "13/10/2026"
    assert Format.date(nil) == nil
    assert Format.date("not a date") == nil

    assert Format.time("2026-10-13T10:00:05-03:00") == "10:00:05"
    assert Format.time("2026-10-13") == nil

    assert Format.datetime("2026-10-13T23:59:59-03:00") == "13/10/2026 23:59:59"
    assert Format.datetime("2026-10-13") == "13/10/2026"
    assert Format.datetime(nil) == nil
  end

  test "money/1: comma for decimals, dot for thousands, two places" do
    assert Format.money("0.00") == "0,00"
    assert Format.money("1234.5") == "1.234,50"
    assert Format.money("1234567.89") == "1.234.567,89"
    assert Format.money("-12.3") == "-12,30"
    assert Format.money("100") == "100,00"
    assert Format.money("abc") == "abc"
    assert Format.money(nil) == nil
  end

  test "quantity/2 and percent/1 keep the places that matter" do
    assert Format.quantity("10.0000") == "10,00"
    assert Format.quantity("25.1234500000") == "25,12345"
    assert Format.quantity("1000.5") == "1.000,50"
    assert Format.quantity("12.5000", 3) == "12,50"
    assert Format.quantity("12.123456", 3) == "12,123"
    assert Format.percent("12.0000") == "12,00"
    assert Format.percent("1.6500") == "1,65"
    assert Format.percent(nil) == nil
  end

  test "access_key/1 in groups of four" do
    key = "35261011222333000181550010000010011498138603"

    assert Format.access_key(key) ==
             "3526 1011 2223 3300 0181 5500 1000 0010 0114 9813 8603"

    assert Format.access_key(nil) == nil
  end

  test "number/1 and series/1" do
    assert Format.number("1001") == "000.001.001"
    assert Format.number(1) == "000.000.001"
    assert Format.number("123456789") == "123.456.789"
    assert Format.number(nil) == nil
    assert Format.series("1") == "001"
    assert Format.series(12) == "012"
    assert Format.series(nil) == nil
  end
end
