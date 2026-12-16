module Review
  # Un grupo que el catálogo todavía no tiene: crea la subcategoría (por la
  # fachada de Catalog) y le asigna el grupo, todo o nada.
  class AssignNewFamily
    def initialize(groups: PendingGroupsQuery.new, assign: AssignFamily.new(groups: groups))
      @groups = groups
      @assign = assign
    end

    def call(user:, group:, parent_id:, name:, unit_id:, out_of_market: false)
      return Result.failure(:group_not_found) if @groups.descriptions(group).empty?

      result = nil
      ReviewDecision.transaction do
        created = Catalog.create_family(organization: Current.organization, parent_id: parent_id, name: name, unit_id: unit_id)
        result = created.success? ? @assign.call(user:, group:, family_id: created.value, out_of_market:) : created
        raise ActiveRecord::Rollback if result.failure?
      end
      result
    end
  end
end
