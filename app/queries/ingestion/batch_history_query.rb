module Ingestion
  # Historial de cargas, de la más nueva a la más antigua. Pagina por cursor:
  # el id del último lote visto (sin OFFSET).
  class BatchHistoryQuery
    PAGE_SIZE = 12

    Page = Data.define(:records, :next_cursor)

    def initialize(page_size: PAGE_SIZE)
      @page_size = page_size
    end

    def call(after: nil)
      scope = ImportBatch.includes(file_attachment: :blob).order(id: :desc)
      scope = scope.where(id: ...after.to_i) if after.present?
      records = scope.limit(@page_size + 1).to_a
      page = records.first(@page_size)

      Page.new(records: page, next_cursor: (page.last.id if records.size > @page_size))
    end
  end
end
