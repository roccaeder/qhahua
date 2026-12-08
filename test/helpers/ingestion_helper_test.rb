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
end
