require "test_helper"

class Ingestion::DirectUploadsControllerTest < ActionDispatch::IntegrationTest
  test "signs the upload of a valid xlsx" do
    sign_in_as users(:one)

    post direct_uploads_path("acme"), params: blob_params, as: :json

    assert_response :success
    assert response.parsed_body["signed_id"].present?
    assert response.parsed_body.dig("direct_upload", "url").present?
    assert_equal Ingestion::FileRules::CONTENT_TYPE, ActiveStorage::Blob.last.content_type
  end

  test "rejects a file over the maximum size before signing" do
    sign_in_as users(:one)

    assert_no_difference -> { ActiveStorage::Blob.count } do
      post direct_uploads_path("acme"), params: blob_params(byte_size: Ingestion::FileRules::MAX_BYTES + 1), as: :json
    end
    assert_response :unprocessable_content
  end

  test "rejects a file that is not an xlsx" do
    sign_in_as users(:one)

    post direct_uploads_path("acme"), params: blob_params(filename: "virus.exe"), as: :json

    assert_response :unprocessable_content
  end

  test "a viewer cannot get a signed upload" do
    Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: "viewer")
    sign_in_as users(:two)

    post direct_uploads_path("acme"), params: blob_params, as: :json

    assert_response :forbidden
  end

  test "without a session there is no signed upload" do
    post direct_uploads_path("acme"), params: blob_params, as: :json

    assert_response :redirect
    assert_equal 0, ActiveStorage::Blob.count
  end

  test "Active Storage's open endpoint is turned off" do
    post "/rails/active_storage/direct_uploads", params: blob_params, as: :json

    assert_response :not_found
    assert_equal 0, ActiveStorage::Blob.count
  end

  private
    def blob_params(filename: "octubre.xlsx", byte_size: 1024)
      { blob: { filename: filename, byte_size: byte_size, checksum: "1B2M2Y8AsgTpgAmY7PhCfg==" } }
    end
end
