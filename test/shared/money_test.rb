require "test_helper"

class MoneyTest < ActiveSupport::TestCase
  test "rounds half up at the limits" do
    assert_equal Money.usd("0.01"), Money.usd("0.005").round
    assert_equal Money.usd("2.68"), Money.usd("2.675").round
    assert_equal Money.usd("-2.68"), Money.usd("-2.675").round
    assert_equal Money.usd("2.67"), Money.usd("2.674999").round
  end

  test "adds without the errors of a Float" do
    assert_equal Money.usd("0.3"), Money.usd("0.1") + Money.usd("0.2")

    total = Array.new(1_000_000, Money.usd("0.01")).sum(Money.usd(0))
    assert_equal Money.usd(10_000), total
  end

  test "subtracts, multiplies by a number and knows when it is zero" do
    assert_equal Money.usd("7.5"), Money.usd(10) - Money.usd("2.5")
    assert_equal Money.usd("31.5"), Money.usd("10.5") * 3
    assert_equal Money.usd("1.05"), Money.usd("10.5") * BigDecimal("0.1")
    assert (Money.usd(5) - Money.usd(5)).zero?
  end

  test "two amounts with the same value and currency are equal" do
    assert_equal Money.usd("1.50"), Money.usd("1.5")
    assert Money.usd("1.50").eql?(Money.usd("1.5"))
    assert_equal 1, [ Money.usd("1.50"), Money.usd("1.5") ].uniq.size
    assert_operator Money.usd(2), :>, Money.usd(1)
  end

  test "operating on different currencies raises right away" do
    assert_raises(Money::CurrencyMismatch) { Money.usd(1) + soles(1) }
    assert_raises(Money::CurrencyMismatch) { Money.usd(1) - soles(1) }
    assert_raises(Money::CurrencyMismatch) { Money.usd(1) < soles(1) }
    assert_not_equal Money.usd(1), soles(1)
  end

  test "does not accept a Float nor an unknown currency" do
    assert_raises(ArgumentError) { Money.usd(0.1) }
    assert_raises(ArgumentError) { Money.usd(1) * 0.5 }
    assert_raises(ArgumentError) { Money.new(1, "XYZ") }
    assert_raises(TypeError) { Money.usd(1) + 1 }
  end

  test "is immutable" do
    money = Money.usd(1)

    assert money.frozen?
    money + Money.usd(1)
    assert_equal Money.usd(1), money
  end

  test "formats with the separators of the language" do
    assert_equal "US$ 1.234.567,58", Money.usd("1234567.575").to_s
    assert_equal "-US$ 2,68", Money.usd("-2.675").to_s
  end

  test "formats compact like the demo" do
    assert_equal "US$ 1,51 M", Money.usd("1509751.07").to_compact_s
    assert_equal "US$ 48,9 k", Money.usd("48924.18").to_compact_s
    assert_equal "US$ 12,30", Money.usd("12.3").to_compact_s
    assert_equal "-US$ 2,5 k", Money.usd("-2500").to_compact_s
  end

  private
    # PEN todavía no está en Money::CURRENCIES; se arma a mano solo para
    # probar que mezclar monedas falla.
    def soles(amount)
      Money.allocate.tap do |money|
        money.instance_variable_set(:@amount, BigDecimal(amount))
        money.instance_variable_set(:@currency, "PEN")
      end
    end
end
