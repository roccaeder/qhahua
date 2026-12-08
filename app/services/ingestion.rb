# Fachada del módulo Ingestion: la única puerta de entrada para el resto de la app.
#
# La fachada crece solo cuando otro módulo necesita algo nuevo.
module Ingestion
  module_function

  # Registra un Excel ya subido como un lote nuevo y lo deja en la cola del
  # worker de Python (estado queued).
  #
  #   Ingestion.register_batch(organization: org, user: Current.user, blob: blob)
  #   # => Result.ok(batch)
  #   # => Result.failure(:duplicate_file, batch_id: 12, uploaded_at: …)
  #   # => Result.failure(:invalid_file_type | :file_too_large, …)  (ver FileRules)
  def register_batch(organization:, user:, blob:)
    Current.set(organization: organization) { RegisterBatch.new.call(user: user, blob: blob) }
  end
end
