module Ingestion
  # Botón "Confirmar" del aviso de cabecera: alguien revisó que el Excel trae
  # otra cantidad de filas que las que declara, y lo deja registrado.
  class HeaderConfirmationsController < ApplicationController
    include OrganizationContext

    def create
      batch = ImportBatch.find(params[:import_batch_id])
      authorize batch, :confirm_header?

      result = ConfirmHeaderWarning.new.call(batch, Current.user)
      flash_message = result.success? ? { notice: t(".confirmed") } : { alert: t("ingestion.errors.#{result.error}") }
      redirect_back_or_to import_batch_path(Current.organization, batch), status: :see_other, **flash_message
    end
  end
end
