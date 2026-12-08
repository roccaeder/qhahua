require "test_helper"

class Ingestion::ImportBatchesControllerTest < ActionDispatch::IntegrationTest
  test "an analyst sees the upload form wired to the organization's direct upload" do
    join_acme(:analyst)
    sign_in_as users(:two)

    get import_batches_path("acme")

    assert_response :success
    assert_select "form[data-controller='upload'][data-upload-url-value='#{direct_uploads_path("acme")}']"
    assert_select "input[type='file']:not([name])"
    assert_select "#sidebar a[href='#{import_batches_path("acme")}']"
  end

  test "a viewer sees the screen without the form" do
    join_acme(:viewer)
    sign_in_as users(:two)

    get import_batches_path("acme")

    assert_response :success
    assert_select "form[data-controller='upload']", count: 0
  end

  test "create registers the batch and shows it" do
    sign_in_as users(:one)
    blob = upload("octubre.xlsx")

    assert_difference -> { Ingestion::ImportBatch.unscoped.count }, 1 do
      post import_batches_path("acme"), params: { signed_blob_id: blob.signed_id }
    end

    batch = Ingestion::ImportBatch.unscoped.last
    assert_redirected_to import_batch_path("acme", batch)
    follow_redirect!
    assert_select "h1", "octubre.xlsx"
    assert_select ".pill", I18n.t("ingestion.statuses.pending")
  end

  test "create rejects the same file twice with the date of the first upload" do
    sign_in_as users(:one)
    post import_batches_path("acme"), params: { signed_blob_id: upload("octubre.xlsx").signed_id }

    assert_no_difference -> { Ingestion::ImportBatch.unscoped.count } do
      post import_batches_path("acme"), params: { signed_blob_id: upload("copia.xlsx").signed_id }
    end

    assert_redirected_to import_batches_path("acme")
    assert_match I18n.l(Date.current, format: :long), flash[:alert]
  end

  test "create rejects a file that is not an xlsx" do
    sign_in_as users(:one)

    post import_batches_path("acme"), params: { signed_blob_id: upload("notas.csv").signed_id }

    assert_equal I18n.t("ingestion.errors.invalid_file_type", extension: ".xlsx"), flash[:alert]
  end

  test "create without a valid file reference asks to upload again" do
    sign_in_as users(:one)

    post import_batches_path("acme"), params: { signed_blob_id: "inventado" }

    assert_redirected_to import_batches_path("acme")
    assert_equal I18n.t("ingestion.errors.missing_file"), flash[:alert]
  end

  test "a viewer cannot create a batch" do
    join_acme(:viewer)
    sign_in_as users(:two)

    assert_no_difference -> { Ingestion::ImportBatch.unscoped.count } do
      post import_batches_path("acme"), params: { signed_blob_id: upload("octubre.xlsx").signed_id }
    end
    assert_response :forbidden
  end

  test "another organization's batch is not found" do
    batch = Current.set(organization: identity_organizations(:globex)) do
      Ingestion::ImportBatch.create!(uploaded_by: users(:two), file_checksum: "globex==", file: upload("globex.xlsx", "otro excel"))
    end
    sign_in_as users(:one)

    get import_batch_path("acme", batch)

    assert_response :not_found
  end

  private
    def upload(filename, content = "contenido del excel")
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new(content), filename: filename)
    end

    def join_acme(role)
      Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: role)
    end
end
