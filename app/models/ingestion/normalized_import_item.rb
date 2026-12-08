module Ingestion
  # Una fila del Excel de Veritrade, ya clasificada y con sus atributos.
  # La escribe el worker de Python al cargar un lote; Rails solo la lee.
  class NormalizedImportItem < ApplicationRecord
    include OrganizationScoped

    belongs_to :import_batch
  end
end
