module Exports
  # Un pedido de descarga a Excel. Rails lo crea en "queued"; el worker de
  # Python lo pasa a "processing" y lo deja en "completed" (con row_count) o
  # "failed". El enlace sirve hasta DOWNLOADABLE_FOR después de terminar.
  class ExportRequest < ApplicationRecord
    include OrganizationScoped

    self.table_name = "export_requests"

    STATUSES = %w[queued processing completed failed].freeze
    DOWNLOADABLE_FOR = 24.hours
    FILENAME = "registros.xlsx".freeze
    CONTENT_TYPE = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet".freeze

    belongs_to :requested_by, class_name: "User"

    validates :status, inclusion: { in: STATUSES }
    validates :file_key, presence: true

    def in_progress? = status.in?(%w[queued processing])
    def completed? = status == "completed"
    def failed? = status == "failed"

    def expired?(now: Time.current)
      completed? && completed_at < now - DOWNLOADABLE_FOR
    end

    def downloadable?(now: Time.current)
      completed? && !expired?(now: now)
    end
  end
end
