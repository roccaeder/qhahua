module Exports
  # Descarga de la lista de registros a Excel: se pide con el filtro de la
  # pantalla, se sigue su avance y se baja por un enlace de pocos minutos.
  class ExportRequestsController < ApplicationController
    include OrganizationContext
    # La URL firmada del servicio Disk (desarrollo) necesita el host del pedido.
    include ActiveStorage::SetCurrent

    # Lo que dura la URL firmada del almacenamiento: basta para empezar la descarga.
    SIGNED_URL_EXPIRES_IN = 5.minutes

    before_action :set_export_request, only: %i[ show download ]

    def create
      authorize ExportRequest.new, :create?
      result = Exports.request(organization: Current.organization, user: Current.user,
        filter: Records::Filter.from_params(params.permit(*Records::Filter::KEYS)))
      @export_request = result.value if result.success?
      @error = result.details[:messages]&.to_sentence if result.failure?
      render :show, formats: :turbo_stream
    end

    def show
      authorize @export_request, :show?
      render formats: :turbo_stream
    end

    def download
      authorize @export_request, :show?
      unless allowed_to?(@export_request, :download?)
        return redirect_to records_path(Current.organization), alert: t("exports.status.expired")
      end

      redirect_to signed_url, allow_other_host: true
    end

    private
      def set_export_request
        @export_request = ExportRequest.find(params[:id])
      end

      def signed_url
        ActiveStorage::Blob.service.url(@export_request.file_key, expires_in: SIGNED_URL_EXPIRES_IN,
          filename: ActiveStorage::Filename.new(ExportRequest::FILENAME), content_type: ExportRequest::CONTENT_TYPE,
          disposition: :attachment)
      end
  end
end
