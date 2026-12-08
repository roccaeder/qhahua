require "test_helper"

class Ingestion::BatchProgressTest < ActiveSupport::TestCase
  EMPTY = Ingestion::BatchStatsQuery::EMPTY

  setup { Current.organization = identity_organizations(:acme) }
  teardown { Current.reset }

  test "a queued batch has the upload done and waits on the check" do
    progress = progress_for(status: "queued")

    assert_equal %i[done queued pending pending pending], progress.steps.map(&:state)
    assert_equal 20, progress.percent
    assert_equal I18n.t("ingestion.progress.states.queued"), progress.steps.second.metric
  end

  test "a batch in processing shows the step the worker is on" do
    progress = progress_for(status: "processing", current_step: "classify")

    assert_equal %i[done done done run pending], progress.steps.map(&:state)
    assert_equal 60, progress.percent
    assert_nil progress.steps.second.metric, "sin conteo todavía no puede decir si cuadra"
  end

  test "a failed batch marks the step where it stopped" do
    progress = progress_for(status: "failed", current_step: "clean")

    assert_equal %i[done done fail pending pending], progress.steps.map(&:state)
  end

  test "a completed batch has every step done with its numbers" do
    stats = Ingestion::BatchStatsQuery::Stats.new(rows_loaded: 4, auto_rows: 3, review_rows: 1, review_fob: BigDecimal(5))

    progress = progress_for({ status: "completed", declared_rows: 4, rows_read: 4, rows_with_errors: 1 }, stats)

    assert_equal [ :done ] * 5, progress.steps.map(&:state)
    assert_equal 100, progress.percent
    assert_equal "Cabecera: 4 registros · hoja: 4 filas", progress.steps.second.detail
    assert_equal [ "cuadra", "1 fila con errores", "75,0% solas", "4 filas" ], progress.steps.drop(1).map(&:metric)
  end

  test "a header that does not match leaves the check with a warning" do
    progress = progress_for(status: "completed", declared_rows: 10, rows_read: 4)

    assert_equal :warn, progress.steps.second.state
    assert_equal "revisar", progress.steps.second.metric
  end

  private
    def progress_for(attributes, stats = EMPTY)
      batch = Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "p==", **attributes,
        file: ActiveStorage::Blob.create_and_upload!(io: StringIO.new("excel"), filename: "octubre.xlsx"))
      Ingestion::BatchProgress.new(batch, stats)
    end
end
