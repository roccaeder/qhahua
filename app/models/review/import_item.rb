module Review
  # Una importación tal como la ve la revisión. La tabla la escribe Ingestion
  # (el worker de Python); Review solo la lee para armar los grupos.
  class ImportItem < ApplicationRecord
    include OrganizationScoped

    self.table_name = "normalized_import_items"

    def readonly? = true
  end
end
