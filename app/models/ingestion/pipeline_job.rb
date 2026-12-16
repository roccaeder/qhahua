module Ingestion
  # Un trabajo para el worker de Python. Rails solo lo crea (EnqueueBatch);
  # el worker lo toma, lo procesa y actualiza su estado.
  class PipelineJob < ApplicationRecord
    include OrganizationScoped

    CHANNEL = "pipeline_jobs"
    INGEST = "ingest"
    REAPPLY = "reapply"
    STATUSES = %w[pending running completed failed].freeze

    validates :kind, presence: true
    validates :status, inclusion: { in: STATUSES }
    validates :payload, presence: true
  end
end
