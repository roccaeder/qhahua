module Ingestion
  # Crea el lote de un Excel subido. Si el archivo no cumple FileRules, falla
  # con su motivo. Si la empresa ya cargó ese mismo archivo, falla con
  # :duplicate_file y dice cuándo se subió: para volver a procesarlo se
  # reintenta el lote existente.
  #
  # El lote nuevo queda en la cola del worker (EnqueueBatch), en estado queued.
  class RegisterBatch
    def initialize(enqueue: EnqueueBatch.new)
      @enqueue = enqueue
    end

    def call(user:, blob:)
      rules = FileRules.check(filename: blob.filename.to_s, byte_size: blob.byte_size)
      return rules if rules.failure?

      duplicate_of(blob) || create(user, blob)
    end

    private
      def create(user, blob)
        batch = ImportBatch.create!(uploaded_by: user, file: blob, file_checksum: blob.checksum)
        @enqueue.call(batch)
        Result.ok(batch.reload)
      rescue ActiveRecord::RecordNotUnique
        # Otra subida del mismo archivo ganó la carrera entre la búsqueda y el INSERT.
        duplicate_of(blob)
      end

      def duplicate_of(blob)
        previous = ImportBatch.find_by(file_checksum: blob.checksum)
        return unless previous

        Result.failure(:duplicate_file, batch_id: previous.id, uploaded_at: previous.created_at)
      end
  end
end
