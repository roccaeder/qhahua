module Identity
  class ChangeRole
    include OwnerGuard

    def call(membership:, role:)
      return Result.failure(:invalid_role) unless Membership.roles.key?(role.to_s)

      keeping_an_owner(membership, stays_owner: role.to_s == "owner") do
        membership.update!(role: role)
      end
    end
  end
end
