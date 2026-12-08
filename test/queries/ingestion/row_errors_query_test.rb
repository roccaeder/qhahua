require "test_helper"

class Ingestion::RowErrorsQueryTest < ActiveSupport::TestCase
  setup do
    Current.organization = identity_organizations(:acme)
    @batch = batch_named("octubre")
  end

  teardown { Current.reset }

  test "lists only rows with errors, in Excel order, with their column and reason" do
    item(@batch, row: 9, errors: [ { column: "FOB", message: "no es un número" } ])
    item(@batch, row: 7, errors: [])
    item(@batch, row: 8, errors: [ { column: "Fecha", message: "fecha inválida" }, { column: "Partida", message: "vacía" } ])

    page = Ingestion::RowErrorsQuery.new.call(@batch)

    assert_equal [ 8, 9 ], page.records.map(&:excel_row)
    assert_equal [ "Fecha", "Partida" ], page.records.first.row_errors.map { it["column"] }
    assert_nil page.next_cursor
  end

  test "pages by the last Excel row seen" do
    (7..11).each { |row| item(@batch, row: row, errors: [ { column: "FOB", message: "no es un número" } ]) }
    query = Ingestion::RowErrorsQuery.new(page_size: 2)

    first = query.call(@batch)
    second = query.call(@batch, after: first.next_cursor)
    last = query.call(@batch, after: second.next_cursor)

    assert_equal [ 7, 8 ], first.records.map(&:excel_row)
    assert_equal [ 9, 10 ], second.records.map(&:excel_row)
    assert_equal [ 11 ], last.records.map(&:excel_row)
    assert_nil last.next_cursor
  end

  test "never shows rows of another organization" do
    foreign = Current.set(organization: identity_organizations(:globex)) do
      batch_named("ajeno").tap { |batch| item(batch, row: 7, errors: [ { column: "FOB", message: "no es un número" } ]) }
    end

    assert_empty Ingestion::RowErrorsQuery.new.call(foreign).records
  end

  private
    def batch_named(name)
      Ingestion::ImportBatch.create!(uploaded_by: users(:one), file_checksum: "#{name}==")
    end

    def item(batch, row:, errors:)
      Ingestion::NormalizedImportItem.create!(import_batch: batch, excel_row: row, row_errors: errors,
        commercial_description: "TERMO ACERO 500ML")
    end
end
