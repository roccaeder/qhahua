require "test_helper"

class Ingestion::HeaderConfirmationsControllerTest < ActionDispatch::IntegrationTest
  test "an analyst confirms the header warning and it is recorded" do
    batch = mismatched_batch
    sign_in_as users(:one)

    freeze_time do
      post import_batch_header_confirmation_path("acme", batch)

      batch.reload
      assert_equal users(:one), batch.header_warning_confirmed_by
      assert_equal Time.current, batch.header_warning_confirmed_at
    end
    assert_redirected_to import_batch_path("acme", batch)
    follow_redirect!
    assert_select ".callout-good"
  end

  test "a viewer cannot confirm" do
    batch = mismatched_batch
    Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: "viewer")
    sign_in_as users(:two)

    post import_batch_header_confirmation_path("acme", batch)

    assert_response :forbidden
    assert_nil batch.reload.header_warning_confirmed_at
  end

  test "a batch of another organization is not found" do
    batch = mismatched_batch(organization: identity_organizations(:globex))
    sign_in_as users(:one)

    post import_batch_header_confirmation_path("acme", batch)

    assert_response :not_found
  end

  private
    def mismatched_batch(organization: identity_organizations(:acme))
      Current.set(organization: organization) do
        Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "cabecera==", status: "completed",
          declared_rows: 10, rows_read: 3,
          file: ActiveStorage::Blob.create_and_upload!(io: StringIO.new("excel"), filename: "octubre.xlsx"))
      end
    end
end
