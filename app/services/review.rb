# Fachada del módulo Review: la única puerta de entrada para el resto de la app.
#
# La fachada crece solo cuando otro módulo necesita algo nuevo.
module Review
  module_function

  # Asigna un grupo de descripciones a una subcategoría. Lo recuerda para las
  # cargas siguientes y publica review.decided para reclasificar las filas.
  #
  #   Review.decide(organization: org, user: Current.user, group: "aligner", family_id: 7)
  #   # => Result.ok(review_decision)
  #   # => Result.failure(:unknown_family | :group_not_found)
  def decide(organization:, user:, group:, family_id:)
    Current.set(organization: organization) { AssignFamily.new.call(user: user, group: group, family_id: family_id) }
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
