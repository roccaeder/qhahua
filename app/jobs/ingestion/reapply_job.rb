module Ingestion
  # Encola la reclasificación de una empresa (lo disparan review.decided,
  # review.reverted y catalog.rule_added).
  class ReapplyJob < ApplicationJob
    def perform(organization_id)
      Ingestion.reapply(organization: Identity::Organization.find(organization_id))
    end
  end
end
