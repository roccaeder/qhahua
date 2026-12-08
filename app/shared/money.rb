# Un monto con su moneda (Value Object): exacto sobre BigDecimal, inmutable e
# igual a otro si tiene el mismo monto y la misma moneda.
#
#   fob = Money.usd("1234.575")
#   (fob + Money.usd(1)).to_s # => "US$ 1.235,58"
#   fob.to_compact_s          # => "US$ 1,2 k"
#
# Redondea siempre con HALF_UP de forma explícita: BigDecimal.mode es por
# hilo, así que un modo global no llegaría a los hilos de Puma.
class Money
  include Comparable

  # Operar montos de monedas distintas: un error inmediato y no un número
  # silenciosamente equivocado.
  class CurrencyMismatch < StandardError; end

  # Moneda => símbolo. PEN entra cuando haya montos en soles (simulador).
  CURRENCIES = { "USD" => "US$" }.freeze
  CENTS = 2
  ROUNDING = :half_up
  # Escalas del formato compacto, de mayor a menor: [desde, divisor, decimales, sufijo].
  COMPACT_SCALES = [
    [ 1_000_000, 1_000_000, 2, " M" ],
    [ 1_000, 1_000, 1, " k" ]
  ].freeze

  attr_reader :amount, :currency

  def self.usd(amount) = new(amount, "USD")

  def initialize(amount, currency)
    raise ArgumentError, "unsupported currency: #{currency.inspect}" unless CURRENCIES.key?(currency)
    raise ArgumentError, "a Float is not exact: use a String, Integer or BigDecimal" if amount.is_a?(Float)

    @amount = BigDecimal(amount)
    @currency = currency
    freeze
  end

  def +(other) = with_amount(amount + same_currency!(other).amount)
  def -(other) = with_amount(amount - same_currency!(other).amount)

  def *(factor)
    raise ArgumentError, "multiply by an Integer or BigDecimal, got #{factor.class}" unless factor.is_a?(Integer) || factor.is_a?(BigDecimal)

    with_amount(amount * factor)
  end

  def zero? = amount.zero?

  # A centavos, con la mitad hacia arriba: 2.675 → 2.68, -2.675 → -2.68.
  def round = with_amount(amount.round(CENTS, ROUNDING))

  def <=>(other)
    return unless other.is_a?(Money)

    amount <=> same_currency!(other).amount
  end

  # Igualdad por valor; monedas distintas no son iguales (sin error).
  def ==(other) = other.is_a?(Money) && currency == other.currency && amount == other.amount
  alias eql? ==
  def hash = [ amount, currency ].hash

  # "US$ 1.234,58", con el separador del idioma actual.
  def to_s = formatted(amount, CENTS)

  # Como en el demo: "US$ 1,51 M", "US$ 48,9 k" o "US$ 12,30".
  def to_compact_s
    from, divisor, precision, suffix = COMPACT_SCALES.find { |from, *| amount.abs >= from }
    return to_s unless from

    formatted(amount / divisor, precision, suffix)
  end

  def inspect = "#<Money #{amount.to_s("F")} #{currency}>"

  private
    def with_amount(new_amount) = self.class.new(new_amount, currency)

    def same_currency!(other)
      raise TypeError, "expected a Money, got #{other.class}" unless other.is_a?(Money)
      raise CurrencyMismatch, "#{currency} and #{other.currency}" unless currency == other.currency

      other
    end

    def formatted(value, precision, suffix = "")
      ActiveSupport::NumberHelper.number_to_currency(value,
        unit: CURRENCIES.fetch(currency), precision: precision, round_mode: ROUNDING,
        format: "%u %n#{suffix}", negative_format: "-%u %n#{suffix}")
    end
end
