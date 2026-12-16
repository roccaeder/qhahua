module Ingestion
  # Encola la reclasificación de una empresa (lo dispara review.decided).
  class ReapplyJob < ApplicationJob
    def perform(organization_id)
      Ingestion.reapply(organization: Identity::Organization.find(organization_id))
    end
  end
end
