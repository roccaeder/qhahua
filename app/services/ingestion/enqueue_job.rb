module Ingestion
  # Deja un trabajo para el worker de Python y lo avisa. Lo usan otros módulos
  # que necesitan trabajo pesado (Exports): pipeline_jobs es de Ingestion y
  # nadie más escribe en ella.
  class EnqueueJob
    def initialize(notifier: WorkerNotifier.new)
      @notifier = notifier
    end

    def call(kind:, payload:)
      job = PipelineJob.transaction(requires_new: true) do
        PipelineJob.create!(kind: kind, payload: payload).tap { |created| @notifier.call(created) }
      end
      Result.ok(job)
    end
  end
end
