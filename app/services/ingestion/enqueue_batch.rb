module Ingestion
  # Deja un lote en la cola del worker de Python. En una sola transacción:
  # el lote pasa de pending a queued, se guarda el trabajo y se avisa por
  # pg_notify (Postgres entrega el aviso solo si la transacción se confirma).
  #
  # Si el lote ya no está pending, no encola de nuevo: falla con
  # :invalid_transition y no deja un trabajo duplicado.
  class EnqueueBatch
    # Versión del contrato contracts/ingest.schema.json que se envía.
    SCHEMA_VERSION = 1

    def initialize(notifier: WorkerNotifier.new)
      @notifier = notifier
    end

    def call(batch)
      transition = nil
      # requires_new: dentro de otra transacción, se deshace completo igual.
      job = ImportBatch.transaction(requires_new: true) do
        transition = batch.transition_to(:queued)
        raise ActiveRecord::Rollback if transition.failure?

        created = PipelineJob.create!(kind: PipelineJob::INGEST, payload: self.class.payload_for(batch))
        @notifier.call(created)
        created
      end
      job ? Result.ok(job) : transition
    end

    # El payload del contrato ingest v1.
    def self.payload_for(batch)
      {
        schema_version: SCHEMA_VERSION,
        organization_id: batch.organization_id,
        import_batch_id: batch.id,
        file_key: batch.file.blob.key
      }
    end
  end
end
