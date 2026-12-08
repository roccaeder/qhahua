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

  test "create registers the batch and stays on the screen to watch it" do
    sign_in_as users(:one)
    blob = upload("octubre.xlsx")

    assert_difference -> { Ingestion::ImportBatch.unscoped.count }, 1 do
      post import_batches_path("acme"), params: { signed_blob_id: blob.signed_id }
    end

    batch = Ingestion::ImportBatch.unscoped.last
    assert_redirected_to import_batches_path("acme")
    follow_redirect!
    assert_select "##{ActionView::RecordIdentifier.dom_id(batch, :progress)}[data-progress-active-value='true']"
    assert_select "##{ActionView::RecordIdentifier.dom_id(batch, :progress)} .pill", I18n.t("ingestion.statuses.queued")
    assert_select "##{ActionView::RecordIdentifier.dom_id(batch, :history)}"
  end

  test "the screen follows the demo layout: drop zone, steps, result and history" do
    sign_in_as users(:one)
    batch = completed_batch(declared: 3, read: 3)

    get import_batches_path("acme")

    assert_select ".split"
    assert_select "label.drop input[type='file']"
    assert_select "##{ActionView::RecordIdentifier.dom_id(batch, :progress)}[data-progress-active-value='false']"
    assert_select ".steps > li", 5
    assert_select ".steps > li.step-done", 5
    assert_select ".kpi", 3
    assert_select ".kpi-value", "3"
    assert_select "tbody tr", 1
    assert_select ".callout", count: 0
  end

  test "a header that does not match the sheet asks for confirmation" do
    sign_in_as users(:one)
    completed_batch(declared: 10, read: 3)

    get import_batches_path("acme")

    assert_select ".steps > li.step-warn", 1
    assert_select ".callout-warn", /dice 10 registros, pero la hoja trae 3/
    assert_select ".callout-warn form button", I18n.t("ingestion.import_batches.result.confirm")
  end

  test "a viewer sees the warning without the confirm button" do
    completed_batch(declared: 10, read: 3)
    join_acme(:viewer)
    sign_in_as users(:two)

    get import_batches_path("acme")

    assert_select ".callout-warn"
    assert_select ".callout-warn form", count: 0
  end

  test "progress answers with turbo streams for the steps, the result and the history row" do
    sign_in_as users(:one)
    batch = completed_batch(declared: 3, read: 3)

    get progress_import_batch_path("acme", batch)

    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    %i[progress result history].each do |part|
      assert_select "turbo-stream[action='replace'][target='#{ActionView::RecordIdentifier.dom_id(batch, part)}']"
    end
  end

  test "the history pages by cursor" do
    sign_in_as users(:one)
    batches = (Ingestion::BatchHistoryQuery::PAGE_SIZE + 1).times.map { |n| completed_batch(declared: 1, read: 1, name: "mes-#{n}.xlsx") }

    get import_batches_path("acme")
    assert_select "tbody tr", Ingestion::BatchHistoryQuery::PAGE_SIZE
    assert_select "a[href='#{import_batches_path("acme", after: batches.second.id)}']"

    get import_batches_path("acme", after: batches.second.id)
    assert_select "tbody tr", 1
    assert_select "##{ActionView::RecordIdentifier.dom_id(batches.first, :history)}"
  end

  test "the batch page lists the rows with errors and the step links to them" do
    sign_in_as users(:one)
    batch = completed_batch(declared: 2, read: 2)
    Current.set(organization: identity_organizations(:acme)) do
      batch.update!(rows_with_errors: 1)
      Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: 12, commercial_description: "TERMO ACERO 500ML",
        row_errors: [ { column: "FOB", message: "no es un número" }, { column: "Fecha", message: "fecha inválida" } ])
    end

    get import_batch_path("acme", batch)

    assert_select ".step-metric a[href$='#row_errors']", I18n.t("ingestion.progress.metrics.errors", count: 1, rows: "1")
    assert_select "#row_errors tbody tr", 1
    assert_select "#row_errors tbody td", /12/
    assert_select "#row_errors tbody td div", "FOB"
    assert_select "#row_errors tbody td div", "fecha inválida"
  end

  test "a batch without row errors has no errors card" do
    sign_in_as users(:one)
    batch = completed_batch(declared: 1, read: 1)

    get import_batch_path("acme", batch)

    assert_select "#row_errors", count: 0
  end

  test "a failed batch shows why it failed and the retry button" do
    sign_in_as users(:one)
    batch = failed_batch(error: "NotAVeritradeFile: no tiene la cabecera de Veritrade")

    get import_batch_path("acme", batch)

    assert_select ".alert-bad", /no tiene la cabecera de Veritrade/
    assert_select "form[action='#{import_batch_retry_path("acme", batch)}'] button", I18n.t("ingestion.import_batches.progress.retry")
  end

  test "a viewer sees why it failed but not the retry button" do
    batch = failed_batch(error: "NotAVeritradeFile: no tiene la cabecera de Veritrade")
    join_acme(:viewer)
    sign_in_as users(:two)

    get import_batch_path("acme", batch)

    assert_select ".alert-bad", /no tiene la cabecera de Veritrade/
    assert_select "form[action='#{import_batch_retry_path("acme", batch)}']", count: 0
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

    get progress_import_batch_path("acme", batch)
    assert_response :not_found
  end

  private
    def upload(filename, content = "contenido del excel")
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new(content), filename: filename)
    end

    def completed_batch(declared:, read:, name: "octubre.xlsx")
      Current.set(organization: identity_organizations(:acme)) do
        batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "#{name}==", file: upload(name, name),
          status: "completed", period_from: Date.new(2026, 10, 1), period_to: Date.new(2026, 10, 31),
          declared_rows: declared, rows_read: read, rows_with_errors: 0)
        read.times { |n| Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: n + 7, fob_usd: 10) }
        batch
      end
    end

    def failed_batch(error:)
      Current.set(organization: identity_organizations(:acme)) do
        batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "fallido==",
          file: upload("fallido.xlsx", "fallido"), status: "failed", current_step: "check")
        Ingestion::PipelineJob.create!(kind: "ingest", status: "failed", last_error: error,
          payload: Ingestion::EnqueueBatch.payload_for(batch))
        batch
      end
    end

    def join_acme(role)
      Identity::Membership.create!(user: users(:two), organization: identity_organizations(:acme), role: role)
    end
end
