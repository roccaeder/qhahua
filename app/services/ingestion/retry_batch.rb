module Ingestion
  # Botón "Procesar de nuevo": vuelve a encolar un lote que falló. El worker
  # reemplaza las filas del lote al cargarlas, así que no se duplican.
  class RetryBatch
    def initialize(enqueue: EnqueueBatch.new)
      @enqueue = enqueue
    end

    def call(batch)
      return Result.failure(:not_failed, status: batch.status) unless batch.status == "failed"
      return Result.failure(:not_retryable) unless batch.retryable?

      @enqueue.call(batch)
    end
  end
end
