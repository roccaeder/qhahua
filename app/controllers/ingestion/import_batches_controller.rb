module Ingestion
  # Pantalla "Carga de archivos": subir el Excel, ver avanzar el último lote
  # y el historial. El archivo llega a R2 desde el navegador; aquí solo se
  # recibe su referencia firmada y se registra el lote.
  class ImportBatchesController < ApplicationController
    include OrganizationContext

    before_action :set_batch, only: %i[ show progress ]

    def index
      authorize ImportBatch.new, :index?

      @history = BatchHistoryQuery.new.call(after: params[:after])
      @latest = ImportBatch.includes(:uploaded_by, file_attachment: :blob).order(id: :desc).first
      @stats = BatchStatsQuery.new.call([ @latest&.id, *@history.records.map(&:id) ].compact)
    end

    def create
      authorize ImportBatch.new, :create?

      blob = ActiveStorage::Blob.find_signed(params[:signed_blob_id])
      return redirect_to(import_batches_path(Current.organization), alert: t("ingestion.errors.missing_file")) unless blob

      result = Ingestion.register_batch(organization: Current.organization, user: Current.user, blob: blob)
      if result.success?
        redirect_to import_batches_path(Current.organization), notice: t(".received")
      else
        redirect_to import_batches_path(Current.organization), alert: error_message(result)
      end
    end

    def show
      authorize @batch, :show?
      @row_errors = RowErrorsQuery.new.call(@batch, after: params[:after])
    end

    # La pantalla lo pide cada 2 s mientras el lote está en proceso
    # (Stimulus progress) y reemplaza sus bloques sin recargar.
    def progress
      authorize @batch, :show?
      render formats: :turbo_stream
    end

    private
      def set_batch
        @batch = ImportBatch.includes(:uploaded_by, file_attachment: :blob).find(params[:id])
        @stats = BatchStatsQuery.new.call([ @batch.id ])
      end

      def error_message(result)
        details = result.details
        t("ingestion.errors.#{result.error}",
          uploaded_on: details[:uploaded_at] && l(details[:uploaded_at].to_date, format: :long),
          max_size: details[:max_bytes] && helpers.number_to_human_size(details[:max_bytes]),
          extension: details[:extension])
      end
  end
end
