module Records
  # Una importación tal como la ve la lista completa. La tabla la escribe
  # Ingestion (el worker de Python); Records solo la lee, así que el modelo es
  # de solo lectura: cualquier intento de guardar lanza ActiveRecord::ReadOnlyRecord.
  class Record < ApplicationRecord
    include OrganizationScoped

    self.table_name = "normalized_import_items"

    def readonly? = true
  end
end
