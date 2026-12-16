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

  # Vuelve a clasificar las filas ya cargadas de la empresa (por ejemplo,
  # después de una decisión de la revisión), sin releer los Excel.
  #
  #   Ingestion.reapply(organization: org)
  #   # => Result.ok(pipeline_job)
  def reapply(organization:)
    Current.set(organization: organization) { EnqueueReapply.new.call }
  end

  # Deja un trabajo para el worker de Python. El payload debe cumplir el
  # contrato contracts/<kind>.schema.json.
  #
  #   Ingestion.enqueue_job(organization: org, kind: "export", payload: { … })
  #   # => Result.ok(pipeline_job)
  def enqueue_job(organization:, kind:, payload:)
    Current.set(organization: organization) { EnqueueJob.new.call(kind: kind, payload: payload) }
  end
end
