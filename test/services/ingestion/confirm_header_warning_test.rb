require "test_helper"

class Ingestion::ConfirmHeaderWarningTest < ActiveSupport::TestCase
  setup { Current.organization = identity_organizations(:acme) }
  teardown { Current.reset }

  test "records who confirmed a header that does not match the sheet" do
    batch = batch_with(declared: 10, read: 3)

    result = Ingestion::ConfirmHeaderWarning.new.call(batch, users(:one))

    assert result.success?
    assert_equal users(:one), batch.reload.header_warning_confirmed_by
    assert batch.header_warning_confirmed?
  end

  test "there is nothing to confirm when the header matches" do
    result = Ingestion::ConfirmHeaderWarning.new.call(batch_with(declared: 3, read: 3), users(:one))

    assert_equal :nothing_to_confirm, result.error
  end

  test "a confirmed warning keeps its first confirmation" do
    batch = batch_with(declared: 10, read: 3)
    Ingestion::ConfirmHeaderWarning.new.call(batch, users(:one))

    result = Ingestion::ConfirmHeaderWarning.new.call(batch, users(:two))

    assert_equal :already_confirmed, result.error
    assert_equal users(:one), batch.reload.header_warning_confirmed_by
  end

  private
    def batch_with(declared:, read:)
      Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "c#{declared}-#{read}==",
        status: "completed", declared_rows: declared, rows_read: read)
    end
end
