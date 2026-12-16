module Ingestion
  # Pide al worker de Python que vuelva a clasificar las filas de la empresa
  # (memoria, reglas, similitud y grupos) sin releer los Excel.
  #
  # Idempotente: si ya hay una reclasificación esperando, no deja otra; la que
  # espera leerá el catálogo y la memoria al empezar, con todo lo decidido.
  class EnqueueReapply
    # Versión del contrato contracts/reapply.schema.json que se envía.
    SCHEMA_VERSION = 1

    def initialize(notifier: WorkerNotifier.new)
      @notifier = notifier
    end

    def call
      waiting = PipelineJob.find_by(kind: PipelineJob::REAPPLY, status: "pending")
      return Result.ok(waiting) if waiting

      job = PipelineJob.transaction(requires_new: true) do
        PipelineJob.create!(kind: PipelineJob::REAPPLY, payload: self.class.payload_for(Current.organization))
          .tap { |created| @notifier.call(created) }
      end
      Result.ok(job)
    end

    # El payload del contrato reapply v1.
    def self.payload_for(organization)
      { schema_version: SCHEMA_VERSION, organization_id: organization.id }
    end
  end
end
