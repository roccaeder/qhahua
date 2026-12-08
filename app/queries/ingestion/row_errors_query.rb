module Ingestion
  # Filas de un lote que llegaron con errores (fila del Excel, columna y
  # motivo), en el orden del Excel. Pagina por cursor: la última fila vista.
  class RowErrorsQuery
    PAGE_SIZE = 50
    WITH_ERRORS = "row_errors <> '[]'::jsonb".freeze

    Page = Data.define(:records, :next_cursor)

    def initialize(page_size: PAGE_SIZE)
      @page_size = page_size
    end

    def call(batch, after: nil)
      scope = NormalizedImportItem.where(import_batch: batch).where(WITH_ERRORS)
        .select(:id, :excel_row, :commercial_description, :row_errors).order(:excel_row)
      scope = scope.where(excel_row: (after.to_i + 1)..) if after.present?
      records = scope.limit(@page_size + 1).to_a
      page = records.first(@page_size)

      Page.new(records: page, next_cursor: (page.last.excel_row if records.size > @page_size))
    end
  end
end
