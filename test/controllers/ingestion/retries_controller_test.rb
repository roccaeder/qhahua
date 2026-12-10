require "test_helper"

class Ingestion::RetriesControllerTest < ActionDispatch::IntegrationTest
  test "an analyst sends a failed batch back to the queue" do
    batch = batch_with_status("failed")
    sign_in_as users(:one)

    assert_difference -> { Ingestion::PipelineJob.unscoped.count }, 1 do
      post import_batch_retry_path("acme", batch)
    end

    assert_equal "queued", batch.reload.status
    assert_redirected_to import_batch_path("acme", batch)
  end

  test "a batch that did not fail is not queued again" do
    batch = batch_with_status("completed")
    sign_in_as users(:one)

    assert_no_difference -> { Ingestion::PipelineJob.unscoped.count } do
      post import_batch_retry_path("acme", batch)
    end

    assert_equal "completed", batch.reload.status
    follow_redirect!
    assert_select ".alert", text: I18n.t("ingestion.errors.not_failed")
  end

  test "a viewer cannot retry" do
    batch = batch_with_status("failed")
    Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: "viewer")
    sign_in_as users(:two)

    post import_batch_retry_path("acme", batch)

    assert_response :forbidden
    assert_equal "failed", batch.reload.status
  end

  test "a batch of another organization is not found" do
    batch = batch_with_status("failed", organization: identity_organizations(:globex))
    sign_in_as users(:one)

    post import_batch_retry_path("acme", batch)

    assert_response :not_found
  end

  test "a file that failed for good is not queued again" do
    batch = batch_with_status("failed", retryable: false)
    sign_in_as users(:one)

    assert_no_difference -> { Ingestion::PipelineJob.unscoped.count } do
      post import_batch_retry_path("acme", batch)
    end

    assert_equal "failed", batch.reload.status
    follow_redirect!
    assert_select ".alert", text: I18n.t("ingestion.errors.not_retryable")
  end

  private
    # Un lote fallido lleva el trabajo que falló: retryable lo marca el worker.
    def batch_with_status(status, organization: identity_organizations(:acme), retryable: true)
      Current.set(organization: organization) do
        batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "#{status}==", status: status,
          file: ActiveStorage::Blob.create_and_upload!(io: StringIO.new("excel"), filename: "octubre.xlsx"))
        if status == "failed"
          Ingestion::PipelineJob.create!(kind: "ingest", status: "failed", retryable: retryable,
            payload: Ingestion::EnqueueBatch.payload_for(batch))
        end
        batch
      end
    end
end
