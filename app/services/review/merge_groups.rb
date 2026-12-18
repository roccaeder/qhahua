module Review
  # Fusiona grupos que el agrupamiento separó pero son lo mismo: todos van a
  # una subcategoría, en una transacción. Queda una decisión por grupo (así se
  # deshace cada uno, #94) y se avisa una sola vez para reclasificar.
  class MergeGroups
    MIN_GROUPS = 2

    def initialize(assign: AssignFamily.new)
      @assign = assign
    end

    def call(user:, groups:, family_id:, out_of_market: false)
      groups = Array(groups).map(&:to_s).uniq
      return Result.failure(:too_few_groups) if groups.size < MIN_GROUPS

      family_id = Integer(family_id, exception: false)
      return Result.failure(:unknown_family) unless @assign.known_family?(family_id)

      result = assign_all(user:, groups:, family_id:, out_of_market:)
      @assign.announce(result.value.last) if result.success?
      result
    end

    private
      def assign_all(user:, groups:, family_id:, out_of_market:)
        decisions = []
        failure = nil
        ReviewDecision.transaction do
          groups.each do |group|
            result = @assign.assign(user:, group:, family_id:, out_of_market:)
            next decisions << result.value if result.success?

            failure = result
            raise ActiveRecord::Rollback
          end
        end
        failure || Result.ok(decisions)
      end
  end
end
