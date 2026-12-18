# Fachada del módulo Review: la única puerta de entrada para el resto de la app.
#
# La fachada crece solo cuando otro módulo necesita algo nuevo.
module Review
  module_function

  # Asigna un grupo de descripciones a una subcategoría. Lo recuerda para las
  # cargas siguientes y publica review.decided para reclasificar las filas.
  #
  # out_of_market: true lo marca fuera de mercado (sigue clasificado).
  # descriptions separa el grupo: solo esas se asignan, el resto sigue pendiente.
  #
  #   Review.decide(organization: org, user: Current.user, group: "aligner", family_id: 7)
  #   # => Result.ok(review_decision)
  #   # => Result.failure(:unknown_family | :group_not_found | :unknown_descriptions)
  def decide(organization:, user:, group:, family_id:, descriptions: nil, out_of_market: false)
    Current.set(organization: organization) do
      AssignFamily.new.call(user:, group:, family_id:, descriptions:, out_of_market:)
    end
  end

  # "No clasificar": el grupo (o esas descripciones) sale de la cola sin
  # subcategoría y no vuelve en las cargas siguientes.
  #
  #   Review.dismiss(organization: org, user: Current.user, group: "repuesto")
  #   # => Result.ok(review_decision)
  #   # => Result.failure(:group_not_found | :unknown_descriptions)
  def dismiss(organization:, user:, group:, descriptions: nil)
    Current.set(organization: organization) { DismissGroup.new.call(user:, group:, descriptions:) }
  end

  # Fusiona dos o más grupos en una subcategoría, todo o nada.
  #
  #   Review.merge_groups(organization: org, user: Current.user, groups: [ "caja", "cajon" ], family_id: 7)
  #   # => Result.ok([ review_decision, … ])
  #   # => Result.failure(:too_few_groups | :unknown_family | :group_not_found)
  def merge_groups(organization:, user:, groups:, family_id:, out_of_market: false)
    Current.set(organization: organization) do
      MergeGroups.new.call(user:, groups:, family_id:, out_of_market:)
    end
  end

  # Crea la subcategoría que el catálogo no tiene y le asigna el grupo.
  #
  #   Review.decide_new_family(organization: org, user: Current.user, group: "aligner",
  #     parent_id: 4, name: "Alineadores", unit_id: 2)
  #   # => Result.ok(review_decision)
  #   # => Result.failure(:invalid_family, messages: […] | :group_not_found)
  def decide_new_family(organization:, user:, group:, parent_id:, name:, unit_id:, out_of_market: false)
    Current.set(organization: organization) do
      AssignNewFamily.new.call(user:, group:, parent_id:, name:, unit_id:, out_of_market:)
    end
  end

  # Deshace una decisión: sus descripciones vuelven a la cola y se reclasifican.
  #
  #   Review.revert(organization: org, user: Current.user, decision: decision)
  #   # => Result.ok(review_decision)
  #   # => Result.failure(:already_reverted | :not_revertible)
  def revert(organization:, user:, decision:)
    Current.set(organization: organization) { RevertDecision.new.call(user:, decision:) }
  end

  # Cuántos grupos esperan una decisión: el número junto a "Calidad y revisión"
  # en el menú.
  #
  #   Review.pending_groups_count(organization: org)
  #   # => Result.ok(12)
  def pending_groups_count(organization:)
    Current.set(organization: organization) { Result.ok(PendingGroupsQuery.new.groups_count) }
  end
end
