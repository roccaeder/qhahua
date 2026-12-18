module Review
  # Asigna un grupo a una subcategoría: guarda cada descripción del grupo en la
  # memoria, deja el historial y avisa con review.decided para que el worker
  # reclasifique las filas. Aceptar la sugerencia es esto mismo con la
  # subcategoría sugerida.
  #
  # Con descriptions se separa el grupo: solo esas descripciones se asignan y
  # el resto sigue pendiente.
  #
  # out_of_market marca el grupo como fuera de mercado: sigue clasificado y
  # cuenta en los totales; Registros lo muestra marcado. Quitar la marca es deshacer
  # la decisión (RevertDecision).
  class AssignFamily
    EVENT = "review.decided".freeze

    def initialize(groups: PendingGroupsQuery.new, events: EventBus)
      @groups = groups
      @events = events
    end

    def call(user:, group:, family_id:, descriptions: nil, out_of_market: false)
      family_id = Integer(family_id, exception: false)
      return Result.failure(:unknown_family) unless known_family?(family_id)

      result = assign(user:, group:, family_id:, descriptions:, out_of_market:)
      announce(result.value) if result.success?
      result
    end

    # Lo mismo sin avisar: quien asigna varios grupos avisa una sola vez.
    def assign(user:, group:, family_id:, descriptions: nil, out_of_market: false)
      pending = @groups.descriptions(group)
      return Result.failure(:group_not_found) if pending.empty?

      chosen = descriptions.nil? ? pending : descriptions.map(&:to_s).uniq
      return Result.failure(:unknown_descriptions) if chosen.empty? || (chosen - pending).any?

      ReviewDecision.transaction do
        # Antes de recordar: una descripción recordada ya no está pendiente.
        rows_count = @groups.rows_count(group, descriptions: chosen)
        decision = ReviewDecision.create!(user: user, description_group: group, product_family_id: family_id,
          descriptions_count: chosen.size, rows_count: rows_count, out_of_market: out_of_market)
        remember(chosen, decision)
        Result.ok(decision)
      end
    end

    def known_family?(family_id)
      family_id && Catalog.family_labels(Current.organization).value.key?(family_id)
    end

    def announce(decision)
      @events.publish(EVENT, organization_id: Current.organization.id, review_decision_id: decision.id)
    end

    private
      def remember(descriptions, decision)
        DescriptionDecision.upsert_all(
          descriptions.map do |description|
            { organization_id: Current.organization.id, description: description, review_decision_id: decision.id,
              product_family_id: decision.product_family_id, decided_by_id: decision.user_id,
              out_of_market: decision.out_of_market }
          end,
          unique_by: %i[organization_id description]
        )
      end
  end
end
