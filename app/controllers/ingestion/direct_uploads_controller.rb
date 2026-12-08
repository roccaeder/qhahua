module Ingestion
  # Firma la subida directa del navegador a R2. Reemplaza al endpoint de Active
  # Storage, que no pide sesión: aquí solo firma quien puede subir en esta
  # empresa, y solo un .xlsx de hasta FileRules::MAX_BYTES. R2 rechaza después
  # un archivo de otro tamaño que el firmado.
  class DirectUploadsController < ApplicationController
    include OrganizationContext
    # Da a Active Storage el host de la petición para armar la URL de subida.
    include ActiveStorage::SetCurrent

    def create
      authorize ImportBatch.new, :create?

      rules = FileRules.check(filename: blob_args[:filename], byte_size: blob_args[:byte_size])
      # El navegador ya validó lo mismo con mensajes en español; aquí basta el código.
      return render json: { error: rules.error }, status: :unprocessable_content if rules.failure?

      blob = ActiveStorage::Blob.create_before_direct_upload!(**blob_args, content_type: FileRules::CONTENT_TYPE)
      render json: direct_upload_json(blob)
    end

    private
      def blob_args
        @blob_args ||= params.expect(blob: %i[filename byte_size checksum]).to_h.symbolize_keys
      end

      # La misma respuesta que espera DirectUpload de @rails/activestorage.
      def direct_upload_json(blob)
        blob.as_json(root: false, methods: :signed_id).merge(direct_upload: {
          url: blob.service_url_for_direct_upload,
          headers: blob.service_headers_for_direct_upload
        })
      end
  end
end
