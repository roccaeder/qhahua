require "test_helper"

class IngestionTest < ActiveSupport::TestCase
  setup do
    @organization = identity_organizations(:acme)
    @user = users(:one)
  end

  test "register_batch creates the batch with the file attached and queues it" do
    blob = upload("octubre.xlsx")

    result = Ingestion.register_batch(organization: @organization, user: @user, blob: blob)

    assert result.success?
    batch = result.value
    assert_equal "queued", batch.status
    assert_equal 1, Ingestion::PipelineJob.unscoped.where(organization_id: @organization.id).count
    assert_equal @organization.id, batch.organization_id
    assert_equal @user, batch.uploaded_by
    assert_equal blob, batch.file.blob
    assert_equal blob.checksum, batch.file_checksum
  end

  test "register_batch rejects the same file twice in the same organization" do
    first = Ingestion.register_batch(organization: @organization, user: @user, blob: upload("octubre.xlsx")).value

    result = nil
    assert_no_difference -> { Ingestion::ImportBatch.unscoped.count } do
      result = Ingestion.register_batch(organization: @organization, user: @user, blob: upload("copia.xlsx"))
    end

    assert_equal :duplicate_file, result.error
    assert_equal first.id, result.details[:batch_id]
    assert_equal first.created_at, result.details[:uploaded_at]
  end

  test "register_batch accepts a different file" do
    Ingestion.register_batch(organization: @organization, user: @user, blob: upload("octubre.xlsx"))

    result = Ingestion.register_batch(organization: @organization, user: @user, blob: upload("noviembre.xlsx", "otro contenido"))

    assert result.success?
  end

  test "another organization can upload the same file" do
    Ingestion.register_batch(organization: @organization, user: @user, blob: upload("octubre.xlsx"))

    result = Ingestion.register_batch(organization: identity_organizations(:globex), user: users(:two), blob: upload("octubre.xlsx"))

    assert result.success?
  end

  test "register_batch checks the file again" do
    result = Ingestion.register_batch(organization: @organization, user: @user, blob: upload("notas.csv"))

    assert_equal :invalid_file_type, result.error
    assert_equal 0, Ingestion::ImportBatch.unscoped.count
  end

  test "register_batch does not leave the organization set" do
    Ingestion.register_batch(organization: @organization, user: @user, blob: upload("octubre.xlsx"))

    assert_nil Current.organization
  end

  private
    def upload(filename, content = "contenido del excel")
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new(content), filename: filename)
    end
end
