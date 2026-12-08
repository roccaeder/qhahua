require "test_helper"

class Ingestion::EnqueueBatchTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
    Current.organization = @organization
    @batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "abc==", file: upload)
  end

  teardown { Current.reset }

  test "queues the batch and saves a job with the ingest payload" do
    result = Ingestion::EnqueueBatch.new.call(@batch)

    assert result.success?
    job = result.value
    assert_equal "queued", @batch.reload.status
    assert_equal "ingest", job.kind
    assert_equal "pending", job.status
    assert_equal @organization.id, job.organization_id
    assert_equal(
      { "schema_version" => 1, "organization_id" => @organization.id, "import_batch_id" => @batch.id, "file_key" => @batch.file.blob.key },
      job.payload
    )
  end

  test "the payload matches the ingest contract shared with Python" do
    assert_matches_contract :ingest, Ingestion::EnqueueBatch.payload_for(@batch)
  end

  test "notifies the worker about the new job" do
    notified = []

    job = Ingestion::EnqueueBatch.new(notifier: ->(created) { notified << created }).call(@batch).value

    assert_equal [ job ], notified
  end

  test "a failed notification leaves neither the job nor the queued batch" do
    failing = ->(_job) { raise ActiveRecord::StatementInvalid, "sin conexión" }

    assert_raises(ActiveRecord::StatementInvalid) { Ingestion::EnqueueBatch.new(notifier: failing).call(@batch) }

    assert_equal "pending", @batch.reload.status
    assert_equal 0, Ingestion::PipelineJob.count
  end

  test "does not queue the same batch twice" do
    Ingestion::EnqueueBatch.new.call(@batch)

    result = nil
    assert_no_difference -> { Ingestion::PipelineJob.count } do
      result = Ingestion::EnqueueBatch.new.call(@batch)
    end
    assert_equal :invalid_transition, result.error
  end

  test "a failed batch can be queued again" do
    %w[queued processing failed].each { |status| @batch.transition_to(status) }

    assert Ingestion::EnqueueBatch.new.call(@batch).success?
    assert_equal "queued", @batch.reload.status
  end

  test "isolates organizations" do
    assert_isolated_between_organizations Ingestion::PipelineJob,
      attributes: { kind: "ingest", payload: { "schema_version" => 1 } }
  end

  private
    def upload
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new("excel"), filename: "octubre.xlsx")
    end
end
