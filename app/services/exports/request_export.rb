module Exports
  # Pide el Excel de la lista de registros con el filtro de la pantalla: crea
  # el pedido y deja el trabajo "export" para el worker de Python, todo o nada.
  class RequestExport
    KIND = "export".freeze
    # Versión del contrato contracts/export.schema.json que se envía.
    SCHEMA_VERSION = 1

    def initialize(enqueue: Ingestion.method(:enqueue_job))
      @enqueue = enqueue
    end

    def call(user:, filter:)
      return Result.failure(:invalid_filter, messages: filter.errors.full_messages) if filter.invalid?

      request = ExportRequest.transaction do
        ExportRequest.create!(requested_by: user, filter: filter.to_params,
          file_key: ActiveStorage::Blob.generate_unique_secure_token).tap do |created|
          @enqueue.call(organization: Current.organization, kind: KIND, payload: self.class.payload_for(created))
        end
      end
      Result.ok(request)
    end

    # El payload del contrato export v1. El filtro y la clave del archivo los
    # lee el worker del pedido.
    def self.payload_for(request)
      { schema_version: SCHEMA_VERSION, organization_id: request.organization_id, export_request_id: request.id }
    end
  end
end
