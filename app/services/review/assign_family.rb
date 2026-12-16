module Review
  # Asigna un grupo a una subcategoría: guarda cada descripción del grupo en la
  # memoria, deja el historial y avisa con review.decided para que el worker
  # reclasifique las filas. Aceptar la sugerencia es esto mismo con la
  # subcategoría sugerida.
  #
  # out_of_market marca el grupo como fuera de mercado: sigue clasificado y
  # cuenta en los totales; Registros lo muestra marcado. Quitar la marca es deshacer
  # la decisión (#94).
  class AssignFamily
    EVENT = "review.decided".freeze

    def initialize(groups: PendingGroupsQuery.new, events: EventBus)
      @groups = groups
      @events = events
    end

    def call(user:, group:, family_id:, out_of_market: false)
      family_id = Integer(family_id, exception: false)
      return Result.failure(:unknown_family) unless known_family?(family_id)

      descriptions = @groups.descriptions(group)
      return Result.failure(:group_not_found) if descriptions.empty?

      decision = ReviewDecision.transaction do
        rows_count = @groups.rows_count(group)
        remember(descriptions, family_id, user, out_of_market)
        ReviewDecision.create!(user: user, description_group: group, product_family_id: family_id,
          descriptions_count: descriptions.size, rows_count: rows_count, out_of_market: out_of_market)
      end
      @events.publish(EVENT, organization_id: Current.organization.id, review_decision_id: decision.id)
      Result.ok(decision)
    end

    private
      def known_family?(family_id)
        family_id && Catalog.family_labels(Current.organization).value.key?(family_id)
      end

      def remember(descriptions, family_id, user, out_of_market)
        DescriptionDecision.upsert_all(
          descriptions.map do |description|
            { organization_id: Current.organization.id, description: description,
              product_family_id: family_id, decided_by_id: user.id, out_of_market: out_of_market }
          end,
          unique_by: %i[organization_id description]
        )
      end
  end
end
