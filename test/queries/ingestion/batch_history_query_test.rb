require "test_helper"

class Ingestion::BatchHistoryQueryTest < ActiveSupport::TestCase
  setup { Current.organization = identity_organizations(:acme) }
  teardown { Current.reset }

  test "lists the newest first and pages by cursor" do
    batches = 3.times.map { |n| Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "h#{n}==") }
    query = Ingestion::BatchHistoryQuery.new(page_size: 2)

    first = query.call
    second = query.call(after: first.next_cursor)

    assert_equal batches.last(2).reverse, first.records
    assert_equal [ batches.first ], second.records
    assert_nil second.next_cursor
  end

  test "only lists the batches of the current organization" do
    Current.set(organization: identity_organizations(:globex)) do
      Ingestion::ImportBatch.create!(uploaded_by: users(:two), file_checksum: "ajeno==")
    end

    assert_empty Ingestion::BatchHistoryQuery.new.call.records
  end
end
