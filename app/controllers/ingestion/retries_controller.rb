module Ingestion
  # Botón "Procesar de nuevo" de un lote que falló.
  class RetriesController < ApplicationController
    include OrganizationContext

    def create
      batch = ImportBatch.find(params[:import_batch_id])
      authorize batch, :retry?

      result = RetryBatch.new.call(batch)
      flash_message = result.success? ? { notice: t(".queued") } : { alert: t("ingestion.errors.#{result.error}") }
      redirect_back_or_to import_batch_path(Current.organization, batch), status: :see_other, **flash_message
    end
  end
end
