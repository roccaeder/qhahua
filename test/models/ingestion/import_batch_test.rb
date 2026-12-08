require "test_helper"

class Ingestion::ImportBatchTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
    Current.organization = @organization
    @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "abc==")
  end

  teardown { Current.reset }

  test "knows when the header does not match the sheet" do
    assert_not @batch.header_mismatch?, "sin leer todavía"
    @batch.assign_attributes(declared_rows: 10, rows_read: 10)
    assert_not @batch.header_mismatch?
    @batch.rows_read = 9
    assert @batch.header_mismatch?
  end

  test "is in progress until it completes or fails" do
    assert @batch.in_progress?
    %w[queued processing].each { |status| @batch.transition_to(status) }
    assert @batch.in_progress?
    @batch.transition_to(:completed)
    assert_not @batch.in_progress?
  end

  test "a new batch starts pending" do
    assert_equal "pending", @batch.status
  end

  test "follows the allowed path to completed" do
    %w[queued processing completed].each do |status|
      result = @batch.transition_to(status)

      assert result.success?, "#{status}: #{result.details.inspect}"
      assert_equal status, @batch.reload.status
    end
  end

  test "a failed batch can be queued again" do
    %w[queued processing failed queued].each { |status| assert @batch.transition_to(status).success? }
  end

  test "rejects a transition that skips a step and keeps the status" do
    result = @batch.transition_to(:completed)

    assert_equal :invalid_transition, result.error
    assert_equal({ from: "pending", to: "completed" }, result.details)
    assert_equal "pending", @batch.reload.status
  end

  test "a completed batch does not change again" do
    %w[queued processing completed].each { |status| @batch.transition_to(status) }

    assert_equal :invalid_transition, @batch.transition_to(:queued).error
  end

  test "does not overwrite a status changed by another process" do
    stale = Ingestion::ImportBatch.find(@batch.id)
    @batch.transition_to(:queued)

    result = stale.transition_to(:queued)

    assert_equal :invalid_transition, result.error
    assert_equal "queued", result.details[:from]
  end

  test "the database rejects an unknown status" do
    assert_raises(ActiveRecord::StatementInvalid) { @batch.update_column(:status, "lost") }
  end

  test "isolates organizations" do
    assert_isolated_between_organizations Ingestion::ImportBatch,
      attributes: -> { { uploaded_by: users(:one), file_checksum: "isolated==" } }
  end
end
