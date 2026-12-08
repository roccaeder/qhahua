module Ingestion
  # Un Excel subido y su paso por el procesamiento.
  #
  #   pending → queued → processing → completed
  #                          └──────→ failed → queued (reintento)
  #
  # El estado solo cambia con transition_to: Rails y el worker de Python pueden
  # tocar el mismo lote, así que el cambio se hace con un UPDATE condicionado al
  # estado actual y nunca pisa uno más nuevo.
  class ImportBatch < ApplicationRecord
    include OrganizationScoped

    TRANSITIONS = {
      "pending" => %w[queued],
      "queued" => %w[processing],
      "processing" => %w[completed failed],
      "completed" => [],
      "failed" => %w[queued]
    }.freeze
    STATUSES = TRANSITIONS.keys.freeze
    IN_PROGRESS = %w[pending queued processing].freeze
    # Pasos que el worker de Python registra en current_step, en orden.
    WORKER_STEPS = %w[check clean classify load].freeze

    belongs_to :uploaded_by, class_name: "User"
    belongs_to :header_warning_confirmed_by, class_name: "User", optional: true
    has_one_attached :file

    validates :status, inclusion: { in: STATUSES }
    validates :file_checksum, presence: true

    def in_progress? = status.in?(IN_PROGRESS)

    # La cabecera del Excel declara otra cantidad de registros que los que
    # trae la hoja. Solo se sabe cuando el worker terminó de leer.
    def header_mismatch?
      declared_rows.present? && rows_read.present? && declared_rows != rows_read
    end

    def header_warning_confirmed? = header_warning_confirmed_at.present?

    # Por qué falló: el error que el worker dejó en su último trabajo fallido.
    def failure_reason
      PipelineJob.where(status: "failed").where("payload->>'import_batch_id' = ?", id.to_s).order(id: :desc).pick(:last_error)
    end

    # Result.ok(self) con el estado nuevo, o Result.failure(:invalid_transition)
    # si no está permitida o si otro proceso cambió el estado antes.
    def transition_to(new_status)
      new_status = new_status.to_s
      return invalid_transition(new_status) unless TRANSITIONS.fetch(status).include?(new_status)

      changed = self.class.where(id: id, status: status).update_all(status: new_status, updated_at: Time.current)
      return invalid_transition(new_status, current: self.class.where(id: id).pick(:status)) if changed.zero?

      reload
      Result.ok(self)
    end

    private
      def invalid_transition(new_status, current: status)
        Result.failure(:invalid_transition, from: current, to: new_status)
      end
  end
end
