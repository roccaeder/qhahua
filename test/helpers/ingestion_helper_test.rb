require "test_helper"

class IngestionHelperTest < ActionView::TestCase
  setup { Current.organization = identity_organizations(:acme) }
  teardown { Current.reset }

  test "the period is a month or a range of months" do
    october = Ingestion::ImportBatch.new(period_from: Date.new(2026, 10, 1), period_to: Date.new(2026, 10, 31))
    years = Ingestion::ImportBatch.new(period_from: Date.new(2023, 1, 1), period_to: Date.new(2026, 11, 30))

    assert_equal "oct-2026", batch_period(october)
    assert_equal "ene-2023 – nov-2026", batch_period(years)
    assert_nil batch_period(Ingestion::ImportBatch.new)
  end

  test "amounts are compact like in the demo" do
    assert_equal "US$ 1,51 M", compact_usd(BigDecimal("1509751.07"))
    assert_equal "US$ 48,9 k", compact_usd(BigDecimal("48924.18"))
    assert_equal "US$ 12,30", compact_usd(BigDecimal("12.3"))
  end
end
