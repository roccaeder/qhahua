require "test_helper"

class Ingestion::RetryBatchTest < ActiveSupport::TestCase
  setup do
    Current.organization = identity_organizations(:acme)
    @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "reintento==",
      file: ActiveStorage::Blob.create_and_upload!(io: StringIO.new("excel"), filename: "octubre.xlsx"))
  end

  teardown { Current.reset }

  test "a batch that failed for a temporary reason goes back to the queue with one new job" do
    fail_batch(retryable: true)

    result = nil
    assert_difference -> { Ingestion::PipelineJob.count }, 1 do
      result = Ingestion::RetryBatch.new.call(@batch)
    end

    assert result.success?
    assert_equal "queued", @batch.reload.status
  end

  test "a batch whose file does not work is not queued again" do
    fail_batch(retryable: false)

    result = nil
    assert_no_difference -> { Ingestion::PipelineJob.count } do
      result = Ingestion::RetryBatch.new.call(@batch)
    end

    assert_equal :not_retryable, result.error
    assert_equal "failed", @batch.reload.status
  end

  test "a batch that did not fail cannot be retried" do
    %w[queued processing completed].each { |status| @batch.transition_to(status) }

    result = nil
    assert_no_difference -> { Ingestion::PipelineJob.count } do
      result = Ingestion::RetryBatch.new.call(@batch)
    end

    assert_equal :not_failed, result.error
    assert_equal "completed", @batch.reload.status
  end

  test "retrying twice does not queue the batch twice" do
    fail_batch(retryable: true)
    Ingestion::RetryBatch.new.call(@batch)

    assert_no_difference -> { Ingestion::PipelineJob.count } do
      assert_equal :not_failed, Ingestion::RetryBatch.new.call(@batch).error
    end
  end

  private
    # Como lo deja el worker: el lote en failed y su trabajo marcado.
    def fail_batch(retryable:)
      %w[queued processing failed].each { |status| @batch.transition_to(status) }
      Ingestion::PipelineJob.create!(kind: "ingest", status: "failed", retryable: retryable,
        payload: Ingestion::EnqueueBatch.payload_for(@batch))
    end
end
