require "test_helper"

class Ingestion::BatchStatsQueryTest < ActiveSupport::TestCase
  setup { Current.organization = identity_organizations(:acme) }
  teardown { Current.reset }

  test "counts rows solved alone and rows to review with their FOB" do
    batch = batch_named("octubre")
    item(batch, fob: "10.50")
    item(batch, fob: "20", review_reason: "unclassified")
    item(batch, fob: "5.25", is_outlier: true)

    stats = Ingestion::BatchStatsQuery.new.call([ batch.id ])[batch.id]

    assert_equal 3, stats.rows_loaded
    assert_equal 1, stats.auto_rows
    assert_equal 2, stats.review_rows
    assert_equal BigDecimal("25.25"), stats.review_fob
    assert_equal Rational(1, 3), stats.auto_share
  end

  test "a batch without loaded rows gives empty stats" do
    batch = batch_named("vacio")

    stats = Ingestion::BatchStatsQuery.new.call([ batch.id ])[batch.id]

    assert_equal Ingestion::BatchStatsQuery::EMPTY, stats
    assert_nil stats.auto_share
  end

  test "never counts rows of another organization" do
    foreign = Current.set(organization: identity_organizations(:globex)) do
      batch_named("ajeno").tap { |batch| item(batch, fob: "1") }
    end

    assert_empty Ingestion::BatchStatsQuery.new.call([ foreign.id ])
  end

  private
    def batch_named(name)
      Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "#{name}==")
    end

    def item(batch, fob:, review_reason: nil, is_outlier: false)
      Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: 7, fob_usd: BigDecimal(fob),
        review_reason: review_reason, is_outlier: is_outlier)
    end
end
