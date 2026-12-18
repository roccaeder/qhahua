module Review
  # Deshace una decisión: borra de la memoria las descripciones que guardó,
  # deja en el historial quién la deshizo y cuándo, y avisa con review.reverted
  # para reclasificar. Las filas vuelven a la cola de revisión y la marca fuera
  # de mercado se va con la memoria. Volver a asignar el grupo es otra decisión.
  class RevertDecision
    EVENT = "review.reverted".freeze

    def initialize(events: EventBus)
      @events = events
    end

    def call(user:, decision:)
      ReviewDecision.transaction do
        decision.lock!
        next Result.failure(:already_reverted) if decision.reverted?
        # Guardada antes de que la memoria apuntara a su decisión (#94).
        remembered = DescriptionDecision.where(review_decision_id: decision.id)
        next Result.failure(:not_revertible) unless remembered.exists?

        remembered.delete_all
        decision.update!(reverted_at: Time.current, reverted_by: user)
        Result.ok(decision)
      end.tap do |result|
        @events.publish(EVENT, organization_id: Current.organization.id, review_decision_id: decision.id) if result.success?
      end
    end
  end
end
