module Ingestion
  # Avisa al worker de Python que hay un trabajo nuevo (LISTEN/NOTIFY).
  # Dentro de una transacción, Postgres entrega el aviso solo al confirmarla.
  class WorkerNotifier
    def call(job)
      PipelineJob.connection.exec_query("SELECT 1 FROM pg_notify($1, $2)", "Ingestion::WorkerNotifier",
        [ PipelineJob::CHANNEL, job.id.to_s ])
    end
  end
end
