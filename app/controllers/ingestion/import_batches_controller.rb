module Ingestion
  # Pantalla "Carga de archivos". El archivo ya llegó a R2 desde el navegador;
  # aquí solo se recibe su referencia firmada y se registra el lote.
  class ImportBatchesController < ApplicationController
    include OrganizationContext

    def index
      authorize ImportBatch.new, :index?
    end

    def create
      authorize ImportBatch.new, :create?

      blob = ActiveStorage::Blob.find_signed(params[:signed_blob_id])
      return redirect_to(import_batches_path(Current.organization), alert: t("ingestion.errors.missing_file")) unless blob

      result = Ingestion.register_batch(organization: Current.organization, user: Current.user, blob: blob)
      if result.success?
        redirect_to import_batch_path(Current.organization, result.value), notice: t(".received")
      else
        redirect_to import_batches_path(Current.organization), alert: error_message(result)
      end
    end

    def show
      @batch = ImportBatch.includes(:uploaded_by, file_attachment: :blob).find(params[:id])
      authorize @batch, :show?
    end

    private
      def error_message(result)
        details = result.details
        t("ingestion.errors.#{result.error}",
          uploaded_on: details[:uploaded_at] && l(details[:uploaded_at].to_date, format: :long),
          max_size: details[:max_bytes] && helpers.number_to_human_size(details[:max_bytes]),
          extension: details[:extension])
      end
  end
end
